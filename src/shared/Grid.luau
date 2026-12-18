--!strict
local Grid = {}
Grid.__index = Grid
Grid.EMPTY = 0
Grid.SOLID = 255

type Data = { sx: number, sy: number, sz: number, buf: buffer, openNegX: boolean }
export type Grid = typeof(setmetatable({} :: Data, Grid))
export type Pairs = {{number}}
export type Dirty = {[number]: true}

function Grid.new(sx: number, sy: number, sz: number): Grid
	return setmetatable({sx = sx, sy = sy, sz = sz, buf = buffer.create(sx * sy * sz), openNegX = false}, Grid)
end

function Grid.index(self: Grid, x: number, y: number, z: number): number
	return x + self.sx * (y + self.sy * z)
end

function Grid.coords(self: Grid, idx: number): (number, number, number)
	local row = math.floor(idx / self.sx)
	return idx % self.sx, row % self.sy, math.floor(row / self.sy)
end

function Grid.inBounds(self: Grid, x: number, y: number, z: number): boolean
	return x >= 0 and x < self.sx and y >= 0 and y < self.sy and z >= 0 and z < self.sz
		and x % 1 == 0 and y % 1 == 0 and z % 1 == 0
end

function Grid.getIdx(self: Grid, idx: number): number
	return buffer.readu8(self.buf, idx)
end

function Grid.setIdx(self: Grid, idx: number, t: number)
	buffer.writeu8(self.buf, idx, t)
end

function Grid.get(self: Grid, x: number, y: number, z: number): number
	if self:inBounds(x, y, z) then
		return self:getIdx(self:index(x, y, z))
	end
	return if x < 0 and self.openNegX then Grid.EMPTY else Grid.SOLID
end

function Grid.set(self: Grid, x: number, y: number, z: number, t: number)
	if self:inBounds(x, y, z) then
		self:setIdx(self:index(x, y, z), t)
	end
end

function Grid.isEatable(t: number): boolean
	return t == 1 or t == 2 or t == 3 or t == 4
end

function Grid.isExposed(self: Grid, x: number, y: number, z: number): boolean
	local t = self:get(x, y, z)
	return t ~= Grid.EMPTY and t ~= Grid.SOLID
		and (self:get(x - 1, y, z) == Grid.EMPTY or self:get(x + 1, y, z) == Grid.EMPTY
		or self:get(x, y - 1, z) == Grid.EMPTY or self:get(x, y + 1, z) == Grid.EMPTY
		or self:get(x, y, z - 1) == Grid.EMPTY or self:get(x, y, z + 1) == Grid.EMPTY)
end

-- Each RLE record is u16 count followed by u8 type, in linear index order.
function Grid.encodeRLE(self: Grid, scratch: buffer?): buffer
	local size = buffer.len(self.buf)
	local bytes = scratch or buffer.create(size * 3)
	assert(buffer.len(bytes) >= size * 3, "RLE scratch buffer is too small")
	local position, offset = 0, 0
	while position < size do
		local t = self:getIdx(position)
		local ending = position + 1
		local limit = math.min(size, position + 65535)
		while ending < limit and self:getIdx(ending) == t do
			ending += 1
		end
		buffer.writeu16(bytes, offset, ending - position)
		buffer.writeu8(bytes, offset + 2, t)
		offset += 3
		position = ending
	end
	local result = buffer.create(offset)
	buffer.copy(result, 0, bytes, 0, offset)
	return result
end

function Grid.decodeRLE(sx: number, sy: number, sz: number, bytes: buffer): Grid
	local grid = Grid.new(sx, sy, sz)
	local size, length = buffer.len(grid.buf), buffer.len(bytes)
	assert(length % 3 == 0, "Incomplete RLE record")
	local position = 0
	for offset = 0, length - 1, 3 do
		local count = buffer.readu16(bytes, offset)
		assert(count > 0 and position + count <= size, "Invalid RLE run")
		buffer.fill(grid.buf, position, buffer.readu8(bytes, offset + 2), count)
		position += count
	end
	assert(position == size, "Incomplete RLE grid")
	return grid
end

type Config = { CELL: number, ORIGIN: {x: number, y: number, z: number} }

function Grid.worldToCell(cfg: Config, wx: number, wy: number, wz: number): (number, number, number)
	local o, s = cfg.ORIGIN, cfg.CELL
	return (wx - o.x) / s, (wy - o.y) / s, (wz - o.z) / s
end

function Grid.cellCenter(cfg: Config, x: number, y: number, z: number): (number, number, number)
	local o, s = cfg.ORIGIN, cfg.CELL
	return o.x + (x + 0.5) * s, o.y + (y + 0.5) * s, o.z + (z + 0.5) * s
