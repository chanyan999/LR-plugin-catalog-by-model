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

local function loadAutoTaggerConfig()
    local cfg = {
        similarity_threshold = 0.90,
        eye_closed_percent = 60,
        enable_no_face = true,
        enable_eyes_closed = true,
        enable_not_looking = true,
        enable_similar = true,
        color_no_face = 'red',
        color_eyes_closed = 'yellow',
        color_not_looking = 'blue',
        color_similar = 'purple',
        gaze_max_yaw = 60.0,
        gaze_max_pitch = 30.0,
        gaze_max_pupil_x = 16.5,
        gaze_max_pupil_y = 24.0,
        gaze_combo_yaw = 44.0,
        gaze_combo_pupil_x = 13.5,
        gaze_subject_only = false,
    }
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
                local at = tbl.auto_tagger
                local v = tonumber(at.similarity_threshold)
                if v and v >= 0.50 and v <= 0.999 then
                    cfg.similarity_threshold = v
                end
                local e = tonumber(at.eye_closed_percent)
                if e and e >= 20 and e <= 95 then
                    cfg.eye_closed_percent = math.floor(e + 0.5)
                end
                if at.enable_no_face ~= nil then cfg.enable_no_face = (at.enable_no_face == true) end
                if at.enable_eyes_closed ~= nil then cfg.enable_eyes_closed = (at.enable_eyes_closed == true) end
                if at.enable_not_looking ~= nil then cfg.enable_not_looking = (at.enable_not_looking == true) end
                if at.enable_similar ~= nil then cfg.enable_similar = (at.enable_similar == true) end
                local validColors = { red = true, yellow = true, green = true, blue = true, purple = true, none = true }
                if type(at.color_no_face) == 'string' and validColors[at.color_no_face] then cfg.color_no_face = at.color_no_face end
                if type(at.color_eyes_closed) == 'string' and validColors[at.color_eyes_closed] then cfg.color_eyes_closed = at.color_eyes_closed end
                if type(at.color_not_looking) == 'string' and validColors[at.color_not_looking] then cfg.color_not_looking = at.color_not_looking end
                if type(at.color_similar) == 'string' and validColors[at.color_similar] then cfg.color_similar = at.color_similar end
                local gy = tonumber(at.gaze_max_yaw); if gy and gy >= 15 and gy <= 85 then cfg.gaze_max_yaw = gy end
                local gp = tonumber(at.gaze_max_pitch); if gp and gp >= 10 and gp <= 60 then cfg.gaze_max_pitch = gp end
                local gpx = tonumber(at.gaze_max_pupil_x); if gpx and gpx >= 5 and gpx <= 35 then cfg.gaze_max_pupil_x = gpx end
                local gpy = tonumber(at.gaze_max_pupil_y); if gpy and gpy >= 8 and gpy <= 45 then cfg.gaze_max_pupil_y = gpy end
                local gcy = tonumber(at.gaze_combo_yaw); if gcy and gcy >= 15 and gcy <= 75 then cfg.gaze_combo_yaw = gcy end
                local gcx = tonumber(at.gaze_combo_pupil_x); if gcx and gcx >= 5 and gcx <= 30 then cfg.gaze_combo_pupil_x = gcx end
                if at.gaze_subject_only ~= nil then cfg.gaze_subject_only = (at.gaze_subject_only == true) end
            end
        end
    else
        if checkPy then checkPy:close() end
        if checkCli then checkCli:close() end
    end
    return cfg
end

