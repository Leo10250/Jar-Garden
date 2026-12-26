# Jar Garden — MVP Roadmap and Status

## Purpose

This document tracks **what is implemented now and what remains next**. It is not the product-design source of truth; normative behavior belongs in `docs/GAME_DESIGN.md`.

Status labels:

- **Implemented** — present in the current prototype and covered by meaningful executable validation.
- **Substantially implemented** — the intended MVP capability exists, with polish/content/tuning still expected.
- **Partial** — meaningful work exists but the phase is not complete.
- **Deferred** — intentionally not part of the current MVP.

The original phase history is retained because it explains how the vertical slice evolved, but agents must use the status below rather than treating every later phase as future work.

## MVP Question

The MVP should answer:

> Is the loop of caring + waiting + growth + reproduction + visible mutation + collection enjoyable enough to continue building?

The common creature is a cute white dumpling/blob with a face. Visible mutation/discovery is a major emotional reward.

## Phase 0 — Foundation

**Status: Implemented**

Implemented:

- Godot 4.7.x project using Mobile renderer and GDScript.
- Portrait mobile configuration and runnable main scene.
- Git-friendly scenes/resources/scripts.
- Local project structure for assets, resources, localization, tests, and tools.

Remaining:

- Device/export validation on real iOS and Android targets as the project approaches shipping quality.

## Phase 1 — Visual / Interaction Prototype

**Status: Implemented and expanded**

Implemented:

- central glass-jar stage,
- responsive portrait main screen,
- five initial common blob plants,
- touch/mouse plant dragging,
- Water, Journal and Stall actions,
- safe-area-aware UI,
- modern shared Theme and responsive HUD/action dock,
- production-prototype blob artwork and layered environment art.

The prototype no longer relies on generic green-circle/realistic-plant placeholders.

Remaining:

- ongoing animation/presentation polish based on playtesting,
- final-device visual tuning.

## Phase 2 — Plant State + Lifecycle + Save

**Status: Implemented**

Implemented:

- Young / Adult / Old lifecycle,
- centralized prototype durations,
- stable per-instance IDs and normalized positions,
- local JSON persistence,
- save schema and migrations,
- safe write/backup/recovery behavior,
- real elapsed-time advancement,
- persisted deterministic RNG state,
- birth context and cultivation history,
- online/offline-equivalence coverage.

Remaining:

- future schema migrations only as new persisted features require them.

## Phase 3 — Water

**Status: Implemented**

Implemented:

- Water action increases pooled jar water,
- two-dimensional direct-watering falloff,
- repeated watering/wetness accumulation,
- evaporation over elapsed time,
- exact wetness/submersion integration across offline intervals,
- partial/full submersion,
- visible rear water + foreground translucent water,
- animated water surface, pour, drops, and ripples,
- retargetable short water-level tween.

This remains a lightweight scalar model, not fluid physics.

Remaining:

- tuning and final visual polish based on playtesting.

## Phase 4 — Reproduction

**Status: Implemented**

Implemented:

- adult-only reproduction,
- elapsed contact progress,
- per-plant reproduction counts/limits,
- same-variant success modifier,
- variant reproduction difficulty,
- deterministic offline reproduction,
- authored visible hitbox geometry shared with reproduction contact logic,
- parent IDs/variant context recorded on offspring,
- capacity safeguards.

Remaining:

- balance tuning and additional content-driven reproduction rules only when design requires them.

## Phase 5 — Automatic Generation + Visible Mutation

**Status: Implemented**

Implemented:

- environmental spawn schedule,
- deterministic persisted RNG,
- capacity handling without spawn backlog bursts,
- common-plant fallback,
- mutation probability and data-driven recipe resolution,
- cultivation profiles using environment, moisture/submersion, light, source, and optional parent requirements,
- exact day/night duration calculation across arbitrary elapsed intervals,
- ten prototype variants using seven silhouette families,
- nine non-base prototype mutation recipes,
- a one-time welcome arrival for a new garden, a slower repeat schedule, longer adulthood and spaced placement,
- recent light and watering profiles, recipe-specific rarity and visible collectible markings,
- mystery silhouettes, pinnable clues, pairing hearts and time to the next attempt,
- return notes with new discoveries, growth and inspectable arrivals.

The current nine recipes are reachable in both jars. Keep the ten authored varieties for this MVP. Further variants should answer a need found in playtesting.

## Phase 6 — Collection + Stall + Economy

**Status: Implemented**

Implemented:

