-- Shared Lightroom Classic Lua bridge for the unified tabbed Antigravity AI floating panel.
-- Can be invoked from ANY of the 3 plugins (SkinRetouch / FaceGrouper / AutoTagger) with initialTab = 0 | 1 | 2.

local LrApplication = import 'LrApplication'
local LrApplicationView = import 'LrApplicationView'
local LrFunctionContext = import 'LrFunctionContext'
local LrDialogs = import 'LrDialogs'
local LrTasks = import 'LrTasks'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrSelection = import 'LrSelection'

local M = {}

local CMD_FILE    = '/tmp/agy_unified_panel_cmd.txt'
local STATUS_FILE = '/tmp/agy_unified_panel_status.txt'
local CTRL_FILE   = '/tmp/agy_unified_panel_ctrl.txt'
local HB_FILE     = '/tmp/agy_unified_panel_hb.txt'
local PID_FILE    = '/tmp/agy_unified_panel.pid'

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function writeFileText(path, text)
    local f = io.open(path, 'w')
    if f then
        f:write(text)
        f:close()
    end
end

local function appendCtrl(cmd)
    local f = io.open(CTRL_FILE, 'a')
    if f then
        f:write(tostring(cmd) .. '\n')
        f:close()
    end
end

local function readAndConsume(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local line = f:read('*l')
    f:close()
    LrFileUtils.delete(path)
    return line
end

local function setStatus(txt)
    writeFileText(STATUS_FILE, tostring(txt or '') .. '\n')
end

local function isExistingPanelAlive()
    local pf = io.open(PID_FILE, 'r')
    if not pf then return false end
    local pid = pf:read('*l')
    pf:close()
    if pid and pid:match('^%d+$') then
        return LrTasks.execute('kill -0 ' .. pid .. ' 2>/dev/null') == 0
    end
    return false
end

local function getTargetPhotosSafe(catalog)
    local photos = catalog:getTargetPhotos()
    if not photos or #photos == 0 then
        local active = catalog:getTargetPhoto()
        if active then photos = { active } end
    end
    return photos or {}
end

local function summarizePhotoNames(photos)
    local names = {}
    local limit = math.min(6, #photos)
    for i = 1, limit do
        local p = photos[i]
        local path = p:getRawMetadata('path') or ''
        local name = LrPathUtils.leafName(path)
        if not name or name == '' then
            name = p:getFormattedMetadata('fileName') or ('Photo #' .. tostring(i))
        end
        table.insert(names, '• ' .. name)
    end
    if #photos > limit then
        table.insert(names, string.format('... 及另外 %d 張照片', #photos - limit))
    end
    return table.concat(names, '\n')
end

local function isInFaceGroupTree(col)
    if not col then return false end
    local cname = ''
    local okN, n = pcall(function() return col:getName() end)
    if okN and type(n) == 'string' then cname = n end
    if cname:match('^Group ') or cname == '未偵測到人臉' then
        return true
    end
    local cur = col
    for _ = 1, 8 do
        local okP, parent = pcall(function() return cur:getParent() end)
        if not okP or not parent then break end
        local okPN, pn = pcall(function() return parent:getName() end)
        if okPN and type(pn) == 'string' and pn:find('AI 人物自動分組', 1, true) then
            return true
        end
        cur = parent
    end
    return false
end

local function collectChildCollections(colSet, out)
    local okC, cols = pcall(function() return colSet:getChildCollections() end)
    if okC and type(cols) == 'table' then
        for _, c in ipairs(cols) do
            local isSmart = false
            if c.isSmartCollection then
                local okS, resS = pcall(function() return c:isSmartCollection() end)
                if okS and resS then isSmart = true end
            end
            if not isSmart then table.insert(out, c) end
        end
    end
    local okS, sets = pcall(function() return colSet:getChildCollectionSets() end)
    if okS and type(sets) == 'table' then
        for _, cs in ipairs(sets) do
            collectChildCollections(cs, out)
        end
    end
end

local function selectionMatchesWhitelist(catalog, allowedPathSet, singleExpectedPath)
    local active = catalog:getTargetPhoto()
    if not active then return false end
    local activePath = active:getRawMetadata('path')
    if not activePath or not allowedPathSet[activePath] then return false end
    local cur = catalog:getTargetPhotos()
    if not cur or #cur == 0 then cur = { active } end
    if singleExpectedPath then
        if activePath ~= singleExpectedPath or #cur ~= 1 then return false end
    end
    for _, p in ipairs(cur) do
        local path = p:getRawMetadata('path')
        if not path or not allowedPathSet[path] then return false end
    end
    return true
end

local function waitForSelectionLock(catalog, allowedPathSet, singleExpectedPath, maxWaitSec)
    local elapsed = 0.0
    while elapsed <= maxWaitSec do
        if selectionMatchesWhitelist(catalog, allowedPathSet, singleExpectedPath) then
            return true
        end
        LrTasks.sleep(0.05)
        elapsed = elapsed + 0.05
    end
    return selectionMatchesWhitelist(catalog, allowedPathSet, singleExpectedPath)
end

local function waitForRemovalSettle(catalog, pathsToCheck, maxWaitSec)
    local elapsed = 0.0
    while elapsed <= maxWaitSec do
        local anyLeft = false
        for _, p in ipairs(pathsToCheck) do
            if catalog:findPhotoByPath(p) then
                anyLeft = true
                break
            end
        end
        if not anyLeft then return true end
        LrTasks.sleep(0.10)
        elapsed = elapsed + 0.10
    end
    return false
end

local function invokeRemoveFromCatalogOnce(catalog, allowedPathSet, singleExpectedPath)
    if type(LrSelection.removeFromCatalog) ~= 'function' then
        return false, 'unsupported'
    end
    if not selectionMatchesWhitelist(catalog, allowedPathSet, singleExpectedPath) then
        return false, 'selection_mismatch'
    end
    local ok1, err1 = LrTasks.pcall(LrSelection.removeFromCatalog)
    if ok1 then return true, nil end
    if not selectionMatchesWhitelist(catalog, allowedPathSet, singleExpectedPath) then
        return false, 'selection_mismatch'
    end
    local ok2, err2 = LrTasks.pcall(function()
        catalog:withWriteAccessDo('從 Lightroom 編目移除照片', function()
            LrSelection.removeFromCatalog()
        end)
    end)
    if ok2 then return true, nil end
    return false, tostring(err2 or err1)
end

local function removePhotosFromCatalogVerified(catalog, items, allowedPathSet)
    if type(LrSelection.removeFromCatalog) ~= 'function' then
        return {}, items, 'unsupported'
    end
    if #items == 0 then return {}, {}, nil end

    local prevModule = nil
    if LrApplicationView and LrApplicationView.getCurrentModuleName then
        local okM, m = LrTasks.pcall(LrApplicationView.getCurrentModuleName)
        if okM then prevModule = m end
    end
    local prevSources = catalog:getActiveSources()

    local function getRemaining()
        local rem = {}
        for _, it in ipairs(items) do
            local found = catalog:findPhotoByPath(it.path)
            if found then table.insert(rem, { photo = found, path = it.path }) end
        end
        return rem
    end

    local allPhotoObjs = {}
    local allPaths = {}
    for _, it in ipairs(items) do
        table.insert(allPhotoObjs, it.photo)
        table.insert(allPaths, it.path)
    end

    if LrApplicationView then
        if prevModule ~= 'library' and LrApplicationView.switchToModule then
            LrTasks.pcall(LrApplicationView.switchToModule, 'library')
            LrTasks.sleep(0.12)
        end
        if LrApplicationView.showView then
            LrTasks.pcall(LrApplicationView.showView, 'grid')
            LrTasks.sleep(0.08)
        end
    end

    LrTasks.pcall(function() catalog:setSelectedPhotos(allPhotoObjs[1], allPhotoObjs) end)
    if waitForSelectionLock(catalog, allowedPathSet, nil, 0.50) then
        invokeRemoveFromCatalogOnce(catalog, allowedPathSet, nil)
        waitForRemovalSettle(catalog, allPaths, 1.40)
    end

    local remaining = getRemaining()
    if #remaining > 0 then
        setStatus(string.format('⏳ 正在安全逐張移出剩餘 %d 張照片...', #remaining))
        for _, it in ipairs(remaining) do
            local found = catalog:findPhotoByPath(it.path)
            if found then
                LrTasks.pcall(function() catalog:setSelectedPhotos(found, { found }) end)
                if waitForSelectionLock(catalog, allowedPathSet, it.path, 0.60) then
                    invokeRemoveFromCatalogOnce(catalog, allowedPathSet, it.path)
                    waitForRemovalSettle(catalog, { it.path }, 1.20)
                end
            end
        end
        remaining = getRemaining()
    end

    local switchedToAll = false
    if #remaining > 0 and catalog.kAllPhotos then
        setStatus(string.format('⏳ 切換至所有相片移出最後 %d 張...', #remaining))
        LrTasks.pcall(function() catalog:setActiveSources({ catalog.kAllPhotos }) end)
        switchedToAll = true
        LrTasks.sleep(0.25)
        for _, it in ipairs(remaining) do
            local found = catalog:findPhotoByPath(it.path)
            if found then
                LrTasks.pcall(function() catalog:setSelectedPhotos(found, { found }) end)
                if waitForSelectionLock(catalog, allowedPathSet, it.path, 0.60) then
                    invokeRemoveFromCatalogOnce(catalog, allowedPathSet, it.path)
                    waitForRemovalSettle(catalog, { it.path }, 1.20)
                end
            end
        end
        remaining = getRemaining()
    end

    if switchedToAll and prevSources and #prevSources > 0 then
        LrTasks.pcall(function() catalog:setActiveSources(prevSources) end)
        LrTasks.sleep(0.10)
    end
    if prevModule and prevModule ~= 'library' and LrApplicationView and LrApplicationView.switchToModule then
        LrTasks.pcall(LrApplicationView.switchToModule, prevModule)
    end

    local removedPaths = {}
    local stillRemaining = {}
    for _, it in ipairs(items) do
        if not catalog:findPhotoByPath(it.path) then
            table.insert(removedPaths, it.path)
        else
            table.insert(stillRemaining, it)
        end
    end
    return removedPaths, stillRemaining, nil
end

local function handleRemoveFromGroup()
    local catalog = LrApplication.activeCatalog()
    local photos = getTargetPhotosSafe(catalog)
    if #photos == 0 then
        setStatus('⚠️ 目前沒有選取任何照片')
        return
    end

    local activeCols = {}
    local colNames = {}
    local sources = catalog:getActiveSources() or {}
    for _, src in ipairs(sources) do
        if type(src) == 'table' and src.type then
            local stype = src:type()
            if stype == 'LrCollection' then
                local isSmart = false
                if src.isSmartCollection then
                    local okS, resS = pcall(function() return src:isSmartCollection() end)
                    if okS and resS then isSmart = true end
                end
                if not isSmart then
                    table.insert(activeCols, src)
                    local okN, cname = pcall(function() return src:getName() end)
                    if okN and cname then table.insert(colNames, cname) end
                end
            elseif stype == 'LrCollectionSet' then
                collectChildCollections(src, activeCols)
                local okN, sname = pcall(function() return src:getName() end)
                if okN and sname then table.insert(colNames, sname) end
            end
        end
    end

    if #activeCols > 0 then
        catalog:withWriteAccessDo('從目前 Group 移出照片', function()
            for _, col in ipairs(activeCols) do col:removePhotos(photos) end
        end)
        setStatus(string.format('✅ 已從「%s」移出 %d 張（原檔與編目均保留）', table.concat(colNames, ', '), #photos))
        return
    end

    local removedCols = 0
    catalog:withWriteAccessDo('從 AI 人物分組移出照片', function()
        for _, photo in ipairs(photos) do
            local cols = photo:getContainedCollections() or {}
            for _, col in ipairs(cols) do
                if isInFaceGroupTree(col) then
                    col:removePhotos({ photo })
                    removedCols = removedCols + 1
                end
            end
        end
    end)

    if removedCols > 0 then
        setStatus(string.format('✅ 已從人物分組移出 %d 張（原檔與編目均保留）', #photos))
    else
        setStatus('⚠️ 選取的照片目前不在任何人物 Group 集合中')
    end
end

local function handleRemoveFromLR()
    local catalog = LrApplication.activeCatalog()
    local photos = getTargetPhotosSafe(catalog)
    if #photos == 0 then
        setStatus('⚠️ 目前沒有選取任何照片')
        return
    end

    local items = {}
    local allowedPathSet = {}
    for _, p in ipairs(photos) do
        local path = p:getRawMetadata('path')
        if type(path) == 'string' and path ~= '' then
            table.insert(items, { photo = p, path = path })
            allowedPathSet[path] = true
        end
    end
    if #items == 0 then
        setStatus('⚠️ 找不到選取照片的本機路徑')
        return
    end

    local preview = summarizePhotoNames(photos)
    local choice = LrDialogs.confirm(
        string.format('從 Lightroom 編目移除 %d 張照片？', #items),
        '以下照片會從 Lightroom 編目與所有集合／資料夾中完全移除，硬碟原始檔案會完整保留：\n\n' .. preview,
        '從 LR 移除',
        '取消'
    )
    if choice ~= 'ok' then
        setStatus('已取消：未從 LR 移除')
        return
    end

    setStatus(string.format('⏳ 正在從 LR 編目移除 %d 張照片...', #items))
    local removedPaths, stillRemaining, reason = removePhotosFromCatalogVerified(catalog, items, allowedPathSet)
    if reason == 'unsupported' then
        LrSelection.flagAsReject()
        setStatus('⚠️ 此版 LR 不支援直接移出編目，已標記拒絕，請按 ⌘⌫')
        LrDialogs.message('請手動完成移除', '目前的 Lightroom Classic 版本（低於 14.3）不開放插件直接移出編目。\n已自動幫你將選取照片標記為「拒絕 (X)」，請在 Lightroom 按 ⌘⌫。', 'info')
    elseif #stillRemaining == 0 then
        setStatus(string.format('🗑️ 已從 LR 編目完全移除 %d 張（硬碟原檔已保留）', #removedPaths))
    else
        setStatus(string.format('⚠️ 已移出 %d 張，尚有 %d 張未能移除', #removedPaths, #stillRemaining))
        LrDialogs.message('部分照片未能從 LR 移除', string.format('成功從 LR 移除 %d 張，但有 %d 張仍留在編目中（未影響其他相片），請重試一次。', #removedPaths, #stillRemaining), 'warning')
    end
end

local function handleDeleteFileOnFS()
    local catalog = LrApplication.activeCatalog()
    local photos = getTargetPhotosSafe(catalog)
    if #photos == 0 then
        setStatus('⚠️ 目前沒有選取任何照片')
        return
    end

    local items = {}
    local allowedPathSet = {}
    local allPaths = {}
    for _, p in ipairs(photos) do
        local path = p:getRawMetadata('path')
        if type(path) == 'string' and path ~= '' then
            table.insert(items, { photo = p, path = path })
            allowedPathSet[path] = true
            table.insert(allPaths, path)
        end
    end
    if #items == 0 then
        setStatus('⚠️ 找不到選取照片的本機檔案路徑')
        return
    end

    local preview = summarizePhotoNames(photos)
    local choice = LrDialogs.confirm(
        string.format('確認刪除硬碟檔案（共 %d 張）', #items),
        '⚠️ 以下 ' .. tostring(#items) .. ' 張照片會從 Lightroom 編目與所有集合徹底移除，並刪除硬碟上的原始檔案：\n\n'
            .. preview
            .. '\n\n請選擇刪除方式：',
        '移至垃圾桶 (可還原)',
        '取消',
        '直接永久刪除 (略過垃圾桶)'
    )
    if choice == 'cancel' then
        setStatus('已取消：硬碟檔案未刪除')
        return
    end

    local permanentMode = (choice == 'other')
    if permanentMode then
        local confirmPerm = LrDialogs.confirm(
            string.format('⚠️ 再次確認永久刪除 %d 張檔案？', #items),
            '這些檔案會直接從硬碟永久刪除，不會進入垃圾桶且無法復原：\n\n' .. preview,
            '確定永久刪除',
            '取消'
        )
        if confirmPerm ~= 'ok' then
            setStatus('已取消永久刪除')
            return
        end
    end

    setStatus(string.format('⏳ 正在從 LR 編目移除 %d 張照片...', #items))
    local removedPaths, stillRemaining, lrReason = removePhotosFromCatalogVerified(catalog, items, allowedPathSet)
    local pathsToDelete = removedPaths

    if lrReason == 'unsupported' or #stillRemaining > 0 then
        if lrReason == 'unsupported' then LrSelection.flagAsReject() end
        local cont = LrDialogs.confirm(
            '部分照片未能自動移出 LR 編目',
            string.format('已從 LR 編目移除 %d 張，尚有 %d 張未能自動移出編目。\n是否仍要刪除全部 %d 張硬碟檔案？', #removedPaths, #stillRemaining, #items),
            '刪除全部硬碟檔案',
            '只刪已移出 LR 的檔案'
        )
        if cont == 'ok' then pathsToDelete = allPaths end
    end

    local trashedCount = 0
    local permDeleted = 0
    local failedTrashPaths = {}
    for _, path in ipairs(pathsToDelete) do
        if LrFileUtils.exists(path) then
            local xmpPath = LrPathUtils.replaceExtension(path, 'xmp')
            if permanentMode then
                if LrFileUtils.delete(path) then
                    permDeleted = permDeleted + 1
                    if xmpPath ~= path and LrFileUtils.exists(xmpPath) then LrFileUtils.delete(xmpPath) end
                end
            else
                if LrFileUtils.moveToTrash(path) then
                    trashedCount = trashedCount + 1
                    if xmpPath ~= path and LrFileUtils.exists(xmpPath) then LrFileUtils.moveToTrash(xmpPath) end
                else
                    table.insert(failedTrashPaths, path)
                end
            end
        end
    end

    if #failedTrashPaths > 0 then
        local failChoice = LrDialogs.confirm(
            string.format('有 %d 個檔案所在磁碟不支援垃圾桶', #failedTrashPaths),
            '部分外接硬碟或網路磁碟無法移至垃圾桶。\n是否改為直接永久刪除這 ' .. tostring(#failedTrashPaths) .. ' 個檔案？（此動作無法復原！）',
            '確定永久刪除',
            '保留檔案'
        )
        if failChoice == 'ok' then
            for _, fp in ipairs(failedTrashPaths) do
                if LrFileUtils.delete(fp) then
                    permDeleted = permDeleted + 1
                    local xmpPath = LrPathUtils.replaceExtension(fp, 'xmp')
                    if xmpPath ~= fp and LrFileUtils.exists(xmpPath) then LrFileUtils.delete(xmpPath) end
                end
            end
        end
    end

    local totalDeleted = trashedCount + permDeleted
    if totalDeleted > 0 then
        setStatus(string.format('🔥 已完成刪除 %d/%d 張（垃圾桶 %d / 永久 %d）', totalDeleted, #items, trashedCount, permDeleted))
    else
        setStatus('⚠️ 未刪除任何檔案（請檢查磁碟權限）')
    end
end

function M.launch(unifiedRoot, lang, initialTab)
    initialTab = tonumber(initialTab) or 0
    lang = lang or 'zh-TW'

    local panelBin = unifiedRoot .. '/engine/unified_panel_app'
    local fCheck = io.open(panelBin, 'r')
    if not fCheck then
        LrDialogs.message('找不到統一浮動面板程式', '請先執行 ./build_and_install.sh --install 編譯 engine/unified_panel_app。', 'critical')
        return
    end
    fCheck:close()

    local function resolvePluginScript(pluginFolder, scriptName)
        -- Prefer installed sibling plugin inside Lightroom Modules (keeps localized strings if any), fallback to unifiedRoot
        local sibling = LrPathUtils.child(LrPathUtils.parent(_PLUGIN.path), pluginFolder)
        local p1 = LrPathUtils.child(sibling, scriptName)
        if LrFileUtils.exists(p1) then return p1 end
        return unifiedRoot .. '/' .. pluginFolder .. '/' .. scriptName
    end

    local function runLocked(taskName, fn)
        if _G.AGY_UNIFIED_BUSY then return end
        LrFunctionContext.postAsyncTaskWithContext(taskName, function(context)
            _G.AGY_UNIFIED_BUSY = true
            appendCtrl('busy')
            context:addCleanupHandler(function()
                LrFileUtils.delete(CMD_FILE)
                appendCtrl('idle')
                _G.AGY_UNIFIED_BUSY = false
            end)
            fn()
        end)
    end

    LrFunctionContext.postAsyncTaskWithContext('AntigravityUnifiedPanelBridge', function(context)
        -- If unified panel is ALREADY running (even if launched from another plugin!), just switch tab & raise!
        -- Must check inside async task because isExistingPanelAlive() uses LrTasks.execute.
        if isExistingPanelAlive() then
            appendCtrl('tab:' .. tostring(initialTab))
            return
        end

        _G.AGY_UNIFIED_OPEN = true
        context:addCleanupHandler(function()
            appendCtrl('quit')
            _G.AGY_UNIFIED_OPEN = false
            _G.AGY_UNIFIED_BUSY = false
        end)

        -- Kill any old standalone panels from prior versions so only the unified tabbed panel exists
        for _, oldPidPath in ipairs({ '/tmp/agy_skin_panel.pid', '/tmp/agy_face_panel.pid', PID_FILE }) do
            local pf = io.open(oldPidPath, 'r')
            if pf then
                local oldPid = pf:read('*l')
                pf:close()
                if oldPid and oldPid:match('^%d+$') then
                    LrTasks.execute('kill -TERM ' .. oldPid .. ' 2>/dev/null')
                end
            end
        end

        LrFileUtils.delete(CMD_FILE)
        LrFileUtils.delete(STATUS_FILE)
        LrFileUtils.delete(CTRL_FILE)
        LrFileUtils.delete(PID_FILE)
        writeFileText(HB_FILE, tostring(os.time()) .. '\n')

        local launchCmd = '(' .. shellQuote(panelBin)
            .. ' --lang ' .. shellQuote(lang)
            .. ' --config ' .. shellQuote(unifiedRoot .. '/config.json')
            .. ' --tab ' .. tostring(initialTab)
            .. ' --cmd ' .. shellQuote(CMD_FILE)
            .. ' --status ' .. shellQuote(STATUS_FILE)
            .. ' --ctrl ' .. shellQuote(CTRL_FILE)
            .. ' --heartbeat ' .. shellQuote(HB_FILE)
            .. ' --pid ' .. shellQuote(PID_FILE)
            .. ' </dev/null >/dev/null 2>&1 &)'
        LrTasks.execute(launchCmd)

        local ticks = 0
        while _G.AGY_UNIFIED_OPEN do
            ticks = ticks + 1
            if ticks % 7 == 1 then
                writeFileText(HB_FILE, tostring(os.time()) .. '\n')
            end

            local cmd = readAndConsume(CMD_FILE)
            if cmd then
                if cmd == 'closed' then
                    break
                elseif _G.AGY_UNIFIED_BUSY then
                    -- Ignore extra clicks while modal/delete operation is running
                elseif cmd == 'skin_run_current' then
                    local ok, runner = pcall(dofile, resolvePluginScript('AntigravitySkinRetouch.lrplugin', 'RetouchRunner.lua'))
                    if ok and type(runner) == 'table' then
                        runner.run({
                            currentOnly = true,
                            silent = true,
                            onStatus = setStatus,
                            onDone = function(txt)
                                setStatus(txt)
                                appendCtrl('idle')
                            end,
                        })
                    else
                        setStatus('⚠️ 無法載入修膚引擎')
                        appendCtrl('idle')
                    end
                elseif cmd == 'skin_run_selected' then
                    local ok, runner = pcall(dofile, resolvePluginScript('AntigravitySkinRetouch.lrplugin', 'RetouchRunner.lua'))
                    if ok and type(runner) == 'table' then
                        runner.run({
                            currentOnly = false,
                            silent = true,
                            onStatus = setStatus,
                            onDone = function(txt)
                                setStatus(txt)
                                appendCtrl('idle')
                            end,
                        })
                    else
                        setStatus('⚠️ 無法載入修膚引擎')
                        appendCtrl('idle')
                    end
                elseif cmd == 'skin_clear_current' then
                    local ok, runner = pcall(dofile, resolvePluginScript('AntigravitySkinRetouch.lrplugin', 'RetouchRunner.lua'))
                    if ok and type(runner) == 'table' then
                        runner.clear({
                            currentOnly = true,
                            silent = true,
                            onDone = function(txt)
                                setStatus(txt)
                                appendCtrl('idle')
                            end,
                        })
                    else
                        setStatus('⚠️ 無法載入修膚引擎')
                        appendCtrl('idle')
                    end
                elseif cmd == 'skin_settings' then
                    setStatus('⚙️ 已開啟修膚模型與強度設定...')
                    local ok = pcall(dofile, resolvePluginScript('AntigravitySkinRetouch.lrplugin', 'ModelSettings.lua'))
                    if not ok then
                        setStatus('⚠️ 無法開啟修膚設定')
                        appendCtrl('idle')
                    end
                elseif cmd == 'face_run_group' then
                    setStatus('⏳ 正在執行 AI 人物辨識分組...')
                    local ok = pcall(dofile, resolvePluginScript('AntigravityFaceGrouper.lrplugin', 'GroupFaces.lua'))
                    if not ok then
                        setStatus('⚠️ 無法啟動人物辨識分組')
                        appendCtrl('idle')
                    end
                elseif cmd == 'face_remove_group' then
                    runLocked('UnifiedRemoveGroup', handleRemoveFromGroup)
                elseif cmd == 'face_remove_lr' then
                    runLocked('UnifiedRemoveLR', handleRemoveFromLR)
                elseif cmd == 'face_delete_fs' then
                    runLocked('UnifiedDeleteFS', handleDeleteFileOnFS)
                elseif cmd == 'face_settings' then
                    setStatus('⚙️ 已開啟人物辨識模型設定...')
                    local ok = pcall(dofile, resolvePluginScript('AntigravityFaceGrouper.lrplugin', 'ModelSettings.lua'))
                    if not ok then
                        setStatus('⚠️ 無法開啟人物模型設定')
                        appendCtrl('idle')
                    end
                elseif cmd == 'tag_run_all' then
                    setStatus('⏳ 正在執行 AI 全自動標籤與相似分組...')
                    local ok, runner = pcall(dofile, resolvePluginScript('AntigravityAutoTagger.lrplugin', 'Runner.lua'))
                    if ok and type(runner) == 'table' then
                        runner.run('all')
                    else
                        setStatus('⚠️ 無法啟動選片分析引擎')
                        appendCtrl('idle')
                    end
                elseif cmd == 'tag_run_sim' then
                    setStatus('⏳ 正在執行極速相似度分組...')
                    local ok, runner = pcall(dofile, resolvePluginScript('AntigravityAutoTagger.lrplugin', 'Runner.lua'))
                    if ok and type(runner) == 'table' then
                        runner.run('group_only')
                    else
                        setStatus('⚠️ 無法啟動相似度分組引擎')
                        appendCtrl('idle')
                    end
                elseif cmd == 'tag_settings' then
                    setStatus('⚙️ 已開啟相似度門檻設定...')
                    local ok = pcall(dofile, resolvePluginScript('AntigravityAutoTagger.lrplugin', 'ThresholdSettings.lua'))
                    if not ok then
                        setStatus('⚠️ 無法開啟相似度設定')
                        appendCtrl('idle')
                    end
                end
            end

            if ticks > 60 then
                -- Fast non-forking check every ~1.5s; only shell-verify PID every ~30s
                if ticks % 10 == 0 and not LrFileUtils.exists(PID_FILE) then
                    break
                elseif ticks % 200 == 0 and not isExistingPanelAlive() then
                    break
                end
            end

            LrTasks.sleep(0.15)
        end
    end)
end

return M
