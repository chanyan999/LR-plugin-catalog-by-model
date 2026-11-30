local LrApplication = import 'LrApplication'
local LrTasks = import 'LrTasks'
local LrDialogs = import 'LrDialogs'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrProgressScope = import 'LrProgressScope'
local LrFunctionContext = import 'LrFunctionContext'

local M = {}

local function resolveUnifiedRoot()
    local rootHint = LrPathUtils.child(_PLUGIN.path, 'engine_root.lua')
    local ok, val = pcall(dofile, rootHint)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return LrPathUtils.parent(_PLUGIN.path)
end

local PY_ENV_PREFIX = 'env -u PATH_LOCALE LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 PYTHONUTF8=1 '

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function loadSkinConfig()
    local root = resolveUnifiedRoot()
    local pyBin = root .. '/.venv/bin/python'
    local cfgCli = root .. '/engine/config_cli.py'
    local defaults = {
        correction_amount = 1.0,
        local_texture = -0.38,
        local_clarity = -0.15,
        local_noise = 0.22,
        local_sharpness = 0.0,
        blemish_threshold = 8.5,
        max_spots = 35,
    }
    local checkPy = io.open(pyBin, 'r')
    local checkCli = io.open(cfgCli, 'r')
    if checkPy and checkCli then
        checkPy:close()
        checkCli:close()
        local tmpLua = '/tmp/agy_skin_cfg_run.lua'
        local rc = LrTasks.execute(PY_ENV_PREFIX .. shellQuote(pyBin) .. ' ' .. shellQuote(cfgCli) .. ' read ' .. shellQuote(tmpLua))
        if rc == 0 then
            local ok, tbl = pcall(dofile, tmpLua)
            if ok and type(tbl) == 'table' and type(tbl.skin_retouch) == 'table' then
                local sr = tbl.skin_retouch
                defaults.correction_amount = clamp(tonumber(sr.correction_amount) or 1.0, 0.0, 2.0)
                defaults.local_texture = clamp(tonumber(sr.local_texture) or -0.38, -1.0, 1.0)
                defaults.local_clarity = clamp(tonumber(sr.local_clarity) or -0.15, -1.0, 1.0)
                defaults.local_noise = clamp(tonumber(sr.local_noise) or 0.22, 0.0, 1.0)
                defaults.local_sharpness = clamp(tonumber(sr.local_sharpness) or 0.0, -1.0, 1.0)
                defaults.blemish_threshold = clamp(tonumber(sr.blemish_threshold) or 8.5, 2.0, 16.0)
                defaults.max_spots = math.floor(clamp(tonumber(sr.max_spots) or 35, 0, 150))
            end
        end
    else
        if checkPy then checkPy:close() end
        if checkCli then checkCli:close() end
    end
    return defaults
end

local function runWithLiveProgress(cmd, progressFile, progress, onStatus)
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
                if type(onStatus) == 'function' then
                    pcall(onStatus, capStr)
                end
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

local function getSelectedPhotos(catalog, currentOnly)
    if currentOnly then
        local active = catalog:getTargetPhoto()
        if active then
            return { active }
        end
        return {}
    end
    local photos = catalog:getTargetPhotos()
    if not photos or #photos == 0 then
        local active = catalog:getTargetPhoto()
        if active then
            photos = { active }
        end
    end
    return photos
end

