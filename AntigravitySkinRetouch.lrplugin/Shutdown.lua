local function closeUnifiedPanel()
    _G.AGY_UNIFIED_OPEN = false
    _G.AGY_SKIN_PANEL_OPEN = false
    for _, ctrl in ipairs({ '/tmp/agy_unified_panel_ctrl.txt', '/tmp/agy_skin_panel_ctrl.txt' }) do
        local f = io.open(ctrl, 'w')
        if f then f:write('quit\n'); f:close() end
    end
end

return {
    LrShutdownFunction = function(doneFunction, progressFunction)
        closeUnifiedPanel()
        if type(doneFunction) == 'function' then doneFunction() end
    end,
}
