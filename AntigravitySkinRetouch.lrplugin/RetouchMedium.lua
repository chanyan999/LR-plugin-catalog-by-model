local LrPathUtils = import 'LrPathUtils'
local Runner = dofile(LrPathUtils.child(_PLUGIN.path, 'RetouchRunner.lua'))
Runner.run('medium')
