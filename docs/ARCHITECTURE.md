# Jar Garden — Current Architecture

## Purpose

This document describes **how the current implementation is organized today**: ownership, data flow, invariants, and the usual place to make a change.

It is not the product-design source of truth. Product behavior belongs in `GAME_DESIGN.md`; milestone status belongs in `MVP_PLAN.md`; stable platform constraints belong in `PROJECT_CONTEXT.md`.

## System Overview

At a high level:

```text
Player input / lifecycle callbacks
            |
            v
        main.gd
     orchestration/UI
       /    |     \
      v     v      v
 GameState  GardenSimulator  LocalSave
 runtime    deterministic    persistence
 state      simulation
      \        /
       \      /
        v    v
 ContentCatalog + MvpTuning
 static content + prototype balance

Presentation:
PlantView / StallPanel / GardenJournal / GardenAlbum / JarDetails
GardenLight / GardenAudio / WaterEffects / Theme / localization
```

The important architectural property is that deterministic domain simulation can run without depending on live UI physics or arbitrary global state.

## `main.gd` — Application Orchestration

`main.gd` is the root controller for the main scene.

Responsibilities include:

- initialize/load `GameState`,
- request offline/foreground advancement through `GardenSimulator`,
- autosave and pause/resume handling,
- wire Water, Journal, Stall, photo and inspection actions,
- advance the visible and inactive gardens to the same checkpoint, then order shared discoveries by birth time,
- present unread news on a return, coordinate modal input and handle Android Back once per gesture,
- synchronize runtime plant state to `PlantView` instances,
- persist drag results,
- handle buy/sell/jar/environment actions,
- reconcile missing/changed content safely,
- apply environment/jar/HUD presentation,
- coordinate water presentation and toast/error UI,
- lock interaction when catch-up or save safety requires it.

Do not move deterministic simulation rules into `main.gd` merely because the UI triggers them. `main.gd` should orchestrate; domain rules should stay in their domain owner.

## `GameState` — Persistent Mutable Domain State

`GameState` owns the state that must survive save/load or participate in deterministic continuation.

Current responsibilities include:

- save schema version,
- simulation checkpoint and frozen timezone bias,
- persisted RNG state,
- plant instances and stable instance-ID sequence,
- pooled water level,
- coins and discovered variants,
- active/owned jars and environments,
- per-garden visitors, unread growth, discoveries, pinned clue, decoration, sanctuary and retained family links,
- shared wallet, collection, markings, purchases and audio preference,
- environmental spawn schedule,
- reproduction-pair progress,
- current-environment jar cultivation history,
- minimum-ecology recovery behavior,
- serialization/deserialization,
- schema migration and structural validation.

Schema 6 keeps the active garden at the root. The optional `other_garden` holds only its local fields. Each garden has its own spawn and introductory flags, dewdrop, guidance progress, RNG, stable ID prefix and simulation checkpoint. `visit_other_garden` transfers the single owning link and copies the sound preference. Both gardens share a wallet and arrays of purchases, discoveries, completed goals and photographed varieties. An inactive garden can earn a reward during catch-up. `order_new_discoveries` assigns credit to the earliest birth across both gardens, breaking simultaneous ties by stable ID.

Version 5 saves keep their existing visitor schedule, pair progress, RNG and coins. New introductory flags default to false and no rewards are applied retroactively. Version 4 and older supported migrations retain their previous handling of birth context and cultivation history.

`PlantState` owns age, normalized position, wetness, name, favorite flag, marking, reproduction counts, birth and parent context, lifetime and current-place exposure, and recent water history. A retired elder stays in the sanctuary. Sold parent snapshots are retained only along live or retired family lines. They consume neither active capacity nor simulation time.

### Invariant

State serialization and migration must remain deterministic, conservative, and backwards-compatible within the supported schema range. New persisted fields require explicit migration/default behavior and tests.

## `GardenSimulator` — Deterministic Elapsed-Time Simulation

`GardenSimulator` owns gameplay changes driven by time or deterministic simulation rules.

Current domains include:

- foreground/offline advancement,
- deterministic event batching/checkpoints,
- lifecycle advancement,
- water evaporation,
- wetness and submersion integration,
- exact day/night exposure accumulation,
- reproduction contact/progress/attempts,
- environmental spawning,
- mutation probability and recipe resolution,
- cultivation-profile classification,
- jar-capacity behavior,
- environment-change settlement,
- watering state effects.

