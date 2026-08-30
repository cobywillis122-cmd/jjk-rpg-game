--!strict
--[[
	Bootstrap (Client)
	------------------
	Entry point that starts Knit on the client and registers every controller in
	the Controllers folder.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Register all controllers.
local success, controllers = pcall(Knit.AddControllers, script.Parent.Controllers)
if not success then
	error(`[Bootstrap.Client] Failed to register controllers: {controllers}`)
end

Knit.Start():andThen(function()
	print("[CursedDomain][Client] Knit started ->", #controllers, "controllers loaded")
end):catch(function(err)
	warn("[CursedDomain][Client] Knit failed to start:", err)
end)

return nil
