# PHASE 3 GOAL

Starting from my existing project archive (PenguinBird_Step2_WANHarness.zip),
I will add rollback reconciliation to its deterministic 60Hz simulation:
a peer that predicts missing remote input, rewinds up to 20 ticks when a
late input proves the prediction wrong, and replays to the present.

I will build a playable two-player match scene with live
Lockstep / Rollback switching, and benchmark both models in a headless
360-tick two-peer match against <= 50 ms input delay and matching CRC32
state checksums, delivering PenguinBird_Step3_RollbackMultiplayer.zip.

## Gates to prove on screen

1. Two windows play one match, and Lockstep / Rollback switches live
2. Lockstep: crc_match=true but delay_ms is over 50
3. Rollback: crc_match=true and delay_ms is 50 or less
4. WINNER: Rollback and EXIT_CODE: 0, BEFORE exporting the zip

## Command (select with the mouse, copy, paste in Terminal)

sh tools/run_godot.sh netcode_bench

## Constants (copy with the mouse)

Mode names:  ["Lockstep", "Rollback"]

## Already in the input, used unchanged, NOT rebuilt here

UDP transport (wan_udp.gd), lobby, WAN emulator, packet-framing benchmark.
