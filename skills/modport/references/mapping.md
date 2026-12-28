# From the source mod to the loader

Look up the rows you are building, do not read this through. `T/` is `tools/modport/`.

## Registries

`T/api.sh sdk register` lists the builders.

| Source | Loader |
|---|---|
| `Block`/`Item` classes | `ctx.blocks()`/`ctx.items()` rows from one const array per kind; a block's item behavior with `BlockSpecBuilder::itemBehavior` |
| Metadata, `BlockState` | properties and variants on the block builder, `StateData::of/with/get/flag`, `stateModel`, `textureFor` |
| `OreDictionary`, hardcoded lists | seeded `minecraft:` and `c:` tags, `ctx.tags()`, `.tag()` on the mod's rows |
| `CraftingManager`, `addRecipe`, `addSmelting` | `ctx.recipes()`, `keyTag` and `shapelessTagged` for tag or any-damage ingredients |
| Machine recipe maps | `ctx.machines().job`, the machine runs `matchJob`; `inputAny` for "anything but" inputs |
| Fuel handlers | `ctx.recipes().fuel`, `ctx.machines().fuel`, read with `fuelTicks`/`machineFuel` |
| Chest loot, mob drops | `ctx.loot()` pools, state dependent drops through loot conditions, never rolled in `onDeath` |
| `IWorldGenerator`, ores, trees | named features: `ctx.worldgen().add` or `custom`; a mod dimension's decoration steps are named features placed in the source's order on the chunk random |
| Dimensions, biomes, structures | `ctx.dimensions()`, biome tags, `ctx.structures()` with a finder |
| Liquids, buckets, cells | `ctx.fluids()` and containers |
| Power | `ctx.energy()`, tile `energy`/`tank` buffers the loader keeps and syncs |
| `IInventory`, pipes, tanks | capabilities: `insertItem`, `extractItem`, `fillFluid`, `drainFluid`, `sendEnergy`; `ctx.services()` for mod APIs |
| Extra equipment slots | `ctx.accessories()` slots taking a `c:accessories/<kind>` tag, an overlay on `GuiInventory` |
| Potions, attributes, particles, achievements, stats, game rules, config, lang | `ctx.effects()`, `attributes()`, `particles()`, `achievements()`, `stats()`, `gameRules()`, `config()`, `lang()` |
| `EntityList`, spawn lists | `ctx.entities()` with `SpawnSpec`, `modifySpawns` |

## Behavior

`T/api.sh find <source method>` names the callback for a beta, MCP, SRG or Mojang method name. This table holds what one
name cannot say.

| Source | Loader |
|---|---|
| `onItemUse`, `onItemRightClick`, `hitEntity`, `onBlockDestroyed`, use duration and release | `ItemBehavior`: `onUseOnBlock`, `onRightClick`, `onHitEntity`, `onBlockDestroyed`, `useDuration`/`onUsingTick`/`onStoppedUsing`/`onUseFinish`, `name` for per-stack names |
| Item used on a mob | the mod entity's `EntityBehavior::onInteract(entity, player)`; for vanilla mobs `ItemBehavior::onInteractEntity`, which names no player (find the nearest player holding the item) |
| Block methods | `BlockBehavior` (`T/api.sh sdk behavior`) |
| Entity AI, update, interact, hurt, death | `EntityBehavior`: `onAi` (replaces template AI), `onTick`, `onInteract`, `onHurt`, `onDeath`, `canSpawn`, `pose` |
| `PlayerInteractEvent` right click on a block | `ItemUseOnBlock` (any held item, blocks included, cancel stops the use) and `BlockActivate` (the block clicked) |
| `FillBucketEvent` | `ItemUseOnBlock` with the bucket stack, the target is the block next to the clicked face. `BucketFill` cancels any use of a bucket but names no block |
| `LivingAttackEvent`, `LivingHurtEvent`, `LivingFallEvent` | `LivingAttack` (cancel) and `LivingHurt` (amount is mutable); the hit's type from `damageType()`, a fall is `minecraft:fall` |
| `LivingDeathEvent`, `LivingDropsEvent` | `LivingDeath`, `LivingDrops` (`addDrop`; the event runs before the loot falls and does not list it) |
| `EntityStruckByLightningEvent` | `LightningStrike` (cancel spares the entity) |
| `BreakEvent`, `HarvestDropsEvent`, `BreakSpeed` | `BlockBreak`, `BlockHarvestDrops` (drops are mutable), `PlayerBreakSpeed` |
| `ItemCraftedEvent`, pickup, toss | `ItemCrafted`, `ItemPickup`, `ItemToss` |
| Login, respawn, dimension change, sleep | `PlayerLogin`, `PlayerRespawn`, `PlayerChangeDimension`, `PlayerSleep` |
| `LivingUpdateEvent`, player tick, `OnTickInGame` | `TickPost` over `allPlayers()`, client-only work behind `isClient()` and `localPlayer()` |
| `RenderGameOverlayEvent`, HUD classes | `ctx.screens().hud(draw)` with `Draw` (`texture` for 256 sheets, `region`, `tinted`, `centered`) |
| GUIs and containers | `ctx.screens().register` with `ScreenBuilder`, buttons as serverbound channel messages validated on the server |
| Packets | `ctx.channels()` for events and button presses; state the client must see is synced data, not a packet |
| Key bindings | `ctx.keybinds()` |

