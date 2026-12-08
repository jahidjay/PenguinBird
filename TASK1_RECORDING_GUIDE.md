# PenguinBird · Task 1 Live Recording Guide (`30–35 min`)

**Deliverable:** `PenguinBird_Step1_Deterministic.zip` (exclude `TASK1_RECORDING_GUIDE.md`, `.git`, `.godot`, `*.html`, `*.zip`)  
**Baseline:** Clean single-player `Scenes/main.tscn` (`Scripts/bird.gd`, `Scripts/ground.gd`, `Scripts/Pipe_Pair.gd`, `Scenes/pipe_spawner.gd`).  
**Target Gates:** Snapshot size `≤ 64 bytes` · `0` trajectory drift · `0` CRC32 mismatches across 600-tick rewind tests.

---

## Timeline Overview (`30–35 min`)

| Time | Segment | What Happens on Screen |
| :--- | :--- | :--- |
| `0:00 – 4:00` | **1. Baseline Audit** | Run `Scenes/main.tscn`, inspect `_process(delta)` and `randf_range()` |
| `4:00 – 11:00` | **2. `sim_clock.gd`** | Create `60Hz` accumulator (`FIXED_DT = 1.0 / 60.0`) & `step_tick()` |
| `11:00 – 17:00` | **3. `snapshot_buffer.gd`** | Create pre-allocated 128-tick ring buffer (`ring[tick % 128]`) |
| `17:00 – 24:00` | **4. `snapshot_serializer.gd`** | Implement `Float64`, `Float32`, `FixedPoint001` & `CRC32` |
| `24:00 – 31:00` | **5. `determinism_harness.gd`** | Record 600 ticks, rewind every 60 ticks, compare all 3 codecs |
| `31:00 – 35:00` | **6. Package & Verify Zip** | Export `PenguinBird_Step1_Deterministic.zip` & test clean copy |

---

## Step 1 · Baseline Audit (`0:00 – 4:00`)

### Where + What Clicks
1. In the **Scene** dock (top-left), confirm `main` (`Scenes/main.tscn`) is open, then press **Cmd+B** (Play Project) to run one quick single-player flight.
2. In the **FileSystem** dock (bottom-left), double-click `Scripts/ground.gd` (line 18) and `Scripts/Pipe_Pair.gd` (line 15) to show `_process(delta)`.
3. In the **FileSystem** dock (bottom-left), expand `Scenes/` and double-click `Scenes/pipe_spawner.gd` (lines 13–31) to show `SpawnTimer` and unseeded `randf_range()`.

> **Callout 1 — Why variable `_process(delta)` breaks impulse flap determinism:**  
> *"Right now, `ground.gd` and `Pipe_Pair.gd` move inside `_process(delta)`, and `pipe_spawner.gd` uses an unseeded `randf_range()` on a frame timer. I could just clamp `delta` inside `_process()`, but an impulse flap integrates `velocity += gravity * dt` every frame—so a 60Hz monitor and a 120Hz ProMotion MacBook accumulate different rounding errors on every single jump. To make replays and future rollback deterministic, we have to decouple simulation from render rate with a fixed `60Hz` accumulator."*

---

## Step 2 · Create `Scripts/sim_clock.gd` (`4:00 – 11:00`)

### Where + What Clicks
1. In the **FileSystem** dock (bottom-left), right-click `Scripts/` → **Create New → Script**, name it `sim_clock.gd`, and click **Create**.
2. Type the blueprint below and press **Cmd+S**.

