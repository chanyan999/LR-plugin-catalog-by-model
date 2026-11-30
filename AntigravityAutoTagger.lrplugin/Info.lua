return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.autotagger',
    LrPluginName = 'Antigravity AI 標籤與相似分組 v2',
    LrLibraryMenuItems = {
        {
            title = 'AI 全自動分析標籤 + 相似分組 (不刪除照片)',
            file = 'AnalyzeAndTag.lua',
        },
        {
            title = '相似度 > 0.9 自動分組 (僅分組，極速模式)',
            file = 'GroupSimilarOnly.lua',
        },
    },
    VERSION = { major = 2, minor = 1, revision = 0, build = 1 },
}
