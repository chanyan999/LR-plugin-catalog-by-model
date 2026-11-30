return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.facegrouper',
    LrPluginName = 'Antigravity AI 人物自動分組 (A/B/C)',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrLibraryMenuItems = {
        {
            title = 'AI 人物辨識自動分組 (A / B / A,B / A,B,C，不刪除照片)',
            file = 'GroupFaces.lua',
        },
        {
            title = '⚙️ 選擇與設定 AI 人物辨識模型...',
            file = 'ModelSettings.lua',
        },
    },
    VERSION = { major = 1, minor = 2, revision = 0, build = 1 },
}
