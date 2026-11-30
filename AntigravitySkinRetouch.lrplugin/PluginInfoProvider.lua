local LrView = import 'LrView'
local LrPathUtils = import 'LrPathUtils'

return {
    sectionsForTopOfDialog = function(f, propertyTable)
        return {
            {
                title = 'AI 修膚模型選擇 (config.json)',
                f:row {
                    spacing = f:control_spacing(),
                    f:static_text {
                        title = '可隨時切換 ONNX 語義分割模型 (SegFormer + FaceParsing) 或 Apple Vision，亦可瀏覽選擇自訂 .onnx 檔案。',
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
