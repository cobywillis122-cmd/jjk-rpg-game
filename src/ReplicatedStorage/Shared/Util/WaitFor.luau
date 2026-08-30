--!strict
--[[
	WaitFor - safe, throw-away WaitForChild helpers shared by services.
]]

local Util = {}

-- Waits for a named child under the given parent.
function Util.WaitFor(parent: Instance, name: string, timeout: number?): Instance
	local child = parent:WaitForChild(name, timeout)
	assert(child ~= nil, `[Util.WaitFor] Timed out waiting for '{name}' under '{parent:GetFullName()}'`)
	return child
end

-- Waits for a descendant under parent by name, walking from the top.
function Util.WaitForDescendant(parent: Instance, name: string, timeout: number?): Instance
	local child = parent:WaitForChild(name, timeout)
	if child then
		return child
	end
	local found = parent:FindFirstChild(name, true)
	assert(found ~= nil, `[Util.WaitForDescendant] Timed out waiting for '{name}' under '{parent:GetFullName()}'`)
	return found
end

return Util
