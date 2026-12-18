--!strict
-- CLI unit tests for src/client/Format.luau. Run with: luau tests/client_format.luau

local Format = require("../src/client/Format")

local function expectEq(actual: any, expected: any, msg: string)
	assert(actual == expected, string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual)))
end

-- Western grouping
expectEq(Format.western(0), "0", "western 0")
expectEq(Format.western(999), "999", "western 999")
expectEq(Format.western(1000), "1,000", "western 1000")
expectEq(Format.western(1000000), "1,000,000", "western 1M")
expectEq(Format.western(10000000), "10,000,000", "western 10M")
expectEq(Format.western(-1000000), "-1,000,000", "western -1M")

-- Indian grouping (lakhs & crores)
expectEq(Format.indian(0), "0", "indian 0")
expectEq(Format.indian(999), "999", "indian 999")
expectEq(Format.indian(1000), "1,000", "indian 1000")
expectEq(Format.indian(10000), "10,000", "indian 10000")
expectEq(Format.indian(100000), "1,00,000", "indian 1 lakh")
expectEq(Format.indian(1000000), "10,00,000", "indian 10 lakh")
expectEq(Format.indian(10000000), "1,00,00,000", "indian 1 crore")
expectEq(Format.indian(-1000000), "-10,00,000", "indian -10 lakh")

-- Language-aware number formatting
expectEq(Format.number(1000000, "en"), "1,000,000", "en uses western")
expectEq(Format.number(1000000, "ta"), "10,00,000", "ta uses indian")
expectEq(Format.number(1000000, "tanglish"), "10,00,000", "tanglish uses indian")

-- Compact formatting
expectEq(Format.compact(500, "en"), "500", "compact 500")
expectEq(Format.compact(1500, "en"), "1.5K", "compact 1.5K")
expectEq(Format.compact(1500000, "en"), "1.5M", "compact 1.5M")
expectEq(Format.compact(150000, "ta"), "1.5L", "compact 1.5L")
expectEq(Format.compact(10000000, "tanglish"), "1.0Cr", "compact 1Cr")

-- Time formatting
expectEq(Format.time(0), "00:00", "time 0")
expectEq(Format.time(-5), "00:00", "time negative clamped")
expectEq(Format.time(65), "01:05", "time 65s")
expectEq(Format.time(3599), "59:59", "time 59:59")
expectEq(Format.time(3665), "1:01:05", "time 1h 1m 5s")

-- Stat value formatting
expectEq(Format.statValue("CashBonus", 1, "en"), "1x", "CashBonus 1x")
expectEq(Format.statValue("CashBonus", 1.25, "en"), "1.25x", "CashBonus 1.25x")
expectEq(Format.statValue("CashBonus", 1.5, "en"), "1.5x", "CashBonus 1.5x")
expectEq(Format.statValue("Spoon_Speed", 0.35, "en"), "0.35s", "Spoon_Speed")
expectEq(Format.statValue("Kadai_Width", 35, "en"), "35°", "Kadai_Width")
expectEq(Format.statValue("Unlock_Spoon", 1, "en"), "✓", "Unlock_Spoon unlocked")
expectEq(Format.statValue("Unlock_Spoon", 0, "en"), "—", "Unlock_Spoon locked")
expectEq(Format.statValue("Vayiru", 12000, "ta"), "12,000", "Vayiru ta")
expectEq(Format.statValue("Vayiru", 100000, "ta"), "1,00,000", "Vayiru ta 1L")

print("client_format.luau: ALL PASSED")
