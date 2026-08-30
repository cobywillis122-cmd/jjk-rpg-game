--!strict
--[[
	Bootstrap (Server)
	------------------
	Entry point that starts the Knit framework on the server and registers every
	service in the Services folder.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Register all services (Knit requires each ModuleScript in the folder).
local success, services = pcall(Knit.AddServices, script.Parent.Services)
if not success then
	error(`[Bootstrap.Server] Failed to register services: {services}`)
end

-- Start the framework. Runs server-only (this is under ServerScriptService).
Knit.Start():andThen(function()
	print("[CursedDomain][Server] Knit started ->", #services, "services loaded")
end):catch(function(err)
	warn("[CursedDomain][Server] Knit failed to start:", err)
end)

return nil
