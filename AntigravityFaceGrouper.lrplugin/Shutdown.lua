local function closeFaceFloatingPanel()
    _G.AGY_FACE_PANEL_OPEN = false
    local f = io.open('/tmp/agy_face_panel_ctrl.txt', 'w')
    if f then
        f:write('quit\n')
        f:close()
    end
end

return {
    LrShutdownFunction = function(doneFunction, progressFunction)
        closeFaceFloatingPanel()
        if type(doneFunction) == 'function' then
            doneFunction()
        end
    end,
}
