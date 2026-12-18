local Grid = require("../src/shared/Grid")

local grid = Grid.new(5, 5, 3)
grid.openNegX = true
local replay = Grid.new(5, 5, 3)

local function put(x, y, z, t)
	grid:set(x, y, z, t)
	replay:set(x, y, z, t)
end

local function step(dirty, budget)
	local moves, pending = grid:settle(dirty, budget)
	assert(#moves <= budget)
	local movedTo = {}
	for _, move in moves do
		local from, to = move[1], move[2]
		assert(not movedTo[from], "Cell moved twice in one batch")
		assert(Grid.isEatable(replay:getIdx(from)) and replay:getIdx(to) == Grid.EMPTY)
		local fx, fy, fz = replay:coords(from)
		local tx, ty, tz = replay:coords(to)
		assert(fy - ty == 1 and math.abs(fx - tx) + math.abs(fz - tz) <= 1)
		replay:setIdx(to, replay:getIdx(from))
		replay:setIdx(from, Grid.EMPTY)
		movedTo[to] = true
	end
	assert(buffer.tostring(replay.buf) == buffer.tostring(grid.buf))
	return moves, pending
end

put(1, 3, 1, 4)
put(2, 3, 1, 2)
put(3, 3, 1, Grid.SOLID)
local hole = grid:index(1, 2, 1)
local other = grid:index(2, 3, 1)
local moves, dirty = step({[other] = true, [hole] = true}, 0)
assert(#moves == 0 and next(dirty))
moves, dirty = step(dirty, 1)
assert(#moves == 1 and moves[1][1] == grid:index(1, 3, 1) and moves[1][2] == hole)
assert(grid:get(2, 3, 1) == 2)
for _ = 1, 20 do
	moves, dirty = step(dirty, 1)
	if not next(dirty) then
		break
	end
end
assert(not next(dirty))
assert(grid:get(1, 0, 1) == 4 and grid:get(2, 0, 1) == 2)
assert(grid:get(3, 3, 1) == Grid.SOLID)

put(0, 1, 0, 3)
put(0, 0, 0, Grid.SOLID)
put(1, 1, 0, Grid.SOLID)
put(0, 1, 1, Grid.SOLID)
local avalanche = grid:index(0, 1, 0)
moves, dirty = step({[avalanche] = true}, 8)
assert(#moves == 0 and not next(dirty), "Blocked sides and open exterior cannot receive avalanche moves")
put(1, 1, 0, Grid.EMPTY)
moves, dirty = step({[grid:index(1, 1, 0)] = true}, 8)
assert(#moves == 1 and moves[1][1] == avalanche and moves[1][2] == grid:index(1, 0, 0))
assert(grid:get(0, 0, 0) == Grid.SOLID and grid:get(1, 0, 0) == 3)
moves, dirty = step(dirty, 8)
assert(#moves == 0 and not next(dirty))

put(3, 2, 2, 1)
put(3, 1, 2, Grid.SOLID)
moves = step({[grid:index(3, 2, 2)] = true}, 8)
assert(#moves == 1 and moves[1][2] == grid:index(2, 1, 2), "Avalanche tie order changed")

local shaft = Grid.new(4, 4, 4)
local slot = shaft:index(1, 2, 1)
shaft:setIdx(slot, 1)
shaft:set(1, 3, 1, 2)
assert(shaft:countEmptyInLayer(2, 1, 2, 1, 2) == 3)
local shaftMoves = shaft:settle({[slot] = true}, 10)
assert(#shaftMoves == 2 and shaftMoves[1][1] == slot and shaftMoves[2][2] == slot)
assert(shaft:countEmptyInLayer(2, 1, 2, 1, 2) == 3, "A refilled shaft cell still counts as occupied")
shaft:setIdx(slot, Grid.EMPTY)
assert(shaft:countEmptyInLayer(2, 1, 2, 1, 2) == 4)

local budgetGrid = Grid.new(3, 3, 1)
local first, second = budgetGrid:index(0, 1, 0), budgetGrid:index(1, 1, 0)
budgetGrid:setIdx(first, 1)
budgetGrid:setIdx(second, 1)
local deferred = {}
local budgetMoves, changed = budgetGrid:settle({[first] = true}, 0, deferred)
assert(#budgetMoves == 0 and not next(changed) and deferred[first] and deferred[second])
local third = budgetGrid:index(2, 1, 0)
budgetGrid:setIdx(third, 1)
budgetMoves = budgetGrid:settle(changed, 1, deferred)
assert(#budgetMoves == 1 and budgetMoves[1][1] == first and deferred[second] and not deferred[third])
print("grid_settle passed")
