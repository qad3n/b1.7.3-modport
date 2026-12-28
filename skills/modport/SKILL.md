---
name: modport
description: Port a Minecraft Java mod (any version, jar or source) to the b1.7.3_rewrite mod loader as one .bmod for client and server. Use when the user says /modport, /port, "port this mod", hands over a mod jar to bring to beta 1.7.3, wants a started port continued, or wants a finished port audited against its source.
---

# Port a mod to the b1.7.3_rewrite loader

Java mods cannot run. A port is a Rust rewrite (wasm guest, `b173_api` SDK) that uses the decompiled mod as its spec:
take the mod apart into content, mechanics and data, then write each piece natively on the loader's registries. The
Java is a source of facts, not a structure to copy.

`T/` below is `tools/modport/`. Run everything from the workspace root, the folder holding `b1.7.3_rewrite/`, `ports/`
and `b1.7.3_modport/`, and write the path out: `tools/modport/ledger.sh aether next`. `<port>` is a mod id or folder.

## Where am I

**First command of every session, after every context compaction, and whenever unsure what is next:**

```bash
tools/modport/ledger.sh <port> next
```

It prints the saved position, the row counts and the next rows with their source file, line and loader hooks. The
ledger is the only record of progress. When it disagrees with a conversation summary, `PORT_STATUS.md` or your memory,
the ledger is right. Never open `ledger.tsv` itself, it is large.

- No port folder: start at step 1 of "The run".
- "no ledger.tsv" (a port from before the ledger): `T/ledger.sh <port> seed`, then follow "Auditing an existing port".
  No `reference/src` either: `T/decompile.sh <port> <jar>` first.
- Rows open: go on with "The loop" for the kind it shows.
- "nothing to build": prove what is left, then steps 5 to 7.

Save the position with `T/ledger.sh <port> now "<group done, what is half written, next step>"` after every group and
before every loader change. A session that ends without it leaves the next one guessing.

## The loop

One group at a time. A group is one kind in the ledger (blocks, items, recipes, ...) or about ten rows of a long one.

1. `T/ledger.sh <port> next` for the rows.
2. `T/api.sh find <word>...` for all of them in one call. Source method names work too.
3. For each row read the methods it lists, at the line it gives, and write the code. Copy the pattern from the exemplar
   that `references/mapping.md` names for it.
4. `T/ledger.sh <port> set <ids> built`.
5. One `T/test.sh deploy <port>` for the whole group, then one `T/modtest.sh run` with all its checks.
6. `T/ledger.sh <port> set <ids> proven "<how>"`, then `now`, then the next group in the same turn.

| State | Means |
|---|---|
| `todo` | not written |
| `loader` | waits for a loader addition |
| `built` | written, not proven |
| `ask` | waits for the user, the note is the question |
| `proven` | the note starts with `console:` (command and printed result), `read:` (source method = port function, and the rules and numbers compared) or `gate:` (the tool that shows it) |
| `eyes` | built, only a person can judge it (looks, sound, feel) |
| `form` | built in beta's form, the note says what was dropped |
| `out` | left out, the note names what beta lacks |

`out` is only for content beta has no place for. A feature that is hard, long or missing from the loader is `todo` or
`loader`.

## Operating rules

- **Tools before files.** Never read loader design or progress docs, guides or whole SDK files to orient. Open a file
  only at a line a tool printed. When `find` comes back empty try the beta word for it before calling it a loader gap.
- **Read the source once per row.** Only the methods the row lists and what they call. Never a class top to bottom "to
  understand the mod", never one already closed.
- **No work without a row.** Something the scan missed gets `T/ledger.sh <port> add <kind> <what>` first. A bug outside
  the group being built gets `add bug <what>` and waits for step 5.
- **Build once per group.** Write the whole group, then deploy. No `cargo check`, clippy or build in between, none after
  editing docs, and no second run of a check that passed on unchanged code.
- **Never stop early.** A turn ends only when every row is closed or in `ask`. A status report, a finished group or a
  loader gap is not an end.
- **Registered is not ported.** A block or item with a texture and a name but without its use, hit, tick or interact
  behavior is a missing feature. This is the commonest way a port ends up incomplete.
- **Report truthfully.** Say what was proven and how, and what was not. "One to one" may only be said of `proven` rows.

## When to ask

Only for these, as an `ask` row, while other rows go on:

