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

local function loadConfigTable()
    local tmpLua = '/tmp/agy_cfg_read_skin.lua'
    local cmd = shellQuote(PY_BIN) .. ' ' .. shellQuote(CFG_CLI) .. ' read ' .. shellQuote(tmpLua)
    local rc = LrTasks.execute(cmd)
    if rc ~= 0 then return nil end
    local ok, tbl = pcall(dofile, tmpLua)
    if ok and type(tbl) == 'table' then return tbl end
    return nil
end

local function saveConfigPairs(pairsList)
    local parts = { shellQuote(PY_BIN), shellQuote(CFG_CLI), 'set' }
    for _, kv in ipairs(pairsList) do
        table.insert(parts, shellQuote(kv))
    end
    return LrTasks.execute(table.concat(parts, ' '))
end

LrTasks.startAsyncTask(function()
    local cfg = loadConfigTable()
    if not cfg then
        LrDialogs.message('無法讀取設定檔', '找不到 ' .. UNIFIED_ROOT .. '/config.json 或 Python 環境。', 'critical')
        return
    end

    local sr = cfg.skin_retouch or {}

    LrFunctionContext.callWithContext('skinModelSettings', function(context)
        local f = LrView.osFactory()
        local props = LrBinding.makePropertyTable(context)

        props.backend = sr.backend or 'onnx_semantic'
        props.bodyModel = sr.body_parsing_model or 'models/segformer_b2_clothes.onnx'
        props.faceModel = sr.face_parsing_model or 'models/face_parsing.onnx'
        props.brushPrecision = sr.brush_precision or 'standard'
        props.useApplePerson = (sr.use_apple_person_mask ~= false)
        props.device = cfg.device or 'coreml'

        local bind = LrView.bind
        local isOnnx = LrBinding.keyEquals('backend', 'onnx_semantic', props)

        local contents = f:column {
            spacing = f:control_spacing(),
            bind_to_object = props,
            fill_horizontal = 1,

            f:group_box {
                title = '皮膚分割模型選擇',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '使用引擎：', width = 120, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'backend',
                        width = 360,
                        items = {
                            { title = 'ONNX 語義分割 (SegFormer-B2 + FaceParsing-B5，推薦)', value = 'onnx_semantic' },
                            { title = 'Apple Vision 原生模型 (免 ONNX，極速輕量)', value = 'apple_vision' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '全身分割模型：', width = 120, alignment = 'right' },
                    f:edit_field { value = bind 'bodyModel', width = 280, enabled = isOnnx },
                    f:push_button {
                        title = '瀏覽 .onnx...',
                        enabled = isOnnx,
                        action = function()
                            local picked = LrDialogs.runOpenPanel({
                                title = '選擇全身分割 ONNX 模型',
                                canChooseFiles = true,
                                canChooseDirectories = false,
                                allowsMultipleSelection = false,
                                fileTypes = { 'onnx' },
                                initialDirectory = UNIFIED_ROOT .. '/models',
                            })
                            if picked and #picked > 0 then
                                props.bodyModel = picked[1]
                            end
                        end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '臉部五官模型：', width = 120, alignment = 'right' },
                    f:edit_field { value = bind 'faceModel', width = 280, enabled = isOnnx },
                    f:push_button {
                        title = '瀏覽 .onnx...',
                        enabled = isOnnx,
                        action = function()
                            local picked = LrDialogs.runOpenPanel({
                                title = '選擇臉部分割 ONNX 模型',
                                canChooseFiles = true,
                                canChooseDirectories = false,
                                allowsMultipleSelection = false,
                                fileTypes = { 'onnx' },
                                initialDirectory = UNIFIED_ROOT .. '/models',
                            })
                            if picked and #picked > 0 then
                                props.faceModel = picked[1]
                            end
                        end,
                    },
                },
            },

            f:group_box {
                title = '遮色片精細度與運算設定',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '筆刷描邊精細度：', width = 120, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'brushPrecision',
                        width = 360,
                        enabled = isOnnx,
                        items = {
                            { title = '標準雙層筆刷 (0.011 + 0.004，速度較快)', value = 'standard' },
                            { title = '極細三層筆刷 (0.011 + 0.004 + 0.0022，更貼合邊緣)', value = 'ultra' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 120 },
                    f:checkbox {
                        title = '配合 Apple Neural Engine 人像輪廓補全裸露胸口／腰腹皮膚',
                        value = bind 'useApplePerson',
                        enabled = isOnnx,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '運算裝置：', width = 120, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'device',
                        width = 220,
                        items = {
                            { title = 'CoreML (Apple Silicon 自動加速)', value = 'coreml' },
                            { title = 'CPU (穩定多核模式)', value = 'cpu' },
                        },
                    },
                },
            },
        }

        local res = LrDialogs.presentModalDialog({
            title = 'Antigravity AI 修膚模型與參數設定',
            contents = contents,
            actionVerb = '儲存設定',
            cancelVerb = '取消',
        })

        if res == 'ok' then
            local rc = saveConfigPairs({
                'device=' .. tostring(props.device),
                'skin_retouch.backend=' .. tostring(props.backend),
                'skin_retouch.body_parsing_model=' .. tostring(props.bodyModel),
                'skin_retouch.face_parsing_model=' .. tostring(props.faceModel),
                'skin_retouch.brush_precision=' .. tostring(props.brushPrecision),
                'skin_retouch.use_apple_person_mask=' .. (props.useApplePerson and 'true' or 'false'),
            })
            if rc == 0 then
                LrDialogs.message('設定已儲存', '已更新模型設定（無需重開 Lightroom，下次執行修膚即時生效）！', 'info')
            else
                LrDialogs.message('儲存失敗', '無法寫入 config.json，錯誤碼：' .. tostring(rc), 'critical')
            end
        end
    end)
end)
