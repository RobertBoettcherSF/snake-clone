# SPARK roadmap

**Status: Silver (v1.2).** Flow analysis is clean and every run-time
check is proved: no overflow, range, index, division or precondition
failure is left. One functional-contract check is open (Gold, below).

`SPARK_Mode` is on for `Snake`, `Snake.Auto` and `Snake.Api` (spec and
body). GNATprove accepts all three. `last_chance_handler` is wasm glue
with an address clause, so it stays outside SPARK and is not in
`snake_spark.gpr`. No `pragma Annotate`, no `pragma Assume`, no
suppressed check or warning anywhere (the report counts 0 assumptions).

Run it with `./run-prove.sh` (needs `gnatprove` on `PATH`; it never
downloads a toolchain). The run below used GNATprove FSF 16.1.0 (Why3
1.8.2, CVC5 1.3.2, Z3 4.15.4, Alt-Ergo 2.6.1), `--mode=all --level=2
--timeout=10`, about 30 s wall time on this box. The full report is kept
in `docs/gnatprove.out`.

## What GNATprove rejected, and the fix

Constructs SPARK does not allow were rewritten before the first run:

- Functions with `out` or `in out` parameters: `Ahead`, `Next_Random`,
  `Shortest_In_Gap`, `Direct_Path_Safe`. They are procedures now, and
  `Ahead` sits on a pure `Step_To`.
- A function with a side effect: `sn_tick` stepped the global world and
  returned the event. It is a procedure now; the page calls
  `sn_last_event` for the outcome (the other exports are unchanged).
- An aliased call (`Take_Safe_Step (W, …, W.Food)`) that the compiler
  flagged; the parameter was dropped.

The first flow run on that code then reported seven "`Safe` might not
be initialized" checks (a loop filled the array) and an unused `out`
result. Both are fixed: `Safe` is an iterated aggregate and the
backtrack uses `Step_To`. Flow analysis now has 0 errors and 0
warnings.

## Counts: v1.1 and v1.2

| Check class | v1.1 total | v1.1 unproved | v1.2 total | v1.2 unproved |
|---|---:|---:|---:|---:|
| Initialization (flow and provers) | 88 | 0 | 69 | 0 |
| Non-aliasing | 1 | 0 | 1 | 0 |
| Run-time checks (AoRTE) | 121 | **29** | 91 | **0** |
| Assertions (loop invariants) | – | – | 34 | 0 |
| Functional contracts | 31 | 15 | 43 | **1** |
| Termination | 51 | 2 | 53 | **0** |
| **Total** | **292** | **46** | **291** | **1** |

v1.2: 118 checks by flow, 172 by the provers (CVC5, Z3, Alt-Ergo), 1
unproved, 0 justified, 0 assumptions. The totals do not line up row by
row because GNATprove inlines and unrolls small local subprograms and
counts the pieces; read the unproved column. Full report:
`docs/gnatprove.out`.

## How the 29 run-time checks were closed (v1.2)

No `Annotate`, `Assume`, suppression, clamp or fallback was added. Every
change keeps seeds 1/1 at 11,042 turns (state hash `2cf1315f`) and the
100-seed batch at mean 10469.5, 100/100 wins; a 200-run sweep (seeds k/k
and k/k+7) matched v1.1 turn for turn and hash for hash.

The four "high" items:

- `Rng_State.State` is now a `Seed_Value` (0 .. 2^31 - 1), so
  `Unsigned_32 (R.State)` cannot fail and `Next_Random` keeps the range.
- `Cycle_Index` has the post `0 .. Cycle_Cells - 1`; `Forward_Dist` and
  `In_Forward_Gap` require their arguments `On_Cycle`, and the callers
  (`Cell_In_Gap`, `Gap_Move`, `Direct_Move`) establish it. `Cell_In_Gap`
  now also tests `On_Cycle (W.Food)` before measuring to it; that case
  was already excluded by its caller, so nothing changes.
- `World.Length` is a `Body_Length` (3 .. 253), so `W.Segments
  (W.Length)`, `Len - 1` and the `Slide` precondition are free.
- `Store_Error` copies with `Text'First + (I - 1)` instead of forming
  `Text'First + N`.

Three further changes did most of the rest:

- **Derived state.** `World.Pellets` and `World.Won` were redundant: a
  pellet adds one cell, and the board is won exactly when the snake
  fills it. They are now `Pellets (W)` and `Has_Won (W)`, computed from
  `Length` (the hash mixes the same values). With that, `Step` knows a
  growing move happens only below 253 cells, and `Choose` requires
  `not Has_Won (W)`; `Tick` checks it before calling it.
- **Bounded BFS.** The three searches (`Reachable_Free`,
  `Can_Reach_Tail`, `Shortest_In_Gap`) are `for Iter in 1 .. Grid_Cells`
  loops that exit when the queue is empty. Every cell is dequeued at
  most once, so the bound is never the reason a search stops; it gives
  `Head_Q = Iter` and `Tail_Q <= 4 * Iter - 2` as invariants, which is
  why the queue (`Cell_Queue`) has `4 * Grid_Cells + 2` slots. The
  walk back in `Shortest_In_Gap` is bounded the same way. This also
  proves termination, so the two termination checks closed with it.
- **Counters.** `Empty_Count`, `Seen` and `Tie_Count` have loop
  invariants bounding them by the cells or directions scanned so far;
  `Mix` takes a `Natural`, `Enclosed_Area` is a `Natural`, and
  `Apply_Step`/`Slide` carry the posts that say how `Len` changes.

`Position` lost its default values (`Segments` and `Food` still have
them) and the queues use `Relaxed_Initialization`, which is a SPARK
aspect the prover checks (`Queue (I)'Initialized` is in the loop
invariants). Default-initialising the larger queue made the wasm
module 49,443 bytes; without it the module is 12,719.

The native test builds pass `-gnatec=tests/native.adc` (loop invariants
ignored at run time; contracts and assertions stay on) because the
`'Initialized` quantifiers made the 100-seed batch more than ten times slower.

## What is not closed

One check, a Gold item: the `Init` postcondition `W.Alive`. `Place_Food`
clears `Alive` when it finds no empty cell, and proving there is one on
a fresh three-cell snake needs a count of free cells (a statement about
body distinctness, see Gold 3). Nothing at run time depends on it.

## Order of work

**Bronze** (flow, no errors) and **Silver** (no run-time errors) hold.
Keep them green: run `./run-prove.sh` before every commit; it takes
about half a minute.

**Gold** (functional correctness), in this order:

1. `Init`: `W.Alive` (the one open check) needs "the board has an empty
   cell" for a short snake; add `Place_Food` a post that it never
   changes the length or the body, so the `Init` post chains through.
2. `Slide` and `Step`: head moves to the next cell, length grows by one
   exactly when a pellet is eaten (`Slide` already says so), `Turns`
   never decreases, a dead or won world does not move. Prove
   `Apply_Step` agrees with `Step` on a copy (a ghost lemma), so the
   auto-player's look-ahead is the real rule.
3. Body distinctness and "food is not on the body" as a World invariant
   kept by `Step`. With it, `Has_Won` and "empty cells = 253 - Length"
   become theorems instead of conventions.
4. `Choose`: the heading it sets is never the opposite of `W.Dir`
   (the smoke test's "auto never reverses", proved), and a heading it
   takes is `Is_Tail_Safe`.
5. `Can_Reach_Tail` and `Reachable_Free` against a ghost reachability
   definition. This is the hard one, last.

The fixed-seed and 100-seed results (turns, hashes) stay the regression
gate throughout; contracts must never change behaviour.
