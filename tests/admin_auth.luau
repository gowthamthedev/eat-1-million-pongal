--!strict
-- CLI unit tests for src/shared/AdminAuth.luau and Config.ADMINS.
-- Run with: luau tests/admin_auth.luau

local AdminAuth = require("../src/shared/AdminAuth")
local Config = require("../src/shared/Config")
local Strings = require("../src/shared/Strings")

local function expectEq(actual: any, expected: any, msg: string)
	assert(actual == expected, string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual)))
end

-- 1. Studio authorization
expectEq(AdminAuth.isAuthorized(Config.ADMINS, {
	userId = -1,
	isStudio = true,
	creatorType = "User",
	creatorId = 12345,
}), true, "Studio test player allowed by default")

expectEq(AdminAuth.isAuthorized({ allowInStudio = false, userIds = { 99 } }, {
	userId = 1,
	isStudio = true,
	creatorType = "User",
	creatorId = 12345,
}), false, "Studio disabled respects allowlist")

-- 2. Live server Creator / UserId / Group checks
expectEq(AdminAuth.isAuthorized(Config.ADMINS, {
	userId = 12345,
	isStudio = false,
	creatorType = "User",
	creatorId = 12345,
}), true, "Place owner allowed")

expectEq(AdminAuth.isAuthorized(Config.ADMINS, {
	userId = 99999,
	isStudio = false,
	creatorType = "User",
	creatorId = 12345,
}), false, "Random player denied")

expectEq(AdminAuth.isAuthorized({ userIds = { 777, 888 } }, {
	userId = 888,
	isStudio = false,
	creatorType = "User",
	creatorId = 12345,
}), true, "Explicit UserId allowlist allowed")

expectEq(AdminAuth.isAuthorized({ groupId = 500, minGroupRank = 200 }, {
	userId = 555,
	isStudio = false,
	creatorType = "Group",
	creatorId = 500,
	groupRank = 200,
}), true, "Group rank >= minGroupRank allowed")

expectEq(AdminAuth.isAuthorized({ groupId = 500, minGroupRank = 200 }, {
	userId = 555,
	isStudio = false,
	creatorType = "Group",
	creatorId = 500,
	groupRank = 150,
}), false, "Group rank < minGroupRank denied")

expectEq(AdminAuth.isAuthorized(Config.ADMINS, {
	userId = 0,
	isStudio = false,
	creatorType = "User",
	creatorId = 0,
}), false, "Invalid userId <= 0 denied")

-- 3. Number & integer sanitization (NaN, inf, bounds)
local nan = 0 / 0
local inf = math.huge
expectEq(AdminAuth.sanitizeNumber(nan, 0, 100, -1), -1, "NaN rejected")
expectEq(AdminAuth.sanitizeNumber(inf, 0, 100, -1), -1, "Inf rejected")
expectEq(AdminAuth.sanitizeNumber(-inf, 0, 100, -1), -1, "-Inf rejected")
expectEq(AdminAuth.sanitizeNumber("not a number", 0, 100, 42), 42, "Non-numeric falls back")
expectEq(AdminAuth.sanitizeNumber("500", 0, 100, 0), 100, "Clamps to max")
expectEq(AdminAuth.sanitizeNumber("-25", 0, 100, 0), 0, "Clamps to min")
expectEq(AdminAuth.sanitizeInt("12.6", 0, 100, 0), 13, "Rounds integer")

-- 4. Text sanitization
expectEq(AdminAuth.sanitizeText("  Hello\nWorld\t!  ", 50), "Hello World !", "Strips control chars & trims")
expectEq(AdminAuth.sanitizeText("abcdef", 4), "abcd", "Truncates to maxLen")
expectEq(AdminAuth.sanitizeText(12345, 10), "", "Non-string returns empty")

-- 5. Strings.AdminBroadcast works in all languages
for _, lang in Strings.LANGUAGES do
	local msg = Strings.get("AdminBroadcast", lang, { msg = "Test 100%" })
	assert(string.find(msg, "Test 100%", 1, true) ~= nil, "AdminBroadcast missing message in " .. lang)
end

print("admin_auth.luau: ALL PASSED")
