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

local function loadConfigTable()
    local tmpLua = '/tmp/agy_cfg_read_skin.lua'
    local cmd = PY_ENV_PREFIX .. shellQuote(PY_BIN) .. ' ' .. shellQuote(CFG_CLI) .. ' read ' .. shellQuote(tmpLua)
    local rc = LrTasks.execute(cmd)
    if rc ~= 0 then return nil end
    local ok, tbl = pcall(dofile, tmpLua)
    if ok and type(tbl) == 'table' then return tbl end
    return nil
end

local function saveConfigPairs(pairsList)
    local parts = { PY_ENV_PREFIX .. shellQuote(PY_BIN), shellQuote(CFG_CLI), 'set' }
    for _, kv in ipairs(pairsList) do
        table.insert(parts, shellQuote(kv))
    end
    return LrTasks.execute(table.concat(parts, ' '))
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

LrFunctionContext.postAsyncTaskWithContext('skinModelSettingsTask', function(taskCtx)
    taskCtx:addCleanupHandler(function()
        notifyUnifiedPanel('idle', nil)
    end)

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

        -- Lightroom-limit skin retouch strength sliders (UI scale matches Lightroom sliders!)
        -- CorrectionAmount: 0..200% (0.0..2.0)
        -- Texture / Clarity / Sharpness: -100..+100 (-1.0..+1.0)
        -- LuminanceNoise: 0..+100 (0.0..+1.0)
        props.amountPct    = math.floor((tonumber(sr.correction_amount) or 1.0) * 100 + 0.5)
        props.textureVal   = math.floor((tonumber(sr.local_texture) or -0.38) * 100 + 0.5)
        props.clarityVal   = math.floor((tonumber(sr.local_clarity) or -0.15) * 100 + 0.5)
        props.noiseVal     = math.floor((tonumber(sr.local_noise) or 0.22) * 100 + 0.5)
        props.sharpnessVal = math.floor((tonumber(sr.local_sharpness) or 0.0) * 100 + 0.5)
        props.maxSpots     = tonumber(sr.max_spots) or 35
        props.blemishThresh = tonumber(sr.blemish_threshold) or 8.5

        local bind = LrView.bind
        local isOnnx = LrBinding.keyEquals('backend', 'onnx_semantic', props)

        local function applyPreset(amt, tex, cla, noi, shp, spots, thresh)
            props.amountPct = amt
            props.textureVal = tex
            props.clarityVal = cla
            props.noiseVal = noi
            props.sharpnessVal = shp
            props.maxSpots = spots
            props.blemishThresh = thresh
        end

        local contents = f:column {
            spacing = f:control_spacing(),
            bind_to_object = props,
            fill_horizontal = 1,

            f:group_box {
                title = '1. 皮膚分割模型選擇',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '使用引擎：', width = 125, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'backend',
                        width = 365,
                        items = {
                            { title = 'ONNX 語義分割 (SegFormer-B2 + FaceParsing-B5，推薦)', value = 'onnx_semantic' },
                            { title = 'Apple Vision 原生模型 (免 ONNX，極速輕量)', value = 'apple_vision' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '全身分割模型：', width = 125, alignment = 'right' },
                    f:edit_field { value = bind 'bodyModel', width = 275, enabled = isOnnx },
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
                    f:static_text { title = '臉部五官模型：', width = 125, alignment = 'right' },
                    f:edit_field { value = bind 'faceModel', width = 275, enabled = isOnnx },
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

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '筆刷描邊精細度：', width = 125, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'brushPrecision',
                        width = 365,
                        enabled = isOnnx,
                        items = {
                            { title = '標準雙層筆刷 (0.011 + 0.004，速度較快)', value = 'standard' },
                            { title = '極細三層筆刷 (0.011 + 0.004 + 0.0022，更貼合邊緣)', value = 'ultra' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 125 },
                    f:checkbox {
                        title = '配合 Apple Neural Engine 人像輪廓補全裸露胸口／腰腹皮膚',
                        value = bind 'useApplePerson',
                        enabled = isOnnx,
                    },
                },
            },

            f:group_box {
                title = '2. 修膚強度設定（支援至 Lightroom Classic 完整極限）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '快速強度預設：', width = 125, alignment = 'right' },
                    f:push_button {
                        title = '自然輕度',
                        action = function() applyPreset(100, -22, -8, 12, 0, 20, 11.5) end,
                    },
                    f:push_button {
                        title = '標準中度',
                        action = function() applyPreset(100, -38, -15, 22, 0, 35, 8.5) end,
                    },
                    f:push_button {
                        title = '強力修膚',
                        action = function() applyPreset(100, -65, -28, 45, -20, 60, 6.2) end,
                    },
                    f:push_button {
                        title = 'LR 極限 (MAX)',
                        action = function() applyPreset(200, -100, -100, 100, -100, 150, 2.5) end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '遮色片總量 (0~200%)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'amountPct', min = 0, max = 200, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'amountPct',
                            transform = function(v) return string.format('%d%%', math.floor((tonumber(v) or 100) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '紋理 Texture (-100~100)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'textureVal', min = -100, max = 100, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'textureVal',
                            transform = function(v) return string.format('%+d', math.floor((tonumber(v) or 0) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '清晰度 Clarity (-100~100)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'clarityVal', min = -100, max = 100, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'clarityVal',
                            transform = function(v) return string.format('%+d', math.floor((tonumber(v) or 0) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '雜訊減少 Noise (0~100)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'noiseVal', min = 0, max = 100, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'noiseVal',
                            transform = function(v) return string.format('+%d', math.floor((tonumber(v) or 0) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '銳利度 Sharp (-100~100)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'sharpnessVal', min = -100, max = 100, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'sharpnessVal',
                            transform = function(v) return string.format('%+d', math.floor((tonumber(v) or 0) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '最多污點修復數 (0~150)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'maxSpots', min = 0, max = 150, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'maxSpots',
                            transform = function(v) return string.format('%d 點', math.floor((tonumber(v) or 35) + 0.5)) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '瑕疵門檻 (越低越敏銳)：', width = 125, alignment = 'right' },
                    f:slider { value = bind 'blemishThresh', min = 2.0, max = 16.0, width = 290 },
                    f:static_text {
                        title = bind {
                            key = 'blemishThresh',
                            transform = function(v) return string.format('%.1f', tonumber(v) or 8.5) end,
                        },
                        width = 50,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '運算裝置：', width = 125, alignment = 'right' },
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
            title = 'Antigravity AI 修膚模型與強度設定（支援 Lightroom 極限）',
            contents = contents,
            actionVerb = '儲存設定',
            cancelVerb = '取消',
        })

        if res == 'ok' then
            local bThresh = tonumber(props.blemishThresh) or 8.5
            local ringMin = math.max(1.2, bThresh * 0.52)
            local rc = saveConfigPairs({
                'device=' .. tostring(props.device),
                'skin_retouch.backend=' .. tostring(props.backend),
                'skin_retouch.body_parsing_model=' .. tostring(props.bodyModel),
                'skin_retouch.face_parsing_model=' .. tostring(props.faceModel),
                'skin_retouch.brush_precision=' .. tostring(props.brushPrecision),
                'skin_retouch.use_apple_person_mask=' .. (props.useApplePerson and 'true' or 'false'),
                string.format('skin_retouch.correction_amount=%.3f', (tonumber(props.amountPct) or 100) / 100.0),
                string.format('skin_retouch.local_texture=%.3f', (tonumber(props.textureVal) or -38) / 100.0),
                string.format('skin_retouch.local_clarity=%.3f', (tonumber(props.clarityVal) or -15) / 100.0),
                string.format('skin_retouch.local_noise=%.3f', (tonumber(props.noiseVal) or 22) / 100.0),
                string.format('skin_retouch.local_sharpness=%.3f', (tonumber(props.sharpnessVal) or 0) / 100.0),
                string.format('skin_retouch.max_spots=%d', math.floor((tonumber(props.maxSpots) or 35) + 0.5)),
                string.format('skin_retouch.blemish_threshold=%.2f', bThresh),
                string.format('skin_retouch.ring_contrast_min=%.2f', ringMin),
            })
            if rc == 0 then
                notifyUnifiedPanel('reload_cfg', '✅ 修膚模型與強度設定已儲存')
                LrDialogs.message('設定已儲存', '已更新修膚模型與強度設定（無需重開 Lightroom，下次點選「AI 皮膚去瑕」即時生效）！', 'info')
            else
                LrDialogs.message('儲存失敗', '無法寫入 config.json，錯誤碼：' .. tostring(rc), 'critical')
            end
        else
            notifyUnifiedPanel(nil, '已關閉修膚設定')
        end
    end)
end)
