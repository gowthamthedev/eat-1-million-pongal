--!strict
-- Procedural surface decals (tools/make_surfaces.py -> art/surfaces/decals). Owner: Claude.
-- The PBR materials themselves are MaterialVariants in default.project.json (MaterialService):
-- RedOxide, LimePlaster, PeelingPaint, Teak, TeakPlanks, ClayTile, VillageGrass, PackedMud, Brass,
-- EmberLogs and EmberBed. They have to live there: game scripts can't create MaterialVariants.
-- IDS holds the uploaded decal image ids, keyed by file name without ".png". An empty id means
-- "not uploaded yet": SurfaceDetail skips that decal.

local Surfaces = {}

Surfaces.IDS = {
	peel_1 = "rbxassetid://133060737594533", peel_2 = "rbxassetid://106670277238976", peel_3 = "rbxassetid://111075275481489",
	grime = "rbxassetid://110247347451589", cracks = "rbxassetid://74629091789887", rainstreak = "rbxassetid://125916953786503",
	splat_1 = "rbxassetid://80474614851540", splat_2 = "rbxassetid://97175704419752",
	caustics = "rbxassetid://121543411728733",
	room_1 = "rbxassetid://126207944580442", room_2 = "rbxassetid://102432500709633", room_3 = "rbxassetid://133738160465991",
} :: { [string]: string }

function Surfaces.id(stem: string): string?
	local v = Surfaces.IDS[stem]
	if v and v ~= "" then
		return v
	end
	return nil
end

return Surfaces