- discovered-variant tracking,
- Collection UI with discovered details and undiscovered hints,
- Market → Buy / Sell,
- Customize → Jars / Places,
- reusable responsive cards,
- custom segmented navigation over hidden native tabs,
- young/old low sale value and configured adult values,
- buying only discovered plant types,
- local coin persistence,
- jar/environment purchase and selection,
- names, protected favorites, linked family pages and permanent sanctuary retirement,
- persistence/reload integration tests,
- ecology-recovery safeguards preventing a permanently empty jar or free-plant coin exploit.

Remaining:

- economy tuning and usability polish from playtesting.

## Phase 7 — Expanded Environments and Jars

**Status: Implemented**

The MVP retains two jars and three places. Clear glass favors natural visitors, while the larger moss nursery favors pairs and holds water longer. Forest, Window Nook and Rainforest differ in evaporation, breeding or mutation opportunities, recipes, local ambience and light effects. The stall shows the jar or place and the trade-offs before purchase.

The journal adds three collection decorations, an unlockable second garden that grows alongside the first, and a private local photo album. These give the existing varieties and places further uses. No additional biome or jar material is planned until player feedback identifies a missing choice.

### Balance checks for Phases 5 and 7

These are deterministic simulation samples with the prototype Resources. They measure outcomes, while player enjoyment still needs human playtesting.

- **First visit.** In 1,000 new clear forest jars starting at noon plus offsets of 0–999 seconds, one pour and no dragging gave six residents after one hour. 338 found Leaf Cap. After eight hours the mean was 7.68 residents, with no full or entirely old jars. At 24 hours, 423 were full and 36 contained only elders. Check how daily visitors use the sanctuary and market.
- **Discovery.** Across 180 starting seconds per recipe and jar, each of the nine recipes produced a discovery under matching care. The setup follows `_try_recipe` in `tests/living_garden_tests.gd`. Glow Pod appeared in 13 of 180 targeted trials in each jar. A recipe's weight alone could not control rarity when it was the sole match.
- **Jars and places.** In 200 starts per combination at 09:00 plus offsets of 0–199 seconds, with one pour and the same pair together, 11.5–16.5% of clear jars filled within eight hours. No moss jars filled. Forest visitors averaged 2.77 in clear glass and 2.23 in moss. A single pour yielded no rainforest discoveries in this sample, so the stall points players toward deeper water.
- **Mobile interaction.** The Android emulator exercised actual touch input, cold restart, welcome, pairing, favorites, photos and system Back. It used the OpenGL fallback because the emulator's Vulkan queue failed to present. Desktop rendering used the Mobile renderer. Physical iOS and Android testing remains open.

## Phase 7.5 — Browser Demo and GitHub Pages

**Status: Implemented**

- The README links to a portrait web build with desktop mouse and mobile touch controls.
- Browser-local saves, return progress, audio and photos use the same game systems as mobile.
- Pull requests to `main` and pushes to `main` run canonical validation, a release export and browser tests. Only a passing push build on `main` publishes to GitHub Pages.

Physical iOS Safari and Android testing remain part of device validation.

## Phase 8 — Real Weather

**Status: Deferred**

Not part of the current MVP.

Before implementation, explicitly decide:

- how user location is handled,
- weather source/provider,
- privacy and permissions UX,
- offline fallback/caching,
- how real weather maps into game mechanics without undermining deterministic/local behavior.

Do not add an external weather API before those decisions.

## Current Vertical-Slice Priorities

The project is no longer waiting for core systems to be built. Near-term work should favor:

1. watching first-time and daily players use the care → wait → discovery loop,
2. tuning lifecycle/water/spawn/reproduction/mutation/economy values,
3. presentation and interaction polish,
4. real-device mobile validation,
5. focused content iteration based on observed player experience,
6. keeping deterministic simulation/save invariants intact,
7. keeping documentation and executable validation synchronized.

Do not respond to this roadmap by rebuilding already implemented phases.

## Explicitly Deferred Unless Requested

- account system,
- backend,
- cloud save,
- multiplayer/player trading,
- ads,
- IAP,
- analytics,
- push-notification pressure loops,
- complex auction system,
- realistic genetics,
- realistic fluid simulation,
- complex temperature simulation,
- anti-clock-cheat,
- hundreds of variants,
- complicated procedural character generation,
- speculative service/manager architecture.

## Development Philosophy

Each change should remain runnable and reviewable.

Prefer:

```text
small coherent task
-> inspect relevant implementation/tests
-> change the owning code/data
-> update durable tests/invariants
-> run tools/validate.*
-> playtest when presentation/feel matters
-> update the owning doc if the contract/status changed
```

Do not implement future systems merely because they are mentioned here.
