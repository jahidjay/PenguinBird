# Recording guide update: narration and Phase 1 fixes

Date: 2026-12-16

This update changes the four recording guides only (`Phase1_Recording_Guide.html` to `Phase4_Recording_Guide.html`). No game code or scripts were changed.

## 1. Narration and notes boxes (all four guides)

Every step now has a pink **Narrate on screen** box. You can read it as written or say it in your own words. Each box has:

- **A line to say:** a short first-person sentence.
- **Project:** how the step fits into PenguinBird and the other phases.
- **Godot:** the engine detail behind the code, for example `_process` vs `_physics_process`, `Timer.process_callback`, `@abstract` / `class_name`, `duplicate()` on packed arrays, `static var`, `extends SceneTree` with `--headless -s`, `load()` vs `preload()`, `signal.emit()`, `@export`, and `.godot` vs `.uid` files in the zip.
- **Expertise:** the general netcode or engineering lesson.

| Guide | Narration boxes |
|---|---|
| Phase 1 | 20 |
| Phase 2 | 16 |
| Phase 3 | 17 |
| Phase 4 | 14 |

**Where the boxes sit:** at the start of each segment (right under its time line), or in the middle of each typing burst (right after the TYPE code, before Function logic and Why). For tests, benchmark runs and planted bugs, the box comes just before the step's own box, so you see it before you act.

Under each narration box is a dashed **My notes** box:

- Click it and type your own lines. Notes save automatically, but only in the browser you typed them in.
- **Export my notes** (bottom right) downloads all your notes as a `.txt` file, grouped by step.
- **Hide narration** (bottom right) switches back to the compact guide.

## 2. Gaps filled in `Phase1_Recording_Guide.html` (the pre-Phase 1 recording guide)

| Gap | Fix |
|---|---|
| No "where" cue before most bursts | Every burst (1–11) now has a **Before** cue that names the exact line to click, and an **After** cue: "Command-S to save in VS Code". |
| Burst 11 could go over 45 s | Split into **Part A** (lines 16–18, ~18 s), a ~10 s talking pause, then **Part B** (lines 19–22, ~22 s). |
| Bursts 2, 3 and 6 close to the limit | Each has a **Timing risk** note with an exact point to pause if practice runs over 35 s. |
| Hard to track the 6 required expert moments | A checklist table under the timeline: each reviewer topic, which guide box covers it, when, and the two points to say. |
| Silence while the benchmark runs | A box of talking points for the ~20 s run: what the re-import does, what the benchmark tests, and what you expect to see. |
| Missing recording rules | Added: never read code aloud while typing, practise each burst to 35 s or less, and say the small actions out loud (empty-line click, Cmd+S, terminal click, Up arrow + Enter, switching to Godot, closing windows). |
| Codec test had no save or terminal cue | The tag now says: Cmd+S, then "I click the VS Code terminal at the bottom right". |
| Segment G had no way to reach line 8 | `Ctrl+G` → 8 → Enter (Go to Line). Also added a terminal click before re-running and a "where" cue when reverting 130 to 120. |
| Segment H was ~40 s of typing in one go | Split into **Burst A** (build the zip, ~15 s), a pause to say what the zip leaves out, then **Burst B** (verify a clean copy, ~25 s). |

## Not changed

- The Phase 1 plan is the same: `net_sim.gd`, `state_codec.gd` and `replay_harness.gd` are all written live in VS Code. This is the fix for Review #2 items 1a and 1b, so don't record `net_sim.gd` as prepared code.
- The timeline, benchmark commands, expected outputs and reference code are the same.
- Typing is still about 7.5 min of ~38 min (about 20%), under the 25% limit.

## 3. One narration script per phase (new files)

The full narration for each phase is also in its own file, step by step, laid out like a speaking script:

