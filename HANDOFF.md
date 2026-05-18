# Universal auto logistics handoff

Current design: the old manual/first-tier transport silo has been removed. The mod now exposes one logistics tier through `universal-orbital-dispatch`, which unlocks:

- `universal-auto-transport-rocket-silo`
- `universal-auto-cargo-landing-pad`

Runtime should be treated as auto-logistics-only. Do not reintroduce the deleted manual destination selector, manual launch limit, or `universal-transport-rocket-silo` prototype.

Key files:

- `prototypes/auto-logistics.lua`: defines the surviving technology, auto silo, auto pad, recipes, and items.
- `scripts/runtime/auto_logistics.lua`: shipment matching and launch preparation.
- `scripts/runtime/auto_logistics_requests.lua`: pad request reading, missing-request calculation, and silo requester-slot syncing.
- `scripts/runtime/auto_logistics_state.lua`: persistent auto logistics state.
- `scripts/runtime/launch_gate.lua`: launch readiness, cargo compatibility, pending launch tracking, and auto status text.
- `scripts/runtime/delayed_landing.lua`: delayed cargo pod handling after auto launches.
- `scripts/runtime/gui_auto.lua`: auto silo/pad GUI.
- `scripts/runtime/transit_gui.lua` and `scripts/runtime/transit_shipments.lua`: shipment display.

Verification command:

```bash
"/mnt/d/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio.exe" --mod-directory "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods" --dump-data
```

Important invariant: avoid using `disabled_by_script` as a generic waiting state. Matched auto shipments waiting for requester/logistic supply should soft-wait through `silo_state.pending_logistics` and useful custom statuses.