- starting a test client (it opens a window on the user's desktop), or taking over another session's test server
- changing vanilla game logic beyond a generic hook line
- a beta substitute that changes what the player must gather or do. Build the closest beta-native choice and list it
  for confirmation
- any commit, push or `gh` write

Everything else has a default in this file: take it and note it once in `PORT_STATUS.md`.

## Porting rules

- **Complete content, native structure.** Every block, item, entity, dimension, structure, mechanic, GUI, HUD element,
  config option and piece of data ships, except what beta has no place for. Gameplay values (drops, costs, timings,
  spawn rates, cooldowns, durability) keep the source's numbers. Never cut or simplify a feature because the SDK route
  takes more work.
- **Names, tags and states, never ids.** Numeric ids and metadata are runtime handles, reassigned on every remap. No id
  cache (`ids.rs`), no comparing against looked-up numbers:
  - identity by name: `world.is(pos, "rubber_wood")`, `blockIs(block, name)`, `ItemRef::is`; place with `world.place`
    or `world.setBlockState`. A bare name means the mod's own namespace.
  - groups by tag: `world.tagged(pos, "minecraft:logs")`, `blockTagged`, `ItemRef::tagged`. Never a list of vanilla
    names. Use the seeded `minecraft:` and `c:` tags or add a `c:` tag, and put the mod's own content in the tags it
    belongs to, so other mods' content takes part.
  - variants by state: named properties on the block builder, read and written with `StateData`. No meta bit masks.
  - vanilla textures by sprite name: `minecraft:block/oak_leaves`, `minecraft:item/stick`, `minecraft:gui/icons`.
- **Everything goes through a registry.** Machines look up registered jobs instead of private tables. Items, fluids and
  energy move through capabilities, never by checking for the mod's own blocks.
- **The game stays vanilla.** Never change vanilla logic or content in `b1.7.3_rewrite` (`crates/game`,
  `crates/server`, vanilla files in `crates/client`). The mod reaches the game only through the loader API. Never
  replace a vanilla screen: extra UI is an overlay behind a toggle on the vanilla screen.
- **The mod adapts to beta.** Where beta lacks a system (enchanting, potion brewing, hunger, experience, creative mode,
  written books, leads, later blocks and mobs) use the closest beta behavior or leave the feature out, and note it once
  under "Beta differences". Never import later-version content into the game.
- **Only block kinds and forms beta has.** Re-skinned vanilla kinds (logs, stairs, slabs, fences, doors) follow beta's
  version, kinds beta lacks (walls, panes, carpets, fence gates) are left out. The lists are in
  `references/beta-forms.md`.
- **Source bugs.** Fix a plain bug (a flag never set, a counter that leaks, a loop that cannot end) and list it under
  "Source bugs fixed". Keep quirks players rely on (an unkeyed recipe letter that leaves a slot empty).

## The run

1. **Set up.** Pick the source version closest to beta (a beta ModLoader build over 1.7.10 over 1.12).
   `T/new_port.sh <modid> <jar> [name] [more archives]` makes the project, `assets.toml`, the decompile and the seeded
   ledger; pass every archive of a mod shipped in parts. When a tool misses a dependency run `T/doctor.sh`.
   - `reference/inventory.txt` starts with a warning about obfuscated names: get the mappings `doctor.sh` names and run
     `T/decompile.sh` and `seed` again before anything else.
   - Third-party art never enters the port or its `.bmod`. `assets.toml` builds the pack layout from the player's own
     download in `mods/<modid>_assets/` (format: `tools/rewrite/modloader-guide.md`, "Assets players supply"). Steps the
     generator cannot write go in the port's `tools/recipe.py`. Text the port writes itself is its own
     `assets/<modid>/lang/en_US.lang`. For testing, drop the download in the test game's `mods/<modid>_assets/` once.
2. **Triage the ledger** before writing code, with `stat`, `next <kind>` and `find`:
   - Close what beta has no place for in bulk: `set 'BlockWall*' out "beta has no walls"`.
   - Mark rows no loader system fits `loader`, after `T/api.sh find`.
   - Add rows for what the scan cannot see: rules inside a big handler, machine recipe tables, spawn lists, behavior
     that depends on config.
   - Write the decisions that shape the port under "Design" in `PORT_STATUS.md`: how machines, energy, dimensions and
     saved state map. Keep it short, it is what a later session reads to understand the code.
3. **Build the groups** in ledger order with the loop above. `references/mapping.md` says which loader system replaces
   which source construct. Every Java `blockID ==`, `instanceof`, metadata mask, private recipe map or hardcoded list
   becomes a name, tag, state or registry entry.
4. **Extend the loader** when the open group has `loader` rows: `references/extending.md`. Then return to the loop.
5. **Fix the `bug` rows.**
6. **Gates.** `T/test.sh deploy <port>`, then `T/gates.sh <port>` until no gate fails:
   - errors: no panic, trap, error or loader warning. A warning names content the loader dropped.
   - source names: each is ported, or named under "Beta differences" or in the ledger.
   - names, tags, states and registries: clean, or a hit that is right to stay is excused under "Audit exceptions" as
     `- <rule> <file>: <reason>`.
   - ledger: every source piece has a closed row.
   - recipe counts: explain every difference. When the source registers recipes in one list, compare both lists in
     order by pattern, result, count and damage with a script, not a read-through.
7. **Finish.** `cargo +nightly fmt` in the port, `cargo clippy` in `b1.7.3_rewrite` if the loader changed,
   `T/modtest.sh stop`. Update `PORT_STATUS.md`: "Beta differences", "Source bugs fixed", "Loader additions", "Not
   checked" (the `eyes` rows, multiplayer). Report the counts `T/ledger.sh <port> check` prints, the `eyes` rows for the
   user to look at, and in user mode the loader changes.

**Auditing an existing port:** `T/ledger.sh <port> seed`, then close each row by opening the source method and the port
function side by side (`read:`). `T/coverage.sh handlers <port>` lists the port's half. A registration or a number that
matches does not close a behavior row, and an earlier claim in `PORT_STATUS.md` that something was checked is no proof.
Build what is missing, then steps 5 to 7.

## Tools

Fix or extend tools in `b1.7.3_modport/tools/`, never inside a port.

| Tool | Use it for |
|---|---|
| `T/ledger.sh <port>` `next`, `now`, `set`, `add`, `find`, `stat`, `seed`, `check` | Progress, see above |
| `T/api.sh find <word>...` | First stop for any API question: signatures, callbacks, events, protocol variants, and the loader hook of a source method |
| `T/api.sh` `sdk <file>`, `spec <Struct>`, `enum <Name>`, `templates`, `events`, `console`, `hooks`, `version` | One SDK file's signatures (`world`, `register`, `screen`, `behavior`, `terrain`), a spec's fields, an enum's variants, and the lists |
| `T/test.sh deploy <port> [--game]` | Build, restart your test server with the port alone, print the start's errors. `--game` after any loader or SDK change, else the old binary runs |
| `T/test.sh errors` | Errors since the start, after each check chain |
| `T/modtest.sh run` | Many console commands from stdin in one call. `cmd <command>` for one, `status` for who runs what |
| `T/gates.sh <port>` | Every final gate |
| `T/coverage.sh registry <port> [kind]` | What the loader registered, from the last deploy |
| `T/py.sh convert_models.py --out src/models/generated.rs <Model.java>...` | ModelBase constructors to parts and boxes, never edited by hand |
| `T/py.sh recipe.py <jar> <modid> [--sheet <png> <names.txt> <to>]... [--url <page>]` | `assets.toml` again, from the port folder. `--sheet` cuts an old 16x16 grid sheet, names.txt lines are `<slot> <name> [span]` |

A check must prove a result: place the block and read it back, run the machine and read its output slot, summon the mob
and read `entities`. `T/api.sh console` has the syntax:

```bash
tools/modport/modtest.sh run <<'EOF'
loader column 0 10 10
loader fill 0 10 100 10 10 100 10 ic2:macerator
loader slot 0 10 100 10 0 minecraft:iron_ore 4
wait 20
loader tile 0 10 100 10
loader rows recipe ic2
EOF
```

Commands that take a player (`use`, `interact`, `give`, `tp`) need a joined client. Without one, prove an item's
behavior with `read:`. Looks are for the user: set the row to `eyes`. Take a screenshot (`T/modtest.sh shot`) only when
the user's own rules allow it and they agreed to a client.

The test server is shared. `deploy` and `stop` refuse one that another session started: give this session its own with
`MODTEST_HOME=<folder> MODTEST_PORT=<port>` on every call. Never pass `--force` without the user's word.

## Modes

Check once per session: `test -f .modport-maintainer`. With the marker (maintainer mode) the loader, SDK and kit repos
are the user's own; commit there when asked. Without it (user mode) loader and SDK changes stay in the working tree,
are logged in `ports/<modid>/LOADER_CHANGES.md`, and are never committed, pushed or sent upstream by any `gh` write.
Never create the marker.

Commit only when asked, one commit per feature or fix: a port holds Rust source, manifests, `assets.toml`,
`PORT_STATUS.md`, `ledger.tsv` and its own lang file, never third-party art, `reference/`, helper scripts or AI files.