function M.run(opts)
    opts = type(opts) == 'table' and opts or {}
    if _G.AGY_SKIN_BUSY then
        if type(opts.onDone) == 'function' then
            opts.onDone('⏳ 上一個修膚工作仍在進行中，請稍候...')
        elseif type(opts.onStatus) == 'function' then
            opts.onStatus('⏳ 上一個修膚工作仍在進行中，請稍候...')
        end
        return
    end
    math.randomseed(os.time())

    LrFunctionContext.postAsyncTaskWithContext('AntigravitySkinRetouchRun', function(context)
        _G.AGY_SKIN_BUSY = true
        local progress = nil
        local doneNotified = false
        local function notifyStatus(txt)
            if type(opts.onStatus) == 'function' then
                opts.onStatus(txt)
            end
        end
        local function notifyDone(txt)
            doneNotified = true
            if type(opts.onDone) == 'function' then
                opts.onDone(txt)
            end
        end

        context:addCleanupHandler(function()
            if progress then
                progress:done()
                progress = nil
            end
            if not doneNotified then
                notifyDone('⚠️ 修膚作業已結束或中斷')
            end
            _G.AGY_SKIN_BUSY = false
        end)

        local catalog = LrApplication.activeCatalog()
        local photos = getSelectedPhotos(catalog, opts.currentOnly)

        if not photos or #photos == 0 then
            if opts.silent then
                notifyDone('⚠️ 目前沒有選取任何照片')
            else
                LrDialogs.message('請先選取照片', '請先在 Lightroom Classic 選取要修復皮膚瑕疵的照片。', 'warning')
            end
            return
        end

        local cfg = loadSkinConfig()

        progress = LrProgressScope({
            title = string.format('AI 皮膚去瑕 (%d 張 RAW)', #photos)
        })
        progress:setCancelable(true)
        progress:setPortionComplete(0.01, 1.0)
        progress:setCaption('正在啟動 AI 皮膚分析引擎...')
        notifyStatus(string.format('正在分析 %d 張照片...', #photos))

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
            cmd = PY_ENV_PREFIX .. shellQuote(pyBin) .. ' ' .. shellQuote(pyEngine) .. ' '
                .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
                .. ' --progress ' .. shellQuote(tmpProg)
        else
            if checkPy then checkPy:close() end
            if checkEng then checkEng:close() end
            local cliPath = LrPathUtils.child(_PLUGIN.path, 'skin_retouch_cli')
            if not LrFileUtils.exists(cliPath) then
                cliPath = unifiedRoot .. '/AntigravitySkinRetouch.lrplugin/skin_retouch_cli'
            end
            cmd = shellQuote(cliPath) .. ' ' .. shellQuote(tmpIn) .. ' ' .. shellQuote(tmpOut)
                .. ' --mode develop'
                .. string.format(' --blemish-threshold %.2f --max-spots %d', cfg.blemish_threshold, cfg.max_spots)
        end

        local exitCode, canceled = runWithLiveProgress(cmd, tmpProg, progress, notifyStatus)
        if canceled then
            progress:done()
            notifyDone('已取消修膚作業')
            return
        end
        if exitCode ~= 0 then
            progress:done()
            if opts.silent then
                notifyDone('❌ 引擎錯誤碼：' .. tostring(exitCode))
            else
                LrDialogs.message('修膚分析執行失敗', '引擎回傳錯誤碼：' .. tostring(exitCode), 'critical')
            end
            return
        end

        local totalSpots = 0
        local processedCount = 0
        local noFaceCount = 0
        local appliedRecords = 0
        local backendUsed = nil
        local totalExpected = math.max(1, #pathLines)

        progress:setPortionComplete(0.92, 1.0)
        progress:setCaption('正在無損套用至原 RAW 編輯參數（絕不刪除原圖）...')
        notifyStatus(string.format('⏳ 正在寫入 Lightroom 編輯參數（共 %d 張）...', totalExpected))

        local function applyBatchToCatalog(batch)
            if #batch == 0 then return end
            catalog:withWriteAccessDo('AI 皮膚去瑕', function()
                local kwBase = catalog:createKeyword('AI_已修膚', {}, true, nil, true)

                for _, res in ipairs(batch) do
                    appliedRecords = appliedRecords + 1
                    if not backendUsed and res.backend and res.backend ~= '' then
                        backendUsed = res.backend
                    end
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
                            for _, area in ipairs(oldRetouch) do
                                if not isAutoSpot(area) then
                                    table.insert(retouchAreas, area)
                                end
                            end
                        end

                        -- Append non-destructive Lightroom Heal spots (Adobe SourceX + OffsetY schema)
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

                        -- Single merged Mask/Paint sub-mask with full Lightroom-limit slider values
                        local allDabCmds = res.allDabCmds
                        local refX, refY = res.refX, res.refY
                        local firstR = res.firstR or 0.012

                        if not allDabCmds then
                            allDabCmds = {}
                            local lastR = nil
                            for _, st in ipairs(res.skinStrokes or {}) do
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
                                            table.insert(allDabCmds, 'f 1.0000')
                                            table.insert(allDabCmds, 'h 0.2500')
                                        end
                                        lastR = st.r
                                    end
                                    for _, pt in ipairs(pts) do
                                        table.insert(allDabCmds, string.format('d %.6f %.6f', pt[1], pt[2]))
                                    end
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
                                CorrectionAmount = cfg.correction_amount,
                                CorrectionID = makeUUID(),
                                CorrectionSyncID = makeSyncID(),
                                CorrectionName = 'Apple AI 膚質柔化遮罩',
                                CorrectionReferenceX = refX or 0.5,
                                CorrectionReferenceY = refY or 0.5,
                                LocalTexture = cfg.local_texture,
                                LocalClarity2012 = cfg.local_clarity,
                                LocalLuminanceNoise = cfg.local_noise,
                                LocalSharpness = cfg.local_sharpness,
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
                                        Flow = 1.0,
                                        CenterWeight = 0.25,
                                        Radius = firstR,
                                        Dabs = allDabCmds,
                                    }
                                },
                            })
                            updates.MaskGroupBasedCorrections = keptMasks
                        end

                        origPhoto:applyDevelopSettings(updates, 'AI 皮膚去瑕')
                        origPhoto:addKeyword(kwBase)
                    end
                end
            end)

            local frac = 0.92 + 0.08 * math.min(1.0, appliedRecords / totalExpected)
            progress:setPortionComplete(frac, 1.0)
            local cap = string.format('正在套用 RAW 編輯參數：%d / %d 張...', appliedRecords, totalExpected)
            progress:setCaption(cap)
            notifyStatus('⏳ ' .. cap)
            LrTasks.yield()
        end

        -- Stream-parse AGY_SKIN_V2 line-by-line (never hits Lua 5.1 constant table overflow even for 10,000+ photos!)
        local rf, rerr = io.open(tmpOut, 'r')
        if not rf then
            progress:done()
            progress = nil
            if opts.silent then
                notifyDone('❌ 讀取修膚結果失敗：' .. tostring(rerr))
            else
                LrDialogs.message('讀取修膚結果失敗', tostring(rerr), 'critical')
            end
            return
        end

        local firstLine = rf:read('*l')
        local BATCH_SIZE = 15
        if firstLine == 'AGY_SKIN_V2' then
            local batch = {}
            local cur = nil
            local lastRStr = nil

            local function flushCurrent()
                if cur then
                    table.insert(batch, cur)
                    cur = nil
                    lastRStr = nil
                    if #batch >= BATCH_SIZE then
                        applyBatchToCatalog(batch)
                        batch = {}
                    end
                end
            end

            for line in rf:lines() do
                local tag = line:sub(1, 1)
                if tag == 'P' then
                    flushCurrent()
                    if progress:isCanceled() then break end
                    local orientS, faceS, blemishS, bk, inPath = line:match('^P\t(%-?%d+)\t(%d+)\t(%d+)\t([^\t]*)\t(.+)$')
                    if inPath then
                        cur = {
                            inputPath = inPath,
                            backend = bk,
                            exifOrientation = tonumber(orientS) or 1,
                            faceCount = tonumber(faceS) or 0,
                            blemishCount = tonumber(blemishS) or 0,
                            spots = {},
                            allDabCmds = {},
                            refX = nil,
                            refY = nil,
                            firstR = 0.012,
                        }
                        lastRStr = nil
                    end
                elseif tag == 'S' and cur then
                    local xs, ys, rs, sxs, sys = line:match('^S\t(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%S+)')
                    if xs then
                        table.insert(cur.spots, {
                            x = tonumber(xs),
                            y = tonumber(ys),
                            r = tonumber(rs),
                            sx = tonumber(sxs),
                            sy = tonumber(sys),
                        })
                    end
                elseif tag == 'D' and cur then
                    local rStr, ptsStr = line:match('^D\t(%S+)\t(.+)$')
                    if rStr and ptsStr and ptsStr ~= '' then
                        if lastRStr ~= rStr then
                            table.insert(cur.allDabCmds, 'r ' .. rStr)
                            if lastRStr == nil then
                                -- Soft 75% feather (h=0.25) + 100% solid Flow (f=1.0) eliminates overlapping rings & scalloped edges!
                                table.insert(cur.allDabCmds, 'f 1.0000')
                                table.insert(cur.allDabCmds, 'h 0.2500')
                                cur.firstR = tonumber(rStr) or 0.012
                            end
                            lastRStr = rStr
                        end
                        for xs, ys in ptsStr:gmatch('(%S+) (%S+)') do
                            if not cur.refX then
                                cur.refX = tonumber(xs)
                                cur.refY = tonumber(ys)
                            end
                            table.insert(cur.allDabCmds, 'd ' .. xs .. ' ' .. ys)
                        end
                    end
                elseif tag == 'E' then
                    flushCurrent()
                    if progress:isCanceled() then break end
                end
            end
            rf:close()
            if not progress:isCanceled() then
                flushCurrent()
                if #batch > 0 then
                    applyBatchToCatalog(batch)
                end
            end
        else
            rf:close()
            -- Legacy Lua table fallback
            local ok, results = pcall(dofile, tmpOut)
            if not ok or type(results) ~= 'table' then
                progress:done()
                progress = nil
                if opts.silent then
                    notifyDone('❌ 讀取修膚結果失敗：' .. tostring(results))
                else
                    LrDialogs.message('讀取修膚結果失敗', tostring(results), 'critical')
                end
                return
            end
            local batch = {}
            for _, res in ipairs(results) do
                table.insert(batch, res)
                if #batch >= BATCH_SIZE then
                    applyBatchToCatalog(batch)
                    batch = {}
                    if progress:isCanceled() then break end
                end
            end
            if #batch > 0 and not progress:isCanceled() then
                applyBatchToCatalog(batch)
            end
        end

        progress:setPortionComplete(1.0, 1.0)
        progress:done()
        progress = nil

        backendUsed = backendUsed or 'Apple Vision'
        local shortMsg = string.format(
            '✅ 已完成 %d 張（修復點 %d 處｜總量 %d%%）',
            processedCount, totalSpots, math.floor(cfg.correction_amount * 100 + 0.5)
        )
        if opts.silent then
            notifyDone(shortMsg)
        else
            local msg = string.format(
                '已完成 AI 無損修膚（直接套用於原 RAW，沒有另存副本或刪除原圖）！\n\n' ..
                '• 使用模型：%s\n' ..
                '• 已處理照片：%d 張（未偵測到人臉：%d 張）\n' ..
                '• 自動建立皮膚污點修復點：%d 處\n' ..
                '• 套用強度：總量 %d%% / 紋理 %+d / 清晰度 %+d / 雜訊 +%d / 銳利度 %+d\n\n' ..
                '提示：在「編輯相片 (Develop)」可直接使用「檔案 → 增效模組額外項目」或浮動面板，無需切回圖庫。',
                backendUsed, processedCount, noFaceCount, totalSpots,
                math.floor(cfg.correction_amount * 100 + 0.5),
                math.floor(cfg.local_texture * 100 + (cfg.local_texture >= 0 and 0.5 or -0.5)),
                math.floor(cfg.local_clarity * 100 + (cfg.local_clarity >= 0 and 0.5 or -0.5)),
                math.floor(cfg.local_noise * 100 + 0.5),
                math.floor(cfg.local_sharpness * 100 + (cfg.local_sharpness >= 0 and 0.5 or -0.5))
            )
            LrDialogs.message('AI 皮膚去瑕完成', msg, 'info')
        end
    end)