end

type Distances = {[number]: number}

local function query(self: Grid, ox: number, oy: number, oz: number,
	minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number,
	maxCells: number, inside: (number, number, number, number) -> boolean): {number}
	local indices: {number} = {}
	if maxCells < 1 then
		return indices
	end
	local distances: Distances = {}
	for z = math.max(0, math.ceil(minZ - 0.5)), math.min(self.sz - 1, math.floor(maxZ - 0.5)) do
		for y = math.max(0, math.ceil(minY - 0.5)), math.min(self.sy - 1, math.floor(maxY - 0.5)) do
			for x = math.max(0, math.ceil(minX - 0.5)), math.min(self.sx - 1, math.floor(maxX - 0.5)) do
				local idx = self:index(x, y, z)
				if Grid.isEatable(self:getIdx(idx)) then
					local dx, dy, dz = x + 0.5 - ox, y + 0.5 - oy, z + 0.5 - oz
					local squared = dx * dx + dy * dy + dz * dz
					if inside(dx, dy, dz, squared) then
						table.insert(indices, idx)
						distances[idx] = squared
					end
				end
			end
		end
	end
	table.sort(indices, function(a, b)
		return if distances[a] == distances[b] then a < b else distances[a] < distances[b]
	end)
	for i = #indices, math.floor(maxCells) + 1, -1 do
		indices[i] = nil
	end
	return indices
end

function Grid.cellsInSphere(self: Grid, cx: number, cy: number, cz: number, r: number, maxCells: number): {number}
	return query(self, cx, cy, cz, cx - r, cy - r, cz - r, cx + r, cy + r, cz + r, maxCells,
		function(_, _, _, squared)
			return squared <= r * r
		end)
end

function Grid.cellsInCone(self: Grid, ox: number, oy: number, oz: number,
	dx: number, dy: number, dz: number, length: number, halfAngleDeg: number, maxCells: number): {number}
	local magnitude = math.sqrt(dx * dx + dy * dy + dz * dz)
	if magnitude == 0 or length < 0 or halfAngleDeg < 0 or halfAngleDeg > 90 then
		return {}
	end
	dx, dy, dz = dx / magnitude, dy / magnitude, dz / magnitude
	local angle = math.rad(halfAngleDeg)
	local cosine, tangent = math.cos(angle), math.tan(angle)
	local function bounds(origin: number, axis: number): (number, number)
		local side = math.sqrt(math.max(0, 1 - axis * axis)) * tangent
		return origin + math.min(0, length * (axis - side)) - 1e-10,
			origin + math.max(0, length * (axis + side)) + 1e-10
	end
	local minX, maxX = bounds(ox, dx)
	local minY, maxY = bounds(oy, dy)
	local minZ, maxZ = bounds(oz, dz)
	return query(self, ox, oy, oz, minX, minY, minZ, maxX, maxY, maxZ, maxCells,
		function(x, y, z, squared)
			local axial = x * dx + y * dy + z * dz
			return axial >= 0 and axial <= length and axial + 1e-10 >= math.sqrt(squared) * cosine
		end)
end

function Grid.cellsInCylinderDown(self: Grid, cx: number, cy: number, cz: number,
	r: number, depth: number, maxCells: number): {number}
	return query(self, cx, cy, cz, cx - r, cy - depth, cz - r, cx + r, cy, cz + r, maxCells,
		function(x, _, z)
			return x * x + z * z <= r * r
		end)
end

local function axisStep(o: number, cell: number, d: number): (number, number, number)
	if d > 0 then
		return 1, (cell + 1 - o) / d, 1 / d
	elseif d < 0 then
		return -1, (cell - o) / d, -1 / d
	end
	return 0, math.huge, math.huge
end

function Grid.raycast(self: Grid, ox: number, oy: number, oz: number,
	dx: number, dy: number, dz: number, maxDist: number, enterFromAbove: boolean?): (number?, number?, number?, number?, number?)
	local x: number, y: number, z: number = math.floor(ox), math.floor(oy), math.floor(oz)
	local distance = 0
	if enterFromAbove and y >= self.sy then
		if dy >= 0 then
			return nil, nil, nil, nil, nil
		end
		distance = (self.sy - oy) / dy
		-- Enter the top row at the boundary while keeping distances relative to the original ray.
		local entryX, entryZ = ox + dx * distance, oz + dz * distance
		x = if dx < 0 then math.ceil(entryX) - 1 else math.floor(entryX)
		y = self.sy - 1
		z = if dz < 0 then math.ceil(entryZ) - 1 else math.floor(entryZ)
	end
	local sx, tx, ix = axisStep(ox, x, dx)
	local sy, ty, iy = axisStep(oy, y, dy)
	local sz, tz, iz = axisStep(oz, z, dz)
	while distance <= maxDist do
		local t = self:get(x, y, z)
		if t ~= Grid.EMPTY then
			return x, y, z, t, distance
		end
		if self.openNegX and x < 0 and dx <= 0 then
			break
		end
		distance = math.min(tx, ty, tz)
		if distance == math.huge then
			break
		end
		if tx == distance then
			x += sx
			tx += ix
		end
		if ty == distance then
			y += sy
			ty += iy
		end
		if tz == distance then
			z += sz
			tz += iz
		end
	end
	return nil, nil, nil, nil, nil
