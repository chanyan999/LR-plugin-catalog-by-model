local LrApplication = import 'LrApplication'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrProgressScope = import 'LrProgressScope'
local LrFunctionContext = import 'LrFunctionContext'

local M = {}

local function notifyUnifiedPanel(ctrlCmd, statusTxt)
    local pf = io.open('/tmp/agy_unified_panel.pid', 'r')
    if not pf then return end
    pf:close()
    if statusTxt then
        local sf = io.open('/tmp/agy_unified_panel_status.txt', 'w')
        if sf then sf:write(statusTxt .. '\n'); sf:close() end
    end
    if ctrlCmd then
        local cf = io.open('/tmp/agy_unified_panel_ctrl.txt', 'a')
        if cf then cf:write(ctrlCmd .. '\n'); cf:close() end
    end
end

local function resolveUnifiedRoot()
    local rootHint = LrPathUtils.child(_PLUGIN.path, 'engine_root.lua')
    local ok, val = pcall(dofile, rootHint)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return LrPathUtils.parent(_PLUGIN.path)
end

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function loadConfiguredThreshold()
    local root = resolveUnifiedRoot()
    local pyBin = root .. '/.venv/bin/python'
    local cfgCli = root .. '/engine/config_cli.py'
    local checkPy = io.open(pyBin, 'r')
    local checkCli = io.open(cfgCli, 'r')
    if checkPy and checkCli then
        checkPy:close()
        checkCli:close()
        local tmpLua = '/tmp/agy_cfg_read_runner.lua'
        local rc = LrTasks.execute('env -u PATH_LOCALE LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 PYTHONUTF8=1 ' .. shellQuote(pyBin) .. ' ' .. shellQuote(cfgCli) .. ' read ' .. shellQuote(tmpLua))
        if rc == 0 then
            local ok, tbl = pcall(dofile, tmpLua)
            if ok and type(tbl) == 'table' and type(tbl.auto_tagger) == 'table' then
                local v = tonumber(tbl.auto_tagger.similarity_threshold)
                if v and v >= 0.50 and v <= 0.999 then
                    return v
                end
            end
        end
    else
        if checkPy then checkPy:close() end
        if checkCli then checkCli:close() end
    end
    return 0.90
end

local function formatThreshold(v)
    local s = string.format('%.2f', v)
    if s:sub(-1) == '0' then
        s = s:sub(1, -2)
    end
    return s
end

local function runWithLiveProgress(cmd, progressFile, progress)
    local doneFile = progressFile .. '.done'
    local pidFile = progressFile .. '.pid'
    LrFileUtils.delete(progressFile)
    LrFileUtils.delete(doneFile)
    LrFileUtils.delete(pidFile)

    local bgCmd = '( ( ' .. cmd .. ' ) >/dev/null 2>&1; echo $? > ' .. shellQuote(doneFile)
        .. ' ) </dev/null >/dev/null 2>&1 & echo $! > ' .. shellQuote(pidFile)
    LrTasks.execute(bgCmd)

    while true do
        if progress:isCanceled() then
            local pf = io.open(pidFile, 'r')
            if pf then
                local pid = pf:read('*l')
                pf:close()
                if pid and pid:match('^%d+$') then
                    LrTasks.execute('pkill -TERM -P ' .. pid .. ' 2>/dev/null; kill -TERM ' .. pid .. ' 2>/dev/null')
                end
            end
            LrFileUtils.delete(progressFile); LrFileUtils.delete(doneFile); LrFileUtils.delete(pidFile)
            return nil, true
        end

        local progF = io.open(progressFile, 'r')
        if progF then
            local fracStr = progF:read('*l')
            local capStr = progF:read('*l')
            progF:close()
            local frac = tonumber(fracStr)
            if frac then
                progress:setPortionComplete(math.max(0, math.min(0.95, frac)), 1.0)
            end
            if capStr and capStr ~= '' then
                progress:setCaption(capStr)
                notifyUnifiedPanel(nil, '⏳ ' .. capStr)
            end
        end

        local df = io.open(doneFile, 'r')
        if df then
            local codeStr = df:read('*l')
            df:close()
            LrFileUtils.delete(progressFile); LrFileUtils.delete(doneFile); LrFileUtils.delete(pidFile)
            return tonumber(codeStr) or 1, false
        end

        LrTasks.sleep(0.2)
    end
end

