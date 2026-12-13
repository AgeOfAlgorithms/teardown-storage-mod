# Storage - hide your things in boxes and furniture

![Storage](preview.jpg)

On the Steam Workshop: [Storage](https://steamcommunity.com/sharedfiles/filedetails/?id=3853780218)

Press **E** on a bed, a desk, a crate or a toilet and it opens like a chest: its slots on the left, your inventory on the right. Hide what you carry, find what others hid.

**Needs the [McPuppet Inventory System](https://steamcommunity.com/sharedfiles/filedetails/?id=3840357667)**: what you store are its items, and the panel is its screen. Without it this mod does nothing, and nothing breaks.

## How it works
- Look at a piece of furniture from close by. When it can hold things you see **E: open** and its name.
- Drag items across, or right-click one to send it to the other side. Big furniture has more than one page. E again (or I) closes it.
- **Break the furniture and everything in it falls out.** What is left of it no longer stores anything.
- Everybody sees the same contents: what one player hides, another can find.

## Which furniture
- **The furniture models the game itself ships**, on any map that uses them: beds, sofas, desks, drawers, cabinets, fridges, shelves, bookshelves, kitchen counters, trunks, crates, boxes, suitcases, barrels, trash cans, dumpsters, bathtubs, plant pots, buckets, cash registers and more - about 1,400 models. A plant pot holds 1 stack, a bed 2, a desk 4, a dumpster 6.
- Furniture that already opens by itself (a wardrobe with real doors, a locker) is left alone.
- Anything a map marked as storage: a bunk, a berth, a key cabinet, a loose crate you can carry off.
- **Furniture another modder modelled themselves is not recognised**, unless their map marks it (two tags, see below).
- **The back of every car, van and truck is a boot**: stand behind it and press E. It travels with the car, and a wrecked car drops what was in it. At the sides E gets you in as always.
- You can turn the game's furniture and the car boots off in the mod's options and keep only what maps marked.

## Locked storage
With [Keys & Locks](https://steamcommunity.com/sharedfiles/filedetails/?id=3849008577) a map can lock a cabinet: it opens for whoever carries the key, or after picking the lock. Without that mod it is simply open.

## Multiplayer
The host turns it on under Global mods, together with the McPuppet Inventory System.

## For map and mod makers
No script and nothing to include. Tag a shape or a body in your map:

```lua
<voxbox tags="storage=6 storagename=Wardrobe" .../>
<body tags="storage=4 storagename=Crate storageitems=mypack_bandage:2,mypack_key" dynamic="true">...</body>
```
- `storage=<slots>`: 1 to 216 stacks. **storagename=** the name on the panel (use _ for a space). **storageitems=** what lies in it at the start.
- `storagelock=<path>`: a lock of Keys & Locks. **nostorage** on a body or a shape keeps the mod away from it.
- A place without a shape of its own (a shelf in a wall) can be declared through the registry as a box: `storage.box.<id>.pos`, **.size**, **.slots**, **.name**.
- Everything else is in **API.md** in the mod's folder.

## Community

Join the [Discord community](https://discord.gg/gNpRewdkxf) to post bug reports and suggestions.

## Install

Subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3853780218), or clone this repository into
`Documents/Teardown/mods/storage`. Enable it under **Global mods** (in multiplayer the host does).

## Credits

Made by AgeOfAlgorithms and Claude (Anthropic). MIT licence.