end

function Grid.countEmptyInLayer(self: Grid, y: number, x0: number, x1: number, z0: number, z1: number): number
	local count = 0
	for z = z0, z1 do
		for x = x0, x1 do
			if self:get(x, y, z) == Grid.EMPTY then
				count += 1
			end
		end
	end
	return count
end

function Grid.packSets(sets: Pairs): buffer
	local bytes = buffer.create(#sets * 5)
	for i, change in sets do
		local offset = (i - 1) * 5
		buffer.writeu32(bytes, offset, change[1])
		buffer.writeu8(bytes, offset + 4, change[2])
	end
	return bytes
end

function Grid.unpackSets(bytes: buffer): Pairs
	local length = buffer.len(bytes)
	assert(length % 5 == 0, "Incomplete set record")
	local sets: Pairs = {}
	for offset = 0, length - 1, 5 do
		sets[offset / 5 + 1] = {buffer.readu32(bytes, offset), buffer.readu8(bytes, offset + 4)}
	end
	return sets
end

function Grid.packMoves(moves: Pairs): buffer
	local bytes = buffer.create(#moves * 8)
	for i, move in moves do
		local offset = (i - 1) * 8
		buffer.writeu32(bytes, offset, move[1])
		buffer.writeu32(bytes, offset + 4, move[2])
	end
	return bytes
end

function Grid.unpackMoves(bytes: buffer): Pairs
	local length = buffer.len(bytes)
	assert(length % 8 == 0, "Incomplete move record")
	local moves: Pairs = {}
	for offset = 0, length - 1, 8 do
		moves[offset / 8 + 1] = {buffer.readu32(bytes, offset), buffer.readu32(bytes, offset + 4)}
	end
	return moves
end

local SIDES = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}}

local function markAffected(self: Grid, dirty: Dirty, x: number, y: number, z: number)
	if self:inBounds(x, y - 1, z) then
		dirty[self:index(x, y - 1, z)] = true
	end
	for level = y, y + 1 do
		if self:inBounds(x, level, z) then
			dirty[self:index(x, level, z)] = true
		end
		for _, side in SIDES do
			local nx, nz = x + side[1], z + side[2]
			if self:inBounds(nx, level, nz) then
				dirty[self:index(nx, level, nz)] = true
			end
		end
	end
end

-- With a deferred set, carry unprocessed candidates directly into the next batch.
function Grid.settle(self: Grid, dirty: Dirty, maxMoves: number, deferred: Dirty?): (Pairs, Dirty)
	local candidates: Dirty = deferred or {}
	for idx in dirty do
		markAffected(self, candidates, self:coords(idx))
	end
	local pending: {number} = {}
	for idx in candidates do
		if Grid.isEatable(self:getIdx(idx)) then
			table.insert(pending, idx)
		end
	end
	table.clear(candidates)
	table.sort(pending)
	local moves: Pairs = {}
	local stillDirty: Dirty = {}
	local movedTo: Dirty = {}
	for _, idx in pending do
		if #moves >= maxMoves then
			local carry = deferred or stillDirty
			carry[idx] = true
		elseif not movedTo[idx] then
			local x, y, z = self:coords(idx)
			local nx, nz = x, z
			if self:get(x, y - 1, z) ~= Grid.EMPTY then
				for _, side in SIDES do
					local sx, sz = x + side[1], z + side[2]
					if self:inBounds(sx, y - 1, sz)
						and self:get(sx, y, sz) == Grid.EMPTY and self:get(sx, y - 1, sz) == Grid.EMPTY
					then
						nx, nz = sx, sz
						break
					end
				end
			end
			if self:get(nx, y - 1, nz) == Grid.EMPTY then
				local to = self:index(nx, y - 1, nz)
				self:setIdx(to, self:getIdx(idx))
				self:setIdx(idx, Grid.EMPTY)
				table.insert(moves, {idx, to})
				movedTo[to] = true
				markAffected(self, stillDirty, x, y, z)
				markAffected(self, stillDirty, nx, y - 1, nz)
			end
		end
	end
	return moves, stillDirty
end

return Grid
