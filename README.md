# Snake Clone

A Snake game whose grid, movement, pellets, collisions, score and auto-player
all live in **Plain Ada**, compiled to WebAssembly and drawn by one
self-contained page.

**Live page:** https://robertboettchersf.github.io/snake-clone/

[![SPARK Silver](https://img.shields.io/badge/SPARK-Silver-silver)](docs/SPARK.md)
GNATprove: no run-time errors possible in the Ada core (1 Gold-level check open).

The Ada core talks to the page with integers only. JavaScript draws the
canvas, wires keys, swipes and buttons, and writes the F9 / Auto-stop report.
It does not decide where the snake turns or where a pellet lands.

## Play

- **23×11** grid (253 cells), wall and self-collision deaths, 10 points per
  pellet, length grows by 1. A full clear is score 2500, length 253. Speed
  starts at 150 ms and drops by 2 ms per pellet, to a 50 ms floor at
  50 pellets. The current tick interval is shown next to **Length**.
- **Score**, **Length** and **Turns**, each with its best so far. The Turns
  best is the fewest turns used to reach the top score (a tie on score with
  fewer turns improves it). Bests are kept in the browser, keyed to 23×11
  so older 20×20 bests are not mixed in.
- Two seeds, both shown and editable: **pellet** placement and **behaviour**
  (auto-player tie-breaks only). Same seeds give the same run.
- The page opens waiting. Nothing moves until **Start** or **Auto**.
  A human Start (and a resume from Pause) shows **Get ready** and
  counts 3, 2, 1 on the board, about one second each, then the
  snake moves. Auto starts at once, with no countdown. After
  **Game over**, Start or Space begins a fresh run with the same
  seeds; bests are kept. Start becomes **Pause**; Pause during a
  countdown cancels it (back to the wait, or back to Paused if
  it was a resume). Space mirrors that button. **R** restarts and
  returns to the wait. Arrows or WASD (same headings) and a swipe
  on a phone steer only once a game has started, and set the first
  heading during the countdown. The countdown is plain text, with
  no animation. F9 pauses and downloads a report. Sound off,
  en-GB / de / es / fr.
- **Auto** starts a run at the ordinary pace (including the length
  speed-up) and becomes **Stop** while auto-play is running. Stop, or
  a death or win during Auto, downloads a `poncelet-report` v1 file
  (stamp, both seeds, score, length, turns, bests, fitness, action
  log, state hash, grid size, death reason, enclosed-area size, log
  cap, Debug toggle).
- **Debug** is a toggle, off by default on a fresh visit, remembered
  in the browser (a previously saved on or off is kept). With Debug
  on, Auto runs at full speed (as many ticks as fit in about 12 ms
  per animation frame, redraw once per frame) and shows a live
  moves/s figure. Human play always uses the ordinary speed-up, even
  if Debug is on.

The auto-player uses only what a player can see. It follows a 252-cell
near-cycle on the 23×11 board (253 is odd, so no Hamiltonian cycle; the
cell (23, 1) is omitted). A heading is taken only if the new head can
still reach its own tail (BFS), or if the step is the last pellet and
fills the board. Shortcuts stay in the forward cycle gap and never jump
over the tail; the omitted cell is taken by a tail-safe one-off when the
head is adjacent. While the snake is short, it takes a shortest grid path
that stays in that gap (and does not skip the pellet) if a virtual run
stays tail-safe, then blends back to cycle play as length grows. From
length 100 it only follows the cycle itself, so a late jump cannot leave
a hole that costs a full lap. Score ranks ahead of turns; turns break
ties. A finished run is ranked as `fitness = score × 100000 − turns`.

The cycle geometry, the gap rule, the report fields, and why v0.1 trapped
itself are in `docs/ALGORITHM.md`. How the project arrived at 23×11 after
shipping 20×20 by mistake is in `docs/HOW_WE_GOT_HERE.md`.

## Auto-player batch (v0.6 vs v0.7)

Native runs of 100 seed pairs `(k, k)` for `k = 1 .. 100` on the same
23×11 board, each played to a win, a death, or a 200 000-turn cap.
`first10` is the number of turns used to eat the first 10 pellets.
v0.6 is commit `b17ab15`. Earlier 23×11 batches, including v0.5, are
in `docs/HOW_WE_GOT_HERE.md`.

| | v0.6 (23×11) | v0.7 (23×11) |
|---|---:|---:|
| Mean score | 2500.0 | 2500.0 |
| Median score | 2500.0 | 2500.0 |
| Mean length | 253.0 | 253.0 |
| Median length | 253.0 | 253.0 |
| Mean turns | 10682.8 | 10469.5 |
| Median turns | 10584.0 | 10399.0 |
| Mean first10 | 165.5 | 165.5 |
| Median first10 | 164.0 | 164.0 |
| Wins | 100 / 100 | 100 / 100 |

Seeds **1/1**:

| | v0.6 | v0.7 |
|---|---:|---:|
| Score | 2500 | 2500 |
| Length | 253 | 253 |
| Turns | 11790 | 11042 |
| First 10 pellets | 146 | 146 |
| Result | won (board full) | won (board full) |

The default `./run-tests.sh` smoke asserts the grid is 23×11 (and not
square) and requires seeds 1/1 to fill that board and terminate. The
100-seed batch is `./run-batch.sh`.

## Size (v1.1 → v1.2)

v1.2 is the SPARK Silver release. Nothing visible changes: seeds 1/1
still win in 11,042 turns (state hash `2cf1315f`), the 100-seed batch is
unchanged (mean 10469.5, median 10399.0, 100/100) and a 200-run sweep
matched v1.1 turn for turn, hash for hash. The Ada grew by contracts and
loop invariants; the wasm module got smaller because `Position` lost its
default values (see `docs/SPARK.md`).

| | v1.1 | v1.2 |
|---|---:|---:|
| Ada `src/` lines | 1,348 | 1,392 |
| Ada `src/` bytes | 44,328 | 47,149 |
| of which `snake-auto.adb` lines | 505 | 534 |
| `web/template.html` lines | 738 | 738 |
| `docs/index.html` | 47,379 bytes | 46,431 bytes |
| Wasm module | 13,431 bytes | 12,719 bytes |
| GNATprove unproved checks | 46 | 1 |

## Build and test

Scripts work from a fresh clone. They expect GNAT 12.3 (or another warning-free
GNAT 14) on `PATH`. They never download a toolchain.

```sh
./run-tests.sh
```

That is a native `-gnata` smoke of the same sources as the wasm build
(`-gnat2022 -gnatwa -gnatwe`, statically linked). It checks the 23×11
grid, the 252-cycle, collisions, growth, scoring, both seeds, auto-player
determinism, and a seeds 1/1 full-board win.

```sh
# ADAWEBPACK defaults to ~/toolchains/adawebpack-24 and stops if it is missing
./build.sh
```

Then open `docs/index.html` (no server needed). GitHub Pages serves `docs/`
on `main`. Each deploy is two commits: sources first, then the built page.
Curl-verify the live URL and `version.txt` from raw GitHub before announcing.

## Layout

| Path | What it is |
|---|---|
| `src/snake.ads/.adb` | grid, snake, pellets, collisions, score, hashes, action log |
| `src/snake-auto.ads/.adb` | 252-cycle, forward-gap, early in-gap shortest path, endgame hold, behind-adjacent eat, tail-reach auto-player |
| `src/snake-api.ads/.adb` | integer exports the page calls (`sn_*`) |
| `snake_spark.gpr`, `run-prove.sh` | GNATprove project and run script for the core |
| `src/last_chance_handler.adb` | reports file and line to the host if a check fails |
| `tests/smoke.adb` | native `-gnata` smokes, including 23×11 and seeds 1/1 |
| `tests/batch.adb` | 100-seed native batch runner |
| `tests/native.adc` | test-build policy: skip loop invariants at run time |
| `web/template.html` | the page; `build.sh` fills in the module and the stamp |
| `docs/index.html` | the built page (one file, no CDN) |
| `docs/HOW_WE_GOT_HERE.md` | design history, including the 20×20 slip |
| `docs/ALGORITHM.md` | cycle, gap rule, fitness, report schema |
| `docs/SPARK.md`, `docs/gnatprove.out` | SPARK status, check counts, roadmap |
| `docs/WEB_SAFE.md` | web-safe checklist, ticked here |
| `docs/version.txt` | the same D-005 stamp as the page |

`SPARK_Mode` is on for the three core packages. GNATprove proves every
run-time check (Silver); one functional contract is left for Gold. See
`docs/SPARK.md` (`./run-prove.sh`, report in `docs/gnatprove.out`).

## Licence

MIT. Copyright (c) 2026 Robert Boettcher.
