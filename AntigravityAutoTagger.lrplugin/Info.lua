return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.autotagger',
    LrPluginName = 'Antigravity AI 標籤與相似分組',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrLibraryMenuItems = {
        {
            title = 'AI 全自動分析標籤 + 相似分組 (不刪除照片)',
            file = 'AnalyzeAndTag.lua',
        },
        {
            title = '圖片相似度自動分組 (僅分組，極速模式)',
            file = 'GroupSimilarOnly.lua',
        },
        {
            title = '⚙️ 設定相似度門檻 (預設 0.9)...',
            file = 'ThresholdSettings.lua',
        },
    },
    VERSION = { major = 2, minor = 2, revision = 0, build = 1 },
}
