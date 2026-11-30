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

local function loadTaggerSettings()
    local res = {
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
    local tmpLua = '/tmp/agy_cfg_read_tagger.lua'
    local cmd = PY_ENV_PREFIX .. shellQuote(PY_BIN) .. ' ' .. shellQuote(CFG_CLI) .. ' read ' .. shellQuote(tmpLua)
    local rc = LrTasks.execute(cmd)
    if rc == 0 then
        local ok, tbl = pcall(dofile, tmpLua)
        if ok and type(tbl) == 'table' and type(tbl.auto_tagger) == 'table' then
            local at = tbl.auto_tagger
            res.similarity_threshold = tonumber(at.similarity_threshold) or 0.90
            local ep = tonumber(at.eye_closed_percent)
            if ep and ep >= 20 and ep <= 95 then
                res.eye_closed_percent = math.floor(ep + 0.5)
            end
            if at.enable_no_face ~= nil then res.enable_no_face = (at.enable_no_face == true) end
            if at.enable_eyes_closed ~= nil then res.enable_eyes_closed = (at.enable_eyes_closed == true) end
            if at.enable_not_looking ~= nil then res.enable_not_looking = (at.enable_not_looking == true) end
            if at.enable_similar ~= nil then res.enable_similar = (at.enable_similar == true) end
            local validColors = { red = true, yellow = true, green = true, blue = true, purple = true, none = true }
            if type(at.color_no_face) == 'string' and validColors[at.color_no_face] then res.color_no_face = at.color_no_face end
            if type(at.color_eyes_closed) == 'string' and validColors[at.color_eyes_closed] then res.color_eyes_closed = at.color_eyes_closed end
            if type(at.color_not_looking) == 'string' and validColors[at.color_not_looking] then res.color_not_looking = at.color_not_looking end
            if type(at.color_similar) == 'string' and validColors[at.color_similar] then res.color_similar = at.color_similar end
            local gy = tonumber(at.gaze_max_yaw); if gy and gy >= 15 and gy <= 85 then res.gaze_max_yaw = gy end
            local gp = tonumber(at.gaze_max_pitch); if gp and gp >= 10 and gp <= 60 then res.gaze_max_pitch = gp end
            local gpx = tonumber(at.gaze_max_pupil_x); if gpx and gpx >= 5 and gpx <= 35 then res.gaze_max_pupil_x = gpx end
            local gpy = tonumber(at.gaze_max_pupil_y); if gpy and gpy >= 8 and gpy <= 45 then res.gaze_max_pupil_y = gpy end
            local gcy = tonumber(at.gaze_combo_yaw); if gcy and gcy >= 15 and gcy <= 75 then res.gaze_combo_yaw = gcy end
            local gcx = tonumber(at.gaze_combo_pupil_x); if gcx and gcx >= 5 and gcx <= 30 then res.gaze_combo_pupil_x = gcx end
            if at.gaze_subject_only ~= nil then res.gaze_subject_only = (at.gaze_subject_only == true) end
        end
    end
    return res
end

local function saveTaggerSettings(p)
    local pairsList = {
        string.format('auto_tagger.similarity_threshold=%.2f', tonumber(p.threshold) or 0.90),
        string.format('auto_tagger.eye_closed_percent=%d', math.floor((tonumber(p.eyeClosedPct) or 60) + 0.5)),
        'auto_tagger.enable_no_face=' .. (p.enableNoFace and 'true' or 'false'),
        'auto_tagger.enable_eyes_closed=' .. (p.enableEyesClosed and 'true' or 'false'),
        'auto_tagger.enable_not_looking=' .. (p.enableNotLooking and 'true' or 'false'),
        'auto_tagger.enable_similar=' .. (p.enableSimilar and 'true' or 'false'),
        'auto_tagger.color_no_face=' .. tostring(p.colorNoFace or 'red'),
        'auto_tagger.color_eyes_closed=' .. tostring(p.colorEyesClosed or 'yellow'),
        'auto_tagger.color_not_looking=' .. tostring(p.colorNotLooking or 'blue'),
        'auto_tagger.color_similar=' .. tostring(p.colorSimilar or 'purple'),
        string.format('auto_tagger.gaze_max_yaw=%.1f', tonumber(p.gazeMaxYaw) or 60.0),
        string.format('auto_tagger.gaze_max_pitch=%.1f', tonumber(p.gazeMaxPitch) or 30.0),
        string.format('auto_tagger.gaze_max_pupil_x=%.1f', tonumber(p.gazeMaxPupilX) or 16.5),
        string.format('auto_tagger.gaze_max_pupil_y=%.1f', tonumber(p.gazeMaxPupilY) or 24.0),
        string.format('auto_tagger.gaze_combo_yaw=%.1f', tonumber(p.gazeComboYaw) or 44.0),
        string.format('auto_tagger.gaze_combo_pupil_x=%.1f', tonumber(p.gazeComboPupilX) or 13.5),
        'auto_tagger.gaze_subject_only=' .. (p.gazeSubjectOnly and 'true' or 'false'),
    }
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

LrFunctionContext.postAsyncTaskWithContext('similarityThresholdSettingsTask', function(taskCtx)
    taskCtx:addCleanupHandler(function()
        notifyUnifiedPanel('idle', nil)
    end)

    local cur = loadTaggerSettings()

    LrFunctionContext.callWithContext('similarityThresholdSettings', function(context)
        local f = LrView.osFactory()
        local props = LrBinding.makePropertyTable(context)

        props.threshold = cur.similarity_threshold
        props.eyeClosedPct = cur.eye_closed_percent
        props.enableNoFace = cur.enable_no_face
        props.enableEyesClosed = cur.enable_eyes_closed
        props.enableNotLooking = cur.enable_not_looking
        props.enableSimilar = cur.enable_similar
        props.colorNoFace = cur.color_no_face
        props.colorEyesClosed = cur.color_eyes_closed
        props.colorNotLooking = cur.color_not_looking
        props.colorSimilar = cur.color_similar
        props.gazeMaxYaw = cur.gaze_max_yaw
        props.gazeMaxPitch = cur.gaze_max_pitch
        props.gazeMaxPupilX = cur.gaze_max_pupil_x
        props.gazeMaxPupilY = cur.gaze_max_pupil_y
        props.gazeComboYaw = cur.gaze_combo_yaw
        props.gazeComboPupilX = cur.gaze_combo_pupil_x
        props.gazeSubjectOnly = cur.gaze_subject_only

        local bind = LrView.bind

        local colorItems = {
            { title = '🔴 紅色 (Red)',    value = 'red' },
            { title = '🟡 黃色 (Yellow)', value = 'yellow' },
            { title = '🟢 綠色 (Green)',  value = 'green' },
            { title = '🔵 藍色 (Blue)',   value = 'blue' },
            { title = '🟣 紫色 (Purple)', value = 'purple' },
            { title = '⚪ 不標顏色 (僅關鍵字/分組)', value = 'none' },
        }

        local contents = f:column {
            spacing = f:control_spacing(),
            bind_to_object = props,
            fill_horizontal = 1,

            f:group_box {
                title = '1. 全自動選片啟用項目與標籤顏色設定',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:control_spacing(),
                    f:push_button {
                        title = '☑ 全選全部項目',
                        action = function()
                            props.enableNoFace = true
                            props.enableEyesClosed = true
                            props.enableNotLooking = true
                            props.enableSimilar = true
                        end,
                    },
                    f:push_button {
                        title = '☐ 全部取消',
                        action = function()
                            props.enableNoFace = false
                            props.enableEyesClosed = false
                            props.enableNotLooking = false
                            props.enableSimilar = false
                        end,
                    },
                    f:push_button {
                        title = '↺ 還原預設顏色',
                        action = function()
                            props.colorNoFace = 'red'
                            props.colorEyesClosed = 'yellow'
                            props.colorNotLooking = 'blue'
                            props.colorSimilar = 'purple'
                        end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:checkbox {
                        title = '並沒有五官（無人臉）',
                        value = bind 'enableNoFace',
                        width = 270,
                    },
                    f:static_text { title = '標籤顏色：' },
                    f:popup_menu {
                        value = bind 'colorNoFace',
                        enabled = bind 'enableNoFace',
                        width = 195,
                        items = colorItems,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:checkbox {
                        title = '已合起雙眼（閉眼／眨眼）',
                        value = bind 'enableEyesClosed',
                        width = 270,
                    },
                    f:static_text { title = '標籤顏色：' },
                    f:popup_menu {
                        value = bind 'colorEyesClosed',
                        enabled = bind 'enableEyesClosed',
                        width = 195,
                        items = colorItems,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:checkbox {
                        title = '並沒有望向我（同時建立 Group 並沒有望向我）',
                        value = bind 'enableNotLooking',
                        width = 270,
                    },
                    f:static_text { title = '標籤顏色：' },
                    f:popup_menu {
                        value = bind 'colorNotLooking',
                        enabled = bind 'enableNotLooking',
                        width = 195,
                        items = colorItems,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:checkbox {
                        title = '圖片高度相似（同時建立 AI 相似分組）',
                        value = bind 'enableSimilar',
                        width = 270,
                    },
                    f:static_text { title = '標籤顏色：' },
                    f:popup_menu {
                        value = bind 'colorSimilar',
                        enabled = bind 'enableSimilar',
                        width = 195,
                        items = colorItems,
                    },
                },

                f:static_text {
                    title = '（同一張相符合多項條件時，標籤顏色按由上而下優先順序套用，所有關鍵字與分組均會保留）',
                    font = '<system/small>',
                },
            },

            f:group_box {
                title = '2. 閉眼／眨眼判定程度設定（預設 ≥60%）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '快速預設：', width = 95, alignment = 'right' },
                    f:push_button {
                        title = '嚴格・微瞇 (40%)',
                        enabled = bind 'enableEyesClosed',
                        action = function() props.eyeClosedPct = 40 end,
                    },
                    f:push_button {
                        title = '半閉即標 (50%)',
                        enabled = bind 'enableEyesClosed',
                        action = function() props.eyeClosedPct = 50 end,
                    },
                    f:push_button {
                        title = '預設眨眼 (60%)',
                        enabled = bind 'enableEyesClosed',
                        action = function() props.eyeClosedPct = 60 end,
                    },
                    f:push_button {
                        title = '僅全閉眼 (78%)',
                        enabled = bind 'enableEyesClosed',
                        action = function() props.eyeClosedPct = 78 end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '閉眼程度 ≥：', width = 95, alignment = 'right' },
                    f:slider {
                        value = bind 'eyeClosedPct',
                        enabled = bind 'enableEyesClosed',
                        min = 20,
                        max = 95,
                        integral = true,
                        width = 265,
                    },
                    f:static_text {
                        title = bind {
                            key = 'eyeClosedPct',
                            transform = function(v)
                                local p = math.floor((tonumber(v) or 60) + 0.5)
                                local ear = math.max(0.08, math.min(0.38, 0.40 - 0.30 * (p / 100.0)))
                                return string.format('%d%% (EAR<%.2f)', p, ear)
                            end,
                        },
                        width = 115,
                    },
                },
            },

            f:group_box {
                title = '3. 「並沒有望向我」視線與頭部姿態參數設定（符合任一條件即觸發）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '快速預設：', width = 95, alignment = 'right' },
                    f:push_button {
                        title = '嚴格正望鏡頭',
                        enabled = bind 'enableNotLooking',
                        action = function()
                            props.gazeMaxYaw = 35
                            props.gazeMaxPitch = 20
                            props.gazeMaxPupilX = 12.0
                            props.gazeMaxPupilY = 18.0
                            props.gazeComboYaw = 28
                            props.gazeComboPupilX = 10.0
                        end,
                    },
                    f:push_button {
                        title = '標準推薦 (預設)',
                        enabled = bind 'enableNotLooking',
                        action = function()
                            props.gazeMaxYaw = 60
                            props.gazeMaxPitch = 30
                            props.gazeMaxPupilX = 16.5
                            props.gazeMaxPupilY = 24.0
                            props.gazeComboYaw = 44
                            props.gazeComboPupilX = 13.5
                        end,
                    },
                    f:push_button {
                        title = '寬鬆 (容許微側臉)',
                        enabled = bind 'enableNotLooking',
                        action = function()
                            props.gazeMaxYaw = 72
                            props.gazeMaxPitch = 40
                            props.gazeMaxPupilX = 22.0
                            props.gazeMaxPupilY = 32.0
                            props.gazeComboYaw = 55
                            props.gazeComboPupilX = 18.0
                        end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '左右轉頭 Yaw ≥', width = 105, alignment = 'right' },
                    f:slider { value = bind 'gazeMaxYaw', enabled = bind 'enableNotLooking', min = 15, max = 85, integral = true, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeMaxYaw', transform = function(v) return string.format('%d°', math.floor((tonumber(v) or 60) + 0.5)) end },
                        width = 36,
                    },
                    f:static_text { title = '上下俯仰 Pitch ≥', width = 105, alignment = 'right' },
                    f:slider { value = bind 'gazeMaxPitch', enabled = bind 'enableNotLooking', min = 10, max = 60, integral = true, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeMaxPitch', transform = function(v) return string.format('%d°', math.floor((tonumber(v) or 30) + 0.5)) end },
                        width = 36,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '眼珠左右 X ≥', width = 105, alignment = 'right' },
                    f:slider { value = bind 'gazeMaxPupilX', enabled = bind 'enableNotLooking', min = 5.0, max = 35.0, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeMaxPupilX', transform = function(v) return string.format('%.1f%%', tonumber(v) or 16.5) end },
                        width = 44,
                    },
                    f:static_text { title = '眼珠上下 Y ≥', width = 97, alignment = 'right' },
                    f:slider { value = bind 'gazeMaxPupilY', enabled = bind 'enableNotLooking', min = 8.0, max = 45.0, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeMaxPupilY', transform = function(v) return string.format('%.1f%%', tonumber(v) or 24.0) end },
                        width = 44,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '複合轉頭 Yaw ≥', width = 105, alignment = 'right' },
                    f:slider { value = bind 'gazeComboYaw', enabled = bind 'enableNotLooking', min = 15, max = 75, integral = true, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeComboYaw', transform = function(v) return string.format('%d°', math.floor((tonumber(v) or 44) + 0.5)) end },
                        width = 36,
                    },
                    f:static_text { title = '且複合眼珠 X ≥', width = 105, alignment = 'right' },
                    f:slider { value = bind 'gazeComboPupilX', enabled = bind 'enableNotLooking', min = 5.0, max = 30.0, width = 115 },
                    f:static_text {
                        title = bind { key = 'gazeComboPupilX', transform = function(v) return string.format('%.1f%%', tonumber(v) or 13.5) end },
                        width = 44,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '', width = 95 },
                    f:checkbox {
                        title = '只判定畫面主要人物（忽略面積小於主體 35% 的背景路人）',
                        value = bind 'gazeSubjectOnly',
                        enabled = bind 'enableNotLooking',
                    },
                },
            },

            f:group_box {
                title = '4. 圖片相似度分組門檻設定（預設 0.90）',
                fill_horizontal = 1,
                spacing = f:control_spacing(),

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '快速預設：', width = 95, alignment = 'right' },
                    f:push_button {
                        title = '極嚴格 (0.95)',
                        enabled = bind 'enableSimilar',
                        action = function() props.threshold = 0.95 end,
                    },
                    f:push_button {
                        title = '預設推薦 (0.90)',
                        enabled = bind 'enableSimilar',
                        action = function() props.threshold = 0.90 end,
                    },
                    f:push_button {
                        title = '較寬鬆 (0.85)',
                        enabled = bind 'enableSimilar',
                        action = function() props.threshold = 0.85 end,
                    },
                    f:push_button {
                        title = '同場景 (0.80)',
                        enabled = bind 'enableSimilar',
                        action = function() props.threshold = 0.80 end,
                    },
                },

                f:row {
                    spacing = f:label_spacing(),
                    f:static_text { title = '相似度門檻：', width = 95, alignment = 'right' },
                    f:slider {
                        value = bind 'threshold',
                        enabled = bind 'enableSimilar',
                        min = 0.70,
                        max = 0.99,
                        width = 265,
                    },
                    f:static_text {
                        title = bind {
                            key = 'threshold',
                            transform = function(v) return string.format('%.2f', tonumber(v) or 0.90) end,
                        },
                        width = 60,
                    },
                },
            },
        }

        local res = LrDialogs.presentModalDialog({
            title = 'Antigravity AI 全自動選片設定（啟用項目 / 顏色 / 門檻）',
            contents = contents,
            actionVerb = '儲存設定',
            cancelVerb = '取消',
        })

        if res == 'ok' then
            local rc = saveTaggerSettings(props)
            if rc == 0 then
                local simVal = tonumber(props.threshold) or 0.90
                local eyePct = math.floor((tonumber(props.eyeClosedPct) or 60) + 0.5)
                notifyUnifiedPanel('reload_cfg', string.format('✅ 選片設定已儲存（相似 %.2f｜閉眼 ≥%d%%）', simVal, eyePct))
                LrDialogs.message(
                    '設定已儲存',
                    string.format('已更新全自動選片啟用項目、標籤顏色與門檻（相似 %.2f / 閉眼 ≥%d%%），無需重開 Lightroom 即時生效！', simVal, eyePct),
                    'info'
                )
            else
                LrDialogs.message('儲存失敗', '無法寫入 config.json，請確認已完成 ./download_models.sh 安裝。', 'critical')
            end
        else
            notifyUnifiedPanel(nil, '已關閉選片設定')
        end
    end)
end)
