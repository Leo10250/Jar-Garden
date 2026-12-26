# Jar Garden

[![Play in Browser](.github/play.svg)](https://leo10250.github.io/Jar-Garden/)

Jar Garden is a relaxing 2D mobile collection/nurturing game built with Godot 4.7.x and GDScript. Players care for cute blob-like plant creatures in a glass jar, then observe growth, reproduction, environmental spawning, mutation, discovery, and collection over real elapsed time.

Open the game on a phone or desktop with WebGL 2 enabled. Start with **Water** in the Forest and watch for sparkles. Tap a blob to meet it, hold to pet it, or drag two adults together until a heart appears. Leave them close and check the journal for their family tree.

Tap the coins to see goals and rewards. You can afford your first new place by growing and discovering friends. The garden keeps growing while you’re away. On wide screens the book button hides or shows the side notes.

Your garden and photos stay in this browser on this device. Clearing site data or closing a private session can erase them.

## Development requirements

- Godot 4.7.x
- GDScript
- Mobile renderer for iOS and Android
- Compatibility renderer and matching Godot export templates for the web demo

## Open and Run

Open the repository root in Godot and run the configured main scene.

If using the command line, make sure Godot is available on PATH or set `GODOT_BIN` to the executable path.

## Validate

Windows PowerShell:

```powershell
./tools/validate.ps1
```

macOS/Linux:

```bash
bash ./tools/validate.sh
```

The validator imports/parses the project, runs all repository test suites in deterministic order, then performs a short headless main-scene smoke run. A failure returns a nonzero exit code.

## Browser build and publishing

Run the validator above, then use Bash (Git Bash on Windows) from the repository root:

```bash
bash tools/export_web.sh
python -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

Open [the local game](http://127.0.0.1:8000/). The export script also copies the page artwork, font and notices. The output in `build/web/` is ignored by Git.

[The Pages workflow](.github/workflows/pages.yml) validates pull requests to `main` and pushes to `main`. It builds a release and checks watering and save recovery in desktop and touch layouts. Only a successful push build on `main` publishes its tested files to GitHub Pages.

To repeat the browser checks locally with Chrome and Node.js 20 or newer, run these commands in Bash after exporting. The test starts its own temporary HTTP server.

```bash
npm install --prefix build/browser --ignore-scripts --no-audit --no-fund playwright-core@1.66.1
NODE_PATH=./build/browser/node_modules node tools/test_web.cjs
```

## Documentation Map

- `AGENTS.md` — coding-agent entrypoint, workflow, and routing rules.
- `docs/PROJECT_CONTEXT.md` — slow-changing platform/product constraints.
- `docs/GAME_DESIGN.md` — normative game-design intent and player-facing rules.
- `docs/ARCHITECTURE.md` — current code/data/test ownership and data flow.
- `docs/MVP_PLAN.md` — living implementation status and roadmap.
- `assets/ART_ASSET_MANIFEST.md` — production-prototype asset provenance and deterministic art preparation.

Do not treat the roadmap as the architecture or the architecture as product intent; each document has one owner role to reduce staleness.

## AI-First Development

The repository favors executable and data-driven contracts over duplicated prose:

- deterministic simulation lives outside UI code,
- prototype balance/content lives in Resources,
- save state has explicit schema/migrations,
- tests run as standalone headless Godot scripts,
- production art has provenance plus deterministic preparation,
- `tools/validate.*` is the canonical feedback loop.

When a durable rule can be tested, prefer adding/updating the test instead of creating another instruction document.
