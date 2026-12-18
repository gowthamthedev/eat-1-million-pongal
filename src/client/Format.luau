--!strict
-- Pure Luau formatting helpers (numbers with Indian/Western grouping, timers, upgrade stats).
-- Owner: agy. Pure Luau so CLI tests can verify it directly.

local Format = {}

-- Formats an integer with Western 3-digit grouping: 1000000 -> "1,000,000"
function Format.western(n: number): string
	local rounded = math.floor(math.abs(n) + 0.5)
	local s = tostring(rounded)
	local len = #s
	if len <= 3 then
		return if n < 0 then "-" .. s else s
	end

	local parts = {}
	local i = len
	while i > 0 do
		local startIdx = math.max(1, i - 2)
		table.insert(parts, 1, string.sub(s, startIdx, i))
		i = startIdx - 1
	end
	local formatted = table.concat(parts, ",")
	return if n < 0 then "-" .. formatted else formatted
end

-- Formats an integer with Indian 3-then-2 grouping: 1000000 -> "10,00,000", 10000000 -> "1,00,00,000"
function Format.indian(n: number): string
	local rounded = math.floor(math.abs(n) + 0.5)
	local s = tostring(rounded)
	local len = #s
	if len <= 3 then
		return if n < 0 then "-" .. s else s
	end

	local last3 = string.sub(s, len - 2, len)
	local rest = string.sub(s, 1, len - 3)
	local parts = {}
	local i = #rest
	while i > 0 do
		local startIdx = math.max(1, i - 1)
		table.insert(parts, 1, string.sub(rest, startIdx, i))
		i = startIdx - 1
	end
	local formatted = table.concat(parts, ",") .. "," .. last3
	return if n < 0 then "-" .. formatted else formatted
end

-- Chooses Indian grouping for Tamil/Tanglish and Western grouping for English.
function Format.number(n: number, lang: string?): string
	if lang == "ta" or lang == "tanglish" then
		return Format.indian(n)
	end
	return Format.western(n)
end

-- Compact number formatting for tight UI badges.
function Format.compact(n: number, lang: string?): string
	local sign = if n < 0 then "-" else ""
	local absN = math.abs(n)
	if absN < 1000 then
		return sign .. tostring(math.floor(absN + 0.5))
	end

	if lang == "ta" or lang == "tanglish" then
		if absN >= 10_000_000 then
			return string.format("%s%.1fCr", sign, absN / 10_000_000)
		elseif absN >= 100_000 then
			return string.format("%s%.1fL", sign, absN / 100_000)
		else
			local k = absN / 1000
			if math.abs(k - math.floor(k + 0.5)) < 0.05 then
				return string.format("%s%dK", sign, math.floor(k + 0.5))
			end
			return string.format("%s%.1fK", sign, k)
		end
	end

	if absN >= 1_000_000 then
		return string.format("%s%.1fM", sign, absN / 1_000_000)
	end
	local k = absN / 1000
	if math.abs(k - math.floor(k + 0.5)) < 0.05 then
		return string.format("%s%dK", sign, math.floor(k + 0.5))
	end
	return string.format("%s%.1fK", sign, k)
end

-- Formats elapsed seconds as MM:SS (or H:MM:SS when >= 1 hour).
function Format.time(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local hours = math.floor(s / 3600)
	local mins = math.floor((s % 3600) / 60)
	local secs = s % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, mins, secs)
	end
	return string.format("%02d:%02d", mins, secs)
end

-- Formats a single upgrade stat value nicely for upgrade cards.
function Format.statValue(upgradeId: string, value: number, lang: string?): string
	if string.sub(upgradeId, 1, 7) == "Unlock_" then
		return if value >= 1 then "✓" else "—"
	end
	if upgradeId == "CashBonus" then
		if math.abs(value - math.floor(value + 0.5)) < 0.001 then
			return string.format("%dx", math.floor(value + 0.5))
		end
		return string.format("%.3gx", value)
	end
	if string.sub(upgradeId, -6) == "_Speed" then
		return string.format("%.2fs", value)
	end
	if upgradeId == "Kadai_Width" then
		return string.format("%d°", math.floor(value + 0.5))
	end
	if math.abs(value - math.floor(value + 0.5)) < 0.001 then
		return Format.number(value, lang)
	end
	return string.format("%.1f", value)
end

return Format
