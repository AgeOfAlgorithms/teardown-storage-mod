#version 2
#include "catalog.lua"
-- Storage: boxes and furniture that hold items of the McPuppet Inventory System. A global mod with no furniture of
-- its own: a map (or any mod) marks what can hold things, this mod finds it, shows "E: open ..", says which player
-- has which container open and spills the contents when the furniture breaks. The slots themselves, the screen
-- (storage left, the player's grid right, hotkeys below) and every move are the Inventory's (its generic container
-- API), so one script on the host owns every item.
--
-- For maps and mods (details in API.md):
--   a body or a shape tagged storage=<slots>             is a container (1..216 slots; over 36: pages), on every machine
--     + storagename=<Name_with_underscores>              what the screen and the prompt call it ("Storage")
--     + storageitems=<id:n,id:n,..>                      what lies in it at the start
--     + storagelock=<path>                               a Keys & Locks node: it opens for that key (or a pick).
--                                                        (Not lock=<path>: that tag makes a loose body a held door.)
--   storage.box.<id>.pos = "x y z" / .slots / .name / .items / .lock      a container at a place, by registry
--     + .size = "x y z"                                  (every machine; <id>: letters, digits, _) its box in m
--                                                        round .pos (0.6 each way when left out): for furniture
--                                                        that is part of a wall and has no body of its own
--   The game's own furniture (beds, toilets, desks, drawers, chests, crates, sofas, counters ..: catalog.lua) is found
--   by itself on any map, unless the host switched that off in the options or
--   storage.nofurniture = true                           (every machine, before the first second) the map says no;
--   a body or a shape tagged nostorage                   is never taken
--   storage.api = 1                                      (every machine) this mod runs
--   storage.off = true                                   (host) nothing opens (a game mode's choice)
--   storage.opened.<player> = "<cid>"                    (host, written here) the container that player has open
--
-- The Inventory's side (host registry, written here):
--   inventory.container.<cid>.slots / .name              the container exists
--   inventory.container.<cid>.put = "id[:n[:ammo]] .."   items laid in it
--   inventory.container.<cid>.spill = "x,y,z"            everything out into the world there, the container gone
--   inventory.open.<player> = <cid>                      that player's screen shows it ("" when the player shut it)
-- and read: inventory.picked.<player> (a counter of E presses that hit an item: the pickup wins over opening),
--   inventory.aimitem (local: its "E: pick up" hint is on screen)

STORAGE_REACH = 3.0         -- m from the eye to the nearest point of a container you can open
STORAGE_AIM = 0.15          -- m beside the view line that still counts as looking at it
STORAGE_SCAN = 2.0          -- s between looks for new containers
STORAGE_BROKEN = 0.6        -- the share of its voxels left under which a container counts as broken
STORAGE_MAX = 216           -- slots at most: six pages of the Inventory's container panel (6 x 6 a page; the user,
                            -- 2026-12-09: "some furnitures should be able to hold more than 36 ... flip pages")

local boxes = {}            -- list of {kind = "body" | "shape" | "point", h, id, name, slots, lock, items, c, r, cid, vox0}
local known = {}            -- "b<h>" / "s<h>" / "p<id>" -> its box (false: gone for good)
local scanT = 0
local nextCid = 0
local opened = {}           -- (server) player -> box
local pending = {}          -- (server) player -> {b = box, v = the pickup counter before the press}
local picked = {}           -- (server) player -> inventory.picked.<player> as of the tick before
local aim = nil             -- (client) the box the local player looks at
local aimT = 0
local furn = {state = 0, wait = 0}   -- the look for the game's own furniture: 0 waiting, 1 reading, 2 done
STORAGE_FURN_STEP = 300     -- shapes read a tick in that look (Villa Gordon: 3,575 shapes)

local function prettyName(s)
	if not s or s == "" then return "Storage" end
	return (string.gsub(s, "_", " "))
end

local function slotsOf(v)
	local n = math.floor(tonumber(v) or 0)
	if n < 1 then n = 1 end
	if n > STORAGE_MAX then n = STORAGE_MAX end
	return n
end

local function vec3(s)                                               -- "x y z" or "x,y,z" -> three numbers (nil: no vector)
	local x, y, z = string.match(s, "^%s*(%-?[%d.]+)[%s,]+(%-?[%d.]+)[%s,]+(%-?[%d.]+)")
	return tonumber(x), tonumber(y), tonumber(z)
end

local function boundsOf(b)
	if b.kind == "body" then return GetBodyBounds(b.h) end
	if b.kind == "shape" then return GetShapeBounds(b.h) end
	return VecSub(b.pos, b.half), VecAdd(b.pos, b.half)
end

local function alive(b)
	if b.kind == "point" then return GetString("storage.box." .. b.id .. ".pos") ~= "" end
	return IsHandleValid(b.h)
end

local function place(b)                                               -- where it is, for the cheap distance test
	local mn, mx = boundsOf(b)
	b.c = VecLerp(mn, mx, 0.5)
	b.r = VecLength(VecSub(mx, mn)) * 0.5
	b.far = (STORAGE_REACH + b.r) ^ 2
end

local function add(key, b)
	known[key] = b
	boxes[#boxes + 1] = b
	place(b)
end

-- Look for containers nobody listed yet (tags are part of the level on every machine; storage.box.* is written by
-- its mod on every machine).
local function scan()
	for _, h in ipairs(FindBodies("storage", true)) do
		local key = "b" .. h
		if known[key] == nil then
			add(key, {kind = "body", h = h, slots = slotsOf(GetTagValue(h, "storage")),
				name = prettyName(GetTagValue(h, "storagename")), lock = GetTagValue(h, "storagelock"),
				items = GetTagValue(h, "storageitems")})
		end
	end
	for _, h in ipairs(FindShapes("storage", true)) do
		local key = "s" .. h
		if known[key] == nil then
			add(key, {kind = "shape", h = h, slots = slotsOf(GetTagValue(h, "storage")),
				name = prettyName(GetTagValue(h, "storagename")), lock = GetTagValue(h, "storagelock"),
				items = GetTagValue(h, "storageitems")})
		end
	end
	for _, id in ipairs(ListKeys("storage.box") or {}) do
		local key = "p" .. id
		local k = "storage.box." .. id
		local x, y, z
		if known[key] == nil then x, y, z = vec3(GetString(k .. ".pos")) end
		if x then
			local sx, sy, sz = vec3(GetString(k .. ".size"))
			add(key, {kind = "point", id = id, pos = Vec(x, y, z),
				half = Vec((sx or 0.6) / 2, (sy or 0.6) / 2, (sz or 0.6) / 2),
				slots = slotsOf(GetString(k .. ".slots")), name = prettyName(GetString(k .. ".name")),
				lock = GetString(k .. ".lock"), items = GetString(k .. ".items")})
		end
	end
end

-- 16 voxels of a shape, as two sorted lists: its 8 corners and the 8 one step in from them, by palette entry and
-- by colour (4 bits a channel; 0 = empty). Sorted, so it does not matter which way the model's axes run.
local function sampled(s, X, Y, Z)
	local es, cs = {}, {}
	for inset = 0, 1 do
		for i = 0, 7 do
			local x = (i % 2 == 0) and math.min(inset, X - 1) or math.max(X - 1 - inset, 0)
			local y = (math.floor(i / 2) % 2 == 0) and math.min(inset, Y - 1) or math.max(Y - 1 - inset, 0)
			local z = (i >= 4) and math.max(Z - 1 - inset, 0) or math.min(inset, Z - 1)
			local _, r, g, b, _, e = GetShapeMaterialAtIndex(s, x, y, z)
			e = e or 0
			es[#es + 1] = e
			cs[#cs + 1] = e == 0 and 0 or (1 + math.floor(r * 15 + 0.5) + math.floor(g * 15 + 0.5) * 16 + math.floor(b * 15 + 0.5) * 256)
		end
	end
	table.sort(es)
	table.sort(cs)
	return table.concat(es, "."), table.concat(cs, ".")
end

-- the kind of a shape by catalog.lua (nil: not furniture): its size and voxel count, then its sampled voxels
local function kindOf(s)
	local X, Y, Z = GetShapeSize(s)
	local x, y, z = X, Y, Z
	if x > y then x, y = y, x end
	if y > z then y, z = z, y end
	if x > y then x, y = y, x end
	local variants = STORAGE_CATALOG[x .. "_" .. y .. "_" .. z .. "_" .. GetShapeVoxelCount(s)]
	if not variants then return nil end
	local e, c = sampled(s, X, Y, Z)
	for _, v in ipairs(variants) do
		if v[2] == e then return v[1] end
	end
	for _, v in ipairs(variants) do                                      -- (the same model in another map's palette)
		for part in string.gmatch(v[3], "[^|]+") do
			if part == c then return v[1] end
		end
	end
	return nil
end

-- The game's own furniture: every shape of the level is read once, a few hundred a tick, and the ones whose size,
-- voxel count and sampled voxels are in catalog.lua become containers. Every machine does it for itself (the level is the same on
-- all); the host says whether (its option, shared.storageFurniture). Not taken: what a map marked itself, shapes
-- with joints (a cabinet with real doors works by itself), vehicles. Only this once: later debris may look like
-- anything.
local function furniture()
	if furn.state == 2 then return end
	if furn.state == 0 then
		if GetBool("storage.nofurniture") or shared.storageFurniture == false then
			furn.state = 2
			return
		end
		if shared.storageFurniture == nil then return end
		furn.wait = furn.wait + 1
		if furn.wait < 30 then return end                                 -- (a shape may read 0 voxels in its first frames)
		furn.list = FindShapes("", true)
		furn.i = 0
		furn.state = 1
	end
	for _ = 1, STORAGE_FURN_STEP do
		furn.i = furn.i + 1
		local s = furn.list[furn.i]
		if not s then
			furn.state = 2
			furn.list = nil
			return
		end
		if IsHandleValid(s) and known["s" .. s] == nil and not HasTag(s, "storage") and not HasTag(s, "nostorage") then
			local k = kindOf(s)
			if k then
				local body = GetShapeBody(s)
				if not HasTag(body, "storage") and not HasTag(body, "nostorage") and known["b" .. body] == nil
					and GetBodyVehicle(body) == 0 and #GetShapeJoints(s) == 0 then
					local nb = {kind = "shape", h = s, slots = STORAGE_KINDS[k][2], name = STORAGE_KINDS[k][1],
						lock = "", items = "", furn = true}
					place(nb)
					local twin = false                                        -- (a bed's base and its mattress: one bed)
					for i = 1, #boxes do
						local o = boxes[i]
						if o.furn and o.name == nb.name and VecLength(VecSub(o.c, nb.c)) < 0.6 then twin = true break end
					end
					if twin then known["s" .. s] = false else add("s" .. s, nb) end
				end
			end
		end
	end
end

-- The container a player looks at. First what the crosshair is ON: the view line as a ray; when it lands on a
-- container (its body or shape, or inside a registry box) that one is it, within reach or nothing (Alcatraz,
-- 2026-12-09: the crosshair on a toilet opened the bunk whose foot the line skimmed on its way). Only when the ray
-- lands on no container: the first one the view line passes (within STORAGE_AIM of it), its nearest point
-- no further than STORAGE_REACH from the eye, nothing solid between the eye and that point. The view line is walked
-- in steps and each step's nearest point of the box is taken: a bed is big, the middle of it may be far off while
-- its edge is at the player's knees; in third person the line starts behind the player.
local function aimed(p)
	local cam = GetPlayerCameraTransform(p)
	local dir = TransformToParentVec(cam, Vec(0, 0, -1))
	local eye = GetPlayerEyeTransform(p).pos
	local ex, ey, ez = eye[1], eye[2], eye[3]
	do
		QueryRequire("physical")
		QueryRejectPlayer(p)
		local tb = GetToolBody(p)
		if tb and tb ~= 0 then QueryRejectBody(tb) end
		local hit, d, _, shape = QueryRaycast(cam.pos, dir, STORAGE_REACH + 4)
		if hit then
			local on = nil
			if shape and shape ~= 0 then
				on = known["s" .. shape] or known["b" .. GetShapeBody(shape)] or nil
			end
			if not on then
				local q = VecAdd(cam.pos, VecScale(dir, d))
				local qx, qy, qz = q[1], q[2], q[3]
				for i = 1, #boxes do
					local b = boxes[i]
					if b.kind == "point" and math.abs(qx - b.pos[1]) <= b.half[1] + 0.06 and math.abs(qy - b.pos[2]) <= b.half[2] + 0.06
						and math.abs(qz - b.pos[3]) <= b.half[3] + 0.06 then
						on = b
						break
					end
				end
			end
			if on and alive(on) then
				local mn, mx = boundsOf(on)
				local c = Vec(math.max(mn[1], math.min(mx[1], ex)), math.max(mn[2], math.min(mx[2], ey)), math.max(mn[3], math.min(mx[3], ez)))
				if VecLength(VecSub(c, eye)) <= STORAGE_REACH then return on end
				return nil
			end
		end
	end
	local best, bestT, bestPt = nil, 1e9, nil
	for i = 1, #boxes do
		local b = boxes[i]
		local c = b.c                                                     -- (plain numbers: a map may list thousands)
		if (c[1] - ex) ^ 2 + (c[2] - ey) ^ 2 + (c[3] - ez) ^ 2 <= b.far and alive(b) then
			local mn, mx = boundsOf(b)
			local t = 0
			while t <= STORAGE_REACH + 4 and t < bestT do
				local q = VecAdd(cam.pos, VecScale(dir, t))
				local c = Vec(math.max(mn[1], math.min(mx[1], q[1])), math.max(mn[2], math.min(mx[2], q[2])),
					math.max(mn[3], math.min(mx[3], q[3])))
				if VecLength(VecSub(q, c)) <= STORAGE_AIM and VecLength(VecSub(c, eye)) <= STORAGE_REACH then
					best, bestT, bestPt = b, t, c
					break
				end
				t = t + 0.1
			end
		end
	end
	if not best then return nil end
	local to = VecSub(bestPt, eye)
	local l = VecLength(to)
	if l > 0.3 then
		QueryRequire("physical")
		QueryRejectPlayer(p)
		if best.kind == "body" then QueryRejectBody(best.h) end
		if best.kind == "shape" then QueryRejectShape(best.h) end
		local tb = GetToolBody(p)
		if tb and tb ~= 0 then QueryRejectBody(tb) end
		local hit, d = QueryRaycast(eye, VecScale(to, 1 / l), l)
		if hit and d < l - 0.15 then return nil end                   -- (a wall, a door, a pane between)
	end
	return best
end

---------------------------------------------------------------------------------------------------- server
local function voxels(b)
	if b.kind == "shape" then return GetShapeVoxelCount(b.h) end
	local n = 0
	for _, s in ipairs(GetBodyShapes(b.h)) do n = n + GetShapeVoxelCount(s) end
	return n
end

-- The Inventory hears of a container the first time somebody opens it (or it breaks with start items in it): a map
-- with hundreds of beds costs nothing until then.
local function declare(b)
	if b.cid then return end
	nextCid = nextCid + 1
	b.cid = "st" .. nextCid
	local k = "inventory.container." .. b.cid
	SetInt(k .. ".slots", b.slots)
	SetString(k .. ".name", b.name)
	if b.items and b.items ~= "" then
		SetString(k .. ".put", (string.gsub(b.items, ",", " ")))
	end
end

local openedT, closeAsk = {}, {}    -- player -> when its container opened; player -> it pressed E on its own machine

function server.storageClose(p)
	if opened[p] then closeAsk[p] = true end
end

local function shut(p)
	local b = opened[p]
	opened[p] = nil
	SetString("storage.opened." .. p, "")
	if b and GetString("inventory.open." .. p) == b.cid then SetString("inventory.open." .. p, "") end
end

local function forget(b)
	for p, o in pairs(opened) do
		if o == b then shut(p) end
	end
	for i = 1, #boxes do
		if boxes[i] == b then
			table.remove(boxes, i)
			break
		end
	end
	local key = (b.kind == "body" and "b" .. b.h) or (b.kind == "shape" and "s" .. b.h) or ("p" .. b.id)
	known[key] = false
end

-- Broken or gone: what it held falls out there, and it is no container any more (its remains neither). A container
-- nobody ever opened is declared first, and spilled once the Inventory has taken its start items (it reads .put
-- four times a second and looks at .spill first: set together, nothing lay on the ground, seen 2026-12-09).
local spilling = {}         -- list of {cid, "x,y,z", ticks to wait at most for its .put to be read}
local function spill(b, at)
	local fresh = false
	if not b.cid and b.items and b.items ~= "" then
		declare(b)
		fresh = true
	end
	if b.cid then
		spilling[#spilling + 1] = {b.cid, string.format("%.2f,%.2f,%.2f", at[1], at[2], at[3]), fresh and 120 or 0}
	end
	forget(b)
end

-- May this player open a lock of this node? Keys & Locks' rule (its API.md).
local function mayOpen(p, path)
	if GetInt("locks.api") == 0 or GetBool("locks.free") then return true end
	if not GetBool("inventory.ready." .. p) then return true end
	local q = path
	while q do
		local id = string.gsub(q, "%.", "_")
		if q == path and GetBool("locks.picked." .. id) then return true end
		if GetInt("inventory.count." .. p .. ".lock_key_" .. id) > 0 then return true end
		q = string.match(q, "^(.*)%.[^.]+$")
	end
	return false
end

local function served(p)
	return GetBool("inventory.present") and GetBool("inventory.ready." .. p) and not GetBool("inventory.block." .. p)
end

function server.init()
	SetInt("storage.api", 1)
	ClearKey("storage.opened")
	shared.storageFurniture = GetInt("savegame.mod.furniture") ~= 2       -- (the option: 0 / 1 on, 2 off)
	scan()
end

local checkI = 0
function server.tick(dt)
	scanT = scanT - dt
	if scanT <= 0 then
		scanT = STORAGE_SCAN
		scan()
	end
	furniture()
	for i = #spilling, 1, -1 do
		local q = spilling[i]
		q[3] = q[3] - 1
		if q[3] < 0 or not HasKey("inventory.container." .. q[1] .. ".put") then
			SetString("inventory.container." .. q[1] .. ".spill", q[2])
			table.remove(spilling, i)
		end
	end
	-- a few containers a tick: still there, still whole? (the count is read a look after the container was found: a
	-- shape may read 0 voxels in its spawn frame)
	for _ = 1, math.min(8, #boxes) do
		checkI = checkI + 1
		if checkI > #boxes then checkI = 1 end
		local b = boxes[checkI]
		if b then
			if not alive(b) then
				spill(b, b.c)
			elseif b.kind ~= "point" then
				local n = voxels(b)
				if not b.vox0 or b.vox0 == 0 then
					b.vox0 = n
				elseif n < b.vox0 * STORAGE_BROKEN then
					place(b)
					spill(b, b.c)
				else
					place(b)                                              -- (a crate somebody carried off, a prop a script moved)
				end
			end
		end
	end
	local off = GetBool("storage.off")
	for _, p in ipairs(GetAllPlayers()) do
		local o = opened[p]
		local now = GetInt("inventory.picked." .. p)
		if o then
			-- E again shuts it (the host reads the press; a client whose screen swallows the action says so itself)
			local again = (InputPressed("interact", p) or closeAsk[p]) and GetTime() - (openedT[p] or 0) > 0.3
			closeAsk[p] = nil
			local gone = off or again or GetPlayerHealth(p) <= 0 or not served(p) or GetString("inventory.open." .. p) ~= o.cid
			if not gone then
				local mn, mx = boundsOf(o)
				local e = GetPlayerEyeTransform(p).pos
				local c = Vec(math.max(mn[1], math.min(mx[1], e[1])), math.max(mn[2], math.min(mx[2], e[2])),
					math.max(mn[3], math.min(mx[3], e[3])))
				gone = VecLength(VecSub(e, c)) > STORAGE_REACH + 1.0     -- (walked off, or it was carried away)
			end
			if gone then shut(p) end
		elseif pending[p] then
			-- the tick after the press: the Inventory's pickup wins (inventory.picked.<player> counts every E that hit
			-- an item; whichever script ticked first, by now it has counted)
			local q = pending[p]
			pending[p] = nil
			local b = q.b
			if q.v == now and not off and alive(b) and GetPlayerHealth(p) > 0 and served(p)
				and GetString("inventory.open." .. p) == "" then
				if b.lock ~= "" and not mayOpen(p, b.lock) then
					SetString("locks.deny." .. p, b.lock)                 -- (Keys & Locks shows the notice, or picks it)
				else
					declare(b)
					opened[p] = b
					openedT[p] = GetTime()
					SetString("inventory.open." .. p, b.cid)
					SetString("storage.opened." .. p, b.cid)
				end
			end
		elseif not off and InputPressed("interact", p) and GetPlayerHealth(p) > 0 and served(p)
			and GetString("inventory.open." .. p) == "" then
			local b = aimed(p)
			if b then pending[p] = {b = b, v = picked[p] or now} end
		end
		picked[p] = now
	end
	for p, _ in pairs(opened) do
		if not IsPlayerValid(p) then shut(p) end
	end
	for p, _ in pairs(picked) do
		if not IsPlayerValid(p) then picked[p], pending[p] = nil, nil end
	end
end

---------------------------------------------------------------------------------------------------- client
function client.init()
	SetInt("storage.api", 1)
	scan()
end

function client.tick(dt)
	furniture()
	if InputPressed("e") or InputPressed("interact") then ServerCall("server.storageClose", GetLocalPlayer()) end
	scanT = scanT - dt
	if scanT <= 0 then
		scanT = STORAGE_SCAN
		scan()
		for i = #boxes, 1, -1 do                                      -- (no upkeep on a client but this)
			local b = boxes[i]
			if not alive(b) then
				table.remove(boxes, i)
			elseif b.kind ~= "point" then
				place(b)
				local n = voxels(b)                                        -- (broken: no hint on the remains)
				if not b.vox0 or b.vox0 == 0 then
					b.vox0 = n
				elseif n < b.vox0 * STORAGE_BROKEN then
					forget(b)
				end
			end
		end
	end
	aimT = aimT - dt
	if aimT <= 0 then
		aimT = 0.1
		aim = nil
		local me = GetLocalPlayer()
		if #boxes > 0 and GetBool("inventory.present") and not GetBool("inventory.block." .. me)
			and not GetBool("storage.off") and not GetBool("inventory.screenopen") and GetPlayerHealth(me) > 0
			and GetPlayerVehicle(me) == 0 and not GetBool("inventory.aimitem") then   -- (its "E: pick up" is showing)
			aim = aimed(me)
		end
	end
end

function client.draw()
	if not aim or GetBool("inventory.screenopen") or GetBool("inventory.aimitem") then return end
	UiPush()
	UiTranslate(UiCenter(), UiMiddle() + 120)                           -- (under the Inventory's "E: pick up" line)
	UiAlign("center middle")
	UiFont("bold.ttf", 24)
	UiColor(1, 1, 1, 1)
	UiTextOutline(0, 0, 0, 0.8, 0.2)
	UiText("E: open " .. aim.name)
	UiPop()
end
