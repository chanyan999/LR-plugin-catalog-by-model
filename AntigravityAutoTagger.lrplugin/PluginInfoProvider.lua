local LrView = import 'LrView'
local LrPathUtils = import 'LrPathUtils'

return {
    sectionsForTopOfDialog = function(f, propertyTable)
        return {
            {
                title = '圖片相似度分組門檻設定',
                f:row {
                    spacing = f:control_spacing(),
                    f:static_text {
                        title = '可自由調整圖片相似度分群門檻（預設 0.90，範圍 0.70–0.99），儲存後立即生效。',
                        fill_horizontal = 1,
                    },
                    f:push_button {
                        title = '設定相似度門檻...',
                        action = function()
                            dofile(LrPathUtils.child(_PLUGIN.path, 'ThresholdSettings.lua'))
                        end,
                    },
                },
            },
        }
    end,
}
