# Transport Rocket Silo for Space Age

## TL;DR
> **Summary**: Add a new `transport rocket silo` mod entity for Factorio 2.0 + Space Age, based on vanilla `rocket-silo`, that stores a per-silo target planet, auto-launches only when vanilla launch conditions pass and the target is valid, and routes cargo to the selected discovered planet using official cargo-pod destination behavior.
> **Deliverables**:
> - Greenfield Factorio mod bootstrap for `Universal`
> - New silo/item/recipe/locale definitions
> - Per-silo runtime target storage and GUI selector
> - Automatic launch gating with localized error feedback
> - Official cargo-pod handoff to destination surface
> - Persistence, multiplayer-force safeguards, and manual QA evidence
> **Effort**: Large
> **Parallel**: YES - 3 waves
> **Critical Path**: 1 → 4 → 5 → 7 → 8 → 9 → F3

## Context
### Original Request
Create a mod that allows building a transport rocket silo on a planet surface. The building should be based on vanilla `rocket-silo`, add a `target planet` selector, and when the rocket becomes ready and vanilla launch logic allows it, launch cargo to the selected planet and create a cargo pod on the destination planet.

### Interview Summary
- Platform: Factorio 2.0 + Space Age
- Repository state: greenfield empty mod directory
- Scope choice: create a new building; do not modify vanilla `rocket-silo`
- Destination rule: only discovered planets are selectable
- Invalid target rule: block launch and show player-visible feedback
- Launch mode: auto-launch when ready
- Delivery rule: use vanilla cargo-pod destination behavior exactly; if a landing pad is available, let official logic use it; otherwise allow official fallback/random landing behavior
- Verification rule for v1: keep scope minimal and rely on repeatable manual QA evidence instead of adding CI/test framework

### Metis Review (gaps addressed)
- Added a mandatory API-validation slice before broad runtime coding
- Explicitly narrowed v1 scope to avoid blueprint support, compatibility work, and custom landing simulation
- Added multiplayer/force rules, stale-target handling, save/load coverage, and concurrent-silo coverage
- Added hard guardrail: use official `CargoDestination` routing instead of hand-rolled landing logic

### Assumptions to Validate First
- `on_rocket_launch_ordered` is early enough to inspect and redirect the transport cargo flow for this custom silo
- Official `CargoDestination` surface routing preserves vanilla landing-pad/fallback behavior when no explicit landing position is provided
- The runtime API exposes a force-scoped notion of discovered planets/surfaces suitable for filtering the selector
- The silo UI can be attached without modifying vanilla behavior globally; if entity-window augmentation is too brittle, the validated fallback is an entity-bound custom modal opened only while the player has the custom silo opened

## Work Objectives
### Core Objective
Ship a first-version Space Age transport-rocket mod that behaves like a dedicated logistics silo: one selected discovered planet per silo, automatic launch only when safe, and destination delivery delegated to official cargo-pod behavior.

### Deliverables
- `info.json`, `data.lua`, `control.lua`, and mod folder structure required to load the mod
- Prototype definitions for a new transport rocket silo entity, item, recipe, and localized strings
- Runtime storage keyed per silo for selected destination and validation state
- GUI flow for choosing a discovered planet from the current force-visible list
- Automatic launch gate that blocks launches with missing/invalid targets and emits localized feedback
- Launch-time cargo routing that assigns the selected destination surface through official cargo-pod APIs
- Cleanup, persistence, concurrency, and multiplayer-force handling
- Evidence files under `.sisyphus/evidence/` for every task QA scenario

### Definition of Done (verifiable conditions with commands)
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/info.json"`
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/data.lua"`
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/control.lua"`
- `grep -R "universal-transport-rocket-silo" "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal"`
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/.sisyphus/evidence/task-4-api-contract.txt"`
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/.sisyphus/evidence/task-7-valid-autolaunch.txt"`
- `test -f "/mnt/c/Users/lz950/AppData/Roaming/Factorio/mods/Universal/.sisyphus/evidence/task-9-multisilo-save-load.txt"`

