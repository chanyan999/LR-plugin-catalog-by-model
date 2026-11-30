return {
    LrSdkVersion = 6.0,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.skinretouch',
    LrPluginName = 'Antigravity AI 皮膚瑕疵修復',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrLibraryMenuItems = {
        {
            title = 'Apple AI 皮膚去瑕 [自然輕度] (無損套用至原 RAW)',
            file = 'RetouchLight.lua',
        },
        {
            title = 'Apple AI 皮膚去瑕 [標準中度] (無損套用至原 RAW)',
            file = 'RetouchMedium.lua',
        },
        {
            title = 'Apple AI 皮膚去瑕 [強力修膚] (無損套用至原 RAW)',
            file = 'RetouchStrong.lua',
        },
        {
            title = 'Apple AI 清除自動修膚 (僅移除 AI 修復點與遮罩)',
            file = 'RetouchClear.lua',
        },
        {
            title = '⚙️ 選擇與設定 AI 修膚模型...',
            file = 'ModelSettings.lua',
        },
    },
    VERSION = { major = 1, minor = 4, revision = 0, build = 1 },
}
