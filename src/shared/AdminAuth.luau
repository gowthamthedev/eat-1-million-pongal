--!strict
-- Pure Luau authorization & input sanitization helpers for the Admin Panel.
-- Tested via CLI (`luau tests/admin_auth.luau`) without Roblox globals.

local AdminAuth = {}

export type AdminConfig = {
	allowInStudio: boolean?,
	userIds: { number }?,
	groupId: number?,
	minGroupRank: number?,
}

export type PlayerContext = {
	userId: number,
	isStudio: boolean,
	creatorType: string?, -- "User" | "Group"
	creatorId: number?,
	groupRank: number?,
}

function AdminAuth.isAuthorized(cfg: AdminConfig?, ctx: PlayerContext): boolean
	if ctx.isStudio and (not cfg or cfg.allowInStudio ~= false) then
		return true
	end
	if ctx.userId <= 0 then
		return false
	end
	if ctx.creatorType == "User" and ctx.creatorId ~= nil and ctx.creatorId > 0 and ctx.userId == ctx.creatorId then
		return true
	end
	if cfg and cfg.userIds then
		for _, allowedId in cfg.userIds do
			if allowedId == ctx.userId then
				return true
			end
		end
	end
	if cfg and (cfg.groupId or 0) > 0 then
		local minRank = cfg.minGroupRank or 255
		if (ctx.groupRank or 0) >= minRank then
			return true
		end
	elseif ctx.creatorType == "Group" and (ctx.groupRank or 0) >= 255 then
		return true
	end
	return false
end

function AdminAuth.sanitizeNumber(raw: any, minVal: number, maxVal: number, defaultVal: number?): number?
	local n = tonumber(raw)
	if n == nil or n ~= n or n <= -math.huge or n >= math.huge then
		return defaultVal
	end
	if n < minVal then
		return minVal
	elseif n > maxVal then
		return maxVal
	end
	return n
end

function AdminAuth.sanitizeInt(raw: any, minVal: number, maxVal: number, defaultVal: number?): number?
	local n = AdminAuth.sanitizeNumber(raw, minVal, maxVal, defaultVal)
	if n == nil then
		return nil
	end
	return math.floor(n + 0.5)
end

function AdminAuth.sanitizeText(raw: any, maxLen: number): string
	if type(raw) ~= "string" then
		return ""
	end
	-- Strip control chars except normal spaces and collapse outer whitespace
	local cleaned = string.gsub(raw, "[%c]", " ")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$") or ""
	if #cleaned > maxLen then
		cleaned = string.sub(cleaned, 1, maxLen)
	end
	return cleaned
end

return AdminAuth
