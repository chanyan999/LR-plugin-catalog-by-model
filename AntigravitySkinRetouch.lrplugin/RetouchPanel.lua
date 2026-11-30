local LrFunctionContext = import 'LrFunctionContext'
local LrBinding = import 'LrBinding'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrTasks = import 'LrTasks'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'

local CMD_FILE    = '/tmp/agy_skin_panel_cmd.txt'
local STATUS_FILE = '/tmp/agy_skin_panel_status.txt'
local CTRL_FILE   = '/tmp/agy_skin_panel_ctrl.txt'
local HB_FILE     = '/tmp/agy_skin_panel_hb.txt'
local PID_FILE    = '/tmp/agy_skin_panel.pid'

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

-- If panel is already running, simply bring it to front and return
if _G.AGY_SKIN_PANEL_OPEN then
    writeFileText(CTRL_FILE, 'show\n')
    return
end

local lang = loadLang()
local unifiedRoot = resolveUnifiedRoot()
local panelBin = unifiedRoot .. '/engine/retouch_panel_app'

local hasNativePanel = false
do
    local f = io.open(panelBin, 'r')
    if f then
        f:close()
        hasNativePanel = true
    end
end

if hasNativePanel then
    -- Native macOS NSPanel with TRUE Always-on-Top (NSWindow.Level.floating) checkbox & zero focus-stealing!
    LrFunctionContext.postAsyncTaskWithContext('AntigravitySkinRetouchNativePanelBridge', function(context)
        _G.AGY_SKIN_PANEL_OPEN = true
        context:addCleanupHandler(function()
            writeFileText(CTRL_FILE, 'quit\n')
            _G.AGY_SKIN_PANEL_OPEN = false
        end)

        -- Clean any stale IPC files and kill any leftover instance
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

        local function setStatus(txt)
            writeFileText(STATUS_FILE, tostring(txt or '') .. '\n')
        end

        local function getRunner()
            return dofile(LrPathUtils.child(_PLUGIN.path, 'RetouchRunner.lua'))
        end

        local ticks = 0
        while _G.AGY_SKIN_PANEL_OPEN do
            ticks = ticks + 1
            -- Refresh heartbeat roughly every 1.5s
            if ticks % 10 == 1 then
                writeFileText(HB_FILE, tostring(os.time()) .. '\n')
            end

            local cmd = readAndConsume(CMD_FILE)
            if cmd then
                if cmd == 'closed' then
                    break
                elseif cmd == 'run_current' then
                    local runner = getRunner()
                    runner.run({
                        currentOnly = true,
                        silent = true,
                        onStatus = setStatus,
                        onDone = setStatus,
                    })
                elseif cmd == 'run_selected' then
                    local runner = getRunner()
                    runner.run({
                        currentOnly = false,
                        silent = true,
                        onStatus = setStatus,
                        onDone = setStatus,
                    })
                elseif cmd == 'clear_current' then
                    local runner = getRunner()
                    runner.clear({
                        currentOnly = true,
                        silent = true,
                        onDone = setStatus,
                    })
                elseif cmd == 'open_settings' then
                    dofile(LrPathUtils.child(_PLUGIN.path, 'ModelSettings.lua'))
                end
            end

            -- After initial 2s startup grace, exit loop if native panel PID is gone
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
    return
end

-- Graceful fallback if native macOS panel binary is unavailable: built-in Lightroom floating dialog
local UI_STRINGS = {
    ['zh-TW'] = {
        title = 'AI 編輯區浮動修膚面板',
        pin = '📌 視窗置前 (點擊後自動拉回最前)',
        ready = '就緒：可直接喺「編輯相片」按一下修膚（無需切回圖庫）',
        btn_cur = '✨ 修膚：目前照片 (1 張)',
        btn_sel = '✨ 批次修膚：已選取照片',
        btn_clr = '🧹 清除目前照片 AI 修膚',
        btn_cfg = '⚙️ 模型與修膚強度設定...',
    },
    ['zh-CN'] = {
        title = 'AI 修改照片浮动修肤面板',
        pin = '📌 窗口置顶',
        ready = '就绪：可直接在「修改照片」中一键修肤（无需切回图库）',
        btn_cur = '✨ 修肤：当前照片 (1 张)',
        btn_sel = '✨ 批量修肤：已选中照片',
        btn_clr = '🧹 清除当前照片 AI 修肤',
        btn_cfg = '⚙️ 模型与修肤强度设定...',
    },
    ['en-US'] = {
        title = 'AI Skin Retouch (Develop Panel)',
        pin = '📌 Keep on Top',
        ready = 'Ready: Retouch directly in Develop without switching to Library.',
        btn_cur = '✨ Retouch Active Photo (1)',
        btn_sel = '✨ Batch Retouch Selected Photos',
        btn_clr = '🧹 Clear Active Photo AI Retouch',
        btn_cfg = '⚙️ Model & Strength Settings...',
    },
    ['ja'] = {
        title = 'AI 肌レタッチ（現像フローティングパネル）',
        pin = '📌 最前面に表示',
        ready = '準備完了：ライブラリに戻らず現像モジュールのままワンクリックで実行できます',
        btn_cur = '✨ 表示中の写真をレタッチ (1枚)',
        btn_sel = '✨ 選択中の写真を一括レタッチ',
        btn_clr = '🧹 表示中の写真の AI 補正を解除',
        btn_cfg = '⚙️ モデル・強度設定...',
    },
}

local L = UI_STRINGS[lang] or UI_STRINGS['zh-TW']

LrFunctionContext.postAsyncTaskWithContext('AntigravitySkinRetouchFloatingPanel', function(context)
    _G.AGY_SKIN_PANEL_OPEN = true
    local winHandle = nil
    context:addCleanupHandler(function()
        _G.AGY_SKIN_PANEL_OPEN = false
    end)

    local f = LrView.osFactory()
    local props = LrBinding.makePropertyTable(context)
    props.status = L.ready
    props.alwaysOnTop = true

    props:addObserver('alwaysOnTop', function(_, _, val)
        if val and winHandle and winHandle.toFront then
            winHandle.toFront()
        end
    end)

    local function getRunner()
        return dofile(LrPathUtils.child(_PLUGIN.path, 'RetouchRunner.lua'))
    end

    local contents = f:column {
        bind_to_object = props,
        spacing = f:control_spacing(),
        margin = 10,
        fill_horizontal = 1,

        f:checkbox {
            title = L.pin,
            value = LrView.bind('alwaysOnTop'),
        },

        f:static_text {
            title = LrView.bind('status'),
            width_in_chars = 34,
            height_in_lines = 2,
            font = '<system/small>',
        },

        f:separator { fill_horizontal = 1 },

        f:push_button {
            title = L.btn_cur,
            fill_horizontal = 1,
            action = function()
                local runner = getRunner()
                runner.run({
                    currentOnly = true,
                    silent = true,
                    onStatus = function(txt) props.status = txt end,
                    onDone = function(txt)
                        props.status = txt
                        if props.alwaysOnTop and winHandle and winHandle.toFront then winHandle.toFront() end
                    end,
                })
            end,
        },

        f:push_button {
            title = L.btn_sel,
            fill_horizontal = 1,
            action = function()
                local runner = getRunner()
                runner.run({
                    currentOnly = false,
                    silent = true,
                    onStatus = function(txt) props.status = txt end,
                    onDone = function(txt)
                        props.status = txt
                        if props.alwaysOnTop and winHandle and winHandle.toFront then winHandle.toFront() end
                    end,
                })
            end,
        },

        f:row {
            spacing = f:control_spacing(),
            fill_horizontal = 1,
            f:push_button {
                title = L.btn_clr,
                fill_horizontal = 1,
                action = function()
                    local runner = getRunner()
                    runner.clear({
                        currentOnly = true,
                        silent = true,
                        onDone = function(txt) props.status = txt end,
                    })
                end,
            },
            f:push_button {
                title = L.btn_cfg,
                action = function()
                    dofile(LrPathUtils.child(_PLUGIN.path, 'ModelSettings.lua'))
                end,
            },
        },
    }

    LrDialogs.presentFloatingDialog(_PLUGIN, {
        title = L.title,
        contents = contents,
        resizable = false,
        save_frame = 'AntigravitySkinRetouchFloatingPanel',
        blockTask = true,
        onShow = function(tbl)
            winHandle = tbl
            if props.alwaysOnTop and tbl and tbl.toFront then
                tbl.toFront()
            end
        end,
        windowWillClose = function()
            _G.AGY_SKIN_PANEL_OPEN = false
        end,
    })
end)
