local function closeUnifiedPanel()
    _G.AGY_UNIFIED_OPEN = false
    local f = io.open('/tmp/agy_unified_panel_ctrl.txt', 'w')
    if f then f:write('quit\n'); f:close() end
end

return {
    LrShutdownFunction = function(doneFunction, progressFunction)
        closeUnifiedPanel()
        if type(doneFunction) == 'function' then doneFunction() end
    end,
}
