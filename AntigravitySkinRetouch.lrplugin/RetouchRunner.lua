local LrApplication = import 'LrApplication'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrProgressScope = import 'LrProgressScope'

local M = {}

local STRENGTH_PRESETS = {
    light = {
        label = '自然輕度',
        texture = -0.22,
        clarity = -0.08,
        noise = 0.12,
    },
    medium = {
        label = '標準中度',
        texture = -0.38,
        clarity = -0.15,
        noise = 0.22,
    },
    strong = {
        label = '強力修膚',
        texture = -0.58,
        clarity = -0.25,
        noise = 0.35,
    },
}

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

local function makeUUID()
    local template = 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'
    return string.upper(string.gsub(template, '[xy]', function(c)
        local v = (c == 'x') and math.random(0, 15) or math.random(8, 11)
        return string.format('%x', v)
    end))
end

local function makeSyncID()
    local chars = '0123456789ABCDEF'
    local out = {}
    for i = 1, 32 do
        local idx = math.random(1, 16)
        out[i] = string.sub(chars, idx, idx)
    end
    return table.concat(out)
end

local function isAutoSpot(area)
    return type(area) == 'table'
        and area.SpotType == 'heal'
        and area.Feather == 0.55
        and area.Opacity == 0.92
end

local function getSelectedPhotos(catalog)
    local photos = catalog:getTargetPhotos()
    if not photos or #photos == 0 then
        local active = catalog:getTargetPhoto()
        if active then
            photos = { active }
        end
    end
    return photos
end