- `Phase1_Narration_Script.html` (10 steps)
- `Phase2_Narration_Script.html`, `Phase3_Narration_Script.html`, `Phase4_Narration_Script.html` (**removed in section 5**: the narration now lives inside each phase's own guide)

Each step has a time range, a **Do** line (what to click or type, and where on screen; typing bursts are red, with their line numbers and target times) and a **Say** paragraph you can read or adapt. They follow the recording guides' order, numbers and commands. Each step also has a "My notes" box that saves in the browser and can be exported, plus a Print button.

## 4. Phase 1 live code cut to 15 lines or fewer, and the guide rewritten as a narration script

**Live files (typed on camera):**

| File | Before | Now |
|---|---|---|
| `net_sim.gd` | 18 lines | 15 lines |
| `state_codec.gd` | 20 lines | 14 lines |
| `replay_harness.gd` | 20 lines | 15 lines |

The behaviour is the same, so every expected output (192.636 px drift, 2320 bad CRCs, WINNER: PACK32) should stay the same.

**What moved into the prepared files:**

- `sim_rules.gd`: `move_pipes()` now stops by itself once both birds are dead.
- `codec_spec.gd`: has `shift_of()`. It also builds the CRC32 table once, in `_static_init()`, from `CRC_POLY`.
- `bench_kit.gd`: has `run()`, the loop over codecs and tunings.
- `RING_MASK` is gone. Code now uses `RING - 1`. `input_log.gd`, `net_link.gd` and `net_telemetry.gd` were updated to match.
- Every constant in `sim_rules.gd`, `codec_spec.gd` and `bench_kit.gd` now has a comment that says why it has its value.

**The Phase 1 guide** (`Phase1_Recording_Guide.html`) is now a 10-step narration script:

- Each step has **Do / Type / Say / See** boxes, a teal **Why these values** box for every number you type, and a My notes box.
- It follows your setup: code is typed in **Godot's Script Editor** on the left (with notes on Godot's auto-indent), and commands run in **Terminal** on the right.

## 5. Phases 2–4: live code cut to 15 lines or fewer, guides rewritten as narration scripts, all four phases tested

**Live files (typed on camera):**

| Phase | File | Before | Now |
|---|---|---|---|
| 2 | `ack_tracker.gd` | 18 | 15 |
| 2 | `packet_codec.gd` | 16 | 15 |
| 2 | `transport_bench.gd` | 16 | 15 |
| 3 | `net_inputs.gd` | 14 | 14 |
| 3 | `net_authority.gd` | 16 | 15 |
| 3 | `net_rollback.gd` | 17 | 15 |
| 4 | `varint.gd` | 16 | 15 |
| 4 | `match_codec.gd` | 20 | 15 |
| 4 | `wan_emulator.gd` wire block | 12 | 12 |

**What changed in the prepared files:**

- `netcode_controller.gd`: new `input_for(p, t)`, which gives a player's known or predicted input plus any host KILL bit. `net_rollback.gd` uses it.
- New `match_spec.gd` (`MatchSpec`), which holds the frame layout and `MAGIC` / `HEADER` / `MAX_VALUES`. `match_codec.gd` extends it.
- `phase1_checks.gd` to `phase4_checks.gd`: if a live file is missing, they now print `[FAIL] Scripts/Net/<file>.gd is not written yet` and exit 1. Before, they crashed with a script error.
- "Why this value" comments were added to the constants in `transport_kit.gd`, `wan_emulator.gd`, `menu.gd`, `netcode_controller.gd`, `input_log.gd` and `authority_base.gd`.

**Guides:**

- `Phase2_Recording_Guide.html`, `Phase3_Recording_Guide.html` and `Phase4_Recording_Guide.html` are now 10-step narration scripts in the same style as Phase 1.
- Each has Do / Type / Say / See boxes, Why-these-values boxes and My notes. The workflow is the Godot Script Editor plus Terminal, using the Create Script dialog with Inherits.
- Each also has a reference code section and a cheat sheet.
- The separate `*_Narration_Script.html` files were deleted.

**Planted bugs (renumbered):**

| Phase | File and line | Change |
|---|---|---|
| 1 | `bench_kit.gd` line 8 | DEPTH set to 130 |
| 2 | `transport_bench.gd` line 11 | early return removed |
| 3 | `net_inputs.gd` line 14 | `return NEVER` |
| 4 | `match_codec.gd` line 15 | canonical check removed |

