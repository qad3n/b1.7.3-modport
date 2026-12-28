# Extending the loader

Read this when a ledger row is in state `loader`. First prove the gap: `T/api.sh find` with the source's word and with
the beta word for it, then `T/api.sh sdk <file>` of the nearest system. Most gaps turn out to be another name.

The loader gives general builders, registries and callbacks. The feature itself stays in the mod: no mod's names,
rules or mechanics in the loader, no fixed size table and no narrow id field.

Paths are inside `b1.7.3_rewrite/`, `T/` is `tools/modport/`. A new host call:

1. Protocol: append the variant at the end of its group enum in
   `vendor/b1.7.3-modding-sdk/mod_protocol/src/abi/calls/<group>.rs` (`T/api.sh enum HostCall` lists the groups) and
   give it a row in the side table `mod_protocol/src/rules.rs`. Shared types live in `abi/shared.rs`, `abi/types.rs`
   and `spec.rs`. Spec structs travel as named data: a new field with a default is safe. Never reorder or remove
   enum variants.
2. Host: the match arm in `crates/modloader/src/host/world.rs` (runtime) or `host/register.rs` (register phase);
   larger systems in their own file. Templates are rows in `crates/modloader/src/entities.rs` or
   `content/templates.rs`.
3. SDK wrapper beside its siblings under `b173_api/src/`, exported in the prelude when mods use it everywhere.

A new event, when the game does something no event covers:

1. `EventKind` variant at the end, plus its `EVENT_NAMES` row and count, in `mod_protocol/src/abi/events.rs`; the
   marker in `event_types!` in `b173_api/src/events.rs`.
2. `GameEvent` variant in `crates/game/src/hooks/mod.rs`, fired by one line at the vanilla site
   (`crate::hooks::fire(..)` returns true when a mod canceled); behavior-neutral with zero mods.
3. Kind mapping and payload in `crates/modloader/src/gameevents.rs`; a row in `crates/modloader/hooks.toml`.

Example chain, `lightning_strike`: `EventKind::LightningStrike`, `GameEvent::LightningStrike` fired in
`entity_lightning_bolt.rs` before `onStruckByLightning`, posted as `EventData::Entity` in `gameevents.rs`.

Then, in this order:

1. Batch every open `loader` row of the group into one change, each `--game` build is slow.
2. `T/test.sh deploy <port> --game`, the one build that proves both the loader and the port.
3. Raise `api` in the port's `mod.toml` when the SDK's version went up (`T/api.sh version`).
4. Note the addition under "Loader additions" in `PORT_STATUS.md`, and where the workspace keeps loader notes
   (maintainer mode) or in `LOADER_CHANGES.md` (user mode).
5. Set the rows back to `todo` and build them.
