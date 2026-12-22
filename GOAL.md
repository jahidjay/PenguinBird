# PHASE 1 GOAL (approved)

Starting from my single-player Godot 4.7 game (PenguinBird.zip),
I will refactor variable frame-delta (_process) execution onto a
deterministic 60Hz fixed-tick integer simulation with an in-state PRNG
and 128-tick snapshot ring buffer, delivering
PenguinBird_Step1_Deterministic.zip as a rollback-ready foundation
for multiplayer gameplay engineers.

I will benchmark three binary snapshot-serialization formats
(RAW64, PACK32, QUANT16) with IEEE CRC32 verification in a headless
600-tick rewind test harness to select a codec that passes both a
<= 64-byte snapshot budget and 0 CRC32 drift across repeated rewinds.

## Gates to prove on screen

1. Solo game runs on the fixed 60 Hz physics tick
2. Rewind 100 ticks and replay gives the same state
3. CRC32("123456789") = CBF43926, sizes are 64 / 32 / 20 bytes
4. RAW64 and PACK32: bad_crc=[0, 0]. QUANT16: drift at gravity 65
5. WINNER: PACK32 and EXIT_CODE: 0, BEFORE exporting the zip

## Commands (select with the mouse, copy, paste in Terminal)

sh tools/run_godot.sh phase1_checks sim
sh tools/run_godot.sh phase1_checks codec
sh tools/run_godot.sh replay_harness

## State layout (8 integers, 256 units = 1 pixel)

0 tick | 1 random | 2 bird1 y | 3 bird1 speed
4 bird2 y | 5 bird2 speed | 6 pipe x | 7 score

## Constants (copy with the mouse)

Start state:  [0, 0, 51200, 0, 51200, 0, 76800, 0]
Codec names:  ["RAW64", "PACK32", "QUANT16"]
Random step:  * 48271 % 2147483647

## Not in this task

No UDP transport, lobby, WAN emulator or packet framing.
