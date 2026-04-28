## 2026-04-26T15:23:22Z Task: session-init
- Repository is greenfield; only `.sisyphus/` planning state existed before implementation.
- Platform target is Factorio 2.0 + Space Age.
- New building only; never modify vanilla `rocket-silo` behavior globally.
- Destination behavior must use official cargo pod routing semantics; no custom landing algorithm.

## 2026-04-26T23:30:00Z Task 1: Bootstrap
- Factorio mod bootstrap requires: info.json (metadata), data.lua (prototype loader), control.lua (runtime).
- Prefix `universal-transport-rocket-silo` chosen for all prototypes, items, recipes, locale keys.
- data.lua uses require() to load from prototypes/transport-rocket-silo.lua (deferred until task 2).
- control.lua initializes global state table on script.on_init and script.on_load.
- Locale strings use standard Factorio .cfg format with sections: [item-description], [entity-name], [recipe-name].
- All lifecycle hooks placeholders documented in control.lua for task 3+ implementation.

## 2026-04-26T23:35:00Z Task 1 Scope Correction
- control.lua must remain a minimal entry point in Task 1, NOT initialize global runtime state.
- Runtime state initialization (script.on_init, global table setup) belongs to Task 3.
- Task 1 control.lua is intentionally empty after module docstring, deferring all logic to later tasks.
- Locale sections must use correct naming: [item-name], [entity-name], [recipe-name] (NOT [item-description]).

## 2026-04-26T23:45:00Z Task 2: Transport Rocket Silo Prototypes
- Prototypes cloned using table.deepcopy() on vanilla rocket-silo entity, item, recipe.
- All identifiers renamed to "universal-transport-rocket-silo" consistently.
- Locale strings defined for entity, item, recipe, and blocked-launch feedback messages.
- Blocked-launch locale keys prepared (no-target, invalid-target, target-required) for Task 7 runtime logic.
- Vanilla rocket-silo not overridden; custom silo is a separate entity coexisting with vanilla.
- Evidence files generated: task-2-prototypes.txt, task-2-no-vanilla-override.txt.

## 2026-04-26T23:55:00Z Task 3: Runtime Lifecycle Scaffold
- Runtime state now lives in `global.universal_transport_rocket_silo_state.transport_silos`, keyed by entity `unit_number`.
- Registration/cleanup hooks are filtered by `entity.name == "universal-transport-rocket-silo"`, so vanilla silos stay untouched.
- Controlled pruning scans only the custom silo prototype and removes stale unit-number records during init/config/lifecycle paths.

## 2026-04-27T00:05:00Z Task 3 Repair: Save-Compatible Registration
- Re-scan registration must merge into existing silo state instead of replacing the full table, or saved destination/validation/feedback fields are lost on config change.
- Lifecycle evidence must list every hook actually registered, including `script_raised_revive` and `script_raised_destroy` when present.

## 2026-04-26T23:50:00Z Task 2 Repair: Recipe Unlock Linkage
- Initial Task 2 missed recipe unlock requirement from plan line 166.
- Implemented additive technology effect strategy: finds rocket-silo technology, extends effects with unlock-recipe entry.
- No mutation of vanilla prototype or technology; purely additive table.insert() approach.
- Recipe now discoverable via same progression path as vanilla rocket-silo.
- Evidence files updated to reflect unlock linkage verification.

## 2026-04-27T00:25:00Z Task 4: Launch/Cargo API Contract
- Strongest doc-backed hook for Space Age transport-silo routing is `defines.events.on_rocket_launch_ordered` because it still exposes both `event.rocket_silo` and the launched rocket object before descent logic is locked in.
- In that event, the cargo pod object path to mutate is `event.rocket.attached_cargo_pod`, and the destination field path is `event.rocket.attached_cargo_pod.cargo_pod_destination`.
- Runtime docs define the assignable field on the pod entity as `LuaEntity::cargo_pod_destination`, with a `CargoDestination` using `type = defines.cargo_destination.surface` and `surface = <SurfaceIdentification>`.
- `CargoDestination.position` should be omitted for cross-surface routing so official landing-pad / default fallback behavior stays in control instead of custom landing simulation.
- Community/staff evidence indicates `on_rocket_launched` is too late / unreliable for Space Age platform-style launches because `event.rocket.cargo_pod` may be nil there.

