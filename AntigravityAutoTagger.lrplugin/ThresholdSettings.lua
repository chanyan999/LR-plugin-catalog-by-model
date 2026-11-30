local LrFunctionContext = import 'LrFunctionContext'
local LrBinding = import 'LrBinding'
local LrDialogs = import 'LrDialogs'
local LrView = import 'LrView'
local LrTasks = import 'LrTasks'
local LrPathUtils = import 'LrPathUtils'

local function resolveUnifiedRoot()
    local rootHint = LrPathUtils.child(_PLUGIN.path, 'engine_root.lua')
    local ok, val = pcall(dofile, rootHint)
    if ok and type(val) == 'string' and val ~= '' then
        return val
    end
    return LrPathUtils.parent(_PLUGIN.path)
end

local UNIFIED_ROOT = resolveUnifiedRoot()
local PY_BIN = UNIFIED_ROOT .. '/.venv/bin/python'
local CFG_CLI = UNIFIED_ROOT .. '/engine/config_cli.py'

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local PY_ENV_PREFIX = 'env -u PATH_LOCALE LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 PYTHONUTF8=1 '

local function loadThreshold()
    local tmpLua = '/tmp/agy_cfg_read_tagger.lua'
    local cmd = PY_ENV_PREFIX .. shellQuote(PY_BIN) .. ' ' .. shellQuote(CFG_CLI) .. ' read ' .. shellQuote(tmpLua)
    local rc = LrTasks.execute(cmd)
    if rc == 0 then
        local ok, tbl = pcall(dofile, tmpLua)
        if ok and type(tbl) == 'table' and type(tbl.auto_tagger) == 'table' then
            return tonumber(tbl.auto_tagger.similarity_threshold) or 0.90
        end
    end
    return 0.90
end

local function saveThreshold(val)
    local cmd = PY_ENV_PREFIX .. shellQuote(PY_BIN) .. ' ' .. shellQuote(CFG_CLI) .. ' set '
        .. shellQuote(string.format('auto_tagger.similarity_threshold=%.2f', val))
    return LrTasks.execute(cmd)
end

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

LrFunctionContext.postAsyncTaskWithContext('similarityThresholdSettingsTask', function(taskCtx)
    taskCtx:addCleanupHandler(function()
        notifyUnifiedPanel('idle', nil)
    end)

    local curThresh = loadThreshold()

    LrFunctionContext.callWithContext('similarityThresholdSettings', function(context)
        local f = LrView.osFactory()
        local props = LrBinding.makePropertyTable(context)

        props.threshold = curThresh

        local bind = LrView.bind

        local contents = f:column {
            spacing = f:control_spacing(),
            bind_to_object = props,
            fill_horizontal = 1,

            f:group_box {
                title = '圖片相似度分組門檻設定（預設 0.90）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '快速預設：', width = 100, alignment = 'right' },
                    f:push_button {
                        title = '極嚴格 (0.95)',
                        action = function() props.threshold = 0.95 end,
                    },
                    f:push_button {
                        title = '預設推薦 (0.90)',
                        action = function() props.threshold = 0.90 end,
                    },
                    f:push_button {
                        title = '較寬鬆 (0.85)',
                        action = function() props.threshold = 0.85 end,
                    },
                    f:push_button {
                        title = '同場景 (0.80)',
                        action = function() props.threshold = 0.80 end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '相似度門檻：', width = 100, alignment = 'right' },
                    f:slider {
                        value = bind 'threshold',
                        min = 0.70,
                        max = 0.99,
                        width = 280,
                    },
                    f:static_text {
                        title = bind {
                            key = 'threshold',
                            transform = function(v) return string.format('%.2f', tonumber(v) or 0.90) end,
                        },
                        width = 45,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 100 },
                    f:static_text {
                        title = '（數值越高代表要越接近連拍才歸入同一組；0.90 為預設值，0.85 可涵蓋輕微構圖偏移的相似照）',
                        font = '<system/small>',
                    },
                },
            },
        }

        local res = LrDialogs.presentModalDialog({
            title = 'Antigravity AI 相似度門檻設定',
            contents = contents,
            actionVerb = '儲存設定',
            cancelVerb = '取消',
        })

        if res == 'ok' then
            local val = tonumber(props.threshold) or 0.90
            local rc = saveThreshold(val)
            if rc == 0 then
                notifyUnifiedPanel('reload_cfg', string.format('✅ 相似度門檻已更新為 %.2f', val))
                LrDialogs.message(
                    '設定已儲存',
                    string.format('已將相似度門檻更新為 %.2f（無需重開 Lightroom，下次執行即時生效）！', val),
                    'info'
                )
            else
                LrDialogs.message('儲存失敗', '無法寫入 config.json，請確認已完成 ./download_models.sh 安裝。', 'critical')
            end
        else
            notifyUnifiedPanel(nil, '已關閉相似度設定')
        end
    end)
end)
