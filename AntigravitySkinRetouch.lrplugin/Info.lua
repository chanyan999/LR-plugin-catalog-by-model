return {
    LrSdkVersion = 14.3,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.skinretouch',
    LrPluginName = 'Antigravity AI 皮膚瑕疵修復',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrShutdownPlugin = 'Shutdown.lua',
    LrShutdownApp = 'Shutdown.lua',
    LrExportMenuItems = {
        {
            title = 'AI 皮膚去瑕 (無損套用至原 RAW)',
            file = 'RetouchApply.lua',
        },
        {
            title = 'AI 清除自動修膚 (僅移除 AI 修復點與遮罩)',
            file = 'RetouchClear.lua',
        },
        {
            title = '🪟 開啟 Antigravity AI 浮動工具列 (修膚分頁)...',
            file = 'RetouchPanel.lua',
        },
        {
            title = '⚙️ 選擇與設定 AI 修膚模型與強度...',
            file = 'ModelSettings.lua',
        },
    },
    LrLibraryMenuItems = {
        {
            title = 'AI 皮膚去瑕 (無損套用至原 RAW)',
            file = 'RetouchApply.lua',
        },
        {
            title = 'AI 清除自動修膚 (僅移除 AI 修復點與遮罩)',
            file = 'RetouchClear.lua',
        },
        {
            title = '🪟 開啟 Antigravity AI 浮動工具列 (修膚分頁)...',
            file = 'RetouchPanel.lua',
        },
        {
            title = '⚙️ 選擇與設定 AI 修膚模型與強度...',
            file = 'ModelSettings.lua',
        },
    },
    VERSION = { major = 1, minor = 7, revision = 0, build = 1 },
}