```gdscript
class_name SimClock extends Node
## Fixed 60Hz accumulator-driven simulation core.

const FIXED_DT := 1.0 / 60.0
const GRAVITY := 900.0
const FLAP_VEL := -420.0
const MAX_FALL := 300.0
const PIPE_SPEED := 150.0
const PIPE_SPACING := 300.0
const GROUND_Y := 430.0

var accumulator := 0.0
var tick := 0
var bird_y := 200.0
var bird_vy := 0.0
var pipe_phase := -420.0
var score := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 42069

func advance_frame(delta: float, flap_pressed: bool) -> void:
	accumulator = minf(accumulator + delta, FIXED_DT * 4.0) # Cap catch-up spiral.
	var did_flap := flap_pressed
	while accumulator >= FIXED_DT:
		step_tick(tick, did_flap)
		did_flap = false
		accumulator -= FIXED_DT
		tick += 1

func step_tick(_tick_index: int, flap_pressed: bool) -> void:
	if flap_pressed:
		bird_vy = FLAP_VEL
	bird_vy = minf(bird_vy + GRAVITY * FIXED_DT, MAX_FALL)
	bird_y = minf(bird_y + bird_vy * FIXED_DT, GROUND_Y)
	pipe_phase += PIPE_SPEED * FIXED_DT
	if pipe_phase >= 0.0:
		pipe_phase -= PIPE_SPACING
		score += 1
		var _gap_y := rng.randi_range(90, 330)
```

---

## Step 3 · Create `Scripts/snapshot_buffer.gd` (`11:00 – 17:00`)

### Where + What Clicks
1. In the **FileSystem** dock (bottom-left), right-click `Scripts/` → **Create New → Script**, name it `snapshot_buffer.gd`, and click **Create**.
2. Type the blueprint below and press **Cmd+S**.

```gdscript
class_name SnapshotBuffer extends RefCounted
## Pre-allocated 128-tick circular ring buffer (~2.13s at 60Hz).

const CAPACITY := 128
var _ring: Array[Dictionary] = []

func _init() -> void:
	_ring.resize(CAPACITY)
	for i in CAPACITY:
		_ring[i] = { tick = -1, bird_y = 0.0, bird_vy = 0.0, pipe_phase = 0.0, score = 0, rng_state = 0 }

func save_snapshot(sim: SimClock) -> void:
	var slot := _ring[sim.tick % CAPACITY]
	slot.tick = sim.tick
	slot.bird_y = sim.bird_y
	slot.bird_vy = sim.bird_vy
	slot.pipe_phase = sim.pipe_phase
	slot.score = sim.score
	slot.rng_state = sim.rng.state

func get_snapshot(t: int) -> Dictionary:
	return _ring[t % CAPACITY]

func restore_snapshot(sim: SimClock, t: int) -> bool:
	var slot := _ring[t % CAPACITY]
	if slot.tick != t:
		return false
	sim.tick = slot.tick
	sim.bird_y = slot.bird_y
	sim.bird_vy = slot.bird_vy
	sim.pipe_phase = slot.pipe_phase
	sim.score = slot.score
	sim.rng.state = slot.rng_state
	return true
```

> **Callout 2 — Why `rng.state` must be serialized inside every snapshot:**  
> *"Notice I'm not just saving `bird_y` and `bird_vy`—I'm also saving `rng.state`. If I rewind 60 ticks and don't restore the `RandomNumberGenerator` internal state, the next pipe gap after the rewind will roll a different height than the original timeline, causing an immediate desync."*

> **Callout 3 — Why a 128-tick circular ring buffer:**  
> *"Instead of appending to an unbounded `Array` every tick, I pre-allocate 128 dictionaries once in `_init()` and index with `tick % 128`. At 60Hz, 128 ticks gives us a 2.13-second rollback window with zero per-tick heap allocations or garbage-collection spikes."*

---

## Step 4 · Create `Scripts/snapshot_serializer.gd` (`17:00 – 24:00`)

### Where + What Clicks
1. In the **FileSystem** dock (bottom-left), right-click `Scripts/` → **Create New → Script**, name it `snapshot_serializer.gd`, and click **Create**.
2. Type the blueprint below and press **Cmd+S**. *(Note: Godot 4.7 `HashingContext` provides MD5/SHA1/SHA256, not CRC32, so we include a concise 9-line IEEE 802.3 `crc32()` helper.)*

