--!strict
-- Client entry point for Eat 1 Million Pongal.
-- Boots PileRenderer, FxController, InputController, and Hud, and drives the per-frame loop.
-- Owner: agy.

local RunService = game:GetService("RunService")

local PileRenderer = require(script:WaitForChild("PileRenderer"))
local FxController = require(script:WaitForChild("FxController"))
local InputController = require(script:WaitForChild("InputController"))
local Hud = require(script:WaitForChild("Hud"))
local AdminPanel = require(script:WaitForChild("AdminPanel"))
local MouseLock = require(script:WaitForChild("MouseLock"))
local ToolVisuals = require(script:WaitForChild("ToolVisuals"))
local Caustics = require(script:WaitForChild("Caustics"))
local Sfx = require(script:WaitForChild("Sfx"))
local ShopUI = require(script:WaitForChild("ShopUI"))
local Guide = require(script:WaitForChild("Guide"))

FxController.setLastToolGetter(function()
	return InputController.getLastFiredTool()
end)

FxController.setOnTierChanged(function(tier: string)
	PileRenderer.setQualityTier(tier)
	Hud.onTierChanged()
end)

FxController.init("en")
local _, initialTier = FxController.getQualityState()
PileRenderer.init(initialTier)
InputController.init()
Sfx.init()
Hud.init()
-- Robux shop and first-time guide live in the HUD's ScreenGui (Claude, Dec 29).
ShopUI.init(Hud.getLanguage)
Hud.setShop({ toggle = ShopUI.toggle, close = ShopUI.close, isOpen = ShopUI.isOpen })
Hud.onLanguageChanged(ShopUI.refresh)
Guide.init(Hud.getScreenGui(), Hud.getLanguage, Hud.getUpgradesButton(), Hud.isModalOpen)
Hud.onLanguageChanged(Guide.refreshLanguage)
AdminPanel.init()
MouseLock.init(function()
	return Hud.isModalOpen() or AdminPanel.isOpen()
end)
InputController.setMouseLockedGetter(MouseLock.isLocked)
-- Tool models and swing animations (Claude, Dec 8).
ToolVisuals.init()
Caustics.start()
FxController.setImpactDelayGetter(ToolVisuals.impactDelay)
InputController.addToolFiredListener(function(toolId: string, targetPos: Vector3, cooldown: number)
	ToolVisuals.playLocal(toolId, targetPos, cooldown)
	if toolId == "Cooker" then
		ToolVisuals.onLocalCooker()
	end
end)

local stepConn: RBXScriptConnection
stepConn = RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.1)
	local camera = workspace.CurrentCamera
	if camera then
		PileRenderer.step(clampedDt, camera.CFrame.Position)
	end
	InputController.step()
	FxController.step(dt)
	Hud.step()
	AdminPanel.step()
end)

script.Destroying:Connect(function()
	if stepConn then
		stepConn:Disconnect()
	end
	AdminPanel.destroy()
	Guide.destroy()
	Sfx.destroy()
	Hud.destroy()
	MouseLock.destroy()
	ToolVisuals.destroy()
	InputController.destroy()
	FxController.destroy()
	PileRenderer.destroy()
end)
