# How we got here

A short history of this Snake clone, for a human or an AI coming to the tree
cold. Standing Ada/web rules live in the private ada-bot-brain; this file only
records what happened in *this* repo.

## Intent

Plain Ada core compiled to WebAssembly, one self-contained page on GitHub
Pages from `main` `/docs`. The engine decides movement, pellets, score and
the auto-player. JavaScript draws the canvas, wires input, and writes the
F9 / Auto-stop `poncelet-report`. The host ABI is integers only.

The intended board was **23×11** (253 cells, odd). Because 253 is odd, a
grid graph has no Hamiltonian cycle, so the auto-player was meant to follow
a **252-cell near-cycle** with safe shortcuts.

## v0.1 — a greedy player on the wrong grid

v0.1 shipped a **20×20** board (400 cells). That was a slip: a single
`Grid_Size : constant := 20` was used for both axes, the page drew an n×n
canvas, and nothing in the smokes asserted 23×11. The auto-player was a
greedy fitness of “eat if legal, else walk toward the pellet, keep some
free space.” Fitness was already `score × 100000 − turns` (score first,
turns break ties). Two seeds: pellet placement, and behaviour for
tie-breaks only.

On seeds 1/1 that player died at score 570, length 60, turns 867
(best turns 849), trapped late in a pocket.

## v0.2 — a 400-cycle that worked, still on 20×20

v0.2 kept 20×20. Because 400 is even, a true Hamiltonian cycle exists, and
the auto-player was given tail-reach BFS, virtual food look-ahead, a
compact-space term, and a late cycle. A first version entered the cycle
only at length 252 (a leftover of the 23×11 plan) and livelocked: greedy
shortcuts had taken the body off the cycle, then tail-follow looped
without eating.

The fix was a 400-cycle that matches the opening snake (reserved column
20, even rows going right), with **forward-gap** shortcuts from turn one:
only step to a neighbour that lies on the cycle between the head and the
tail, and only jump toward a pellet that itself sits in that gap. A 100-seed
native batch then won 100/100 and filled the board every time (score 3970,
length 400, mean turns 44073). Seeds 1/1 won in 42590 turns.

Robert’s own v0.2 Auto-stop report on seeds 1/1 confirmed that win
(stamp `v0.2 b20261126-1123 a2f6d83`, fitness 396957410). The report did
not include the grid size.

v0.2 was still the wrong grid. The README even argued that a 252-cycle
was “not required” because 400 is even — honest for that board, wrong
against the original 23×11 request.

## v0.3 — 23×11, 252-cycle, simpler auto-player

v0.3 changes the core, the ABI and the page to **23×11**, with a smoke
test that the grid is 23×11 and not square so the slip cannot recur
quietly. The auto-player follows a 252-cell near-cycle that omits (23,1),
keeps the forward-gap / no-jump-over-tail rule, and takes a tail-safe
one-off onto the omitted cell (the last pellet is always such a move when
the head is adjacent). Unused recovery (shortest-path look-ahead, stall,
hug/hole scoring) was dropped; the 23×11 batch did not need a fallback.
`Body_Store` was folded into `Body_Array`. Magic `Mid := 10` is gone;
the opening snake is named start cells that already lie on the cycle.

The action log has a fixed cap of 65536 (no heap). That covers a full
23×11 fill even if every pellet waited a whole cycle (~63k turns). If a
run still overflows, later moves are dropped and the report sets
`log_truncated`. The report also carries `grid_width`, `grid_height`,
`death_reason`, `enclosed_area`, and `log_cap`.

Batch scores and turns are **not directly comparable** to v0.2: the board
is smaller (max score 2500, not 3970). See the README table.


## v0.4 — shorter early game, same 23×11 cycle

Robert’s v0.3 Auto-stop report on seeds 1/1 (stamp
`v0.3 b20261126-1310 8a923fb`) confirmed a full clear in 18830 turns
(score 2500, length 253, fitness 249981170, log not truncated). Mid
and endgame already played well. The waste was at the start: the first
pellet sat at Manhattan 13 but 143 steps forward on the cycle, and was
eaten on turn 41; the first ten pellets used 214 turns against a
Manhattan sum of 102 (extra 112). Many early pellets had a tiny
Manhattan distance and a huge forward cycle distance, because with a
short snake the forward gap is almost the whole board and “food in the
gap” still means walking the long way around.

