local function closeFloatingPanel()
    _G.AGY_SKIN_PANEL_OPEN = false
    local f = io.open('/tmp/agy_skin_panel_ctrl.txt', 'w')
    if f then
        f:write('quit\n')
        f:close()
    end
end

return {
    LrShutdownFunction = function(doneFunction, progressFunction)
        closeFloatingPanel()
        if type(doneFunction) == 'function' then
            doneFunction()
        end
    end,
}
