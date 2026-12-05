# Project Dawn: PenguinBird Multiplayer Overhaul (Brief)

Rebuilt from the code in `Scripts/Net/` and the three recording guides on 2026-11-25. The original brief was cut off partway through Phase 2. Phases 1 and 2 follow the original text. Phase 3 is rebuilt from the code and its guide. Phase 4 is new, written to close the gaps the earlier guides listed.

## Role and scope

Act as a senior Godot 4.7 gameplay and multiplayer netcode engineer working in the existing single-player project `PenguinBird`. Turn it into a 2-player online game in 4 sequential phases. Each phase ends with a recorded video and a zip checkpoint.

## Rules for every phase

- **No high-level sync nodes.** Do not use `MultiplayerSpawner`, `MultiplayerSynchronizer`, `ENetMultiplayerPeer` or `set_multiplayer_authority()`. Use raw `PacketPeerUDP` with explicit binary framing.
- **Minimal and easy to use.** Keep each script around 100–130 lines, with clear comments. Drive tuning from `@export` Inspector values and the runtime hotkeys `1 / 2 / 3`, so trade-offs can be shown live on camera.
- **Zero warnings** in Godot 4.7.
- **Every claim is proven** by a headless script that prints a winner or PASS and exits with code 0.

---

## Phase 1: Deterministic 60Hz simulation and snapshot ring buffer

Checkpoint: `PenguinBird_Step1_Deterministic`

1. **Fixed-tick simulation.** Move bird gravity, flap and pipe movement from frame-delta `_process(delta)` code onto a 60Hz deterministic step: `step_tick(tick_index, p1_input, p2_input)`. Use integer math (1 px = 256 units).
2. **Serializable randomness.** Replace global random calls with a PRNG whose state lives inside the simulation state.
3. **128-tick ring buffer.** Each snapshot stores `tick`, `p1_y`, `p1_vy`, `p2_y`, `p2_vy`, `pipe_phase`, `prng_state` and `status`.
4. **Replay test.** An input recorder, a mid-run rewind replayer and a CRC32 checksum check. Compare three serializers (`RAW64`, `PACK32`, `QUANT16`) against a 64-byte budget with 0 bad checksums.

**Files:** `net_sim.gd`, `state_codec.gd`, `replay_harness.gd`. Solo scripts move to `_physics_process`.
**Gate:** `WINNER: PACK32` (32 bytes, 0 bad CRCs), exit code 0.

## Phase 2: UDP lobby, WAN emulator and packet policy benchmark

Checkpoint: `PenguinBird_Step2_WANHarness`

1. **Menu and lobby.** Keep **Start** for solo play and add **Multiplayer** below it. The lobby has Host / Join, shows *"Waiting for second player to join..."*, then *"Player 2 Connected!"*, and enables **Start Match** once the UDP `HELLO` / `WELCOME` handshake completes.
2. **WAN emulator (`wan_emulator.gd`).** Wraps `PacketPeerUDP` with `base_rtt_ms = 120`, `jitter_ms = 35`, `packet_loss_percent = 3`, reordering, and a toggleable burst-loss model.
3. **Binary packets.** A 9-byte header (uint16 `seq`, `ack`, 32-bit `ack_bits`, history count), then input masks. The sequence compare must survive the 65535 to 0 wrap.
4. **Policy benchmark.** Compare 4 send policies on a seeded virtual network, normal and burst.

**Files:** `menu.gd`, `wan_emulator.gd`, `packet_codec.gd`, `ack_tracker.gd`, `transport_bench.gd`.
**Gate:** upload ≤ 15 KB/s, unrecovered input drops < 0.5%, 0 stale packets accepted. `WINNER: AckedWindow32`, exit code 0.

## Phase 3: Netcode model benchmark

Checkpoint: `PenguinBird_Step3_NetcodeWinner`

1. **Three models in one tick loop**, switched by hotkeys:
   `1` InputDelayLockstep · `2` PredictionRollback · `3` LagCompensatedHitbox. The host schedules each switch so both players change on the same tick.
2. **Rollback.** Predict a missing remote input as "no flap", then rewind and re-simulate when the real input arrives. A predicted bird can never die.
3. **Lag compensation.** The host rewinds to each confirmed tick and issues kill verdicts.
4. **Telemetry HUD.** Input delay, on-screen snap, raw correction, phantom deaths and desyncs, plus a Burst Loss toggle.
5. **Match benchmark.** Two bots play over real localhost UDP through the emulator.

**Files:** `netcode_controller.gd`, `net_inputs.gd`, `net_authority.gd`, `net_link.gd`, `net_telemetry.gd`, `net_view.gd`, `netcode_hud.gd`, `netcode_bench.gd`, plus `menu.tscn` and `netcode_hud.tscn`.
**Gate:** delay ≤ 50 ms, snap ≤ 12 px per tick, 0 phantoms, 0 desyncs, matching final CRC. `WINNER: PredictionRollback`, exit code 0.

## Phase 4: Binary live match and clean release build

Checkpoint and deliverable: `PenguinBird_Step4_Release`

Phases 1 to 3 each left a gap: the live match still sent `var_to_bytes`, the debug tools were always on, and there was no clean build to hand over. Phase 4 closes those gaps and **shows the finished multiplayer game**, with a walkthrough of the code.

1. **Binary match frames (`match_codec.gd`).** Replace `var_to_bytes` in the live path with an explicit frame: magic byte, uint16 `seq`, value count, then zigzag varints. Reject anything malformed or non-canonical.
2. **Stale packet rejection.** `WanEmulator` drops any frame that is not newer than the last one it accepted, using a wrap-safe uint16 compare. This is safe because every packet repeats all unacknowledged inputs.
3. **Upload meter.** The HUD shows upload KB/s against the 15 KB/s target.
4. **One debug switch.** `NetcodeController.debug_tools` (`@export`):
   - **On (video):** HUD, emulated lag and loss, and hotkeys `1 / 2 / 3`.
   - **Off (zip):** no HUD, real network only, hotkeys off, locked to the winner `PredictionRollback`.
5. **Gate (`wire_bench.gd`).** Codec round-trip and malformed-frame tests, a 20,000-frame fuzz test, and a check that `wan_emulator.gd` contains no `var_to_bytes`. Then live rollback matches over real UDP on three networks: normal, burst, and release (emulation off).
6. **Release zip.** Built with `debug_tools` off and without the four test scripts (`replay_harness`, `transport_bench`, `netcode_bench`, `wire_bench`). It must import and run cleanly from an extracted copy.

**Video focus:** play the multiplayer match and explain the code. The network internals were already covered in Phases 2 and 3, so they get only a short mention.
**Gate:** `RESULT: PASS`, exit code 0. Upload ≤ 15 KB/s (measured about 3.4), 0 malformed frames, 0 desyncs, 0 phantoms, matching CRC on all three networks.
