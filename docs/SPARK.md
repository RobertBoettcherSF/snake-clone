# SPARK roadmap

`SPARK_Mode` is on for `Snake`, `Snake.Auto` and `Snake.Api` (spec and
body). GNATprove accepts all three. `last_chance_handler` is wasm glue
with an address clause, so it stays outside SPARK and is not in
`snake_spark.gpr`. No `pragma Annotate`, no `pragma Assume`, no
suppressed check or warning anywhere (the report counts 0 assumptions).

Run it with `./run-prove.sh` (needs `gnatprove` on `PATH`; it never
downloads a toolchain). The run below used GNATprove FSF 16.1.0 (Why3
1.8.2, CVC5 1.3.2, Z3 4.15.4, Alt-Ergo 2.6.1), `--mode=all --level=2
--timeout=10`, about three minutes wall time. The full report is kept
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

## Current counts (v1.1)

| Check class | Total | Flow | Provers | Unproved |
|---|---:|---:|---:|---:|
| Initialization | 88 | 88 | – | 0 |
| Non-aliasing | 1 | 1 | – | 0 |
| Run-time checks (AoRTE) | 121 | – | 92 | 29 |
| Functional contracts | 31 | – | 16 | 15 |
| Termination | 51 | 49 | – | 2 |
| **Total** | **292** | **138** | **108** | **46** |

Flow-only (`--mode=flow`): 140 checks, 138 proved, 2 unproved (the
termination ones below). Unproved by unit: `snake-auto.adb` 27,
`snake.adb` 16, `snake-api.adb` 2, `snake.ads` 1. GNATprove rates four
of them "high" (likely real gaps rather than prover limits):

- `Rng_State.State` is a plain `Integer`, so `Unsigned_32 (R.State)`
  can fail (`Next_Random`, `snake.adb`).
- `Forward_Dist` calls `Cycle_Index` (precondition `On_Cycle`) without
  proving its arguments are on the cycle (`snake-auto.adb`, line 92;
  eight more medium items on the same line).
- `W.Segments (W.Length)` in `Cell_In_Gap`: `Length` is not known to be
  at least 1 (`snake-auto.adb`).
- `Text'First + N` in `Store_Error` can overflow for a pathological
  string (`snake-api.adb`).

## Order of work

**Bronze** (flow, no errors) holds today. Keep it green: run
`./run-prove.sh --mode=flow` before every commit.

**Silver** (no run-time errors), target 0 unproved of the 29 + 2:

1. Types first. Give `Rng_State.State` a `Seed_Value`-like range and a
   `Next_Random` post that keeps it; give `Cycle_Index` a post
   (`0 .. Cycle_Cells - 1`) and put `On_Cycle` preconditions on
   `Forward_Dist`, `In_Forward_Gap` and `Cell_In_Gap`, then discharge
   them at the call sites in `Choose`/`Gap_Move`/`Direct_Move`. This
   clears the "precondition" and `Cycle_Index (To) - Cycle_Index (From)`
   overflow items (about 20).
2. A World validity predicate (`Length in Start_Length .. Grid_Cells`,
   `Pellets <= Length - Start_Length`, `Log_Count <= Max_Log`) as a
   `Pre`/`Post` on `Init`, `Step`, `Place_Food`, `Slide`, `Choose`.
   This clears `W.Length >= 1`, `Len - 1`, `W.Pellets + 1` and the
   `Best_*` range items.
3. Loop variants and invariants on the three BFS loops
   (`Reachable_Free`, `Can_Reach_Tail`, `Shortest_In_Gap`): `Head_Q`
   increases and stays below `Tail_Q <= Grid_Cells + 1`. This settles
   the two termination checks and the `Queue`/`Count`/`Tail_Q`/`I`
   index and overflow checks. Same pattern for `Place_Food`
   (`Seen`, `Empty_Count`) and `Pick_Tied` (`Tie_Count`).
4. Bound the scores in `Gap_Move` (`10_000 * Score`, `Score <=
   Cycle_Cells`) and `Store_Error` (`Text'First + N`).

**Gold** (functional correctness), in this order:

1. `Init`: `W.Length = Start_Length` (today's unproved post) needs a
   `Place_Food` post that it never changes the length.
2. `Slide` and `Step`: head moves to the next cell, length grows by one
   exactly when a pellet is eaten, `Turns` never decreases, a dead or
   won world does not move. Prove `Apply_Step` agrees with `Step` on a
   copy (a ghost lemma), so the auto-player's look-ahead is the real
   rule.
3. Body distinctness and "food is not on the body" as a World invariant
   kept by `Step`.
4. `Choose`: the heading it sets is never the opposite of `W.Dir`
   (the smoke test's "auto never reverses", proved), and a heading it
   takes is `Is_Tail_Safe`.
5. `Can_Reach_Tail` and `Reachable_Free` against a ghost reachability
   definition. This is the hard one, last.

The fixed-seed and 100-seed results (turns, hashes) stay the regression
gate throughout; contracts must never change behaviour.
