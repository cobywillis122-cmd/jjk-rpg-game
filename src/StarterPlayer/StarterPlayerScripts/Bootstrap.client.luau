--!strict
--[[
    Bootstrap (Client)
    ------------------
    Entry point that starts Knit on the client and registers every controller in
    the Controllers folder.

    DEBUG LOGGING: every step prints so a playtest can confirm the chain:
        1. bootstrap runs
        2. controller folder contents
        3. AddControllers success/failure
        4. Knit.Start resolve/reject
    If you see step 1 but never step 4, Knit client startup is hanging/rejected.
    If you never see step 1, this LocalScript isn't running at all (check that
    StarterPlayerScripts are being copied into the player).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

print("[Bootstrap.Client] === CLIENT BOOTSTRAP RUNNING ===")

-- List what is actually in the Controllers folder so we can see exactly what
-- Knit is going to register.
local controllersFolder = script.Parent.Controllers
local moduleNames = {}
for _, child in controllersFolder:GetChildren() do
    if child:IsA("ModuleScript") then
        table.insert(moduleNames, child.Name)
    else
        warn(`[Bootstrap.Client] non-module child in Controllers: {child.ClassName} {child.Name}`)
    end
end
print(`[Bootstrap.Client] Controllers folder contents: {table.concat(moduleNames, ", ")}`)

-- Register all controllers. Requiring every ModuleScript in the folder happens
-- here — if any controller's top-level code throws, this pcall catches it.
local ok, controllers = pcall(Knit.AddControllers, controllersFolder)
if not ok then
    warn(`[Bootstrap.Client] AddControllers FAILED: {tostring(controllers)}`)
    return nil
end
print(`[Bootstrap.Client] AddControllers OK -> {#controllers} controller module(s) required`)

-- Start Knit. Guarded with andThen/catch so a rejected start is visible.
Knit.Start():andThen(function()
    print(`[Bootstrap.Client] Knit.Start RESOLVED -> {#controllers} controller(s) started`)
end):catch(function(err)
    warn(`[Bootstrap.Client] Knit.Start REJECTED: {tostring(err)}`)
end)

-- LocalScript: also surface any fatal uncaught script error from Knit's
-- internal promise chain via LogService so the Output window catches it.
local LogService = game:GetService("LogService")
LogService.MessageOut:Connect(function(message: string, _type: Enum.MessageType)
    if message:find("[Bootstrap.Client]") or message:find("CombatController") then
        print("[Bootstrap.Client] Output echo:", message)
    end
end)

return nil