```gdscript
class_name SnapshotSerializer extends Node
## Encodes snapshots in 3 quantization modes and computes IEEE 802.3 CRC32.

enum Mode { FLOAT64, FLOAT32, FIXED_POINT_001 }
@export_enum("Float64", "Float32", "FixedPoint001") var quantization_mode := Mode.FIXED_POINT_001

func encode(s: Dictionary, mode := quantization_mode) -> PackedByteArray:
	var out := PackedByteArray()
	match mode:
		Mode.FLOAT64:
			out.resize(40) # tick(4) + 3*f64(24) + score(4) + rng_state(8)
			out.encode_s32(0, s.tick); out.encode_double(4, s.bird_y); out.encode_double(12, s.bird_vy)
			out.encode_double(20, s.pipe_phase); out.encode_s32(28, s.score); out.encode_u64(32, s.rng_state)
		Mode.FLOAT32:
			out.resize(28) # tick(4) + 3*f32(12) + score(4) + rng_state(8)
			out.encode_s32(0, s.tick); out.encode_float(4, s.bird_y); out.encode_float(8, s.bird_vy)
			out.encode_float(12, s.pipe_phase); out.encode_s32(16, s.score); out.encode_u64(20, s.rng_state)
		Mode.FIXED_POINT_001:
			out.resize(28) # tick(4) + 3*int32(12) + score(4) + rng_state(8)
			out.encode_s32(0, s.tick); out.encode_s32(4, roundi(s.bird_y * 100.0))
			out.encode_s32(8, roundi(s.bird_vy * 100.0)); out.encode_s32(12, roundi(s.pipe_phase * 100.0))
			out.encode_s32(16, s.score); out.encode_u64(20, s.rng_state)
	return out

func decode(b: PackedByteArray, mode := quantization_mode) -> Dictionary:
	if mode == Mode.FLOAT64:
		return { tick = b.decode_s32(0), bird_y = b.decode_double(4), bird_vy = b.decode_double(12),
			pipe_phase = b.decode_double(20), score = b.decode_s32(28), rng_state = b.decode_u64(32) }
	if mode == Mode.FLOAT32:
		return { tick = b.decode_s32(0), bird_y = b.decode_float(4), bird_vy = b.decode_float(8),
			pipe_phase = b.decode_float(12), score = b.decode_s32(16), rng_state = b.decode_u64(20) }
	return { tick = b.decode_s32(0), bird_y = b.decode_s32(4) / 100.0, bird_vy = b.decode_s32(8) / 100.0,
		pipe_phase = b.decode_s32(12) / 100.0, score = b.decode_s32(16), rng_state = b.decode_u64(20) }

static func crc32(bytes: PackedByteArray) -> int:
	var crc := 0xFFFFFFFF
	for byte in bytes:
		crc ^= byte
		for _bit in 8:
			crc = (crc >> 1) ^ 0xEDB88320 if (crc & 1) else (crc >> 1)
	return crc ^ 0xFFFFFFFF
```

> **Callout 4 — Weighing `Float64` vs. `Float32` vs. `FixedPoint001`:**  
> *"Here's the trade-off: `Float64` preserves full 64-bit precision at 40 bytes—under our 64-byte cap, but 64-bit floats can still behave slightly differently across CPU architectures. `Float32` and `FixedPoint001` both shrink the snapshot to 28 bytes, but `Float32` loses mantissa bits while `FixedPoint001` rounds to `0.01px` `int32` (`roundi(val * 100.0)`). Let's run the 600-tick rewind harness and see which codecs actually keep zero drift."*

---

## Step 5 · Create & Run `Scripts/determinism_harness.gd` (`24:00 – 31:00`)

### Where + What Clicks
1. In the **FileSystem** dock (bottom-left), right-click `Scripts/` → **Create New → Script**, name it `determinism_harness.gd`, and click **Create**.
2. Type the blueprint below and press **Cmd+S**.
3. In the **Scene** dock (top-left), select `main`, click **+** (Add Child Node) → add `Node` named `DeterminismHarness`, drag `Scripts/determinism_harness.gd` onto it, and press **Cmd+B** (or run headless from Terminal).
4. In the **Inspector** panel (far right), under `SnapshotSerializer`, click the **Quantization Mode** dropdown to test `Float64`, `Float32`, and `FixedPoint001`, watching the **Output** panel at the bottom.