local function colorBadge(c)
    local map = {
        red    = '🔴 紅色',
        yellow = '🟡 黃色',
        green  = '🟢 綠色',
        blue   = '🔵 藍色',
        purple = '🟣 紫色',
        none   = '⚪ 不標顏色',
    }
    return map[c] or '⚪ 不標顏色'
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

        local tagCfg = loadAutoTaggerConfig()
        local threshold = tagCfg.similarity_threshold
        local eyeClosedPct = tagCfg.eye_closed_percent
        local threshStr = formatThreshold(threshold)

        local isGroupOnly = (mode == 'group_only')
        local enNoFace = (not isGroupOnly) and tagCfg.enable_no_face
        local enEyes = (not isGroupOnly) and tagCfg.enable_eyes_closed
        local enNotLook = (not isGroupOnly) and tagCfg.enable_not_looking
        local enSimilar = isGroupOnly or tagCfg.enable_similar

        if not (enNoFace or enEyes or enNotLook or enSimilar) then
            notifyUnifiedPanel(nil, '⚠️ 請至少勾選一項分析項目')
            LrDialogs.message('未勾選任何分析項目', '請至少勾選一項要啟用的選片分析項目（五官 / 閉眼 / 並沒有望向我 / 相似連拍）再執行。', 'warning')
            return
        end

        local enabledLabels = {}
        if enNoFace then table.insert(enabledLabels, '五官') end
        if enEyes then table.insert(enabledLabels, string.format('閉眼≥%d%%', eyeClosedPct)) end
        if enNotLook then table.insert(enabledLabels, '沒有望向我') end
        if enSimilar then table.insert(enabledLabels, '相似>' .. threshStr) end

        local title = 'Antigravity AI：正在分析照片（' .. table.concat(enabledLabels, ' / ') .. '）...'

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
            .. ' --eye-closed-pct ' .. tostring(eyeClosedPct)
            .. ' --enable-no-face ' .. (enNoFace and '1' or '0')
            .. ' --enable-eyes-closed ' .. (enEyes and '1' or '0')
            .. ' --enable-not-looking ' .. (enNotLook and '1' or '0')
            .. ' --enable-similar ' .. (enSimilar and '1' or '0')
            .. ' --color-no-face ' .. shellQuote(tagCfg.color_no_face)
            .. ' --color-eyes-closed ' .. shellQuote(tagCfg.color_eyes_closed)
            .. ' --color-not-looking ' .. shellQuote(tagCfg.color_not_looking)
            .. ' --color-similar ' .. shellQuote(tagCfg.color_similar)
            .. ' --gaze-max-yaw ' .. string.format('%.1f', tagCfg.gaze_max_yaw)
            .. ' --gaze-max-pitch ' .. string.format('%.1f', tagCfg.gaze_max_pitch)
            .. ' --gaze-max-pupil-x ' .. string.format('%.2f', tagCfg.gaze_max_pupil_x)
            .. ' --gaze-max-pupil-y ' .. string.format('%.2f', tagCfg.gaze_max_pupil_y)
            .. ' --gaze-combo-yaw ' .. string.format('%.1f', tagCfg.gaze_combo_yaw)
            .. ' --gaze-combo-pupil-x ' .. string.format('%.2f', tagCfg.gaze_combo_pupil_x)
            .. ' --gaze-subject-only ' .. (tagCfg.gaze_subject_only and '1' or '0')
            .. ' --progress ' .. shellQuote(tmpProg)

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
        local notLookingGroups = result.notLookingGroups or {}
        local usedThresh = result.threshold or threshStr
        local sourceName = getActiveSourceLabel(catalog)
        local rootSetName = string.format('AI 相似分組 (>%s)', usedThresh)
        local notLookingRootName = 'AI 並沒有望向我'

        local colorCounts = { red = 0, yellow = 0, blue = 0, purple = 0 }
        local taggedCount = 0
        local groupedPhotoCount = 0
        local folderSetCount = 0
        local seenFolderKeys = {}
        local notLookingPhotoCount = 0
        local notLookingFolderCount = 0

        progress:setPortionComplete(0.95, 1.0)
        progress:setCaption('正在依原本資料夾結構寫入標籤與分組集合（不刪除任何照片）...')

        catalog:withWriteAccessDo('Antigravity AI 標籤與分組', function()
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
                    if entry.color and entry.color ~= '' and entry.color ~= 'none' then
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

            -- 2. Create nested Similarity Collection Sets mirroring original folder structure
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

            -- 3. Create "並沒有望向我" Collection Set mirroring original folder structure
            if #notLookingGroups > 0 then
                local nlRootSet = catalog:createCollectionSet(notLookingRootName, nil, true)
                local nlSetCache = {}
                local nlSeenKeys = {}

                local function getOrCreateNLFolderSet(chain)
                    local curParent = nlRootSet
                    local key = ''
                    for _, seg in ipairs(chain) do
                        key = key .. '/' .. seg
                        if not nlSetCache[key] then
                            nlSetCache[key] = catalog:createCollectionSet(seg, curParent, true)
                        end
                        curParent = nlSetCache[key]
                    end
                    if not nlSeenKeys[key] then
                        nlSeenKeys[key] = true
                        notLookingFolderCount = notLookingFolderCount + 1
                    end
                    return curParent
                end

                for _, grp in ipairs(notLookingGroups) do
                    local nlPhotos = {}
                    for _, pth in ipairs(grp.paths or {}) do
                        local photo = photoByPath[pth]
                        if photo then
                            table.insert(nlPhotos, photo)
                        end
                    end
                    if #nlPhotos >= 1 then
                        local chain = grp.folderChain
                        if not chain or #chain == 0 then
                            chain = { sourceName }
                        end
                        local folderSet = getOrCreateNLFolderSet(chain)
                        local col = catalog:createCollection('Group 並沒有望向我', folderSet, true)
                        col:removeAllPhotos()
                        col:addPhotos(nlPhotos)
                        notLookingPhotoCount = notLookingPhotoCount + #nlPhotos
                    end
                end
            end
        end)

        progress:done()

        local counts = result.counts or {}
        local usedEyePct = tonumber(result.eyeClosedPct) or eyeClosedPct
        local statLines = {}
        if enNoFace then
            table.insert(statLines, string.format('• %s｜並沒有五官：%d 張', colorBadge(tagCfg.color_no_face), counts.noFace or 0))
        end
        if enEyes then
            table.insert(statLines, string.format('• %s｜已合起雙眼（閉眼程度 ≥%d%%）：%d 張', colorBadge(tagCfg.color_eyes_closed), usedEyePct, counts.eyesClosed or 0))
        end
        if enNotLook then
            table.insert(statLines, string.format('• %s｜並沒有望向我：%d 張', colorBadge(tagCfg.color_not_looking), counts.notLooking or 0))
        end
        if enSimilar then
            table.insert(statLines, string.format('• %s｜相似連拍（> %s）：%d 張（共 %d 組）', colorBadge(tagCfg.color_similar), usedThresh, counts.similar or groupedPhotoCount, #groups))
        end

        local groupLines = {}
        if enSimilar then
            table.insert(groupLines, string.format('• 相似分組（> %s）：%d 個資料夾共 %d 組（%d 張）→「%s」', usedThresh, folderSetCount, #groups, groupedPhotoCount, rootSetName))
        end
        if enNotLook then
            table.insert(groupLines, string.format('• 並沒有望向我分組：%d 張（%d 個資料夾）→「%s」→ Group 並沒有望向我', notLookingPhotoCount, notLookingFolderCount, notLookingRootName))
        end

        local msg = string.format(
            '已完成「%s」共 %d 張照片的 AI 選片分析（沒有刪除任何照片）！\n\n已啟用項目統計（共標記 %d 張）：\n%s',
            sourceName, #pathLines, taggedCount, table.concat(statLines, '\n')
        )
        if #groupLines > 0 then
            msg = msg .. '\n\n已建立左側「集合」面板分組：\n' .. table.concat(groupLines, '\n')
        end

        local statusParts = {}
        if enNoFace then table.insert(statusParts, string.format('無臉%d', counts.noFace or 0)) end
        if enEyes then table.insert(statusParts, string.format('閉眼%d', counts.eyesClosed or 0)) end
        if enNotLook then table.insert(statusParts, string.format('未望%d', notLookingPhotoCount)) end
        if enSimilar then table.insert(statusParts, string.format('相似%d組', #groups)) end
        notifyUnifiedPanel(nil, '✅ 完成：' .. table.concat(statusParts, '｜'))

        LrDialogs.message('Antigravity AI 選片完成', msg, 'info')
    end)
end

return M
