--!strict
-- Pure Luau graphics tier selection & auto-quality policy.
-- Owner: agy. Tested via luau CLI without Roblox globals.

local QualityPolicy = {}

export type TierName = "Low" | "Medium" | "High" | "Ultra"

QualityPolicy.AUTO_SAMPLE_SECONDS = 10
QualityPolicy.MIN_ACCEPTABLE_FPS = 40
QualityPolicy.STEP_UP_FPS = 58

local ORDER: { TierName } = { "Low", "Medium", "High", "Ultra" }

function QualityPolicy.isValidTier(tier: string?): boolean
	if not tier then
		return false
	end
	for _, name in ORDER do
		if name == tier then
			return true
		end
	end
	return false
end

function QualityPolicy.clampTier(tier: string?): TierName
	if tier == "Low" or tier == "Medium" or tier == "High" or tier == "Ultra" then
		return tier
	end
	return "Medium"
end

function QualityPolicy.tierIndex(tier: string): number
	for i, name in ORDER do
		if name == tier then
			return i
		end
	end
	return 2
end

function QualityPolicy.stepDown(tier: string): (TierName, boolean)
	local idx = QualityPolicy.tierIndex(tier)
	if idx <= 1 then
		return "Low", false
	end
	return ORDER[idx - 1], true
end

function QualityPolicy.stepUp(tier: string): (TierName, boolean)
	local idx = QualityPolicy.tierIndex(tier)
	if idx >= #ORDER then
		return "Ultra", false
	end
	return ORDER[idx + 1], true
end

-- Maps Roblox UserGameSettings.SavedQualityLevel.Value (0 = Automatic, 1..10 = manual levels)
function QualityPolicy.tierFromSavedQuality(savedLevel: number): TierName
	if savedLevel <= 0 then
		return "Medium" -- Automatic starts balanced and adapts after 10s
	elseif savedLevel <= 3 then
		return "Low"
	elseif savedLevel <= 6 then
		return "Medium"
	elseif savedLevel <= 8 then
		return "High"
	else
		return "Ultra"
	end
end

-- Evaluates FPS after AUTO_SAMPLE_SECONDS and decides if Auto mode should adjust tier.
-- Returns (newTier, changed).
function QualityPolicy.evaluateAutoTier(currentTier: string, avgFps: number, elapsedSeconds: number, allowStepUp: boolean?): (TierName, boolean)
	local clamped = QualityPolicy.clampTier(currentTier)
	if elapsedSeconds < QualityPolicy.AUTO_SAMPLE_SECONDS then
		return clamped, false
	end
	if avgFps < QualityPolicy.MIN_ACCEPTABLE_FPS then
		return QualityPolicy.stepDown(clamped)
	end
	if allowStepUp and avgFps >= QualityPolicy.STEP_UP_FPS and clamped == "Low" then
		return QualityPolicy.stepUp(clamped)
	end
	return clamped, false
end

return QualityPolicy
