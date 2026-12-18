local Grid = require("../src/shared/Grid")
local Config = require("../src/shared/Config")

local grid = Grid.new(4, 3, 2)
assert(grid.sx == 4 and grid.sy == 3 and grid.sz == 2 and buffer.len(grid.buf) == 24)
for z = 0, 1 do
	for y = 0, 2 do
		for x = 0, 3 do
			local i = x + 4 * (y + 3 * z)
			assert(grid:inBounds(x, y, z) and grid:index(x, y, z) == i)
			local ix, iy, iz = grid:coords(i)
			assert(ix == x and iy == y and iz == z)
			assert(grid:getIdx(i) == Grid.EMPTY)
			grid:set(x, y, z, i + 1)
			assert(grid:getIdx(i) == i + 1)
			grid:setIdx(i, 4)
			assert(grid:get(x, y, z) == 4)
		end
	end
end

local outside = {{-1, 0, 0}, {4, 0, 0}, {0, -1, 0}, {0, 3, 0}, {0, 0, -1}, {0, 0, 2}, {0.5, 0, 0}}
for _, point in outside do
	local x, y, z = table.unpack(point)
	assert(not grid:inBounds(x, y, z))
	assert(grid:get(x, y, z) == Grid.SOLID)
	grid:set(x, y, z, 7)
end
for i = 0, 23 do
	assert(grid:getIdx(i) == 4)
end
assert(not grid:isExposed(0, 1, 0))
grid.openNegX = true
assert(grid:get(-1, 1, 0) == Grid.EMPTY and grid:get(-1, -1, 5) == Grid.EMPTY)
assert(grid:get(4, 1, 0) == Grid.SOLID and grid:isExposed(0, 1, 0))
assert(not grid:isExposed(1, 1, 0))
grid:set(2, 1, 0, Grid.EMPTY)
assert(grid:isExposed(1, 1, 0) and not grid:isExposed(2, 1, 0))
grid:set(1, 1, 0, Grid.SOLID)
assert(not grid:isExposed(1, 1, 0) and not grid:isExposed(-1, 1, 0))
for t = 0, 255 do
	assert(Grid.isEatable(t) == (t >= 1 and t <= 4))
end

local wx, wy, wz = Grid.cellCenter(Config, 12, 30, 8)
local cx, cy, cz = Grid.worldToCell(Config, wx, wy, wz)
assert(cx == 12.5 and cy == 30.5 and cz == 8.5)
local translated = {CELL = 4, ORIGIN = {x = -6, y = 7, z = 10}}
wx, wy, wz = Grid.cellCenter(translated, 1, 2, 3)
assert(wx == 0 and wy == 17 and wz == 24)

local runGrid = Grid.new(48, 48, 48)
local scratch = buffer.create(48 ^ 3 * 3)
local emptyBytes = runGrid:encodeRLE(scratch)
local bytes = emptyBytes
assert(buffer.len(bytes) == 6 and buffer.readu16(bytes, 0) == 65535)
assert(buffer.tostring(Grid.decodeRLE(48, 48, 48, bytes).buf) == buffer.tostring(runGrid.buf))
for i = 0, 48 ^ 3 - 1 do
	if i % 13 == 0 then
		runGrid:setIdx(i, 255)
	elseif i % 101 == 0 then
		runGrid:setIdx(i, 4)
	end
end
bytes = runGrid:encodeRLE(scratch)
assert(buffer.tostring(Grid.decodeRLE(48, 48, 48, bytes).buf) == buffer.tostring(runGrid.buf))
assert(buffer.tostring(bytes) == buffer.tostring(runGrid:encodeRLE()))
assert(buffer.readu16(emptyBytes, 0) == 65535 and buffer.readu8(emptyBytes, 2) == Grid.EMPTY)
assert(not pcall(Grid.decodeRLE, 1, 1, 1, buffer.create(3)))
assert(not pcall(Grid.decodeRLE, 1, 1, 1, bytes))
assert(not pcall(Grid.decodeRLE, 1, 1, 1, buffer.create(2)))

local sets = Grid.packSets({{0, 0}, {4294967295, 255}, {70001, 4}})
assert(buffer.len(sets) == 15 and buffer.readu32(sets, 5) == 4294967295 and buffer.readu8(sets, 9) == 255)
local changes = Grid.unpackSets(sets)
assert(#changes == 3 and changes[1][1] == 0 and changes[3][1] == 70001 and changes[3][2] == 4)
local moves = Grid.packMoves({{4294967295, 32}, {1, 70000}})
assert(buffer.len(moves) == 16 and buffer.readu32(moves, 4) == 32)
local unpacked = Grid.unpackMoves(moves)
assert(#unpacked == 2 and unpacked[1][1] == 4294967295 and unpacked[2][1] == 1 and unpacked[2][2] == 70000)
assert(#Grid.unpackMoves(Grid.packMoves({})) == 0 and #Grid.unpackSets(Grid.packSets({})) == 0)
assert(not pcall(Grid.unpackMoves, buffer.create(7)) and not pcall(Grid.unpackSets, buffer.create(4)))
print("grid_storage passed")
