local LrPathUtils = import 'LrPathUtils'
local LrDialogs = import 'LrDialogs'

local function readHint(name, fallback)
    local ok, val = pcall(dofile, LrPathUtils.child(_PLUGIN.path, name))
    if ok and type(val) == 'string' and val ~= '' then return val end
    return fallback
end

local root = readHint('engine_root.lua', LrPathUtils.parent(_PLUGIN.path))
local lang = readHint('engine_lang.lua', 'zh-TW')
local ok, bridge = pcall(dofile, root .. '/engine/unified_panel_bridge.lua')
if ok and type(bridge) == 'table' and type(bridge.launch) == 'function' then
    bridge.launch(root, lang, 2) -- Tab 2: Auto Tagger & Similarity
else
    LrDialogs.message('無法啟動浮動工具列', tostring(bridge), 'critical')
end
