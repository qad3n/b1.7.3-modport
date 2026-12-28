# Block kinds and forms beta has

Read this in step 2, when the mod adds building blocks. The mod's own inventions always ship: machines, portals,
traps, ores, mobs, its own mechanics. Where the mod re-skins a vanilla kind in its own material, the port follows
beta's version of that kind exactly and drops what beta's version lacks.

- Kinds beta has stay: logs, planks, leaves, saplings, stairs, slabs, fences, doors, trapdoors, ladders, pressure
  plates, signs, beds, chests, torches.
- Kinds beta lacks are left out with their recipes, loot and tab rows, never rebuilt as new blocks: walls, fence
  gates, glass panes, iron bars, carpets, buttons other than stone, vertical slabs, double plants, vines, lily
  pads, flower pots, item frames, trapped chests, stained or colored variants, stripped logs, bark (all sides
  wood) blocks, grass paths.
- Forms beta's kind lacks are dropped from kept blocks: logs only stand upright (no axis state, no sideways
  placement), slabs are bottom halves joining into a double slab (no top halves), stairs never turn upside down
  or form corners, pillars of vanilla style do not rotate.
- Where the mod's own trees, structures or machines place a dropped kind or form, place the nearest beta block or
  form: a sideways or bark log becomes the upright log, a top slab the bottom slab, a wall the cobblestone or
  fence of its material, a pane glass, bars a fence, a carpet air or wool.
- Orientation that is part of an invented block's function stays (a machine's front, a thorn growing along an
  axis, a sliding trap's direction).
- Set these ledger rows to `out` or `form` in step 2, before any code, and list them in one line under
  "Beta differences".