## State

| Source | Loader |
|---|---|
| Fields of a mod entity, extended entity properties | `EntityState<T>` statics (`.saved()` for NBT fields, `.kept()` to survive death), `entity.setSynced` for what clients draw |
| Player NBT of the mod | `player.setData(key, ..)`; client-visible parts in synced data |
| Tile entity fields | tile data with `Tile::new(..).synced()` |
| A saved link to another entity | its `EntityUid` (`entity.uid()`, `EntityUid::find`), never the entity id, which is reused |
| Data on blocks, chunks, the world that other code reads | `Attachment<T>` statics (`saved()`, `synced()`), declared with `ctx.attachments().declare`, clients hear changes through `watch` |
| Item NBT | data components (`stackComponent`/`setStackComponent`); one item per variant instead of damage subtypes |
| World saved data | `setWorldData`, shared across saves `setSharedData` |

## Shapes that always apply

Renderer GL calls become `ModelOp` ops (`T/api.sh enum ModelOp`) in the `Pose` that an entity's or tile's `pose` returns; check `isAuthority()`
before changing the world (single player runs client and server code in one place, so the same handler sees both);
client-side motion on mobs and other players does nothing in multiplayer, port it to the server; validate every
serverbound payload; chat through `translate("<modid>.gui...")`; sounds as `<modid>.<path.with.dots>`; textures as
`<modid>:<path>`; config values are readable during registration once `config().options` ran.

## Exemplars

SDK examples, always present: `b1.7.3_rewrite/vendor/b1.7.3-modding-sdk/examples/` with `testmod` (every API module
in one file), `ruby` (data only), `energy`, `energy_api`, `machines` (services between mods).

A finished port, when the workspace has one, is the faster map (`ports/aether/src` unless noted):

| Need | File |
|---|---|
| Block and item tables, tools, armor, food | `blocks.rs`, `items.rs`, `tools.rs` |
| Item behaviors: use on block, eat, throw, cooldown, hit effects | `items.rs`, `weapons.rs`, `gear.rs` |
| Event handlers for world rules and player protections | `portal.rs` (`bucketUsed`), `abilities.rs` |
| HUD overlays | `hud.rs`, `portal_overlay.rs` |
| Config options | `config.rs` (port every spawn rate roll, missing ones flood the world) |
| Entities: passive mount, hostile, flyer, projectile, synced state | `entities/phyg.rs` + `mount.rs`, `cockatrice.rs`, `zephyr.rs`, `projectile.rs`, `moa.rs` |
| Models and animation | `models/mod.rs` |
| Boss, boss bar, dialogue screen | `entities/bosses/mod.rs`, `valkyrie_queen.rs` |
| Machine with GUI, jobs and tile data | `machines.rs` |
| Extra equipment slots, render layers | `accessories.rs` |
| Dimension, terrain, ordered decoration features | `world/mod.rs`, `world/terrain.rs`, `world/decorate.rs` |
| Structures | `world/dungeons/mod.rs`, `world/dungeons/writer.rs` |
| Recipes as one ordered table | `ports/ic2/src/recipes.rs` |
| Energy net, cables, machines taking tags | `ports/ic2/src/energy/`, `ports/ic2/src/machines/processing.rs` |
| Pipes, capabilities, synced attachments with `watch` | `ports/buildcraft/src/transport/`, `ports/buildcraft/src/energy/engine.rs` |
| Tile data driving textures, channels for GUI buttons, a service other mods call | `ports/wirelessredstone/src/` |

## Known limits and traps

- A mod cannot read the wall clock or files. Date-driven features become config options; say so in
  `PORT_STATUS.md`.
- One guest call has a time budget: a warning at 500 ms of the mod's own code, a trap that disables the mod at 5 s. Never
  scan thousands of blocks in one call; spread the work over ticks.
- A server never learns a player's own motion. Derive speed from the position change between ticks.
- A numeric id from `world.block(pos)`, a callback or a stack changes on every remap, and mod ids sit above beta's
  256. Compare through `blockIs`/`blockTagged`. A block with more than 16 states has hidden page ids that only
  `world.is` and `nameOf` resolve.
- A vanilla texture string that names no sprite fails registration (names from `loader texturepack export`).
- A tag the port reads but nothing fills is empty, not an error. An item name in loot or a recipe that is not
  registered is dropped with a loader warning, not an error: `T/test.sh errors` shows it.
- A lang row beats a spec `name`. A name that depends on config or on the stack is an `ItemBehavior::name`.
- `LivingDrops` cannot see what falls. To change a mob's own loot use loot pools and conditions; to act on the fallen
  items, handle them at the end of the tick.
- Player data set on an entity does not survive death unless it is `player.setData` or a `.kept()` state. Worn
  extra-slot items do not drop on death by themselves: the port drops them in `LivingDeath`.
- A field added to a struct the mod already stores (tile, entity, player, world or component data) needs
  `#[serde(default)]`, or old saves lose that state.
- Nothing kept in a `static` or `thread_local` is saved or synced. World state goes where the State table says.
- After registration ends, registering anything fails with a message naming the call.