v0.4 keeps the 252-cycle and the forward-gap / no-jump-over-tail rule,
and while the snake is short takes a shortest grid path that stays
inside that gap and does not skip the pellet, after a virtual
tail-safety check. A gradual blend (always at length ≤ 60, only if the
cycle way is at least twice as long until 120) hands play back to the
same mid/endgame policy. An earlier idea — an unconstrained shortest
path plus a “rejoin the cycle after eating” check — cut early turns
further but livelocked: the virtual rejoin did not match live play, and
chained shortcuts left a body the gap rule could not recover.

`Compact_Length` (unused since the v0.3 simplification) is removed. The
100-seed batch still wins 100/100, now also reporting turns to the first
ten pellets. See the README table. The v0.3 README figure of 44,544
bytes for `docs/index.html` was a two-byte slip; the deployed v0.3 page
was 44,542 bytes.


## v0.5 — Debug toggle, Auto at full speed

v0.5 is a page change only. The existing Debug button is a toggle (on by
default, kept in `localStorage`). With Debug on, Auto bursts as many
ticks as fit in about 12 ms of each animation frame and redraws once;
a full clear takes a few seconds. A live moves/s figure is shown while
that is running. Human play is unchanged. F9 still opens the report
prompt. The F9 and Auto-stop reports record `debug`. The Ada core and
the 252-cycle auto-player are unchanged.


## v0.6 — endgame hold, fewer full-lap chases

Robert’s v0.5 Auto-stop report on seeds 1/1 (stamp
`v0.5 b20261126-1612 76b2ab2`, Debug on) confirmed the same 18,396-turn
clear as v0.4 (score 2500, length 253, fitness 249981604). Early play
was already tight (first ten pellets 146 turns vs Manhattan 98). The
waste was later: a grid-adjacent cycle jump leaves a hole behind the
head, and a pellet that lands in that hole is not in the forward gap,
so Auto walks almost a full 252-lap to come back. On that 1/1 run,
turns by start-of-chase length were:

- length ≤ 60: 1,686 turns (58 pellets)
- 61–120: 4,157 (60)
- 121–200: 7,618 (80)
- 201–252: 4,935 (52)

Of the 18,396 turns, 17,704 (96%) were on chases where the food was
not in the gap, including 22 chases of 200 turns or more.

v0.6 keeps the 60/120 early in-gap shortest path and, from length 100,
refuses those jumps (`Cycle_Next` only, plus the omitted-cell one-off).
On the same 1/1 seeds the clear drops to 11,790 turns; the first ten
pellets stay at 146, early (≤60) stays at 1,686, mid “food not in the
gap” turns fall from 7,443 to 95, and ≥200-turn laps fall from 22 to
5. Raising the midgame direct thresholds (120/200, or always-on) was
measured on the 100-seed batch and made mean turns *worse*. See the
README table.


## v0.7 — eat a behind neighbour after the hold

Robert’s v0.6 Auto-stop report on seeds 1/1 (stamp
`v0.6 b20261126-1707 b17ab15`, Debug on) confirmed the 11,790-turn
clear (score 2500, length 253, fitness 249988210). The hold had almost
removed mid-game “food in a hole” laps, but a few late pellets still
sat one cell beside the head and were not in the forward gap, so Auto
walked a nearly full 252-lap instead of eating. The largest remaining
share of the run was mid in-gap walking of the cycle (the price of not
opening new holes).

v0.7 keeps the 60/120 early in-gap path and the hold at length 100.
From that length, if the pellet is a direct neighbour of the head but
not in the forward gap, and the step is tail-safe, Auto eats it.
In-gap side neighbours are still refused, so the hold does not start
punching holes. On the same 1/1 seeds the clear drops to 11,042 turns;
the first ten pellets stay at 146. The official 100-seed batch stays
100/100 with mean 10,469.5 and median 10,399.0; first-10 is unchanged.
A longer shortest-path “dive” into a hole was measured on the batch
and could shave a few more mean turns, but caps of 6 or more livelocked
on some seeds, and a second path search grew the wasm module by several
kilobytes. The neighbour check keeps the module close to its v0.6 size.
See the README table.


## v0.8 — Start/Pause, Debug off by default

v0.8 does not change the Ada auto-player. Robert asked to bring Auto
back to the ordinary pre-v0.5 pace and to wait for an explicit start.

The page now opens paused: nothing moves until **Start** or **Auto**.
Start becomes **Pause**, Space mirrors the button, and **R** restarts
to the waiting state. WASD steers the same headings as the arrows,
and only once a game has started. Debug is off on a fresh visit so
Auto uses the length speed-up (150 ms down to a 50 ms floor). A
Debug value already saved in the browser is kept; the full-speed Auto
burst stays behind the Debug toggle. Labels are in en-GB, de, es and
fr. See the README size table.


