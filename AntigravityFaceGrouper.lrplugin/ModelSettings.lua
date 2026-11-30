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
    local tmpLua = '/tmp/agy_cfg_read_face.lua'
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

LrFunctionContext.postAsyncTaskWithContext('faceModelSettingsTask', function(taskCtx)
    taskCtx:addCleanupHandler(function()
        notifyUnifiedPanel('idle', nil)
    end)

    local cfg = loadConfigTable()
    if not cfg then
        LrDialogs.message('無法讀取設定檔', '找不到 ' .. UNIFIED_ROOT .. '/config.json 或 Python 環境。', 'critical')
        return
    end

    local fg = cfg.face_grouper or {}

    LrFunctionContext.callWithContext('faceModelSettings', function(context)
        local f = LrView.osFactory()
        local props = LrBinding.makePropertyTable(context)

        local curBackend = fg.backend or 'insightface'
        local curRec = fg.recognition_model or 'models/w600k_r50.onnx'
        local curDet = fg.detector_model or 'models/det_500m.onnx'

        if curBackend == 'apple_vision' then
            props.preset = 'apple_vision'
        elseif string.find(curRec, 'glintr100', 1, true) then
            props.preset = 'glintr100'
        elseif string.find(curRec, 'w600k_r50', 1, true) then
            props.preset = 'w600k_r50'
        elseif string.find(curRec, 'w600k_mbf', 1, true) then
            props.preset = 'w600k_mbf'
        else
            props.preset = 'custom'
        end

        props.detPreset = string.find(curDet, 'det_10g', 1, true) and 'det_10g' or 'det_500m'
        props.customModel = curRec
        props.useTTA = (fg.use_tta == true)
        props.simThresh = tonumber(fg.similarity_threshold) or 0.38
        props.detThresh = tonumber(fg.det_score_threshold) or 0.62
        props.sharpFilterEnabled = (fg.sharpness_filter_enabled == true)
        props.sharpThresh = tonumber(fg.face_sharpness_threshold) or 45

        local bind = LrView.bind
        local isNotApple = LrBinding.keyIsNot('preset', 'apple_vision', props)
        local isCustom = LrBinding.keyEquals('preset', 'custom', props)

        local contents = f:column {
            spacing = f:control_spacing(),
            bind_to_object = props,
            fill_horizontal = 1,

            f:group_box {
                title = '人物辨識模型選擇',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '辨識模型：', width = 120, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'preset',
                        width = 380,
                        items = {
                            { title = 'InsightFace ArcFace w600k_mbf (3.4M - 極速，千張活動推薦)', value = 'w600k_mbf' },
                            { title = 'InsightFace ArcFace w600k_r50 (44M - 標準平衡高精度)', value = 'w600k_r50' },
                            { title = 'InsightFace ArcFace glintr100 (65M - 旗艦最高精度)', value = 'glintr100' },
                            { title = 'Apple Vision 原生模型 (免 ONNX，極速)', value = 'apple_vision' },
                            { title = '自訂 ONNX 識別模型 (下方手動選擇 .onnx 檔)', value = 'custom' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '偵測速度模型：', width = 120, alignment = 'right' },
                    f:popup_menu {
                        value = bind 'detPreset',
                        width = 380,
                        enabled = isNotApple,
                        items = {
                            { title = 'SCRFD-500M (det_500m - 極速快 8 倍，千張照片首選)', value = 'det_500m' },
                            { title = 'SCRFD-10G (det_10g - 高精度，適合極遠極小人臉)', value = 'det_10g' },
                        },
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '自訂 .onnx 模型：', width = 120, alignment = 'right' },
                    f:edit_field { value = bind 'customModel', width = 290, enabled = isCustom },
                    f:push_button {
                        title = '瀏覽 .onnx...',
                        enabled = isCustom,
                        action = function()
                            local picked = LrDialogs.runOpenPanel({
                                title = '選擇人臉識別 ONNX 模型',
                                canChooseFiles = true,
                                canChooseDirectories = false,
                                allowsMultipleSelection = false,
                                fileTypes = { 'onnx' },
                                initialDirectory = UNIFIED_ROOT .. '/models',
                            })
                            if picked and #picked > 0 then
                                props.customModel = picked[1]
                            end
                        end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 120 },
                    f:checkbox {
                        title = '啟用水平翻轉 TTA 雙向特徵平均（大側臉與不同角度更穩定）',
                        value = bind 'useTTA',
                        enabled = isNotApple,
                    },
                },
            },

            f:group_box {
                title = '分群精準度微調（僅 InsightFace ONNX 模式適用）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '同人相似度門檻：', width = 120, alignment = 'right' },
                    f:slider {
                        value = bind 'simThresh',
                        min = 0.25,
                        max = 0.60,
                        width = 260,
                        enabled = isNotApple,
                    },
                    f:static_text {
                        title = bind {
                            key = 'simThresh',
                            transform = function(v) return string.format('%.2f', tonumber(v) or 0.38) end,
                        },
                        width = 45,
                    },
                },
                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 120 },
                    f:static_text {
                        title = '（數值越低越容易把換造型／側臉歸為同一人；數值越高越嚴格，建議 0.35–0.42）',
                        font = '<system/small>',
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '人臉偵測門檻：', width = 120, alignment = 'right' },
                    f:slider {
                        value = bind 'detThresh',
                        min = 0.35,
                        max = 0.85,
                        width = 260,
                        enabled = isNotApple,
                    },
                    f:static_text {
                        title = bind {
                            key = 'detThresh',
                            transform = function(v) return string.format('%.2f', tonumber(v) or 0.62) end,
                        },
                        width = 45,
                    },
                },
            },

            f:group_box {
                title = '面容清晰度主體篩選模式（過濾散景／模糊路人）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 120 },
                    f:checkbox {
                        title = '啟用面容清晰度主體篩選（勾選後僅計入達標清晰人臉）',
                        value = bind 'sharpFilterEnabled',
                        enabled = isNotApple,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '面容清晰度門檻：', width = 120, alignment = 'right' },
                    f:slider {
                        value = bind 'sharpThresh',
                        min = 0,
                        max = 100,
                        integral = true,
                        width = 260,
                        enabled = bind {
                            keys = { 'preset', 'sharpFilterEnabled' },
                            operation = function(_, values)
                                return values.preset ~= 'apple_vision' and values.sharpFilterEnabled == true
                            end,
                        },
                    },
                    f:static_text {
                        title = bind {
                            key = 'sharpThresh',
                            transform = function(v) return string.format('%d', math.floor((tonumber(v) or 45) + 0.5)) end,
                        },
                        width = 45,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 120 },
                    f:static_text {
                        title = '（達標對象有多位時照舊分入多人組合 Group A,B；若全張均未達標，自動取最清晰 1 位為主體；建議 35–60）',
                        font = '<system/small>',
                    },
                },
            },
        }

        local res = LrDialogs.presentModalDialog({
            title = 'Antigravity AI 人物辨識模型與參數設定',
            contents = contents,
            actionVerb = '儲存設定',
            cancelVerb = '取消',
        })

        if res == 'ok' then
            local newBackend = 'insightface'
            local newModel = props.customModel
            if props.preset == 'apple_vision' then
                newBackend = 'apple_vision'
            elseif props.preset == 'glintr100' then
                newModel = 'models/glintr100.onnx'
            elseif props.preset == 'w600k_r50' then
                newModel = 'models/w600k_r50.onnx'
            elseif props.preset == 'w600k_mbf' then
                newModel = 'models/w600k_mbf.onnx'
            end

            local newDet = (props.detPreset == 'det_10g') and 'models/det_10g.onnx' or 'models/det_500m.onnx'
            local rc = saveConfigPairs({
                'face_grouper.backend=' .. newBackend,
                'face_grouper.detector_model=' .. newDet,
                'face_grouper.recognition_model=' .. tostring(newModel),
                'face_grouper.use_tta=' .. (props.useTTA and 'true' or 'false'),
                string.format('face_grouper.similarity_threshold=%.3f', tonumber(props.simThresh) or 0.38),
                string.format('face_grouper.det_score_threshold=%.3f', tonumber(props.detThresh) or 0.62),
                'face_grouper.sharpness_filter_enabled=' .. (props.sharpFilterEnabled and 'true' or 'false'),
                string.format('face_grouper.face_sharpness_threshold=%d', math.floor((tonumber(props.sharpThresh) or 45) + 0.5)),
            })
            if rc == 0 then
                -- Sync live unified floating panel checkbox/slider if currently open
                notifyUnifiedPanel('reload_cfg', '✅ 人物辨識模型與清晰度設定已儲存')
                LrDialogs.message('設定已儲存', '已更新人物辨識模型與清晰度篩選設定（無需重開 Lightroom，下次分組即時生效）！', 'info')
            else
                LrDialogs.message('儲存失敗', '無法寫入 config.json，錯誤碼：' .. tostring(rc), 'critical')
            end
        else
            notifyUnifiedPanel(nil, '已關閉人物模型設定')
        end
    end)
end)
