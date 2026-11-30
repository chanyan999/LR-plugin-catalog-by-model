local LrApplication = import 'LrApplication'
local LrApplicationView = import 'LrApplicationView'
local LrFunctionContext = import 'LrFunctionContext'
local LrDialogs = import 'LrDialogs'
local LrTasks = import 'LrTasks'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrSelection = import 'LrSelection'

local CMD_FILE    = '/tmp/agy_face_panel_cmd.txt'
local STATUS_FILE = '/tmp/agy_face_panel_status.txt'
local CTRL_FILE   = '/tmp/agy_face_panel_ctrl.txt'
local HB_FILE     = '/tmp/agy_face_panel_hb.txt'
local PID_FILE    = '/tmp/agy_face_panel.pid'

local function resolveUnifiedRoot()
    local rootHint = LrPathUtils.child(_PLUGIN.path, 'engine_root.lua')
    local ok, val = pcall(dofile, rootHint)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return LrPathUtils.parent(_PLUGIN.path)
end

local function loadLang()
    local hint = LrPathUtils.child(_PLUGIN.path, 'engine_lang.lua')
    local ok, val = pcall(dofile, hint)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return 'zh-TW'
end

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

local function getTargetPhotosSafe(catalog)
    local photos = catalog:getTargetPhotos()
    if not photos or #photos == 0 then
        local active = catalog:getTargetPhoto()
        if active then
            photos = { active }
        end
    end
    return photos or {}
end

