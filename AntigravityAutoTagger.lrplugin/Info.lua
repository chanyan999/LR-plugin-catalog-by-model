return {
    LrSdkVersion = 14.3,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.autotagger',
    LrPluginName = 'Antigravity AI 標籤與相似分組',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrExportMenuItems = {
        {
            title = 'AI 全自動選片分析與分組 (依勾選項目，不刪除照片)',
            file = 'AnalyzeAndTag.lua',
        },
        {
            title = '圖片相似度自動分組 (僅分組，極速模式)',
            file = 'GroupSimilarOnly.lua',
        },
        {
            title = '🪟 開啟 Antigravity AI 浮動工具列 (選片分頁)...',
            file = 'TaggerPanel.lua',
        },
        {
            title = '⚙️ 設定選片啟用項目、標籤顏色與門檻...',
            file = 'ThresholdSettings.lua',
        },
    },
    LrLibraryMenuItems = {
        {
            title = 'AI 全自動選片分析與分組 (依勾選項目，不刪除照片)',
            file = 'AnalyzeAndTag.lua',
        },
        {
            title = '圖片相似度自動分組 (僅分組，極速模式)',
            file = 'GroupSimilarOnly.lua',
        },
        {
            title = '🪟 開啟 Antigravity AI 浮動工具列 (選片分頁)...',
            file = 'TaggerPanel.lua',
        },
        {
            title = '⚙️ 設定選片啟用項目、標籤顏色與門檻...',
            file = 'ThresholdSettings.lua',
        },
    },
    VERSION = { major = 2, minor = 3, revision = 0, build = 1 },
}