```gdscript
class_name DeterminismHarness extends Node
## Records 600 ticks, forces a restore_snapshot() every 60 ticks, and prints CRC32 drift.

const TOTAL_TICKS := 600
const REWIND_EVERY := 60

@onready var serializer := SnapshotSerializer.new()

func _ready() -> void:
	for mode in [SnapshotSerializer.Mode.FLOAT64, SnapshotSerializer.Mode.FLOAT32, SnapshotSerializer.Mode.FIXED_POINT_001]:
		_run_mode(mode)

func _run_mode(mode: int) -> void:
	var gold := SimClock.new()
	var test := SimClock.new()
	var buf := SnapshotBuffer.new()
	var inputs := PackedByteArray()
	var gold_crcs := PackedInt64Array()
	var gold_ys := PackedFloat64Array()
	inputs.resize(TOTAL_TICKS); gold_crcs.resize(TOTAL_TICKS); gold_ys.resize(TOTAL_TICKS)

	for t in TOTAL_TICKS:
		var flap := (t % 24) == 0
		inputs[t] = int(flap)
		gold.step_tick(t, flap); gold.tick += 1
		gold_ys[t] = gold.bird_y
		var snap := { tick = gold.tick, bird_y = gold.bird_y, bird_vy = gold.bird_vy,
			pipe_phase = gold.pipe_phase, score = gold.score, rng_state = gold.rng.state }
		gold_crcs[t] = SnapshotSerializer.crc32(serializer.encode(snap, SnapshotSerializer.Mode.FLOAT64))

	var bad_crc := 0
	var max_drift := 0.0
	var snap_bytes := 0
	for t in TOTAL_TICKS:
		buf.save_snapshot(test)
		test.step_tick(t, inputs[t] == 1); test.tick += 1
		if t > 0 and t % REWIND_EVERY == 0:
			var rewind_t := t - REWIND_EVERY
			var encoded := serializer.encode(buf.get_snapshot(rewind_t), mode)
			snap_bytes = encoded.size()
			var decoded := serializer.decode(encoded, mode)
			test.tick = decoded.tick; test.bird_y = decoded.bird_y; test.bird_vy = decoded.bird_vy
			test.pipe_phase = decoded.pipe_phase; test.score = decoded.score; test.rng.state = decoded.rng_state
			for r in range(rewind_t, t + 1):
				buf.save_snapshot(test)
				test.step_tick(r, inputs[r] == 1); test.tick += 1
			var test_snap := { tick = test.tick, bird_y = test.bird_y, bird_vy = test.bird_vy,
				pipe_phase = test.pipe_phase, score = test.score, rng_state = test.rng.state }
			if SnapshotSerializer.crc32(serializer.encode(test_snap, SnapshotSerializer.Mode.FLOAT64)) != gold_crcs[t]:
				bad_crc += 1
			max_drift = maxf(max_drift, absf(test.bird_y - gold_ys[t]))
	print("Mode %d | Bytes: %d | Max Drift: %.4f px | CRC32 Mismatches: %d" % [mode, snap_bytes, max_drift, bad_crc])
```

> **Callout 5 — Reading the live 600-tick `CRC32` benchmark output:**  
> *"Look at the Output panel at the bottom: `Float64` passes at 40 bytes with `0.0000 px` drift and `0` CRC32 mismatches. `Float32` and `FixedPoint001` both hit 28 bytes, but quantizing `bird_y` and `bird_vy` on every restore introduces sub-pixel drift that compounds over 60 ticks—causing CRC32 mismatches. `Float64` is under our 64-byte budget and is the only codec here with 0 drift and 0 mismatches."*

---

## Step 6 · Package & Verify Clean Zip (`31:00 – 35:00`)

Run in macOS Terminal from `/Users/Shared/penguinbird`:

```zsh
godot="/Users/Shared/Godot.app/Contents/MacOS/Godot"
rm -f PenguinBird_Step1_Deterministic.zip
COPYFILE_DISABLE=1 tar -a -c -f PenguinBird_Step1_Deterministic.zip --exclude=.git --exclude=.godot --exclude="*.html" --exclude="*.md" --exclude="*.zip" --exclude=.DS_Store .

check="${TMPDIR}PenguinBird_Step1_Check"
rm -rf "$check" && mkdir -p "$check"
tar -x -f PenguinBird_Step1_Deterministic.zip -C "$check"
"$godot" --headless --path "$check" --import
"$godot" --headless --path "$check" --quit-after 60 && echo "EXIT_CODE: 0 (PASS)" || echo "EXIT_CODE: $? (FAIL)"
```