local function summarizePhotoNames(photos)
    local names = {}
    local limit = math.min(5, #photos)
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
            if not isSmart then
                table.insert(out, c)
            end
        end
    end
    local okS, sets = pcall(function() return colSet:getChildCollectionSets() end)
    if okS and type(sets) == 'table' then
        for _, cs in ipairs(sets) do
            collectChildCollections(cs, out)
        end
    end
end

local function invokeRemoveFromCatalogOnce(catalog)
    if type(LrSelection.removeFromCatalog) ~= 'function' then
        return false, 'unsupported'
    end
    local ok1, err1 = LrTasks.pcall(LrSelection.removeFromCatalog)
    if ok1 then
        return true, nil
    end
    local ok2, err2 = LrTasks.pcall(function()
        catalog:withWriteAccessDo('從 Lightroom 編目移除照片', function()
            LrSelection.removeFromCatalog()
        end)
    end)
    if ok2 then
        return true, nil
    end
    return false, tostring(err2 or err1)
end

-- Guaranteed multi-select catalog removal:
-- Fixes Lightroom's Loupe/Develop/Collection quirk where LrSelection.removeFromCatalog()
-- only removes the active cursor photo and ignores secondary multi-selected photos!
local function removePhotosFromCatalogVerified(catalog, photos)
    if type(LrSelection.removeFromCatalog) ~= 'function' then
        return {}, photos, 'unsupported'
    end

    local items = {}
    for _, p in ipairs(photos) do
        local path = p:getRawMetadata('path')
        if type(path) == 'string' and path ~= '' then
            table.insert(items, { photo = p, path = path })
        end
    end
    if #items == 0 then
        return {}, {}, nil
    end

    -- Remember current module & active sources (e.g. Group A collection / Develop module)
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
            if found then
                table.insert(rem, { photo = found, path = it.path })
            end
        end
        return rem
    end

    -- Stage 1: Switch briefly to Library Grid so multi-select batch removal works natively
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

    LrTasks.pcall(function()
        catalog:setSelectedPhotos(photos[1], photos)
    end)
    LrTasks.sleep(0.12)
    invokeRemoveFromCatalogOnce(catalog)
    LrTasks.sleep(0.22)

    -- Stage 2: Check every photo via findPhotoByPath(); for ANY non-cursor photo still present,
    -- focus it individually as the SOLE active cursor photo and remove it!
    local remaining = getRemaining()
    if #remaining > 0 then
        setStatus(string.format('⏳ 正在逐張移出剩餘 %d 張照片...', #remaining))
        for _, it in ipairs(remaining) do
            local found = catalog:findPhotoByPath(it.path)
            if found then
                LrTasks.pcall(function()
                    catalog:setSelectedPhotos(found, { found })
                end)
                LrTasks.sleep(0.10)
                invokeRemoveFromCatalogOnce(catalog)
                LrTasks.sleep(0.14)
            end
        end
        remaining = getRemaining()
    end

    -- Stage 3: If any photo STILL remains (collection view restriction), temporarily switch to
    -- All Photographs (catalog.kAllPhotos), remove each remaining photo individually, and restore view!
    local switchedToAll = false
    if #remaining > 0 and catalog.kAllPhotos then
        setStatus(string.format('⏳ 切換至所有相片移出最後 %d 張...', #remaining))
        LrTasks.pcall(function()
            catalog:setActiveSources({ catalog.kAllPhotos })
        end)
        switchedToAll = true
        LrTasks.sleep(0.22)
        for _, it in ipairs(remaining) do
            local found = catalog:findPhotoByPath(it.path)
            if found then
                LrTasks.pcall(function()
                    catalog:setSelectedPhotos(found, { found })
                end)
                LrTasks.sleep(0.10)
                invokeRemoveFromCatalogOnce(catalog)
                LrTasks.sleep(0.14)
            end
        end
        remaining = getRemaining()
    end

    -- Restore previous collection/folder & module seamlessly
    if switchedToAll and prevSources and #prevSources > 0 then
        LrTasks.pcall(function()
            catalog:setActiveSources(prevSources)
        end)
        LrTasks.sleep(0.10)
    end
    if prevModule and prevModule ~= 'library' and LrApplicationView and LrApplicationView.switchToModule then
        LrTasks.pcall(LrApplicationView.switchToModule, prevModule)
    end

    local removedPaths = {}
    local stillRemaining = {}
    for _, it in ipairs(items) do
        local found = catalog:findPhotoByPath(it.path)
        if not found then
            table.insert(removedPaths, it.path)
        else
            table.insert(stillRemaining, it)
        end
    end
    return removedPaths, stillRemaining, nil
end

-- Action 1: Remove ALL multi-selected photo(s) from active Group collection / Collection Set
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
            for _, col in ipairs(activeCols) do
                col:removePhotos(photos)
            end
        end)
        setStatus(string.format('✅ 已從「%s」移出 %d 張（原檔與編目均保留）', table.concat(colNames, ', '), #photos))
        return
    end

    -- If currently viewing a folder instead of a collection, remove from all AI Face Group collections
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

-- Action 2: Remove ALL multi-selected photo(s) from Lightroom Catalog only (keep files on disk)
local function handleRemoveFromLR()
    local catalog = LrApplication.activeCatalog()
    local photos = getTargetPhotosSafe(catalog)
    if #photos == 0 then
        setStatus('⚠️ 目前沒有選取任何照片')
        return
    end

    local preview = summarizePhotoNames(photos)
    local choice = LrDialogs.confirm(
        string.format('從 Lightroom 編目移除 %d 張照片？', #photos),
        '以下照片會從 Lightroom 編目與所有集合／資料夾中完全移除，硬碟原始檔案會完整保留：\n\n' .. preview,
        '從 LR 移除',
        '取消'
    )
    if choice ~= 'ok' then
        setStatus('已取消：未從 LR 移除')
        return
    end

    setStatus(string.format('⏳ 正在從 LR 編目移除 %d 張照片...', #photos))
    local removedPaths, stillRemaining, reason = removePhotosFromCatalogVerified(catalog, photos)
    if reason == 'unsupported' then
        LrSelection.flagAsReject()
        setStatus('⚠️ 此版 LR 不支援直接移出編目，已標記拒絕，請按 ⌘⌫')
        LrDialogs.message(
            '請手動完成移除',
            '目前的 Lightroom Classic 版本（低於 14.3）不開放插件直接移出編目。\n已自動幫你將選取照片標記為「拒絕 (X)」，請在 Lightroom 按 ⌘⌫（刪除拒絕的照片）並選「移除」。',
            'info'
        )
    elseif #stillRemaining == 0 then
        setStatus(string.format('🗑️ 已從 LR 編目完全移除 %d 張（硬碟原檔已保留）', #removedPaths))
    else
        setStatus(string.format('⚠️ 已移出 %d 張，尚有 %d 張未能移除', #removedPaths, #stillRemaining))
        LrDialogs.message(
            '部分照片未能從 LR 移除',
            string.format('成功從 LR 移除 %d 張，但有 %d 張仍留在編目中，請重試一次。', #removedPaths, #stillRemaining),
            'warning'
        )
    end
end

-- Action 3: Delete ALL multi-selected photo file(s) on Filesystem (Move to macOS Trash + Remove from LR)
local function handleDeleteFileOnFS()
    local catalog = LrApplication.activeCatalog()
    local photos = getTargetPhotosSafe(catalog)
    if #photos == 0 then
        setStatus('⚠️ 目前沒有選取任何照片')
        return
    end

    local filePaths = {}
    for _, photo in ipairs(photos) do
        local p = photo:getRawMetadata('path')
        if type(p) == 'string' and p ~= '' then
            table.insert(filePaths, p)
        end
    end
    if #filePaths == 0 then
        setStatus('⚠️ 找不到選取照片的本機檔案路徑')
        return
    end

    local preview = summarizePhotoNames(photos)
    local choice = LrDialogs.confirm(
        string.format('確定將 %d 張照片移至垃圾桶並從 LR 刪除？', #filePaths),
        '⚠️ 此操作會把選取的 ' .. tostring(#filePaths) .. ' 張原始檔案移至 macOS 垃圾桶，並從 Lightroom 編目與所有集合徹底移除：\n\n'
            .. preview
            .. '\n\n（如誤刪可從 macOS 垃圾桶還原）',
        '移至垃圾桶並刪除',
        '取消'
    )
    if choice ~= 'ok' then
        setStatus('已取消：硬碟檔案未刪除')
        return
    end

    -- Step 1: Verified removal of ALL selected photos from Lightroom catalog (collections + folders!)
    setStatus(string.format('⏳ 正在從 LR 編目移除 %d 張照片...', #filePaths))
    local removedPaths, stillRemaining, lrReason = removePhotosFromCatalogVerified(catalog, photos)
    local pathsToTrash = removedPaths

    if lrReason == 'unsupported' or #stillRemaining > 0 then
        if lrReason == 'unsupported' then
            LrSelection.flagAsReject()
        end
        local cont = LrDialogs.confirm(
            '部分照片未能自動移出 LR 編目',
            string.format(
                '已從 LR 編目移除 %d 張，尚有 %d 張未能自動移出編目。\n是否仍要將這 %d 張全部移至 macOS 垃圾桶？（未移出 LR 的相片之後會顯示為遺失相片）',
                #removedPaths, #stillRemaining, #filePaths
            ),
            '全部移至垃圾桶',
            '只刪已移出 LR 的檔案'
        )
        if cont == 'ok' then
            pathsToTrash = filePaths
        end
    end

    -- Step 2: Move files (and matching .xmp sidecars if any) to macOS Trash
    local trashedCount = 0
    local failedPaths = {}
    for _, path in ipairs(pathsToTrash) do
        if LrFileUtils.exists(path) then
            local okTrash = LrFileUtils.moveToTrash(path)
            if okTrash then
                trashedCount = trashedCount + 1
                local xmpPath = LrPathUtils.replaceExtension(path, 'xmp')
                if xmpPath ~= path and LrFileUtils.exists(xmpPath) then
                    LrFileUtils.moveToTrash(xmpPath)
                end
            else
                table.insert(failedPaths, path)
            end
        end
    end

    -- Step 3: If external volume has no Trash support, ask explicit permission before permanent delete
    local permDeleted = 0
    if #failedPaths > 0 then
        local failChoice = LrDialogs.confirm(
            string.format('有 %d 個檔案所在磁碟不支援垃圾桶', #failedPaths),
            '部分外接硬碟或網路磁碟無法移至垃圾桶。\n是否改為直接永久刪除這 ' .. tostring(#failedPaths) .. ' 個檔案？（此動作無法復原！）',
            '永久刪除',
            '保留檔案'
        )
        if failChoice == 'ok' then
            for _, fp in ipairs(failedPaths) do
                local okDel = LrFileUtils.delete(fp)
                if okDel then
                    permDeleted = permDeleted + 1
                    local xmpPath = LrPathUtils.replaceExtension(fp, 'xmp')
                    if xmpPath ~= fp and LrFileUtils.exists(xmpPath) then
                        LrFileUtils.delete(xmpPath)
                    end
                end
            end
        end
    end

    local totalRemoved = trashedCount + permDeleted
    if totalRemoved > 0 then
        setStatus(string.format('🔥 已刪除硬碟檔案 %d/%d 張（垃圾桶 %d / 永久 %d）', totalRemoved, #filePaths, trashedCount, permDeleted))
    else
        setStatus('⚠️ 未能刪除檔案（請檢查磁碟權限）')
    end
end

-- If panel is already running, just bring it to front
if _G.AGY_FACE_PANEL_OPEN then
    writeFileText(CTRL_FILE, 'show\n')
    return
end

local lang = loadLang()
local unifiedRoot = resolveUnifiedRoot()
local panelBin = unifiedRoot .. '/engine/face_panel_app'

local hasNativePanel = false
do
    local f = io.open(panelBin, 'r')
    if f then
        f:close()
        hasNativePanel = true
    end
end

if not hasNativePanel then
    LrDialogs.message('找不到浮動面板程式', '請先執行 ./build_and_install.sh --install 編譯 engine/face_panel_app。', 'critical')
    return
end

LrFunctionContext.postAsyncTaskWithContext('AntigravityFaceGrouperNativePanelBridge', function(context)
    _G.AGY_FACE_PANEL_OPEN = true
    context:addCleanupHandler(function()
        writeFileText(CTRL_FILE, 'quit\n')
        _G.AGY_FACE_PANEL_OPEN = false
    end)

    -- Clean stale IPC files & any previous leftover instance
    do
        local pf = io.open(PID_FILE, 'r')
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
        .. ' --cmd ' .. shellQuote(CMD_FILE)
        .. ' --status ' .. shellQuote(STATUS_FILE)
        .. ' --ctrl ' .. shellQuote(CTRL_FILE)
        .. ' --heartbeat ' .. shellQuote(HB_FILE)
        .. ' --pid ' .. shellQuote(PID_FILE)
        .. ' </dev/null >/dev/null 2>&1 &)'
    LrTasks.execute(launchCmd)

    local ticks = 0
    while _G.AGY_FACE_PANEL_OPEN do
        ticks = ticks + 1
        if ticks % 10 == 1 then
            writeFileText(HB_FILE, tostring(os.time()) .. '\n')
        end

        local cmd = readAndConsume(CMD_FILE)
        if cmd then
            if cmd == 'closed' then
                break
            elseif cmd == 'run_group' then
                setStatus('⏳ 正在啟動 AI 人物辨識分組...')
                dofile(LrPathUtils.child(_PLUGIN.path, 'GroupFaces.lua'))
            elseif cmd == 'remove_group' then
                LrTasks.startAsyncTask(handleRemoveFromGroup)
            elseif cmd == 'remove_lr' then
                LrTasks.startAsyncTask(handleRemoveFromLR)
            elseif cmd == 'delete_fs' then
                LrTasks.startAsyncTask(handleDeleteFileOnFS)
            elseif cmd == 'open_settings' then
                dofile(LrPathUtils.child(_PLUGIN.path, 'ModelSettings.lua'))
            end
        end

        if ticks > 15 and ticks % 20 == 0 then
            local pf = io.open(PID_FILE, 'r')
            if not pf then
                break
            end
            local pid = pf:read('*l')
            pf:close()
            if pid and pid:match('^%d+$') then
                local alive = LrTasks.execute('kill -0 ' .. pid .. ' 2>/dev/null')
                if alive ~= 0 then
                    break
                end
            end
        end

        LrTasks.sleep(0.15)
    end
end)