### Must Have
- Separate custom silo; vanilla `rocket-silo` remains unchanged
- One stored target per silo entity instance
- Discovered-planet-only selector filtered by player force
- Automatic launch when ready only if target is valid at launch time
- Localized visible player feedback on blocked launch
- Official cargo destination assignment to the chosen surface with no custom landing simulation
- Runtime cleanup on mining/destruction and state persistence across save/load

### Must NOT Have (guardrails, AI slop patterns, scope boundaries)
- No modification of vanilla `rocket-silo` prototypes or global rocket behavior
- No custom cargo-pod physics, random-landing logic, or landing-pad selection algorithm
- No blueprint/copy-paste/ghost-tag support in v1 unless the task explicitly adds it later
- No CI, test framework bootstrap, or compatibility layer work in v1
- No force-leaking destination list; always resolve selectable planets per querying player/force
- No hidden silent launch failures; every blocked launch path must surface localized feedback and preserved cargo state

## Verification Strategy
> ZERO HUMAN INTERVENTION - all verification is agent-executed.
- Test decision: none for automated framework; use task-sliced manual QA evidence and file/log assertions
- QA policy: Every task includes explicit happy-path and failure-path scenarios with evidence output
- Evidence: `.sisyphus/evidence/task-{N}-{slug}.{ext}`
- Runtime validation method: launch Factorio with the mod enabled in a tmux-backed session, execute predefined console/setup steps, and capture logs/screenshots/text notes as evidence

## Execution Strategy
### Parallel Execution Waves
> Target: 5-8 tasks per wave. <3 per wave (except final) = under-splitting.
> Extract shared dependencies as Wave-1 tasks for max parallelism.

Wave 1: bootstrap + prototype/runtime scaffolds (Tasks 1-3)

Wave 2: API contract + GUI + lifecycle plumbing (Tasks 4-6)

Wave 3: launch gating + destination routing + hardening (Tasks 7-9)

### Dependency Matrix (full, all tasks)
| Task | Depends On | Notes |
|---|---|---|
| 1 | none | Mod must load before any runtime proof work |
| 2 | 1 | Prototype clone depends on loadable skeleton |
| 3 | 1 | Runtime/storage scaffold depends on loadable skeleton |
| 4 | 1, 3 | API proof slice needs minimal runtime hooks |
| 5 | 2, 4 | GUI uses validated contract + custom silo identity |
| 6 | 3, 5 | Lifecycle wiring depends on runtime state + GUI ownership |
| 7 | 4, 5, 6 | Launch gate needs exact validity rules and stored target state |
| 8 | 4, 5, 7 | Launch routing must use validated launch event and valid destination |
| 9 | 5, 6, 7, 8 | Hardening depends on complete behavior |
| F1-F4 | 1-9 | Final verification only after all implementation tasks complete |

### Agent Dispatch Summary (wave → task count → categories)
| Wave | Tasks | Recommended Categories |
|---|---:|---|
| 1 | 3 | quick, quick, unspecified-high |
| 2 | 3 | deep, unspecified-high, unspecified-high |
| 3 | 3 | unspecified-high, deep, unspecified-high |
| Final | 4 | oracle, unspecified-high, unspecified-high, deep |

## TODOs
> Implementation + Test = ONE task. Never separate.
> EVERY task MUST have: Agent Profile + Parallelization + QA Scenarios.