## v0.9 — Get ready countdown, Start after Game over

v0.9 does not change the Ada auto-player. After Game over, Start or
Space begins a fresh human run with the same seeds; bests stay in
the browser. Every new human game, and a resume from Pause, first
shows **Get ready** and counts 3, 2, 1 on the board (about one
second each). Auto still starts at once. Pause or Space during the
countdown cancels it: back to the wait for a new game, or back to
Paused if it was a resume. Arrows, WASD or a swipe during the
countdown set the first heading. The overlay is plain text, with
no animation, including when the system asks for reduced motion.
Labels are in en-GB, de, es and fr. See the README size table.


## v1.0 — Smooth speed-up, speed on the HUD

The auto-player's turn counts are unchanged (seeds 1/1 still 11,042).
The tick interval is now `150 − 2 × pellets` milliseconds, with a
50 ms floor reached at 50 pellets (it used to drop 15 ms every 5
pellets). The current interval is shown next to **Length**, as
Speed / Tempo / Velocidad / Vitesse. See the README size table.

## v1.1 — Simplify, then SPARK_Mode

Features were frozen at v1.0, so v1.1 only simplifies. In the Ada
core, duplicated helpers were merged (`Imagine` and `Apply_Step` became
one step on a copy; `Slide` is shared with `Step`; the two death paths
in `Step` became one), leftovers were removed (`Is_Omitted`, the dead
`Direct_Blend_Length` branch, the unused `sn_restart`, `sn_set_seeds`
and `Error_*_Value`), and the auto-player's steps were split into small
named procedures. Behaviour is byte-identical: a 200-run sweep of
turns, hashes and log lengths matched v1.0, seeds 1/1 still take
11,042 turns and the 100-seed batch is unchanged. The page code
shares one `syncUi` for the Start/Pause/Auto/Debug labels and the
overlay, and the countdown helpers got shorter; a headless run of the
same script against v1.0 and v1.1 gave identical results.

`SPARK_Mode` is then on for `Snake`, `Snake.Auto` and `Snake.Api`.
SPARK would not take functions with `out` parameters or side effects,
so those became procedures; `sn_tick` is now a procedure and the page
reads `sn_last_event`. The proof push is a separate job; see
`docs/SPARK.md`. See the README size table (the wasm module shrank by
more than a third).

## v1.2 — SPARK Silver

The 29 open run-time checks from v1.1 are closed in code, with no
`Annotate`, `Assume`, suppression, clamp or fallback. The types do most
of it: the RNG state is a `Seed_Value`, `Length` runs 3 .. 253, and
`Pellets` and `Won` stopped being fields because they follow from
`Length`. The three breadth-first searches became bounded `for` loops
with invariants (which also proved the two termination checks), and
`Cycle_Index`/`Forward_Dist` got their on-cycle preconditions and a
range post. Seeds 1/1 still take 11,042 turns and the 100-seed batch is
unchanged; a 200-run sweep matched v1.1 hash for hash. One lesson: the
first version of the larger queue made the wasm module 49 KB because
`Position` had default values, so `Position` lost them and the queues
use `Relaxed_Initialization` (12.7 KB again). Open: one `Init`
postcondition, for Gold (`docs/SPARK.md`).

## Fitness, seeds, report, build

- Fitness of a finished run: `score × 100000 − turns`. Length is not a
  term; it only grows by eating (10 points per pellet).
- Pellet seed drives placement. Behaviour seed breaks auto-player ties
  only. Same seeds, same run.
- The page opens waiting. Start or Auto begins a run. Stop, or a death
  or win during Auto, downloads a `poncelet-report` v1 (see
  `docs/ALGORITHM.md` for the fields).
- Native smoke: `./run-tests.sh` (`-gnata -gnatwa -gnatwe`, gnatmake, not
  `gprbuild -P`). Batch: `./run-batch.sh`. Wasm: `./build.sh`, with
  `ADAWEBPACK` defaulting to `~/toolchains/adawebpack-24` and never
  downloading a toolchain.
- Pages deploys are two commits on `main`: sources first, then the built
  `docs/index.html` so the stamp can name the source SHA without a
  trailing `+`. Curl-verify the live page, `version.txt` from raw GitHub
  (not githack), and a commit-pinned githack URL of the built page.
