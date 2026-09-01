--!strict
--[[
	Bootstrap (Server)
	------------------
	Entry point that starts the Knit framework on the server and registers every
	service in the Services folder. Uses Knit.AddServices (Knit's canonical
	registration path) instead of manually requiring each service by itself.

	DIAGNOSTIC FLOW (so a crashing service is identifiable in the Output window):
		1. Print "[Bootstrap.Server] Starting..." — confirms the script runs at all.
		2. PRE-FLIGHT: individually pcall-require each service module to see which
		   ones crash at require-time. Each result is printed. This is diagnostics
		   ONLY, NOT the actual registration. (A successful require also runs
		   Knit.CreateService and is cached by Roblox, so it is effectively safe.)
		3. REGISTRATION: call Knit.AddServices(script.Parent.Services) wrapped in
		   pcall. THIS is how Knit actually registers/collects the services.
		4. If AddServices throws, fall back to a per-module require sweep to name
		   the exact service module that caused the failure.
		5. Knit.Start() as before.

	WHY: the previous approach (require each module individually in a pcall and
	stop there) caused ALL services to fail because it bypassed Knit.AddServices'
	own wiring. We go back to AddServices (which worked) but keep per-service
	diagnostics so a crasher is easy to spot.
]]
print("[Bootstrap.Server] Starting...")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local servicesFolder = script.Parent.Services

-- Collect the ModuleScript children up front so the pre-flight sweep and the
-- AddServices fallback agree on the exact same set/order.
local modules = {}
local totalModules = 0
for _, child in servicesFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		totalModules += 1
		table.insert(modules, child)
	end
end
print(`[Bootstrap.Server] Found {totalModules} service module(s) to load`)

-- ============================================================================
-- STEP 1 — PRE-FLIGHT DIAGNOSTICS
-- Individually require each service so we can see exactly which ones crash on
-- their own. A failing require is NOT cached by Roblox, so these requires do not
-- interfere with the real registration pass below.
-- ============================================================================
local preflightOkCount = 0
local preflightFailed = {}
for _, module in modules do
	local ok, err = pcall(require, module)
	if ok then
		preflightOkCount += 1
		print(`[Bootstrap.Server] [pre-flight] {module.Name} -> OK`)
	else
		table.insert(preflightFailed, module.Name)
		warn(`[Bootstrap.Server] [pre-flight] {module.Name} -> CRASHED: {tostring(err)}`)
	end
end
print(
	`[Bootstrap.Server] [pre-flight] passed {preflightOkCount}/{totalModules}, failed {#preflightFailed}`
)
if #preflightFailed > 0 then
	warn(`[Bootstrap.Server] [pre-flight] crashing service(s): {table.concat(preflightFailed, ", ")}`)
end

-- ============================================================================
-- STEP 2 — REAL REGISTRATION VIA Knit.AddServices (pcall-wrapped)
-- This is how Knit actually registers the services. pcall catches a synchronous
-- require-time crash inside AddServices; a Promise is not expected here since
-- AddServices is synchronous (it returns a table of services).
-- ============================================================================
local ok, addResult = pcall(function()
	return Knit.AddServices(servicesFolder)
end)

if not ok then
	-- AddServices threw. A failed require is not cached by Roblox, so we can
	-- re-require each module individually to find exactly which one throws.
	warn(`[Bootstrap.Server] Knit.AddServices FAILED: {tostring(addResult)}`)
	local culprit = "<unknown>"
	for _, module in modules do
		local mok, merr = pcall(require, module)
		if not mok then
			culprit = module.Name
			warn(`[Bootstrap.Server] AddServices fail -> culprit service: {module.Name} :: {tostring(merr)}`)
			break
		end
	end
	warn(`[Bootstrap.Server] AddServices blocked by service: {culprit}`)
else
	local serviceCount = 0
	if typeof(addResult) == "table" then
		serviceCount = #addResult
	end
	print(`[Bootstrap.Server] Knit.AddServices OK -> {serviceCount} service(s) registered`)
end

-- ============================================================================
-- STEP 3 — START KNIT
-- ============================================================================
Knit.Start():andThen(function()
	print(`[Bootstrap.Server] Knit started -> {preflightOkCount} service(s) loaded OK`)
end):catch(function(err)
	warn(`[Bootstrap.Server] Knit.Start REJECTED: {tostring(err)}`)
end)

return nil
