--!strict
--[[
	CameraController (Client)
	-------------------------
	Owns combat-feel camera effects: kicks, shake, and hit-stop (brief
	time-freeze on heavy hits / Black Flash) — GDD §4.3, §8.5.

	Gameplay wiring (gameplay scripter):
	 - Subscribes to CombatService.CombatEvent: heavy hits and every Black Flash
	   trigger a camera kick + shake; Black Flash triggers an extra-hard hit-stop
	   freeze-frame.
	 - Shake uses exponential decay so it feels weighty, not jittery.
	 - HitStop freezes the camera CFrame for a few frames (a visual time-freeze
	   that sells impact without touching the environment). Public API: Shake,
	   HitStop so VFX/UI can also drive it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local Controller = Knit.CreateController({
	Name = "CameraController",
})

local SETTINGS = {
	ShakeMagnitude = 1.0,
	ShakeTime = 0.15,
	HitStopTime = 0.08,
	BlackFlashHitStop = 0.3,
	BlackFlashShake = 3.0,
	BlackFlashShakeTime = 0.45,
}

local shake = { Active = false, UntilTime = 0, Amplitude = 0, StartTime = 0 }
local hitStop = { Active = false, UntilTime = 0, FrozenCF = nil }

function Controller:KnitInit()
	local CombatService = Knit.GetService("CombatService")
	CombatService.CombatEvent:Connect(function(result: any)
		if result.BlackFlash then
			self:HitStop(SETTINGS.BlackFlashHitStop)
			self:Shake(SETTINGS.BlackFlashShake, SETTINGS.BlackFlashShakeTime)
		elseif result.HitLanded and (result.MoveId == "Heavy" or result.MoveId == "Skill1") then
			-- Heavy / big techniques sell weight with a brief freeze + kick.
			self:HitStop(SETTINGS.HitStopTime)
			self:Shake(SETTINGS.ShakeMagnitude, SETTINGS.ShakeTime)
		end
	end)
end

function Controller:KnitStart()
	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local now = os.clock()

		-- Hit-stop: freeze the camera (visual time-freeze on impact).
		if hitStop.Active then
			if now >= hitStop.UntilTime then
				hitStop.Active = false
			elseif hitStop.FrozenCF then
				cam.CFrame = hitStop.FrozenCF
				return
			end
		end

		-- Shake: exponential decay on a random offset.
		if shake.Active then
			if now > shake.UntilTime then
				shake.Active = false
			else
				local t = 1 - (now - shake.StartTime) / (shake.UntilTime - shake.StartTime)
				local decay = t * t -- ease out
				local mag = shake.Amplitude * decay
				cam.CFrame *= CFrame.new(
					(math.random() - 0.5) * mag,
					(math.random() - 0.5) * mag,
					(math.random() - 0.5) * mag
				)
			end
		end
	end)
end

function Controller:Shake(amplitude: number?, duration: number?)
	shake.Active = true
	shake.Amplitude = amplitude or SETTINGS.ShakeMagnitude
	shake.StartTime = os.clock()
	shake.UntilTime = shake.StartTime + (duration or SETTINGS.ShakeTime)
end

function Controller:HitStop(duration: number?)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	hitStop.FrozenCF = cam.CFrame
	hitStop.Active = true
	hitStop.UntilTime = os.clock() + (duration or SETTINGS.HitStopTime)
end

return Controller
