--!strict
-- Robux shop, badges and leaderboard catalog. Owner: Claude. Pure Luau (CLI tests can load it).
--
-- IDs are 0 until the place is published and the passes / products / badges are made in the
-- Creator Dashboard. Paste each real id here. Anything with id 0 is shown as "coming soon" in a
-- live game; in a Studio playtest the server grants it for free so it can be tested.

local Shop = {}

-- Game passes: bought once, kept forever.
Shop.PASSES = {
	DoubleRupees = { id = 0, price = 99 }, -- every doctor visit pays twice the rupees
	AutoSell = { id = 0, price = 149 }, -- a full belly sells itself, no walk to the clinic
	VIP = { id = 0, price = 199 }, -- belly holds 50% more, gold name tag
}
Shop.PASS_ORDER = { "DoubleRupees", "AutoSell", "VIP" }

-- Developer products: bought any number of times. They last for the current run only (the pile
-- and every run upgrade reset when the vault opens), so the shop says so.
Shop.PRODUCTS = {
	SpoonNow = { id = 0, price = 25 }, -- unlocks the Spoon right away
	KadaiNow = { id = 0, price = 75 }, -- unlocks Spoon and Kadai right away
	CookerBlast = { id = 0, price = 15 }, -- +5 pressure cooker blasts
	StarterPack = { id = 0, price = 49 }, -- +1,500 rupees and +3 cooker blasts
}
Shop.PRODUCT_ORDER = { "StarterPack", "SpoonNow", "KadaiNow", "CookerBlast" }

Shop.COOKER_BLAST_CHARGES = 5
Shop.STARTER_RUPEES = 1500
Shop.STARTER_CHARGES = 3
Shop.VIP_BELLY_MULT = 1.5
Shop.DOUBLE_RUPEES_MULT = 2

-- Badges (BadgeService). Make each badge in the Creator Dashboard and paste its id.
Shop.BADGES = {
	Welcome = 0, -- joined the game
	FirstSale = 0, -- sold pongal to the doctor
	Floor2 = 0, -- the team opened the second floor
	Floor3 = 0, -- the team opened the ground floor
	Pongalo = 0, -- was there when the vault opened (helped eat 1 million)
	SpeedRun = 0, -- a run finished in under SPEED_RUN_SECONDS
	Lakh = 0, -- ate 1,00,000 pongal across all runs
}
Shop.SPEED_RUN_SECONDS = 20 * 60
Shop.LAKH = 100_000

-- All-time pongal eaten, one integer per player (key "u<UserId>"). Register this store in the
-- Creator Hub (Leaderboards) to show Friends / Global tabs in the player list.
Shop.LEADERBOARD_STORE = "PongalEatenAllTime_v1"
Shop.LEADERBOARD_SIZE = 10

function Shop.find(key: string): ({ id: number, price: number }?, string?)
	local pass = Shop.PASSES[key]
	if pass then
		return pass, "pass"
	end
	local product = Shop.PRODUCTS[key]
	if product then
		return product, "product"
	end
	return nil, nil
end

function Shop.keyForProductId(id: number): string?
	for key, product in Shop.PRODUCTS do
		if product.id ~= 0 and product.id == id then
			return key
		end
	end
	return nil
end

function Shop.keyForPassId(id: number): string?
	for key, pass in Shop.PASSES do
		if pass.id ~= 0 and pass.id == id then
			return key
		end
	end
	return nil
end

return Shop
