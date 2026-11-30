local LrApplication = import 'LrApplication'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrProgressScope = import 'LrProgressScope'
local LrFunctionContext = import 'LrFunctionContext'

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

local function runWithLiveProgress(cmd, progressFile, progress)
    local doneFile = progressFile .. '.done'
    local pidFile = progressFile .. '.pid'
    LrFileUtils.delete(progressFile)
    LrFileUtils.delete(doneFile)
    LrFileUtils.delete(pidFile)

    -- Launch background subshell with all stdio detached so LrTasks.execute returns immediately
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

LrFunctionContext.postAsyncTaskWithContext('AntigravityFaceGroupTask', function(taskCtx)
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

    local progress = LrProgressScope({ title = 'Antigravity AI 人物自動分組 (A/B/C)' })
    progress:setCancelable(true)
    progress:setPortionComplete(0.01, 1.0)
    progress:setCaption(string.format('準備分析 %d 張照片...', #photos))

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
        progress:setPortionComplete(1.0, 1.0)
    progress:done()
        LrDialogs.message('找不到有效檔案路徑', '目前選取的項目沒有本機檔案路徑。', 'warning')
        return
    end

    local tmpIn = '/tmp/agy_face_paths.txt'
    local tmpOut = '/tmp/agy_face_result.lua'

    local f, ferr = io.open(tmpIn, 'w')
    if not f then
        progress:setPortionComplete(1.0, 1.0)
    progress:done()
        LrDialogs.message('無法寫入暫存檔', tostring(ferr), 'critical')
        return
    end
    f:write(table.concat(pathLines, '\n') .. '\n')
    f:close()

    local tmpProg = '/tmp/agy_face_progress.txt'
    local unifiedRoot = resolveUnifiedRoot()
    local pyBin = unifiedRoot .. '/.venv/bin/python'
    local pyEngine = unifiedRoot .. '/engine/face_group_engine.py'
    local cmd

    local checkPy = io.open(pyBin, 'r')
    local checkEng = io.open(pyEngine, 'r')
    if checkPy and checkEng then
        checkPy:close()
        checkEng:close()
        cmd = 'env -u PATH_LOCALE LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 PYTHONUTF8=1 '
            .. shellQuote(pyBin) .. ' ' .. shellQuote(pyEngine) .. ' '
            .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
            .. ' --progress ' .. shellQuote(tmpProg)
    else
        if checkPy then checkPy:close() end
        if checkEng then checkEng:close() end
        local cliPath = LrPathUtils.child(_PLUGIN.path, 'face_group_cli')
        if not LrFileUtils.exists(cliPath) then
            cliPath = unifiedRoot .. '/AntigravityFaceGrouper.lrplugin/face_group_cli'
        end
        cmd = shellQuote(cliPath) .. ' ' .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
    end

    local exitCode, canceled = runWithLiveProgress(cmd, tmpProg, progress)
    if canceled then
        progress:setPortionComplete(1.0, 1.0)
        progress:done()
        notifyUnifiedPanel(nil, '已取消人物辨識分組')
        return
    end

    if exitCode ~= 0 then
        progress:setPortionComplete(1.0, 1.0)
        progress:done()
        notifyUnifiedPanel(nil, '⚠️ 人物分析執行失敗 (code ' .. tostring(exitCode) .. ')')
        LrDialogs.message('人物分析執行失敗', '引擎回傳錯誤碼：' .. tostring(exitCode), 'critical')
        return
    end

    local ok, result = pcall(dofile, tmpOut)
    if not ok or type(result) ~= 'table' then
        progress:setPortionComplete(1.0, 1.0)
    progress:done()
        LrDialogs.message('讀取人物分析結果失敗', tostring(result), 'critical')
        return
    end

    local peopleCount = result.peopleCount or 0
    local groups = result.groups or {}
    local sourceName = getActiveSourceLabel(catalog)
    local rootSetName = 'AI 人物分組 (A/B/C)'

    local summaryLines = {}
    progress:setPortionComplete(0.95, 1.0)
    progress:setCaption(string.format('正在寫入 %d 個 Lightroom 集合與關鍵字（絕不刪除照片）...', #groups))

    catalog:withWriteAccessDo('Antigravity AI 人物自動分組', function()
        local kwCache = {}
        local function getKw(name)
            if not kwCache[name] then
                kwCache[name] = catalog:createKeyword(name, {}, true, nil, true)
            end
            return kwCache[name]
        end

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

                if #grpPhotos > 0 then
                    local chain = grp.folderChain
                    if not chain or #chain == 0 then
                        chain = { sourceName }
                    end
                    local folderSet = getOrCreateFolderSet(chain)
                    local colName = string.format('Group %s (%d張)', grp.name, #grpPhotos)
                    local col = catalog:createCollection(colName, folderSet, true)
                    col:removeAllPhotos()
                    col:addPhotos(grpPhotos)

                    -- Also add individual person keywords (AI_人物_A, AI_人物_B) and combo keyword (AI_人物組_A,B)
                    local labels = grp.labels or {}
                    if #labels > 0 then
                        local comboKw = getKw('AI_人物組_' .. grp.name)
                        for _, p in ipairs(grpPhotos) do
                            p:addKeyword(comboKw)
                            for _, lbl in ipairs(labels) do
                                p:addKeyword(getKw('AI_人物_' .. lbl))
                            end
                        end
                    end

                    table.insert(summaryLines, string.format('• [%s] Group %s：%d 張', table.concat(chain, '/'), grp.name, #grpPhotos))
                end
            end
        end
    end)

    progress:setPortionComplete(1.0, 1.0)
    progress:done()

    local maxShow = math.min(#summaryLines, 15)
    local preview = {}
    for i = 1, maxShow do
        table.insert(preview, summaryLines[i])
    end
    if #summaryLines > maxShow then
        table.insert(preview, string.format('...及其他 %d 個分組', #summaryLines - maxShow))
    end

    local backendUsed = result.backend or 'Apple Vision'
    local msg = string.format(
        '已完成「%s」共 %d 張照片的人物辨識分組（沒有刪除任何照片）！\n\n' ..
        '• 使用模型：%s\n' ..
        '• 共辨識出 %d 位主要人物（A, B, C...）\n' ..
        '• 已在左側「集合」面板建立：\n  「%s」→ <原本資料夾> → Group A / B / A,B ...\n\n' ..
        '分組摘要：\n%s',
        sourceName, #pathLines, backendUsed, peopleCount, rootSetName, table.concat(preview, '\n')
    )
    notifyUnifiedPanel(nil, string.format('✅ 人物分組完成：%d 張 → %d 位人物 / %d 組', #pathLines, peopleCount, #groups))
    LrDialogs.message('Antigravity AI 人物分組完成', msg, 'info')
end)
