local LrPathUtils = import 'LrPathUtils'
local Runner = dofile(LrPathUtils.child(_PLUGIN.path, 'Runner.lua'))
Runner.run('group_only')