The simulator accepts explicit state/tuning/catalog/jar/environment inputs instead of reaching into the scene tree. Preserve this property.

### Online/offline equivalence

A long offline advance and equivalent smaller foreground advances should produce the same deterministic state when given the same initial state and inputs. Tests treat this as a core invariant.

### Geometry without runtime physics

Visible plant hitboxes are authored through `PlantVisualDefinition`. Reproduction reconstructs equivalent deterministic convex geometry in canonical jar coordinates rather than requiring live `Area2D` physics during offline simulation. The live view projects this geometry into the actual bounds. The same small edge tolerance applies to contact after drag resolution and to the offline solver. `get_eligible_pairs` supplies each pair's active interval to the event loop, rings, inspection and clues. It assigns the introductory interval to the longest contact that can finish before either parent becomes an elder, breaking ties by stable resident order. Clues compare every matching pair and natural opportunity to show the earliest valid timer. `refresh_pairs` also drops stale progress when a pair separates or a jar fills.

## `ContentCatalog` — Static Content Registry

`ContentCatalog` is a Resource containing the static selectable content used by the prototype:

- plant variants,
- jars,
- environments.

It provides stable-ID lookup. Add content here/data resources rather than hard-coding large ID switches into UI or simulation logic.

Current prototype content includes 10 plant variants, 2 jars, and 3 environments.

Stable IDs matter because save data and recipes refer to them.

## `MvpTuning` — Prototype Balance and Rules Configuration

`MvpTuning` centralizes values that are intentionally expected to change during balancing, including:

- lifecycle durations,
- foreground/autosave timing,
- water and evaporation behavior,
- day/night boundaries/modifiers,
- reproduction timing/chance/limits,
- introductory visits and pairing, environmental spawn timing, crowding and placement sampling,
- mutation chance, recent care, light classification and rare markings,
- collection goals for decorations and the second garden,
- data-driven mutation recipes,
- initial economy values, journey payouts, discovery, dew and photo rewards.

Do not scatter duplicate balance literals through gameplay code when a tuning seam already exists.

Values in the prototype tuning Resource are **working balance**, not automatically permanent game-design commitments.

## Mutation Recipes

`PlantMutationRecipe` represents explicit data-driven mutation eligibility instead of a genetics engine.

A recipe can constrain:

- target variant,
- environmental-spawn vs reproduction source,
- environment,
- light profile,
- water/moisture/submersion profile,
- required parent variants,
- weighted selection between matching recipes,
- a separate expression chance, which also works for a single eligible recipe.

Natural births use the jar profile. Reproduction averages the two settled parent profiles. `WaterMemory` accumulates exact integrals for the current watering cycle independently of the full history. A pour or place change resets the cycle. Older saves fall back to the recorded history until a new cycle begins. Recent light is calculated over a bounded interval of the current place with the saved timezone bias. `moisture_forecast` searches for the next drier label using the same evaporation rate and integrated water history without advancing the clock or RNG. `_matching_recipes` supplies both regular mutation selection and the exception to the crowding penalty. The introductory Forest visit records a separate `first_dew` birth recipe.

`recipe_gap` is shared by selection and `clue_for`. It reports the next unmet requirement. A matching clue has no side effects and consumes no RNG.

## `LocalSave` — Persistence Boundary

`LocalSave` owns disk IO and save safety.

Current behavior includes:

- JSON local save,
- validation through `GameState`,
- temporary write then verification,
- last-good backup,
- invalid-save quarantine/preservation behavior,
- backup recovery,
- unsupported/newer-schema handling.

UI controllers should not recreate ad-hoc save-file logic.

Tests and headless main-scene smoke runs use isolated temporary save paths. The photo album is stored separately from the JSON and its backup.

## `PlantView` — Plant Presentation and Interaction

`PlantView` is the reusable presentation/interaction scene for both jar plants and preview rendering.

Responsibilities include:

- apply `PlantVariantDefinition` / `PlantVisualDefinition`,
- layered back/main/front textures,
- fallback white blob rendering when art is absent,
- lifecycle scale/motion presentation,
- wetness presentation,
- authored convex hitbox creation,
- mouse/touch tap, hold and drag separation, with the original center retained until initial layout,
- drag collision resolution,
- contact squeeze/tilt/rebound feedback,
- exposing stable collision geometry.