## 2026-04-27T00:40:00Z Task 5: GUI + Per-Silo Destination Persistence
- Stable GUI host chosen: a small custom `player.gui.screen` frame opened from `on_gui_opened` only when `event.entity.name == "universal-transport-rocket-silo"`; this avoids modifying vanilla silo UI globally.
- Per-player GUI session state is tracked separately from per-silo runtime state so multiple silos keep separate `selected_destination_id` values while each player only edits the silo they currently opened.
- Best available discovered-planet filter in this environment is `for planet_name, planet in pairs(game.planets)` plus `player.force:is_space_location_unlocked(planet_name)` and `planet.surface ~= nil`; this stays force-scoped and planet-only without needing non-planet space-location handling.

## 2026-04-26T15:57:03Z Task 6: Lifecycle hardening
- Stale target handling works best when validation is persisted separately from the stored target ID; clearing the target would lose the player's context and violate the plan.
- Multi-viewer GUI coherence is simplest if every confirmed selection rewrites all open selectors for the same silo from the authoritative silo record.
- Orphan GUI cleanup must happen both on direct silo removal and during broader prune passes after init/config reloads.

## 2026-04-27T01:20:00Z Task 7: Launch gate and auto-launch
- The safest local implementation path for Task 7 is a mod-owned tick gate that watches only `universal-transport-rocket-silo` entities when they reach `defines.entity_status.waiting_to_launch_rocket`.
- Re-validating the persisted destination immediately before launch preserves Task 6 stale-target semantics while letting valid silos auto-launch without extra player input.
- `defines.events.on_rocket_launch_ordered` remains the best place to assign `event.rocket.attached_cargo_pod.cargo_pod_destination`, so launch permission and destination assignment can stay split without touching vanilla silos.

## 2026-04-27T01:35:00Z Task 7 Repair: scope correction
- Task 7 must stop at launch gating; even doc-backed destination assignment belongs to Task 8 and cannot remain in Task 7 runtime code.
- The custom-silo-only tick gate is sufficient for Task 7 acceptance because it handles missing/invalid blocking, visible feedback, and valid-target auto-launch without cargo-pod routing.

## 2026-04-27T02:00:00Z Task 8: Cargo routing
- The cleanest Task 8 split is a dedicated `scripts/runtime/cargo_routing.lua` module that owns only `on_rocket_launch_ordered` handling, while `scripts/transport_silo_runtime.lua` stays thin and only wires dependencies/events.
- Reusing `resolve_launch_destination_surface()` keeps routing aligned with the same authoritative per-silo validation path used by the launch gate, so Task 8 does not invent a second destination source.
- Omitting `CargoDestination.position` is enough to preserve official landing-pad/default landing behavior; no extra routing logic is needed in the mod.

## 2026-04-27T03:10:00Z Task 9: Runtime hardening
- Near-simultaneous launches and save/load around launch ordering are safest when the validated destination is snapshotted onto each silo's own persisted state just before `launch_rocket()`, then consumed by the launch-ordered routing hook.
- Multiplayer force-leak prevention needs a distinction between silo-force validation for launch logic and querying-player-force validation for GUI visibility; sharing one validation result for both can expose hidden destination names across forces.
- Keeping the hidden-target UI neutral (`none/no target`) avoids selector leakage without changing the silo's stored destination or launch-time authority.

## 2026-04-27T03:25:00Z Task 9 regression repair
- Task 6 stale-target visibility must survive cross-force hiding: suppressing the hidden stale entry entirely breaks the established rule that stale targets remain visible and marked invalid.
- The safe compromise is to keep the stale hidden option and status visible, but swap the destination label for a generic non-revealing caption such as `hidden destination`.