function M.run(strength)
    math.randomseed(os.time())
    local preset = STRENGTH_PRESETS[strength] or STRENGTH_PRESETS.medium

    LrTasks.startAsyncTask(function()
        local catalog = LrApplication.activeCatalog()
        local photos = getSelectedPhotos(catalog)

        if not photos or #photos == 0 then
            LrDialogs.message('請先選取照片', '請先在 Lightroom Classic 選取要修復皮膚瑕疵的照片。', 'warning')
            return
        end

        local progress = LrProgressScope({
            title = string.format('AI 皮膚去瑕 [%s] (%d 張 RAW)', preset.label, #photos)
        })
        progress:setCancelable(true)
        progress:setPortionComplete(0.01, 1.0)
        progress:setCaption('正在啟動 AI 皮膚分析引擎...')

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
            LrDialogs.message('找不到檔案路徑', '選取的照片沒有本機檔案路徑。', 'warning')
            return
        end

        local tmpIn = '/tmp/agy_skin_paths.txt'
        local tmpOut = '/tmp/agy_skin_result.lua'

        local f, ferr = io.open(tmpIn, 'w')
        if not f then
            progress:done()
            LrDialogs.message('無法寫入暫存檔', tostring(ferr), 'critical')
            return
        end
        f:write(table.concat(pathLines, '\n') .. '\n')
        f:close()

        local tmpProg = '/tmp/agy_skin_progress.txt'
        local unifiedRoot = resolveUnifiedRoot()
        local pyBin = unifiedRoot .. '/.venv/bin/python'
        local pyEngine = unifiedRoot .. '/engine/skin_retouch_engine.py'
        local cmd

        local checkPy = io.open(pyBin, 'r')
        local checkEng = io.open(pyEngine, 'r')
        if checkPy and checkEng then
            checkPy:close()
            checkEng:close()
            cmd = shellQuote(pyBin) .. ' ' .. shellQuote(pyEngine) .. ' '
                .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
                .. ' --strength ' .. shellQuote(strength)
                .. ' --progress ' .. shellQuote(tmpProg)
        else
            if checkPy then checkPy:close() end
            if checkEng then checkEng:close() end
            local cliPath = LrPathUtils.child(_PLUGIN.path, 'skin_retouch_cli')
            cmd = shellQuote(cliPath) .. ' ' .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
                .. ' --mode develop --strength ' .. shellQuote(strength)
        end

        local exitCode, canceled = runWithLiveProgress(cmd, tmpProg, progress)
        if canceled then
            progress:done()
            return
        end
        if exitCode ~= 0 then
            progress:done()
            LrDialogs.message('修膚分析執行失敗', '引擎回傳錯誤碼：' .. tostring(exitCode), 'critical')
            return
        end

        local ok, results = pcall(dofile, tmpOut)
        if not ok or type(results) ~= 'table' then
            progress:done()
            LrDialogs.message('讀取修膚結果失敗', tostring(results), 'critical')
            return
        end

        local totalSpots = 0
        local processedCount = 0
        local noFaceCount = 0

        progress:setPortionComplete(0.95, 1.0)
        progress:setCaption('正在無損套用至原 RAW 編輯參數（絕不刪除原圖）...')

        catalog:withWriteAccessDo('Apple AI 皮膚去瑕 [' .. preset.label .. ']', function()
            local kwBase = catalog:createKeyword('AI_已修膚', {}, true, nil, true)
            local kwLevel = catalog:createKeyword('AI_修膚_' .. preset.label, {}, true, nil, true)
            local allLevelKws = {
                catalog:createKeyword('AI_修膚_自然輕度', {}, true, nil, true),
                catalog:createKeyword('AI_修膚_標準中度', {}, true, nil, true),
                catalog:createKeyword('AI_修膚_強力修膚', {}, true, nil, true),
            }

            for _, res in ipairs(results) do
                local origPhoto = photoByPath[res.inputPath]
                if (res.faceCount or 0) == 0 then
                    noFaceCount = noFaceCount + 1
                elseif origPhoto then
                    processedCount = processedCount + 1
                    totalSpots = totalSpots + (res.blemishCount or 0)

                    local curDev = origPhoto:getDevelopSettings() or {}
                    local oldRetouch = curDev.RetouchAreas
                    local retouchAreas = {}
                    if type(oldRetouch) == 'table' then
                        -- Keep all user/Firefly spots, replace previous auto-generated Apple AI heal spots
                        for _, area in ipairs(oldRetouch) do
                            if not isAutoSpot(area) then
                                table.insert(retouchAreas, area)
                            end
                        end
                    end

                    -- Append non-destructive Lightroom Heal spots (using Adobe's SourceX + OffsetY schema)
                    for _, sp in ipairs(res.spots or {}) do
                        table.insert(retouchAreas, {
                            SpotType = 'heal',
                            SourceState = 'sourceSetExplicitly',
                            Method = 'gaussian',
                            Opacity = 0.92,
                            Feather = 0.55,
                            HealVersion = 2,
                            SourceX = sp.sx,
                            OffsetY = sp.sy,
                            Masks = {
                                {
                                    What = 'Mask/Ellipse',
                                    MaskActive = true,
                                    MaskBlendMode = 0,
                                    MaskInverted = false,
                                    MaskValue = 1,
                                    MaskID = makeUUID(),
                                    MaskSyncID = makeSyncID(),
                                    X = sp.x,
                                    Y = sp.y,
                                    SizeX = sp.r,
                                    SizeY = sp.r,
                                    Alpha = 0,
                                    CenterValue = 1,
                                    PerimeterValue = 0,
                                }
                            }
                        })
                    end

                    local updates = {
                        RetouchAreas = retouchAreas,
                    }

                    -- Merge all skin brush dabs into ONE SINGLE Mask/Paint sub-mask (clean 1-row mask panel!)
                    -- Note: Each "d x y" in Lightroom Dabs is an independent circular stamp, so disconnected skin
                    -- regions (face / arms / torso / legs) never draw stray lines across eyes or clothes.
                    local strokes = res.skinStrokes or {}
                    if #strokes > 0 then
                        local allDabCmds = {}
                        local refX, refY = nil, nil
                        local lastR = nil
                        local firstR = 0.012

                        for _, st in ipairs(strokes) do
                            local pts = st.points or {}
                            if #pts > 0 then
                                if not refX then
                                    refX = pts[1][1]
                                    refY = pts[1][2]
                                    firstR = st.r
                                end
                                if lastR ~= st.r then
                                    table.insert(allDabCmds, string.format('r %.6f', st.r))
                                    if lastR == nil then
                                        table.insert(allDabCmds, 'h 0.8500')
                                    end
                                    lastR = st.r
                                end
                                for _, pt in ipairs(pts) do
                                    table.insert(allDabCmds, string.format('d %.6f %.6f', pt[1], pt[2]))
                                end
                            end
                        end

                        if #allDabCmds > 0 then
                            local masks = curDev.MaskGroupBasedCorrections
                            local keptMasks = {}
                            if type(masks) == 'table' then
                                for _, m in ipairs(masks) do
                                    if type(m) == 'table' and m.CorrectionName ~= 'Apple AI 膚質柔化遮罩' then
                                        table.insert(keptMasks, m)
                                    end
                                end
                            end
                            table.insert(keptMasks, {
                                What = 'Correction',
                                CorrectionActive = true,
                                CorrectionAmount = 1,
                                CorrectionID = makeUUID(),
                                CorrectionSyncID = makeSyncID(),
                                CorrectionName = 'Apple AI 膚質柔化遮罩',
                                CorrectionReferenceX = refX or 0.5,
                                CorrectionReferenceY = refY or 0.5,
                                LocalTexture = preset.texture,
                                LocalClarity2012 = preset.clarity,
                                LocalLuminanceNoise = preset.noise,
                                LocalSharpness = 0,
                                CorrectionMasks = {
                                    {
                                        What = 'Mask/Paint',
                                        MaskName = '皮膚區域',
                                        MaskActive = true,
                                        MaskBlendMode = 0,
                                        MaskInverted = false,
                                        MaskValue = 1,
                                        MaskID = makeUUID(),
                                        MaskSyncID = makeSyncID(),
                                        Flow = 0.85,
                                        CenterWeight = 0.5,
                                        Radius = firstR,
                                        Dabs = allDabCmds,
                                    }
                                },
                            })
                            updates.MaskGroupBasedCorrections = keptMasks
                        end
                    end

                    origPhoto:applyDevelopSettings(updates, 'Apple AI 皮膚去瑕 [' .. preset.label .. ']')
                    for _, lk in ipairs(allLevelKws) do
                        origPhoto:removeKeyword(lk)
                    end
                    origPhoto:addKeyword(kwBase)
                    origPhoto:addKeyword(kwLevel)
                end
            end
        end)

        progress:done()

        local backendUsed = (results[1] and results[1].backend) or 'Apple Vision'
        local msg = string.format(
            '已完成 AI 無損修膚 [%s]（直接套用於原 RAW，沒有另存副本或刪除原圖）！\n\n' ..
            '• 使用模型：%s\n' ..
            '• 已處理照片：%d 張（未偵測到人臉：%d 張）\n' ..
            '• 自動建立皮膚污點修復點：%d 處\n' ..
            '• 皮膚柔化遮罩參數：紋理 %d / 清晰度 %d / 雜訊減少 +%d\n\n' ..
            '提示：可隨時在 lightroom_plugin/config.json 切換或調整模型設定。',
            preset.label, backendUsed, processedCount, noFaceCount, totalSpots,
            math.floor(preset.texture * 100),
            math.floor(preset.clarity * 100),
            math.floor(preset.noise * 100)
        )
        LrDialogs.message('Apple AI 皮膚去瑕完成', msg, 'info')
    end)
end

function M.clear()
    LrTasks.startAsyncTask(function()
        local catalog = LrApplication.activeCatalog()
        local photos = getSelectedPhotos(catalog)
        if not photos or #photos == 0 then
            LrDialogs.message('請先選取照片', '請先在 Lightroom Classic 選取要清除 AI 修膚的照片。', 'warning')
            return
        end

        local clearedCount = 0
        catalog:withWriteAccessDo('清除 Apple AI 自動修膚', function()
            local kwsToRemove = {
                catalog:createKeyword('AI_已修膚', {}, true, nil, true),
                catalog:createKeyword('AI_修膚_自然輕度', {}, true, nil, true),
                catalog:createKeyword('AI_修膚_標準中度', {}, true, nil, true),
                catalog:createKeyword('AI_修膚_強力修膚', {}, true, nil, true),
            }

            for _, photo in ipairs(photos) do
                local curDev = photo:getDevelopSettings() or {}
                local updates = {}
                local changed = false

                if type(curDev.RetouchAreas) == 'table' then
                    local keptSpots = {}
                    for _, area in ipairs(curDev.RetouchAreas) do
                        if isAutoSpot(area) then
                            changed = true
                        else
                            table.insert(keptSpots, area)
                        end
                    end
                    if changed then
                        updates.RetouchAreas = keptSpots
                    end
                end

                if type(curDev.MaskGroupBasedCorrections) == 'table' then
                    local keptMasks = {}
                    local maskChanged = false
                    for _, m in ipairs(curDev.MaskGroupBasedCorrections) do
                        if type(m) == 'table' and m.CorrectionName == 'Apple AI 膚質柔化遮罩' then
                            maskChanged = true
                        else
                            table.insert(keptMasks, m)
                        end
                    end
                    if maskChanged then
                        updates.MaskGroupBasedCorrections = keptMasks
                        changed = true
                    end
                end

                if changed then
                    photo:applyDevelopSettings(updates, '清除 Apple AI 自動修膚')
                    clearedCount = clearedCount + 1
                end
                for _, kw in ipairs(kwsToRemove) do
                    photo:removeKeyword(kw)
                end
            end
        end)

        LrDialogs.message(
            '清除完成',
            string.format('已從 %d 張照片移除 Apple AI 修復點與膚質遮罩（你的其他調色與手動修復點均完整保留）。', clearedCount),
            'info'
        )
    end)
end

return M