- [x] 1. Bootstrap Space Age mod skeleton

    **What to do**: Create the minimum loadable Factorio mod structure for a greenfield repo: `info.json`, `data.lua`, `control.lua`, plus a predictable directory layout for `prototypes/`, `scripts/`, and `locale/en/`. Declare the Space Age dependency explicitly and choose a single internal naming prefix such as `universal-transport-rocket-silo` for all prototypes, runtime IDs, and locale keys.
    **Must NOT do**: Do not add optional tooling, CI, formatter config, compatibility shims, or placeholder features unrelated to this silo flow.

    **Recommended Agent Profile**:
    - Category: `quick` - Reason: straightforward bootstrap with clear file inventory
    - Skills: `[]` - no special skill required
    - Omitted: `[/git-master]` - no git work required at task level

    **Parallelization**: Can Parallel: YES | Wave 1 | Blocks: [2, 3] | Blocked By: []

    **References** (executor has NO interview context - be exhaustive):
    - Plan context: `.sisyphus/plans/transport-rocket-silo.md:16-87` - confirmed requirements, decisions, and scope boundaries
    - Runtime docs index: `https://lua-api.factorio.com/stable/index-runtime.html` - confirms runtime stage references for later control logic

    **Acceptance Criteria** (agent-executable only):
    - [ ] `info.json` exists and declares Factorio 2.0 + Space Age dependency
    - [ ] `data.lua` and `control.lua` both exist and the mod can be loaded without syntax errors
    - [ ] Internal prefix naming is consistent across bootstrap files

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Bootstrap files present
        Tool: Bash
        Steps: Run `test -f info.json && test -f data.lua && test -f control.lua && test -d prototypes && test -d scripts && test -d locale/en`
        Expected: Command exits 0
        Evidence: .sisyphus/evidence/task-1-bootstrap.txt

    Scenario: Missing dependency rejected before task completion
        Tool: Bash
        Steps: Run `grep -n "space-age\|Space Age" info.json`
        Expected: Output contains the declared Space Age dependency line; absence is a failure
        Evidence: .sisyphus/evidence/task-1-space-age-dependency.txt
    ```

    **Commit**: YES | Message: `chore(mod): bootstrap universal space-age skeleton` | Files: [`info.json`, `data.lua`, `control.lua`, `prototypes/**`, `scripts/**`, `locale/en/**`]

- [x] 2. Define the transport rocket silo prototypes

    **What to do**: Clone the vanilla `rocket-silo` into a new entity prototype plus matching item/recipe/recipe unlock/localized name entries. Preserve core visuals and behavior where possible, but give the new entity its own prototype names so vanilla silos remain untouched. Keep the first pass visually vanilla-based; new art is out of scope.
    **Must NOT do**: Do not overwrite `data.raw["rocket-silo"]["rocket-silo"]`, do not alter vanilla recipes, and do not add custom cargo-pod prototypes unless API validation later proves they are required.

    **Recommended Agent Profile**:
    - Category: `quick` - Reason: mostly deterministic prototype duplication work
    - Skills: `[]` - no special skill required
    - Omitted: `[/frontend-ui-ux]` - no UI design work at prototype stage

    **Parallelization**: Can Parallel: YES | Wave 1 | Blocks: [5] | Blocked By: [1]

    **References** (executor has NO interview context - be exhaustive):
    - Prototype target: vanilla `rocket-silo` - copy behavior, not identity
    - Requirement source: `.sisyphus/plans/transport-rocket-silo.md:16-87` - separate building, vanilla-based, minimal v1
    - Guardrail: `.sisyphus/plans/transport-rocket-silo.md:49-56` - vanilla behavior must remain unchanged

    **Acceptance Criteria** (agent-executable only):
    - [ ] A new silo prototype exists with a unique `universal-*` name
    - [ ] A craftable/buildable item and recipe exist for the new silo
    - [ ] Locale text exists for entity, item, recipe, and blocked-launch messages introduced so far
    - [ ] Vanilla `rocket-silo` prototype names and recipe remain unmodified

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Custom silo identifiers exist
        Tool: Bash
        Steps: Run `grep -R "universal-transport-rocket-silo" .`
        Expected: Output includes prototype, item, recipe, and locale references
        Evidence: .sisyphus/evidence/task-2-prototypes.txt

    Scenario: Vanilla rocket silo not overridden
        Tool: Bash
        Steps: Run `grep -R 'data.raw\["rocket-silo"\]\["rocket-silo"\].*=\|name *= *"rocket-silo"' prototypes scripts control.lua data.lua`
        Expected: No override assignment to the vanilla prototype; any direct mutation is a failure requiring fix
        Evidence: .sisyphus/evidence/task-2-no-vanilla-override.txt
    ```

    **Commit**: YES | Message: `feat(prototypes): add transport rocket silo item recipe and locale` | Files: [`data.lua`, `prototypes/**`, `locale/en/**`]

- [x] 3. Build runtime state registry and entity lifecycle scaffold

    **What to do**: Implement a single runtime state model for transport silos keyed by entity unit number. Add initialization, save-compatible storage, registration on build/revive, cleanup on mining/destruction, and invalid-entity pruning hooks. Store at least: selected destination ID, last validation result, and optional last feedback tick to prevent spam.
    **Must NOT do**: Do not implement launch logic or destination routing yet; this task is only for durable state ownership and cleanup.

    **Recommended Agent Profile**:
    - Category: `unspecified-high` - Reason: runtime lifecycle correctness matters across many events
    - Skills: `[]` - no special skill required
    - Omitted: `[/playwright]` - game runtime logic, not browser work

    **Parallelization**: Can Parallel: YES | Wave 1 | Blocks: [4, 6] | Blocked By: [1]

    **References** (executor has NO interview context - be exhaustive):
    - Runtime docs index: `https://lua-api.factorio.com/stable/index-runtime.html` - event registry location
    - State requirements: `.sisyphus/plans/transport-rocket-silo.md:36-41` - one target per silo, persistence, cleanup
    - Metis guardrail: stale runtime state after entity removal must be explicitly handled

    **Acceptance Criteria** (agent-executable only):
    - [ ] Runtime storage table initializes on save start/load without nil errors
    - [ ] Building a custom silo registers state; mining/destroying it removes state
    - [ ] Invalid entity records are pruned during relevant lifecycle events or controlled validation passes
    - [ ] State schema clearly distinguishes custom transport silos from vanilla silos

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Lifecycle hooks exist for build and cleanup
        Tool: Bash
        Steps: Run `grep -R "on_built_entity\|on_robot_built_entity\|script_raised_built\|on_pre_player_mined_item\|on_robot_pre_mined\|on_entity_died" control.lua scripts`
        Expected: Output shows registration and cleanup hooks for custom silo lifecycle
        Evidence: .sisyphus/evidence/task-3-lifecycle-hooks.txt

    Scenario: State model excludes vanilla silo instances
        Tool: Bash
        Steps: Run `grep -R "rocket-silo" control.lua scripts`
        Expected: References guard on the custom transport silo name instead of applying to every vanilla silo; a global vanilla catch-all is a failure
        Evidence: .sisyphus/evidence/task-3-custom-silo-guard.txt
    ```

    **Commit**: YES | Message: `feat(runtime): add silo state registry and lifecycle scaffolds` | Files: [`control.lua`, `scripts/**`]

- [x] 4. Prove the launch and cargo-destination API contract

    **What to do**: Implement a narrow proof slice that confirms which runtime event and object path are correct for the custom silo launch flow in Factorio 2.0 + Space Age. Validate that the chosen hook can identify the custom silo launch, access the launch/cargo object needed for routing, and apply a `CargoDestination` targeting the destination surface without specifying a manual landing position. Record the validated contract in an evidence file and inline comments.
    **Must NOT do**: Do not finish the production feature in this task; do not add fallback custom landing logic; do not skip evidence capture.

    **Recommended Agent Profile**:
    - Category: `deep` - Reason: this is the highest-risk API uncertainty in the whole plan
    - Skills: `[]` - no special skill required
    - Omitted: `[/review-work]` - final review comes later, not during proof spike

    **Parallelization**: Can Parallel: YES | Wave 2 | Blocks: [5, 7, 8] | Blocked By: [1, 3]

    **References** (executor has NO interview context - be exhaustive):
    - Runtime docs index: `https://lua-api.factorio.com/stable/index-runtime.html` - event list includes `on_rocket_launch_ordered`, `on_rocket_launched`, and cargo-pod events
    - Event evidence from planning: `on_rocket_launch_ordered` is the preferred first candidate for pre-launch routing validation
    - Cargo destination docs: `https://lua-api.factorio.com/stable/concepts/CargoDestination.html` - surface destination with omitted position should prefer station if available, else default fallback behavior

    **Acceptance Criteria** (agent-executable only):
    - [ ] Evidence identifies the exact event used for the final implementation
    - [ ] Evidence identifies the exact runtime object/property path used to assign the destination
    - [ ] Evidence confirms no custom landing position is needed for vanilla-like landing-pad/fallback behavior
    - [ ] If the preferred hook fails, evidence names the fallback hook and reason

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: API contract recorded
        Tool: Bash
        Steps: Run `test -f .sisyphus/evidence/task-4-api-contract.txt && grep -n "event\|cargo\|destination\|surface" .sisyphus/evidence/task-4-api-contract.txt`
        Expected: Evidence file exists and states the validated hook/object path
        Evidence: .sisyphus/evidence/task-4-api-contract.txt

    Scenario: No custom landing simulation introduced
        Tool: Bash
        Steps: Run `grep -R "find_non_colliding_position\|random.*position\|math.random" control.lua scripts`
        Expected: No custom destination-position generation for cargo-pod landing exists; any such logic is a failure unless explicitly justified in the evidence file
        Evidence: .sisyphus/evidence/task-4-no-custom-landing.txt
    ```

    **Commit**: YES | Message: `test(runtime): validate rocket and cargo destination api contract` | Files: [`control.lua`, `scripts/**`, `.sisyphus/evidence/task-4-api-contract.txt`]

- [x] 5. Add the per-silo discovered-planet selector UI

    **What to do**: Implement the transport-silo-only UI flow for selecting a destination. Use the simplest stable presentation supported by the validated GUI approach: prefer attaching controls to the silo interaction flow; if that is too brittle, open a custom modal/screen linked to the selected custom silo. Populate options from the querying player's force-visible discovered planets only, persist the selection to the silo state, and show the current target in the UI.
    **Must NOT do**: Do not expose undiscovered planets, non-planet destinations, or global shared targets. Do not modify the vanilla silo UI for vanilla silo entities.

    **Recommended Agent Profile**:
    - Category: `unspecified-high` - Reason: GUI + runtime ownership + force filtering is moderately intricate
    - Skills: `[]` - no special skill required
    - Omitted: `[/frontend-ui-ux]` - functional Factorio GUI is enough; no visual redesign needed

    **Parallelization**: Can Parallel: YES | Wave 2 | Blocks: [6, 7, 8, 9] | Blocked By: [2, 4]

    **References** (executor has NO interview context - be exhaustive):
    - Requirement source: `.sisyphus/plans/transport-rocket-silo.md:16-87` - target planet selector, discovered planets only, visible invalid state
    - Multiplayer guardrail: `.sisyphus/plans/transport-rocket-silo.md:54-56` - no force leakage
    - API contract evidence: `.sisyphus/evidence/task-4-api-contract.txt` - must guide final GUI host choice if any event/UI constraint was discovered

    **Acceptance Criteria** (agent-executable only):
    - [ ] Opening a custom transport silo exposes a destination selection control
    - [ ] Only discovered planets for the player's force appear in the choices
    - [ ] Selecting a destination updates that silo's stored target only
    - [ ] Reopening the same silo shows the previously selected target

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: GUI stores and reloads target
        Tool: interactive_bash
        Steps: Launch Factorio in tmux, place one transport silo, open its UI, select a discovered planet, close and reopen the UI, then save textual notes of the displayed target into an evidence file
        Expected: The same target remains displayed after reopen
        Evidence: .sisyphus/evidence/task-5-gui-persistence.txt

    Scenario: Undiscovered planet not shown
        Tool: interactive_bash
        Steps: In a test save with at least one undiscovered planet, open the transport silo selector and record the visible options to an evidence file
        Expected: Undiscovered planets are absent from the option list
        Evidence: .sisyphus/evidence/task-5-discovered-filter.txt
    ```

    **Commit**: YES | Message: `feat(gui): add discovered planet selector for transport silo` | Files: [`control.lua`, `scripts/**`, `locale/en/**`]

- [x] 6. Harden silo lifecycle, stale target handling, and concurrent edits

    **What to do**: Finalize lifecycle behavior around the selector and state model: handle stale targets when a once-valid planet becomes invalid, define how concurrent player edits resolve, debounce repeated feedback, and ensure mining/destroy/load does not leave orphaned state. The chosen stale-target rule for v1 is: keep the stale target ID, mark it invalid, block launch, and require the player to select a new valid target.
    **Must NOT do**: Do not auto-clear targets silently and do not implement blueprint tag persistence in v1.

    **Recommended Agent Profile**:
    - Category: `unspecified-high` - Reason: race conditions and stale-state correctness need deliberate handling
    - Skills: `[]` - no special skill required
    - Omitted: `[/git-master]` - not a git-specific task

    **Parallelization**: Can Parallel: YES | Wave 2 | Blocks: [7, 9] | Blocked By: [3, 5]

    **References** (executor has NO interview context - be exhaustive):
    - Stale-target rule: retain invalid selection but block launch until reselection
    - Metis guidance: cover two players editing one silo, save/load between selection and launch, and stale entity cleanup
    - Scope boundary: blueprint/copy-paste support is out of scope for v1

    **Acceptance Criteria** (agent-executable only):
    - [ ] If a selected target becomes invalid later, the silo still stores it but treats it as invalid for launch
    - [ ] Mining/destroying a silo removes its runtime state
    - [ ] Two players editing one silo do not corrupt storage; last confirmed write wins deterministically
    - [ ] Save/load preserves state and invalid status correctly

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Stale target blocks but remains visible
        Tool: interactive_bash
        Steps: Select a valid target, alter test conditions so it becomes invalid, reopen the silo UI, and record the shown target plus invalid state message to an evidence file
        Expected: The old target is still shown, flagged invalid, and not auto-cleared
        Evidence: .sisyphus/evidence/task-6-stale-target.txt

    Scenario: Destroyed silo state cleaned up
        Tool: Bash
        Steps: Run a scripted or logged verification that after silo removal no orphaned registry entry remains; capture output to evidence
        Expected: State count decreases/removes the destroyed silo entry
        Evidence: .sisyphus/evidence/task-6-state-cleanup.txt
    ```

    **Commit**: YES | Message: `fix(runtime): harden selector lifecycle and stale target handling` | Files: [`control.lua`, `scripts/**`, `locale/en/**`]

- [x] 7. Block invalid launches and auto-launch valid ones

    **What to do**: Implement the runtime launch gate for the custom transport silo. When vanilla readiness/launch ordering is reached, inspect the silo state. If the silo has no target or an invalid target, prevent the transport-launch path from proceeding and emit a localized visible error while preserving cargo. If the target is valid, allow automatic launch without extra player input.
    **Must NOT do**: Do not affect vanilla silos, do not consume cargo on blocked launches, and do not require manual click confirmation once the custom silo is valid and ready.

    **Recommended Agent Profile**:
    - Category: `unspecified-high` - Reason: launch gating touches sensitive runtime behavior and failure handling
    - Skills: `[]` - no special skill required
    - Omitted: `[/frontend-ui-ux]` - feedback is localized utility UX, not front-end design

    **Parallelization**: Can Parallel: YES | Wave 3 | Blocks: [8, 9] | Blocked By: [4, 5, 6]

    **References** (executor has NO interview context - be exhaustive):
    - Validity rules: selected target exists, belongs to discovered-planet selector domain, and remains routable at launch time
    - Event choice: `.sisyphus/evidence/task-4-api-contract.txt` - authoritative hook selection
    - Feedback rule: blocked launch must show localized visible error and preserve cargo state

    **Acceptance Criteria** (agent-executable only):
    - [ ] A ready transport silo with no target does not launch and surfaces localized feedback
    - [ ] A ready transport silo with an invalid target does not launch and surfaces localized feedback
    - [ ] A ready transport silo with a valid target auto-launches without manual launch click
    - [ ] Cargo remains in place/accessible after blocked launch paths

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Missing target blocks launch
        Tool: interactive_bash
        Steps: Place and prepare a transport silo for launch without selecting a target; trigger the readiness condition and record the observed feedback and cargo state
        Expected: No launch occurs, cargo remains, and the localized missing-target feedback appears
        Evidence: .sisyphus/evidence/task-7-missing-target.txt

    Scenario: Valid target auto-launches
        Tool: interactive_bash
        Steps: Place and prepare a transport silo, select a valid discovered planet target, trigger vanilla-ready launch conditions, and record the result
        Expected: Launch proceeds automatically with no extra player click
        Evidence: .sisyphus/evidence/task-7-valid-autolaunch.txt
    ```

    **Commit**: YES | Message: `feat(launch): block invalid transport launches with feedback` | Files: [`control.lua`, `scripts/**`, `locale/en/**`]

- [x] 8. Route launched cargo to the selected destination surface

    **What to do**: On the validated launch hook, assign the cargo destination for the transport silo's launched cargo to the selected target planet surface using official `CargoDestination` behavior. Do not provide a manual landing position so the official logic can choose a landing pad if available or fall back to its default landing behavior. Ensure the routing only applies to the custom silo and the silo's current stored target.
    **Must NOT do**: Do not write a custom landing algorithm, do not redirect vanilla silos, and do not silently reroute to a different planet when the selected one is invalid.

    **Recommended Agent Profile**:
    - Category: `deep` - Reason: core feature depends on correct cargo routing semantics
    - Skills: `[]` - no special skill required
    - Omitted: `[/playwright]` - in-game runtime verification is sufficient

    **Parallelization**: Can Parallel: YES | Wave 3 | Blocks: [9] | Blocked By: [4, 5, 7]

    **References** (executor has NO interview context - be exhaustive):
    - Cargo destination docs: `https://lua-api.factorio.com/stable/concepts/CargoDestination.html`
    - API contract evidence: `.sisyphus/evidence/task-4-api-contract.txt`
    - Product rule from user: if landing pad exists, official logic should use it; otherwise let official random/default logic handle landing

    **Acceptance Criteria** (agent-executable only):
    - [ ] A valid launch assigns destination to the selected target surface
    - [ ] No explicit custom landing position is passed for default-routing behavior
    - [ ] A target surface with landing pad uses official pad routing behavior
    - [ ] A target surface without landing pad still receives cargo via official fallback behavior

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Landing pad destination honored
        Tool: interactive_bash
        Steps: Prepare a target planet with a cargo landing pad, launch from a transport silo with that planet selected, and record where cargo is delivered
        Expected: Cargo is delivered through the official landing-pad path on the selected target planet
        Evidence: .sisyphus/evidence/task-8-pad-routing.txt

    Scenario: No pad falls back to official landing behavior
        Tool: interactive_bash
        Steps: Prepare a target planet without a cargo landing pad, launch from a transport silo with that planet selected, and record where cargo lands
        Expected: Cargo still arrives on the selected target planet through official fallback/default behavior
        Evidence: .sisyphus/evidence/task-8-no-pad-routing.txt
    ```

    **Commit**: YES | Message: `feat(cargo): route valid launches to destination surface` | Files: [`control.lua`, `scripts/**`, `.sisyphus/evidence/task-8-*.txt`]

- [x] 9. Harden multi-silo, save/load, and multiplayer force behavior

    **What to do**: Complete the v1 runtime hardening pass. Verify and fix independent state for multiple silos launching near-simultaneously, save/load between selection and launch, and force-specific destination visibility in multiplayer. Capture known limitations explicitly if blueprint/copy-paste remains unsupported.
    **Must NOT do**: Do not broaden scope into full multiplayer permissions systems or add blueprint support just to satisfy hardening.

    **Recommended Agent Profile**:
    - Category: `unspecified-high` - Reason: this is a reliability/edge-case consolidation task
    - Skills: `[]` - no special skill required
    - Omitted: `[/review-work]` - final verification wave handles global review

    **Parallelization**: Can Parallel: YES | Wave 3 | Blocks: [F1, F2, F3, F4] | Blocked By: [5, 6, 7, 8]

    **References** (executor has NO interview context - be exhaustive):
    - Metis edge cases: two silos, two players, two forces, save/load between selection and launch
    - State model requirements: `.sisyphus/plans/transport-rocket-silo.md:36-41`
    - Scope boundary: blueprint/copy-paste support remains explicitly out of scope unless separately added

    **Acceptance Criteria** (agent-executable only):
    - [ ] Two transport silos with different targets maintain separate state and route cargo independently
    - [ ] Save/load preserves target state and launch behavior across a pending launch boundary
    - [ ] Force A does not see Force B-only undiscovered destinations in the selector
    - [ ] Any unsupported blueprint/copy-paste limitation is documented, not silently broken

    **QA Scenarios** (MANDATORY - task incomplete without these):
    ```
    Scenario: Two silos launch independently
        Tool: interactive_bash
        Steps: Build two transport silos, assign different valid targets, prepare both for launch, trigger readiness, and record both delivery outcomes
        Expected: Each silo launches to its own selected destination with no state cross-contamination
        Evidence: .sisyphus/evidence/task-9-multisilo-save-load.txt

    Scenario: Force visibility does not leak
        Tool: interactive_bash
        Steps: In a multiplayer or scripted multi-force test, compare selector options for two forces with different discovery states and record the results
        Expected: Each force sees only its own discovered planet list
        Evidence: .sisyphus/evidence/task-9-force-filter.txt
    ```

    **Commit**: YES | Message: `fix(runtime): harden save load multiplayer and multi-silo state` | Files: [`control.lua`, `scripts/**`, `.sisyphus/evidence/task-9-*.txt`, `README.md` if a limitations note is needed]

## Final Verification Wave (MANDATORY — after ALL implementation tasks)
> 4 review agents run in PARALLEL. ALL must APPROVE. Present consolidated results to user and get explicit "okay" before completing.
> **Do NOT auto-proceed after verification. Wait for user's explicit approval before marking work complete.**
> **Never mark F1-F4 as checked before getting user's okay.** Rejection or user feedback -> fix -> re-run -> present again -> wait for okay.
- [ ] F1. Plan Compliance Audit — oracle
- [ ] F2. Code Quality Review — unspecified-high
- [ ] F3. Real Manual QA — unspecified-high (+ playwright if UI)
- [ ] F4. Scope Fidelity Check — deep

## Commit Strategy
- Commit in small reversible slices that each expose a new verifier-visible capability:
    1. `chore(mod): bootstrap universal space-age skeleton`
    2. `feat(prototypes): add transport rocket silo item recipe and locale`
    3. `feat(runtime): add silo state registry and lifecycle scaffolds`
    4. `test(runtime): validate rocket and cargo destination api contract`
    5. `feat(gui): add discovered planet selector for transport silo`
    6. `feat(launch): block invalid transport launches with feedback`
    7. `feat(cargo): route valid launches to destination surface`
    8. `fix(runtime): harden save load multiplayer and multi-silo state`
    9. `docs(qa): record manual verification evidence and known limits`

## Success Criteria
- The mod loads in Factorio 2.0 + Space Age without changing vanilla `rocket-silo`
- A player can craft/build a distinct transport silo and set a discovered planet target per silo
- A silo with no target or an invalid target never launches and always gives visible localized feedback
- A silo with a valid target launches automatically once vanilla launch readiness is satisfied
- Cargo is delivered to the selected surface through official cargo-pod routing, using landing pads when available and official fallback behavior when not
- Save/load, mining/destruction, two-silo concurrency, and force-specific planet visibility behave correctly
