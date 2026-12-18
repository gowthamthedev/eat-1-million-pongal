--!strict
-- CLI unit tests for src/client/QualityPolicy.luau. Run with: luau tests/client_quality.luau

local Config = require("../src/shared/Config")
local QualityPolicy = require("../src/client/QualityPolicy")

local function expectEq(actual: any, expected: any, msg: string)
	assert(actual == expected, string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual)))
end

-- 1. SavedQualityLevel mapping
expectEq(QualityPolicy.tierFromSavedQuality(0), "Medium", "Auto -> Medium")
expectEq(QualityPolicy.tierFromSavedQuality(1), "Low", "Lvl 1 -> Low")
expectEq(QualityPolicy.tierFromSavedQuality(3), "Low", "Lvl 3 -> Low")
expectEq(QualityPolicy.tierFromSavedQuality(5), "Medium", "Lvl 5 -> Medium")
expectEq(QualityPolicy.tierFromSavedQuality(8), "High", "Lvl 8 -> High")
expectEq(QualityPolicy.tierFromSavedQuality(10), "Ultra", "Lvl 10 -> Ultra")

-- 2. All mapped tiers exist in Config.GRAPHICS
for lvl = 0, 10 do
	local t = QualityPolicy.tierFromSavedQuality(lvl)
	assert((Config.GRAPHICS :: any)[t] ~= nil, "Missing tier in Config.GRAPHICS: " .. t)
end

-- 3. Auto evaluation does nothing before 10 seconds
do
	local t, changed = QualityPolicy.evaluateAutoTier("High", 22, 5.0, true)
	expectEq(t, "High", "Before 10s no change")
	expectEq(changed, false, "Before 10s changed=false")
end

-- 4. Auto evaluation steps down when FPS < 40 at >= 10s
do
	local t, changed = QualityPolicy.evaluateAutoTier("Ultra", 31, 10.1, true)
	expectEq(t, "High", "Ultra steps down to High")
	expectEq(changed, true, "Ultra -> High changed=true")

	local t2, changed2 = QualityPolicy.evaluateAutoTier("Low", 24, 10.1, true)
	expectEq(t2, "Low", "Low stays Low")
	expectEq(changed2, false, "Low -> Low changed=false")
end

-- 5. Auto evaluation stays steady at healthy FPS, or steps up from Low at >= 58 FPS
do
	local t, changed = QualityPolicy.evaluateAutoTier("Medium", 52, 10.5, true)
	expectEq(t, "Medium", "Healthy Medium stays Medium")
	expectEq(changed, false, "Healthy Medium changed=false")

	local t2, changed2 = QualityPolicy.evaluateAutoTier("Low", 60, 10.5, true)
	expectEq(t2, "Medium", "Low at 60fps steps up to Medium")
	expectEq(changed2, true, "Low -> Medium changed=true")
end

print("client_quality.luau: ALL PASSED")
