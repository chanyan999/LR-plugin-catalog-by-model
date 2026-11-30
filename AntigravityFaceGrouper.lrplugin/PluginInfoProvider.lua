local LrView = import 'LrView'
local LrPathUtils = import 'LrPathUtils'

return {
    sectionsForTopOfDialog = function(f, propertyTable)
        return {
            {
                title = 'AI 人物辨識模型選擇 (config.json)',
                f:row {
                    spacing = f:control_spacing(),
                    f:static_text {
                        title = '可隨時切換 InsightFace ArcFace (glintr100 65M / w600k_r50 44M)、Apple Vision 或自訂 .onnx 識別模型。',
                        fill_horizontal = 1,
                    },
                    f:push_button {
                        title = '選擇與設定 AI 模型...',
                        action = function()
                            dofile(LrPathUtils.child(_PLUGIN.path, 'ModelSettings.lua'))
                        end,
                    },
                },
            },
        }
    end,
}