local function getActiveSourceLabel(catalog)
    local sources = catalog:getActiveSources()
    if sources and #sources > 0 then
        local s = sources[1]
        if type(s) == 'table' and s.getName then
            local ok, name = pcall(function() return s:getName() end)
            if ok and name and name ~= '' then
                return name
            end
        end
    end
    return os.date('%Y%m%d_%H%M')
end

function M.run(mode)
    LrFunctionContext.postAsyncTaskWithContext('AntigravityAutoTaggerTask', function(taskCtx)
        taskCtx:addCleanupHandler(function()
            notifyUnifiedPanel('idle', nil)
        end)

        local catalog = LrApplication.activeCatalog()
        local photos = catalog:getMultipleSelectedOrAllPhotos()

        if not photos or #photos == 0 then
            notifyUnifiedPanel(nil, '⚠️ 請先打開資料夾或選取照片')
            LrDialogs.message('找不到照片', '請先在圖庫中打開一個資料夾或選取照片。', 'warning')
            return
        end

        local threshold = loadConfiguredThreshold()
        local threshStr = formatThreshold(threshold)

        local isGroupOnly = (mode == 'group_only')
        local title = isGroupOnly
            and string.format('Antigravity AI：正在計算相似度 (>%s) 並分組...', threshStr)
            or string.format('Antigravity AI：正在分析所有照片（人臉 / 眼神 / 閉眼 / 相似度 >%s）...', threshStr)

        local progress = LrProgressScope({ title = title })
        progress:setCancelable(true)
        progress:setPortionComplete(0.01, 1.0)
        progress:setCaption(string.format('準備處理 %d 張照片...', #photos))

        -- Build path list & exact lookup map
        local photoByPath = {}
        local pathLines = {}
        for _, p in ipairs(photos) do
            local path = p:getRawMetadata('path')
            if path and path ~= '' then
                photoByPath[path] = p
                table.insert(pathLines, path)
            end
        end

        if #pathLines == 0 then
            progress:done()
            LrDialogs.message('找不到有效檔案路徑', '目前選取的項目沒有本機檔案路徑。', 'warning')
            return
        end

        local tmpIn = '/tmp/agy_lrc_paths.txt'
        local tmpOut = '/tmp/agy_lrc_result.lua'

        local f, ferr = io.open(tmpIn, 'w')
        if not f then
            progress:done()
            LrDialogs.message('無法寫入暫存檔', tostring(ferr), 'critical')
            return
        end
        f:write(table.concat(pathLines, '\n') .. '\n')
        f:close()

        local tmpProg = '/tmp/agy_lrc_progress.txt'
        local cliPath = LrPathUtils.child(_PLUGIN.path, 'analyze_cli')
        if not LrFileUtils.exists(cliPath) then
            cliPath = resolveUnifiedRoot() .. '/AntigravityAutoTagger.lrplugin/analyze_cli'
        end
        local cmd = shellQuote(cliPath) .. ' ' .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
            .. ' --threshold ' .. string.format('%.2f', threshold)
            .. ' --progress ' .. shellQuote(tmpProg)
        if isGroupOnly then
            cmd = cmd .. ' --group-only'
        end

        local exitCode, canceled = runWithLiveProgress(cmd, tmpProg, progress)
        if canceled then
            progress:done()
            notifyUnifiedPanel(nil, '已取消選片分析')
            return
        end
        if exitCode ~= 0 then
            progress:done()
            notifyUnifiedPanel(nil, '⚠️ 選片分析執行失敗 (code ' .. tostring(exitCode) .. ')')
            LrDialogs.message('分析執行失敗', 'analyze_cli 回傳錯誤碼：' .. tostring(exitCode), 'critical')
            return
        end

        local ok, result = pcall(dofile, tmpOut)
        if not ok or type(result) ~= 'table' then
            progress:done()
            LrDialogs.message('讀取分析結果失敗', tostring(result), 'critical')
            return
        end

        local tags = result.tags or {}
        local groups = result.groups or {}
        local usedThresh = result.threshold or threshStr
        local sourceName = getActiveSourceLabel(catalog)
        local rootSetName = string.format('AI 相似分組 (>%s)', usedThresh)

        local colorCounts = { red = 0, yellow = 0, blue = 0, purple = 0 }
        local taggedCount = 0
        local groupedPhotoCount = 0
        local folderSetCount = 0
        local seenFolderKeys = {}

        progress:setPortionComplete(0.95, 1.0)
        progress:setCaption('正在依原本資料夾結構寫入標籤與相似分組集合（不刪除任何照片）...')

        catalog:withWriteAccessDo('Antigravity AI 標籤與相似分組', function()
            local kwCache = {}
            local function getKw(name)
                if not kwCache[name] then
                    kwCache[name] = catalog:createKeyword(name, {}, true, nil, true)
                end
                return kwCache[name]
            end

            -- 1. Apply Color Labels & Keywords
            for _, entry in ipairs(tags) do
                local photo = photoByPath[entry.path]
                if photo then
                    if entry.color then
                        if not isGroupOnly then
                            photo:setRawMetadata('colorNameForLabel', entry.color)
                        else
                            local cur = photo:getRawMetadata('colorNameForLabel')
                            if not cur or cur == '' or cur == 'none' then
                                photo:setRawMetadata('colorNameForLabel', entry.color)
                            end
                        end
                        if colorCounts[entry.color] ~= nil then
                            colorCounts[entry.color] = colorCounts[entry.color] + 1
                        end
                    end
                    if entry.keywords then
                        for _, kwName in ipairs(entry.keywords) do
                            photo:addKeyword(getKw(kwName))
                        end
                    end
                    taggedCount = taggedCount + 1
                end
            end

            -- 2. Create nested Collection Sets mirroring original folder structure
            if #groups > 0 then
                local rootSet = catalog:createCollectionSet(rootSetName, nil, true)
                local setCache = {}

                local function getOrCreateFolderSet(chain)
                    local curParent = rootSet
                    local key = ''
                    for _, seg in ipairs(chain) do
                        key = key .. '/' .. seg
                        if not setCache[key] then
                            setCache[key] = catalog:createCollectionSet(seg, curParent, true)
                        end
                        curParent = setCache[key]
                    end
                    if not seenFolderKeys[key] then
                        seenFolderKeys[key] = true
                        folderSetCount = folderSetCount + 1
                    end
                    return curParent
                end

                for _, grp in ipairs(groups) do
                    local grpPhotos = {}
                    for _, pth in ipairs(grp.paths or {}) do
                        local photo = photoByPath[pth]
                        if photo then
                            table.insert(grpPhotos, photo)
                        end
                    end
                    if #grpPhotos >= 2 then
                        local chain = grp.folderChain
                        if not chain or #chain == 0 then
                            chain = { sourceName }
                        end
                        local folderSet = getOrCreateFolderSet(chain)
                        local colName = string.format('相似組 #%02d (%d張)', grp.id, #grpPhotos)
                        local col = catalog:createCollection(colName, folderSet, true)
                        col:removeAllPhotos()
                        col:addPhotos(grpPhotos)
                        groupedPhotoCount = groupedPhotoCount + #grpPhotos
                    end
                end
            end
        end)

        progress:done()

        local msg
        if isGroupOnly then
            msg = string.format(
                '已完成「%s」共 %d 張照片的相似度分析（沒有刪除任何照片）！\n\n' ..
                '• 依原本資料夾分開比對，共在 %d 個資料夾找到 %d 組相似度 > %s（共 %d 張）\n' ..
                '• 已在左側「集合」面板建立階層結構：\n  「%s」→ <原本資料夾名稱> → 相似組 #01、#02 ...',
                sourceName, #pathLines, folderSetCount, #groups, usedThresh, groupedPhotoCount, rootSetName
            )
        else
            msg = string.format(
                '已完成「%s」共 %d 張照片的 AI 分析與分組（沒有刪除任何照片）！\n\n' ..
                '標籤統計（共標記 %d 張）：\n' ..
                '• 🔴 紅色（並沒有五官）：%d 張\n' ..
                '• 🟡 黃色（已合起雙眼）：%d 張\n' ..
                '• 🔵 藍色（人眼並沒有望著我）：%d 張\n' ..
                '• 🟣 紫色（相似度超過 %s）：%d 張\n\n' ..
                '相似分組（> %s，依原資料夾分開）：\n' ..
                '• 共在 %d 個資料夾分成 %d 組（%d 張），位於左側「集合」面板：\n  「%s」→ <原本資料夾名稱> → 相似組 #01 ...',
                sourceName, #pathLines, taggedCount,
                colorCounts.red, colorCounts.yellow, colorCounts.blue, usedThresh, colorCounts.purple,
                usedThresh, folderSetCount, #groups, groupedPhotoCount, rootSetName
            )
        end

        notifyUnifiedPanel(nil, string.format('✅ 選片分析完成：%d 張 → %d 組相似照', #pathLines, #groups))
        LrDialogs.message('Antigravity AI 完成', msg, 'info')
    end)
end

return M
