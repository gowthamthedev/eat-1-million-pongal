local Grid = require("../src/shared/Grid")
local grid = Grid.new(9, 9, 9)
for idx = 0, 9 ^ 3 - 1 do
	grid:setIdx(idx, 1 + idx % 4)
end
grid:set(4, 3, 4, Grid.SOLID)
grid:set(4, 5, 4, Grid.EMPTY)

local function checkQuery(run, ox, oy, oz, predicate)
	local expected = {}
	local distances = {}
	for idx = 0, 9 ^ 3 - 1 do
		local x, y, z = grid:coords(idx)
		local dx, dy, dz = x + 0.5 - ox, y + 0.5 - oy, z + 0.5 - oz
		local d2 = dx * dx + dy * dy + dz * dz
		if Grid.isEatable(grid:getIdx(idx)) and predicate(dx, dy, dz, d2) then
			table.insert(expected, idx)
			distances[idx] = d2
		end
	end
	table.sort(expected, function(a, b)
		return distances[a] < distances[b] or (distances[a] == distances[b] and a < b)
	end)
	assert(#expected > 3)
	for _, cap in {0, 1, 3, 1000} do
		local result = run(cap)
		assert(#result == math.min(cap, #expected), "Wrong shape membership or cap")
		for i, idx in result do
			assert(idx == expected[i], "Wrong shape order or membership at index " .. i)
		end
	end
end

checkQuery(function(cap)
	return grid:cellsInSphere(4.5, 4.5, 4.5, 2, cap)
end, 4.5, 4.5, 4.5, function(_, _, _, d2)
	return d2 <= 4
end)

checkQuery(function(cap)
	return grid:cellsInCone(4.5, 4.5, 4.5, 2, 0, 0, 3, 45, cap)
end, 4.5, 4.5, 4.5, function(dx, dy, dz)
	return dx >= 0 and dx <= 3 and dy * dy + dz * dz <= dx * dx
end)

local diagonal = math.sqrt(0.5)
checkQuery(function(cap)
	return grid:cellsInCone(1.25, 2.75, 2, diagonal, diagonal, 0, 4, 30, cap)
end, 1.25, 2.75, 2, function(dx, dy, _, d2)
	local axial = (dx + dy) * diagonal
	return axial >= 0 and axial <= 4 and axial >= math.sqrt(d2) * math.cos(math.rad(30))
end)

checkQuery(function(cap)
	return grid:cellsInCylinderDown(4.5, 5.5, 4.5, 1.5, 3, cap)
end, 4.5, 5.5, 4.5, function(dx, dy, dz)
	return dy <= 0 and dy >= -3 and dx * dx + dz * dz <= 2.25
end)

local small = Grid.new(3, 3, 3)
small:set(1, 1, 1, 3)
small:set(2, 1, 1, Grid.SOLID)
local function ray(ox, oy, oz, dx, dy, dz, distance, ex, ey, ez, et)
	local x, y, z, t = small:raycast(ox, oy, oz, dx, dy, dz, distance)
	assert(x == ex and y == ey and z == ez and t == et, "Unexpected ray result")
end
ray(0.5, 1.5, 1.5, 1, 0, 0, 0.49)
ray(0.5, 1.5, 1.5, 1, 0, 0, 0.5, 1, 1, 1, 3)
ray(1.5, 1.5, 1.5, 0, 0, -1, 0, 1, 1, 1, 3)
ray(2.9, 1.5, 1.5, -1, 0, 0, 2, 2, 1, 1, Grid.SOLID)
ray(-1, 1.5, 1.5, 1, 0, 0, 5, -1, 1, 1, Grid.SOLID)
small.openNegX = true
ray(-1, 1.5, 1.5, 1, 0, 0, 5, 1, 1, 1, 3)
ray(0.5, 1.5, 1.5, -1, 0, 0, 5)
ray(0.5, 2.5, 0.5, 0, 1, 0, 1, 0, 3, 0, Grid.SOLID)
ray(0.5, 0.5, 1.5, diagonal, diagonal, 0, 1, 1, 1, 1, 3)
ray(0.5, 0.5, 0.5, 0, 0, 0, 2)

local x, y, z, t, distance = small:raycast(1.5, 4, 1.5, 0, -1, 0, 2, true)
assert(x == 1 and y == 1 and z == 1 and t == 3 and distance == 2)
assert(small:raycast(1.5, 4, 1.5, 0, -1, 0, 1.99, true) == nil)
assert(small:raycast(1.5, 4, 1.5, 0, 1, 0, 10, true) == nil)
small:set(0, 2, 1, 2)
x, y, z, t, distance = small:raycast(-1, 4, 1.5, diagonal, -diagonal, 0, 3, true)
assert(x == 0 and y == 2 and z == 1 and t == 2 and math.abs(distance - 1 / diagonal) < 1e-9)
local _, _, _, side = small:raycast(3.5, 1.5, 1.5, -1, 0, 0, 3, true)
local _, _, _, bottom = small:raycast(1.5, -0.5, 1.5, 0, 1, 0, 3, true)
assert(side == Grid.SOLID and bottom == Grid.SOLID)

local coneGrid = Grid.new(12, 5, 5)
coneGrid:set(5, 2, 3, 1)
coneGrid:set(7, 2, 3, 1)
assert(coneGrid:raycast(0.5, 2.5, 2.5, 1, 0, 0, 5) == nil)
local coneHits = coneGrid:cellsInCone(0.5, 2.5, 2.5, 1, 0, 0, 5, 30, 10)
assert(#coneHits == 1 and coneHits[1] == coneGrid:index(5, 2, 3))
print("grid_geometry passed")
