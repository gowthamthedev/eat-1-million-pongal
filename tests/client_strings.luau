--!strict
-- CLI unit tests for src/shared/Strings.luau. Run with: luau tests/client_strings.luau

local Strings = require("../src/shared/Strings")
local Config = require("../src/shared/Config")

local function expectEq(actual: any, expected: any, msg: string)
	assert(actual == expected, string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual)))
end

-- 1. Every entry must have non-empty en, ta, tanglish
for key, entry in Strings.DATA do
	assert(type(entry.en) == "string" and #entry.en > 0, "Missing en for " .. key)
	assert(type(entry.ta) == "string" and #entry.ta > 0, "Missing ta for " .. key)
	assert(type(entry.tanglish) == "string" and #entry.tanglish > 0, "Missing tanglish for " .. key)
end

-- 2. Every upgrade and tool in Config has localized entries
for _, upgId in Config.UPGRADE_ORDER do
	assert(Strings.DATA["Upg_" .. upgId .. "_Name"], "Missing name key for upgrade " .. upgId)
	assert(Strings.DATA["Upg_" .. upgId .. "_Desc"], "Missing desc key for upgrade " .. upgId)
end

for _, toolId in Config.TOOL_ORDER do
	assert(Strings.DATA["Tool_" .. toolId], "Missing tool key for " .. toolId)
end

-- 3. Every Announce key from Net.EVENTS exists
local announceKeys = {
	"FloorUncovered",
	"VayiruFull",
	"NeiFever",
	"Deposit",
	"UpgradeBought",
	"UpgradeFailed",
	"VaultReady",
	"PongaloPongal",
}
for _, key in announceKeys do
	assert(Strings.DATA[key], "Missing Announce key: " .. key)
end

-- 4. Interpolation works across languages and tolerates '%' in replacement strings
local s1 = Strings.get("FloorUncovered", "en", { floor = 2 })
expectEq(s1, "FLOOR CLEARED! Floor 2 is open: take the lift down!", "FloorUncovered en")

local s2 = Strings.get("PongaloPongal", "ta", { name = "100%Ravi" })
assert(string.find(s2, "100%%Ravi", 1, true) == nil and string.find(s2, "100%Ravi", 1, true) ~= nil, "Percent arg unescaped cleanly")
assert(string.find(s2, "பொங்கலோ பொங்கல்", 1, true) ~= nil, "Tamil text preserved")

local s3 = Strings.get("Deposit", "tanglish", { sugar = "480", rupees = "1,500" })
expectEq(s3, "Doctor Mama: \"Aiyo, 480-ah?!\" +₹1,500", "Deposit tanglish")

-- Upgrade failure reason keys exist and interpolate cleanly in all languages
for _, reasonCode in { "Maxed", "Locked", "InsufficientRupees" } do
	local reasonKey = "Reason_" .. reasonCode
	assert(Strings.DATA[reasonKey], "Missing reason key: " .. reasonKey)
	for _, lang in Strings.LANGUAGES do
		local reasonText = Strings.get(reasonKey, lang)
		assert(reasonText ~= reasonKey and #reasonText > 0, "Empty reason text for " .. reasonKey .. " in " .. lang)
		local banner = Strings.get("UpgradeFailed", lang, { id = "Spoon", reason = reasonText })
		assert(string.find(banner, reasonCode, 1, true) == nil, "Raw code leaked in " .. lang .. ": " .. banner)
	end
end

-- 5. Fallback behavior
expectEq(Strings.get("NonExistentKey", "ta"), "NonExistentKey", "Unknown key returns key")
expectEq(Strings.get("Hud_Max", "unknown_lang"), "MAX", "Unknown lang falls back to en")

-- 6. Language cycling
expectEq(Strings.nextLanguage("en"), "ta", "en -> ta")
expectEq(Strings.nextLanguage("ta"), "tanglish", "ta -> tanglish")
expectEq(Strings.nextLanguage("tanglish"), "en", "tanglish -> en")
expectEq(Strings.nextLanguage(nil), "en", "nil -> en")

print("client_strings.luau: ALL PASSED")
