--!strict
-- Animates the caustic light on the well and cattle-trough water (Dec 29). Owner: Claude.
-- SurfaceDetail puts two Textures tagged "Caustics" on each water surface; scrolling them in
-- different directions makes the bright net shimmer like light through moving water.
-- It only moves four textures per frame, so it runs on every graphics tier.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Caustics = {}

local enabled = true

function Caustics.setEnabled(on: boolean)
	enabled = on
end

function Caustics.start()
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		if not enabled then
			return
		end
		t += dt
		for _, tex in CollectionService:GetTagged("Caustics") do
			if tex:IsA("Texture") then
				local speed = (tex:GetAttribute("CausticSpeed") :: number?) or 0.3
				tex.OffsetStudsU = t * speed
				tex.OffsetStudsV = t * speed * 0.6 + math.sin(t * 0.7 + speed * 10) * 0.25
			end
		end
	end)
end

return Caustics