`plant_face.gdshader` animates authored facial landmarks and masks locked collection portraits. `PlantAccents` paints the markings, sleep bubbles, favorites, water reactions and glints. Each plant's phase and personality derive from its ID, independent of gameplay RNG. The visual scale of a friend in a sparse jar can increase while contact geometry and saved positions remain stable.

Visual-only animation must not mutate persisted plant positions.

Collection/Buy/Sell previews intentionally reuse the same plant presentation path rather than maintaining unrelated duplicate renderers.

## `PlantVisualDefinition` — Art and Collision Metadata

This Resource owns replaceable presentation data for a plant variant:

- optional back/main/front textures,
- visual offset/scale and face landmarks in source pixels,
- hitbox size/offset or authored convex polygon,
- lifecycle presentation scales,
- lifecycle motion periods,
- idle motion tuning.

The catalog's 10 prototype plants intentionally use 7 authored collision-silhouette families.

## `StallPanel` and `StallItemCard` — Collection/Economy UI

`StallPanel` owns presentation/navigation for:

- Collection,
- Market → Buy / Sell,
- Customize → Jars / Places.

It receives current state/catalog/tuning through refresh calls and emits request signals rather than directly owning persistence/simulation state transitions.

`StallItemCard` is the reusable responsive card presentation, including compact narrow-screen action layout.

Preserve the existing public signals when changing stall presentation unless an explicit API change is required.

## Journal, jar and photography

- `GardenJournal` renders return notes, live clues and forecasts, tappable family trees, names, the journey, garden rewards, the sanctuary and paginated photos. It emits requests to the main controller. The journal reuses `PlantView` for portraits.
- `JarDetails` draws pollen, visitor sparkles, pair hearts and seeds, jar trim and miniature previews for the stall and journal.
- `GardenAlbum` captures a rendered viewport after hiding UI for one frame. It owns local PNG storage and enumeration in the save's sibling `_photos` directory. Each save path has its own album. Both gardens in one save use it. The controller calls `GameState.reward_photo` only after a successful save.

## Water Presentation

Simulation water remains lightweight scalar state. Presentation is deliberately richer.

`WaterEffects` owns:

- smoothed visual water-level targeting,
- animated surface line,
- pour stream/drops,
- ripples, edge bubbles and the shared `water_glass.gdshader` mask for both layers.

The main scene has both rear and translucent foreground water layers so plant portions can visually read as submerged. Presentation must follow simulation state; it must not become a second gameplay state source.

## Environments

`EnvironmentDefinition` binds selectable environment metadata and layered art.

Current environments:

- Forest,
- Window Nook,
- Rainforest.

Each environment has far, mid, front and thumbnail textures, plus a local ambience loop. `GardenLight` adds tint, moonlight, motes, shafts of light or rain from the selected style and local light state. `GardenAudio` handles the selected loop, pour and discovery cues, mute and app suspension. Neither presentation system changes simulated water, weather or time.

Art provenance and deterministic preparation details belong in `assets/ART_ASSET_MANIFEST.md`.

## UI, Theme, Safe Areas, Localization

- `resources/ui_theme.tres` is the centralized shared visual Theme.
- Nunito font files and OFL license are checked into `assets/fonts/`.
- `SafeAreaContainer` centralizes safe-area inset calculations for relevant interaction/feedback layers.
- English and Simplified Chinese translation resources live under `localization/`.
- Player-facing text should use translation keys.

Responsive behavior is covered at multiple portrait viewport sizes and with enlarged UI text.

## Browser demo

The Web preset in `export_presets.cfg` exports the same main scene and resources with a single-threaded WebAssembly template. Web settings in `project.godot` select Compatibility rendering and streamed audio. The native targets keep their existing defaults.

`web/shell.html` owns the responsive portrait canvas, desktop help, fullscreen controls and optional side panels. The shell reads localized timers, the pinned clue and ordered catalog entries from `main.gd` through `JavaScriptBridge`. The game never passes raw saves or nicknames to the side panels. The panels never calculate game progress. The book toggle, fullscreen and narrow layouts hide the panels. `main.gd` connects browser tab visibility to the same checkpoint and catch-up code used for mobile pause and resume. `LocalSave` and the photo album continue using `user://`, backed by IndexedDB in the browser.