**Tested end to end on Godot 4.7.2** (headless, on a copy of the project, adding each phase's live files in order):

- **Before Phase 1:** every phase check fails cleanly.
- **Phase 1:** sim and codec checks pass. replay_harness gives 192.636 px drift, retuned QUANT16 has 2320 bad CRCs, `WINNER: PACK32`. The DEPTH 130 bug fails as expected.
- **Phase 2:** acks and codec checks pass. transport_bench gives `WINNER: AckedWindow32`. The bug produces about 9,000 stale packets and `WINNER: none`.
- **Phase 3:** inputs, authority and rollback checks pass. netcode_bench gives `WINNER: PredictionRollback`. The bug causes desyncs and a CRC `DIFF`.
- **Phase 4:** varint, codec and wan checks pass. wire_bench gives `RESULT: PASS`. The bug lets 7,437 fuzz frames through and fails.
- **Final:** all four gates pass again. The release copy imports with 0 errors and runs.

## 6. Phase 1 guide rebuilt to match Phases 2–4

- `Phase1_Recording_Guide.html` is now built by the same generator as the Phase 2–4 guides.
  - It uses the same "How to read this page" text and the same "Rules while recording" box, with bursts of 45 s or less.
  - Every code block is generated from the tested live files.
- The steps, Say text, "Why these values" boxes and expected outputs did not change.
- Your saved My notes still show up, because the storage key (`p1_narration:`) and the box order are the same.
- The cheat sheet's pre-recording check now matches the new message: `"net_sim.gd is not written yet"`.


## 7. Live code cut to 12–13 lines TOTAL per phase (fixing >35% video typing share)

Date: 2026-12-17

To bring on-camera typing well under the 25% AutoQC cap (down to ~2–2.5 min, ~6–8% of each recording) without changing the live files, workflow, checks, benchmarks, planted bugs or terminal packaging commands:

| Phase | File 1 | File 2 | File 3 | **Total live lines** | Before |
|---|---|---|---|---|---|
| **1** | `net_sim.gd` (4, `SimRules`) | `state_codec.gd` (4, `CodecSpec`) | `replay_harness.gd` (4, `BenchKit`) | **12 lines** (+3 tiny solo edits) | 44 lines (+3 edits) |
| **2** | `ack_tracker.gd` (4, `AckBase`) | `packet_codec.gd` (4, `PacketSpec`) | `transport_bench.gd` (5, `TransportKit`) | **13 lines** | 45 lines |
| **3** | `net_inputs.gd` (4, `InputLog`) | `net_authority.gd` (4, `AuthorityBase`) | `net_rollback.gd` (5, `RollbackBase`) | **13 lines** | 44 lines |
| **4** | `varint.gd` (3, `RefCounted`) | `match_codec.gd` (5, `MatchSpec`) | `wan_emulator.gd` wire block (4) | **12 lines** | 42 lines |

- Every live script is now **1 single short typing burst (~15–25 s)** with at most 1 tab of indentation and zero semicolons.
- Prepared support helpers added/updated: `sim_rules.gd`, `codec_spec.gd`, `bench_kit.gd` (`extends SceneTree`), `ack_base.gd`, `packet_spec.gd`, `transport_kit.gd`, `input_log.gd`, `authority_base.gd`, `rollback_base.gd`, `match_spec.gd`, `wan_emulator.gd` (lines 89–100 wire-format positions preserved).
- Planted bugs (updated line numbers):
  - Phase 1: `bench_kit.gd` line 8 (`DEPTH` 120 → 130)
  - Phase 2: `transport_bench.gd` line 4 (remove early return)
  - Phase 3: `net_inputs.gd` line 4 (`return NEVER`)
  - Phase 4: `match_codec.gd` line 5 (`return f`, canonical check removed)
- Browser `My notes` keys (`p1_narration:` .. `p4_narration:`) and 10-step order are unchanged.
