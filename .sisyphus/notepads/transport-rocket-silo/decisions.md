## 2026-04-26T15:23:22Z Task: session-init
- Use a separate transport rocket silo prototype based on vanilla `rocket-silo`.
- Only discovered planets are valid selector targets.
- Invalid or stale target blocks launch and shows player-visible feedback.
- Auto-launch when vanilla readiness conditions pass and target is valid.
- v1 excludes blueprint/copy-paste support and excludes CI/test framework setup.

## 2026-04-26T23:30:00Z Task 1: Bootstrap
- Internal naming prefix: `universal-transport-rocket-silo` (consistent across all prototype identifiers, item names, recipe names, locale keys).
- Prototype file strategy: data.lua requires from prototypes/transport-rocket-silo.lua (allows parallel task 2 work).
- Global state location: global.universal_transport_rocket_silo_state (keyed by entity unit_number later).
- Locale file format: single locale/en/locale.cfg with sections for item-description, entity-name, recipe-name.

## 2026-04-26T23:35:00Z Task 1 Scope Correction
- control.lua scope: entry point only; no runtime logic in Task 1 bootstrap.
- Locale naming convention: Factorio uses [item-name], [entity-name], [recipe-name] for bootstrap naming strings.
- Deferred work: global state table, lifecycle hooks, GUI, launch logic → Tasks 3-8.

## 2026-04-26T23:45:00Z Task 2: Prototype Strategy
- Clone-by-deepcopy approach preserves vanilla behavior and visuals in v1.
- Recipe results array uses explicit {type, name, amount} format for Factorio 2.0 compat.
- Blocked-launch feedback messages provisioned but not implemented in Task 2; Task 7 will wire them.

## 2026-04-26T23:55:00Z Task 3: Runtime State Shape
- Runtime schema records `silo_kind = "transport"`, `entity_name`, `selected_destination_id`, `last_validation_result`, and `last_feedback_tick` per custom silo.
- Lifecycle implementation lives in `scripts/transport_silo_runtime.lua`, with `control.lua` kept as a thin require-only entry point.

## 2026-04-27T00:05:00Z Task 3 Repair: Registration Merge Policy
- `register_transport_silo()` now fills missing defaults onto an existing unit-number entry rather than overwriting persisted fields during re-registration.
- `entity_name` is refreshed from the live entity while player-configurable runtime fields remain preserved.

## 2026-04-26T23:50:00Z Task 2 Repair: Recipe Unlock Decision
- Recipe unlock strategy: additive (table.insert to technology effects) vs. destructive (data.raw mutation).
- Chose additive for safety and compatibility; ensures vanilla technology remains usable and non-brittle.
- Vanilla rocket-silo technology ("rocket-silo") discovered via conditional check: if tech exists, extend effects array.
- This approach aligns with guardrail: no vanilla prototype mutation, only additive extension.

## 2026-04-27T00:25:00Z Task 4: Launch/Cargo API Decision
- Preferred launch hook for later Tasks 5/7/8 is `defines.events.on_rocket_launch_ordered`.
- Preferred destination assignment path is `event.rocket.attached_cargo_pod.cargo_pod_destination = { type = defines.cargo_destination.surface, surface = <SurfaceIdentification> }`.
- Fallback hook, only if launch-ordered proves insufficient for a specific custom-pod edge case, is `defines.events.on_cargo_pod_finished_ascending` using `event.cargo_pod.cargo_pod_destination`.
- Do not provide `position` in the normal transport-silo contract; later tasks must rely on official cargo-pod landing semantics, not custom placement.

## 2026-04-27T00:40:00Z Task 5: GUI Hosting / Filtering Decision
- Use a custom modal/screen instead of native entity-window augmentation; it is simpler and still bound to the opened custom silo through `on_gui_opened` + `player.opened` unit-number matching.
- Store only `selected_destination_id` on the silo record keyed by `unit_number`; transient dropdown option maps live in per-player GUI state and are destroyed when the UI closes.
- Treat `LuaForce:is_space_location_unlocked(planet_name)` on entries from `game.planets` as the selector source of truth for discovered planets in v1.

## 2026-04-26T15:57:03Z Task 6: Lifecycle hardening decisions
- Chosen stale-target rule implementation: preserve `selected_destination_id`, derive invalid/stale status in `last_validation_result`, and surface that status in the GUI instead of auto-clearing.
- Concurrent edit resolution: last confirmed dropdown write wins; after each write, rebuild every open selector bound to that silo so all players see the same authoritative value.
- Cleanup policy: direct unregister removes silo runtime state and all player GUI bindings for the silo; prune passes also remove orphaned GUI bindings left after load/config drift.

## 2026-04-27T01:20:00Z Task 7: Launch gating decisions
- Auto-launch for the custom silo is implemented in script by detecting `waiting_to_launch_rocket` and calling `LuaEntity.launch_rocket()` only after destination re-validation succeeds.
- Invalid/no-target launch states use script-side blocking plus localized visible feedback rather than clearing cargo or mutating the stored target.
- Keep Task 4's `on_rocket_launch_ordered` hook as the routing source of truth; Task 7 only decides whether launch may proceed and whether the custom launch should be auto-triggered.

## 2026-04-27T01:35:00Z Task 7 Repair: scope decision
- Remove all `on_rocket_launch_ordered` / cargo-pod destination logic from Task 7 so the task contains launch gating only.
- Defer every `cargo_pod_destination` assignment and `attached_cargo_pod` interaction to Task 8.

## 2026-04-27T02:00:00Z Task 8: routing decisions
- Implement Task 8 in `scripts/runtime/cargo_routing.lua` rather than expanding `launch_gate.lua`, preserving the focused runtime-module split requested by the user.
- Route only from the persisted validated silo target by calling `resolve_launch_destination_surface(rocket_silo, silo_state)` inside the launch-ordered handler.
- Assign only `{ type = defines.cargo_destination.surface, surface = destination_surface }`; do not pass `position` or any custom fallback landing data.

## 2026-04-27T03:10:00Z Task 9: hardening decisions
- Add a per-silo persisted `pending_launch_destination_id` field instead of any shared transient routing cache, so multi-silo launches and save/load around launch ordering stay isolated by `unit_number`.
- GUI force filtering stays based on the querying player's force, but hidden targets are no longer echoed back as stale dropdown/current-target entries to avoid cross-force destination disclosure.
- Blueprint/copy-paste support remains explicitly out of scope for v1 and is documented as a limitation rather than partially implemented.

## 2026-04-27T03:25:00Z Task 9 regression repair decisions
- Keep hidden stale targets visible in the GUI so Task 6's stale-target rule remains intact.
- Replace the hidden target's displayed name with generic locale text instead of the actual planet name for forces that have not unlocked it.
