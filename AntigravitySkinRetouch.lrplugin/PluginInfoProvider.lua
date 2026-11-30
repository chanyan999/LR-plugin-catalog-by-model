local LrView = import 'LrView'
local LrPathUtils = import 'LrPathUtils'

return {
    sectionsForTopOfDialog = function(f, propertyTable)
        return {
            {
                title = 'AI 修膚模型與強度設定 (config.json)',
                f:row {
                    spacing = f:control_spacing(),
                    f:static_text {
                        title = '可切換 ONNX / Apple Vision 模型，並調整修膚強度至 Lightroom 極限（總量 200%、紋理/清晰度/銳利度 -100、雜訊 +100）。',
                        fill_horizontal = 1,
                    },
                    f:push_button {
                        title = '選擇模型與修膚強度...',
                        action = function()
                            dofile(LrPathUtils.child(_PLUGIN.path, 'ModelSettings.lua'))
                        end,
                    },
                },
            },
        }
    end,
}
