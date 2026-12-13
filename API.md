# Storage: for map and mod makers

Storage lets furniture and boxes in your map hold items of the McPuppet Inventory System. A player looks at one,
presses E, and the inventory screen opens with the container's slots on the left and their own items on the right.
You only say which things are containers and how many slots each has. Without this mod (or without the Inventory)
the marks do nothing, so your map still works for everyone.

**Furniture you modelled yourself does not work by itself.** The mod only recognises the furniture models the game
ships (see "The game's own furniture" below). Your own beds, lockers and crates hold nothing until you mark them
as described here.

## Mark an object: tags

Put tags on the body (or on one shape) of the furniture, in the editor or in your generated XML:

```xml
<body tags="storage=2 storagename=Bunk">
    <vox file="MOD/vox/bunk.vox"/>
</body>
```

| tag | meaning |
|---|---|
| `storage=<slots>` | this is a container with that many slots, 1 to 216. The screen shows 36 at a time; a bigger container has pages to flip through |
| `storagename=<Name>` | what the screen and the "E: open ..." hint call it; write `_` for a space (`Filing_cabinet`). Left out: "Storage" |
| `storageitems=<id:n,id:n>` | what lies in it when the map starts, Inventory item ids with counts (`lock_pick:1,bandage:2`) |
| `storagelock=<path>` | a node of the Keys & Locks mod: it opens only for a player carrying that key (or a key above it), or who picks it |

Static and loose bodies both work. A loose one (a crate) can be carried about; it shuts when it gets more than 4 m
from whoever is looking into it.

Do **not** use the tag `lock=<path>` on furniture: that is Keys & Locks' door tag, and a loose body carrying it is
held in place as a door.

## Mark a place: registry

For furniture that is part of a wall and has no body of its own (or a hiding place that is no object at all: a loose
brick, a hollow under a floorboard), declare a box in the world. Every machine must say it, so write it in both
`server.init` and `client.init`:

```lua
#version 2

local function box(id, pos, size, slots, name)
    local k = "storage.box." .. id
    SetString(k .. ".pos", pos)          -- the middle of the box, "x y z" in metres
    SetString(k .. ".size", size)        -- its size, "x y z" in metres (left out: 0.6 each way)
    SetInt(k .. ".slots", slots)
    SetString(k .. ".name", name)
end

function MyStorage()
    box("cell12_brick", "14.2 1.1 -8.0", "0.3 0.2 0.3", 1, "Loose brick")
end

function server.init() MyStorage() end
function client.init() MyStorage() end
```

`<id>` is yours: letters, digits and `_`. Also `.items` (as `storageitems`, e.g. `"lock_pick:1"`) and `.lock` (as
`storagelock`). Clear `storage.box.<id>.pos` to remove the container; what was inside drops out.

## The game's own furniture

On any map the mod also takes the furniture models the game ships (beds, toilets, desks, drawers, trunks, crates,
boxes, cases, barrels, sofas, closed cabinets ..) as containers, by itself: it knows them by their size and voxel
count. Pieces with working doors (a joint) are left alone. The host can switch this off in the mod's options.

- `nostorage` (tag on a body or a shape): never a container.
- `storage.nofurniture = true` (registry, every machine, set in your init): none of it on this map.

## Vehicles

The back of every vehicle is a boot: stand behind a car, a van or a truck, look at its back and press E (6 to 12
stacks by its length; a truck's is called Cargo space). It travels with the vehicle, and when the vehicle is wrecked
what was in it falls out. At the sides E gets you into the vehicle as always. While somebody looks at a boot from
behind, or has it open, the mod puts the game's tag `nodrive` on the vehicle (and takes it off again) so that E does
not also put them in the driver's seat. No boot: a vehicle somebody sits in, one shorter than 2.5 m, one driven from
its back (a fork lift).

- `nostorage` (tag on the vehicle or its body): no boot.
- `storage.novehicles = true` (registry, every machine): no boots on this map.
- A vehicle body you tagged `storage=<slots>` yourself is your container (the whole body) and gets no boot on top.
- Furniture you tagged yourself (`storage=..`) keeps your slots and name.
- Furniture you modelled yourself is not recognised: tag it.

## What players get

- **E: open <name>** while looking at a container within 3 m with nothing solid in the way. An item lying on it is
  picked up first.
- The screen shuts when the player closes it, walks off, or dies.
- **Break the furniture** (under 60 % of its voxels left, or deleted by a script) and everything inside falls out
  where it stood. That container is gone for the rest of the map.
- Two players can look into one container at the same time.
- Contents are not kept when the map changes.

## Keys for scripts (host)

| key | meaning |
|---|---|
| `storage.api` | 1 on every machine while this mod runs |
| `storage.off = true` | nothing opens, open containers shut (a game mode's choice) |
| `storage.opened.<player>` | the container that player is looking into (an id of the Inventory's `inventory.container.*`), or `""` |

The items themselves are the Inventory's: see its MODDING.md for item ids, giving and taking.