After canonical validation, `tools/export_web.sh` prepares the game and its page assets. `tools/test_web.cjs` runs the exported game under its project URL prefix in isolated Chrome contexts. It verifies portrait sizing, desktop panels, mobile visibility and the persisted water level after two pours separated by a reload. It then advances the isolated page clock to check the first discovery and reward. Playwright is only a test dependency.

Windows editor imports run serially because Godot 4.7.1 intermittently crashed on clean parallel imports. This setting only affects asset preparation.

## Test Architecture

Repository test scripts are standalone `SceneTree` entrypoints that exit 0 on success and nonzero on failure. This makes them directly runnable by agents/CI without an external testing framework.

Canonical suites currently include:

- `tests/content_asset_tests.gd` — catalog counts/IDs, artwork bindings/dimensions, silhouette families, jar-capacity invariant.
- `tests/environment_provider_tests.gd` — environment/time calculations.
- `tests/phase2_tests.gd` — lifecycle, state/save/migration, recovery, input basics; historical filename retained for now.
- `tests/mvp_simulation_tests.gd` — water, cultivation, reproduction, spawning, mutation, offline equivalence, serialization.
- `tests/living_garden_tests.gd` — opening pacing, shipped recipe reachability, recent care, migration, family, shared unlocks and offline equivalence.
- `tests/plant_visual_tests.gd` — layered/fallback visuals, hitbox/input geometry, drag collision, contact animation.
- `tests/main_integration_tests.gd` — real main-scene flows, economy/customization, save/restart, safety/catch-up behavior.
- `tests/journal_integration_tests.gd` — first-visit guidance, petting, touch pairing, journey rewards, return and family navigation, protected sales, camera bounds, album, two-garden restart and discovery order.
- `tests/main_visual_tests.gd` — responsive main UI, safe areas, art binding, localization, water presentation.
- `tests/stall_ui_tests.gd` — stall navigation, cards, responsiveness, accessibility sizing, public signals.

`tests/test_temp_paths.gd` is a helper, not a standalone suite.

Run all suites through `tools/validate.ps1` or `tools/validate.sh` rather than inventing a different list in task prompts.

## Where to Put Changes

Typical routing:

- New/changed durable product rule → `GAME_DESIGN.md` + relevant code/data/tests.
- Balance-only adjustment → `MvpTuning` or catalog Resources + targeted tests if invariant changes.
- New plant/jar/environment content → content Resources + localization + art manifest/assets when applicable + content tests.
- Time/water/reproduction/spawn/mutation logic → `GardenSimulator`/state data + simulation tests.
- Persisted field → `GameState`/`PlantState` + migration/round-trip tests.
- Save IO/recovery → `LocalSave` + save/integration tests.
- Plant interaction/presentation → `PlantView`/plant scene/visual Resource + visual/integration tests.
- Stall presentation → `StallPanel`/`StallItemCard` + stall UI/integration tests.
- Main orchestration → `main.gd` + main integration tests.
- Shared UI visual styling → `ui_theme.tres`/scenes, not scattered script constants when Theme supports the state.
- Agent validation workflow → `tools/validate.*` + `AGENTS.md`.

## Extraction Guidance

Some files are growing, especially simulation and integration tests. File size alone is not a reason to introduce new architecture.

When future work makes a responsibility independently useful, natural extraction seams include water simulation, reproduction/mutation, or presentation coordination. Prefer domain extraction over generic manager/service abstractions.

Tests are candidates for domain-based splitting when it improves focused iteration. Historical filenames such as `phase2_tests.gd` can eventually be replaced with domain names, but avoid renaming churn without a practical benefit.

## Documentation Ownership

- This file: current implementation ownership and architectural invariants.
- `GAME_DESIGN.md`: what the game should do/feel like.
- `PROJECT_CONTEXT.md`: slow-changing project constraints.
- `MVP_PLAN.md`: current status and roadmap.
- `ART_ASSET_MANIFEST.md`: production asset provenance/pipeline.
- `AGENTS.md`: agent routing/workflow contract.

If a fact is likely to change every few tasks, do not copy it into several documents.
