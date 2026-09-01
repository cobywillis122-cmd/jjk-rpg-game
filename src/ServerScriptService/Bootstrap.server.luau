--!strict
--[[
	Bootstrap (Server)
	------------------
	Entry point that starts the Knit framework on the server and registers every
	service in the Services folder.

	Each service module is required individually inside its own pcall so one
	crashing module (e.g. a DataStore call at require-time) cannot silently kill
	the whole bootstrap. Failures are logged and the remaining services still
	start.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Require each service module on its own, catching failures one at a time.
-- (Knit registers a service through Knit.CreateService when its module is
-- required, so a successful require == a registered service.)
local servicesFolder = script.Parent.Services
local loadedCount = 0
local failedCount = 0

for _, module in servicesFolder:GetChildren() do
	if not module:IsA("ModuleScript") then
		continue
	end

	local ok, err = pcall(require, module)
	if ok then
		loadedCount += 1
		print(`[Bootstrap] Loaded {module.Name}`)
	else
		failedCount += 1
		warn(`[Bootstrap] FAILED to load {module.Name}: {tostring(err)}`)
	end
end

print(`[Bootstrap] Loaded {loadedCount} services ({failedCount} failed)`)

-- Start the framework. Runs server-only (this is under ServerScriptService).
Knit.Start():andThen(function()
	print("[CursedDomain][Server] Knit started ->", loadedCount, "services loaded")
end):catch(function(err)
	warn("[CursedDomain][Server] Knit failed to start:", err)
end)

return nil