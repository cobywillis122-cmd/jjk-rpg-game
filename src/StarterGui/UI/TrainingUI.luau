--!strict
--[[
    TrainingUI.luau (client ModuleScript)
    -------------------------------------
    Daily training station panel (GDD §2.2, §3.2, MVP #3). Shows the bounded
    daily session count, per-session rewards (stat + technique points) and the
    Cursed Technique mastery track. Socializes the time-respecting loop.

    Wired to TrainingService (GetSessionsRemaining / CompleteTrainingSession /
    TrainingUpdated) so the numbers are live. Soft-fails if the service isn't up.
]]

local Theme = require(script.Parent.Theme)
local Training = require(game:GetService("ReplicatedStorage").Shared.Config.Training)
local Techniques = require(game:GetService("ReplicatedStorage").Shared.Config.Techniques)

local P = Theme.Palette
local F = Theme.Fonts

local TrainingUI = {}

local function reqService(name: string)
    local ok, Knit = pcall(require, game:GetService("ReplicatedStorage").Packages.Knit)
    if not ok then
        return nil
    end
    local ok2, svc = pcall(Knit.GetService, Knit, name)
    if not ok2 then
        return nil
    end
    return svc
end

--- Build a small reward card.
local function rewardCard(parent: Instance, label: string, points: number, color: Color3, hint: string)
    local card = Theme.frame("Reward_" .. label, {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        AutomaticSize = Enum.AutomaticSize.X,
        ZIndex = 3,
    }, parent)
    Theme.corner(0.06, card)
    Theme.stroke(P.Stroke, 1, 0.3, card)

    local padF = Theme.frame("Pad", { Size = UDim2.new(0, 10, 1, 0), BackgroundTransparency = 1 }, card)
    local inner = Theme.frame("Inner", {
        Size = UDim2.new(0, 64, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, card)
    Theme.list("Vertical", 1, inner)

    Theme.label("Value", "+" .. tostring(points), {
        Size = UDim2.new(1, 0, 0, 22),
        Font = F.Black,
        TextSize = 20,
        TextColor3 = color,
        BackgroundTransparency = 1,
    }, inner)
    Theme.label("Label", label, {
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.Bold,
        TextSize = 11,
        TextColor3 = P.OnSurface,
        BackgroundTransparency = 1,
    }, inner)
    Theme.label("Hint", hint, {
        Size = UDim2.new(1, 0, 0, 12),
        Font = F.Medium,
        TextSize = 9,
        TextColor3 = P.OnSurfaceMuted,
        BackgroundTransparency = 1,
    }, inner)
    return card
end

function TrainingUI.Build(playerGui: Player): { any }
    local ui = Theme.new("ScreenGui", "TrainingUI", {
        ResetOnSpawn = false,
        IgnoreGuiInset = false,
        DisplayOrder = 60,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ui.Parent = playerGui
    ui.Enabled = false

    -- Modal backdrop (tap-anywhere to close).
    local backdrop = Theme.button("Backdrop", "", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Background,
        BackgroundTransparency = 0.55,
        Text = "",
        ZIndex = 1,
    }, ui)

    -- Panel.
    local panel = Theme.frame("Panel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.9, 0, 0.82, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, ui)
    Theme.corner(0.03, panel)
    Theme.stroke(P.Imperial, 1, 0.1, panel)
    Theme.gradient(P.Panel, P.Background2, 100, nil, panel)

    local header = Theme.frame("Header", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = P.PanelLight,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, panel)
    Theme.corner(0.03, header)
    Theme.stroke(P.Stroke, 1, 0.2, header)

    Theme.label("HeaderTitle", "TRAINING STATION", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 14, 0.5, 0),
        Size = UDim2.new(0.6, 0, 0, 20),
        Font = F.Black,
        TextSize = 17,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, header)

    local closeBtn = Theme.button("CloseButton", "✕", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.new(0, 34, 0, 30),
        BackgroundColor3 = P.Background2,
        TextColor3 = P.OnSurface,
        TextSize = 15,
    }, header)
    Theme.corner(0.5, closeBtn)
    closeBtn.MouseButton1Click:Connect(function()
        ui.Enabled = false
    end)

    local body = Theme.frame("Body", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 46),
        Size = UDim2.new(1, 0, 1, -46),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, panel)

    -- Sessions remaining.
    local sessionsRow = Theme.frame("SessionsRow", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 12),
        Size = UDim2.new(0.94, 0, 0, 40),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, body)
    Theme.corner(0.08, sessionsRow)
    Theme.stroke(P.DeepBlue, 1, 0.4, sessionsRow)

    local sessionsLabel = Theme.label("SessionsLabel", "DAILY SESSIONS", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 12, 0.5, 0),
        Size = UDim2.new(0.5, 0, 0, 16),
        Font = F.Bold,
        TextSize = 12,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, sessionsRow)

    local sessionsValue = Theme.label("SessionsValue", "- / " .. tostring(Training.MaxSessionsPerDay), {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.new(0.4, 0, 0, 20),
        Font = F.Black,
        TextSize = 18,
        TextColor3 = P.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
    }, sessionsRow)

    -- Reward cards.
    local rewards = Theme.frame("Rewards", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 60),
        Size = UDim2.new(0.94, 0, 0, 84),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, body)
    Theme.label("RewardsHint", "Rewards per completed session", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.DimText,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, rewards)
    local rList = Theme.list("Horizontal", 12, rewards)
    local statCard = rewardCard(rewards, "Stat Point", Training.StatPointsPerSession, P.Accent, "Any core stat")
    statCard.LayoutOrder = 1
    statCard.Position = UDim2.new(0, 0, 0, 18)
    statCard.Size = UDim2.new(0.46, 0, 0, 60)
    local techCard = rewardCard(rewards, "Technique Pts", Training.TechniquePointsPerSession, P.VioletLight, "Mastery track")
    techCard.LayoutOrder = 2
    techCard.Position = UDim2.new(0.54, 0, 0, 18)
    techCard.Size = UDim2.new(0.46, 0, 0, 60)

    -- Technique mastery progress.
    local mastery = Theme.frame("Mastery", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 156),
        Size = UDim2.new(0.94, 0, 0, 92),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, body)

    Theme.label("MasteryTitle", "TECHNIQUE MASTERY — CURSED FIST", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 16),
        Font = F.Bold,
        TextSize = 12,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, mastery)

    local tech = Techniques.CATALOG["Curse_Fist"]
    local curve = tech and tech.MasteryCurve or { 0, 100, 250, 500 }
    -- Placeholder mastery level (real value pushed in from CursedTechniqueService later).
    local masteryEl = Theme.frame("MasteryBar", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 20),
        Size = UDim2.new(1, 0, 0, 12),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, mastery)
    Theme.corner(0.5, masteryEl)
    Theme.stroke(P.Stroke, 1, 0.3, masteryEl)
    local masteryFill = Theme.frame("MasteryFill", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(0.32, 0, 1, 0),
        BackgroundColor3 = P.Violet,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, masteryEl)
    Theme.corner(0.5, masteryFill)
    Theme.gradient(P.Violet, P.VioletDark, 90, nil, masteryFill)

    local stageNames = { "Acquire", "Unlock Moveset", "Master", "Awaken" }
    local stageLbl = Theme.label("StageLabel", "Stage: " .. stageNames[1], {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 36),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, mastery)

    -- Train button + fair note.
    Theme.label("FairNote", "Bounded daily cap • resets daily • no grind walls", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.62, 0),
        Size = UDim2.new(0.94, 0, 0, 14),
        Font = F.Medium,
        TextSize = 11,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, body)

    local trainBtn = Theme.button("TrainButton", "◆  TRAIN", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -14),
        Size = UDim2.new(0.7, 0, 0, 50),
        BackgroundColor3 = P.VioletDark,
        TextColor3 = P.White,
        TextSize = 16,
        Font = F.Black,
    }, body)
    Theme.corner(0.5, trainBtn)
    Theme.stroke(P.Violet, 2, 0, trainBtn)
    Theme.gradient(P.VioletDark, P.Imperial, 90, nil, trainBtn)

    -- Handles for UIRoot wiring.
    local State = {
        ui = ui,
        sessionsValue = sessionsValue,
        trainButton = trainBtn,
    }

    -- Refresh sessions remaining from the service (soft-fail).
    local function refresh()
        local svc = reqService("TrainingService")
        if not svc then
            sessionsValue.Text = "- / " .. tostring(Training.MaxSessionsPerDay)
            trainBtn.Text = "◆ TRAIN (offline)"
            return
        end
        local ok, result = pcall(function()
            return svc:GetSessionsRemaining():andThen(function(n)
                sessionsValue.Text = tostring(n) .. " / " .. tostring(Training.MaxSessionsPerDay)
            end)
        end)
        if not ok then
            sessionsValue.Text = "0 / " .. tostring(Training.MaxSessionsPerDay)
        end
    end
    State.Refresh = refresh

    trainBtn.MouseButton1Click:Connect(function()
        local svc = reqService("TrainingService")
        if not svc then
            return
        end
        trainBtn.Text = "TRAINING…"
        trainBtn.BackgroundColor3 = P.Background2
        pcall(function()
            svc:CompleteTrainingSession():andThen(function(res)
                if res and res.success then
                    trainBtn.Text = "◆ TRAIN"
                    trainBtn.BackgroundColor3 = P.VioletDark
                    refresh()
                else
                    trainBtn.Text = "CAP REACHED"
                    task.delay(1.2, function()
                        trainBtn.Text = "◆ TRAIN"
                        trainBtn.BackgroundColor3 = P.VioletDark
                    end)
                end
            end):catch(function()
                trainBtn.Text = "FAILED"
                trainBtn.BackgroundColor3 = P.Danger
                task.delay(1.2, function()
                    trainBtn.Text = "◆ TRAIN"
                    trainBtn.BackgroundColor3 = P.VioletDark
                end)
            end)
        end)
    end)

    -- Close on backdrop tap.
    backdrop.MouseButton1Click:Connect(function()
        ui.Enabled = false
    end)

    return State
end

return TrainingUI