end

function M.clear(opts)
    opts = type(opts) == 'table' and opts or {}
    LrTasks.startAsyncTask(function()
        local catalog = LrApplication.activeCatalog()
        local photos = getSelectedPhotos(catalog, opts.currentOnly)
        if not photos or #photos == 0 then
            if opts.silent then
                if type(opts.onDone) == 'function' then pcall(opts.onDone, '⚠️ 目前沒有選取任何照片') end
            else
                LrDialogs.message('請先選取照片', '請先在 Lightroom Classic 選取要清除 AI 修膚的照片。', 'warning')
            end
            return
        end

        local clearedCount = 0
        catalog:withWriteAccessDo('清除 AI 自動修膚', function()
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
                    photo:applyDevelopSettings(updates, '清除 AI 自動修膚')
                    clearedCount = clearedCount + 1
                end
                for _, kw in ipairs(kwsToRemove) do
                    photo:removeKeyword(kw)
                end
            end
        end)

        if opts.silent then
            if type(opts.onDone) == 'function' then
                pcall(opts.onDone, string.format('🧹 已清除 %d 張照片的 AI 修膚', clearedCount))
            end
        else
            LrDialogs.message(
                '清除完成',
                string.format('已從 %d 張照片移除 AI 修復點與膚質遮罩（你的其他調色與手動修復點均完整保留）。', clearedCount),
                'info'
            )
        end
    end)
end

return M
