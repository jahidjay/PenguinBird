# PHASE 2 GOAL

Building on my deterministic 60Hz PenguinBird archive
(PenguinBird_Step1_Deterministic.zip), I will add a PacketPeerUDP
transport with an artificial WAN emulator (120ms RTT, +/-35ms jitter,
3% packet loss) and a 2-player waiting-room lobby in Godot 4.7.

I will benchmark three binary packet-framing strategies (BareSingle5B,
StateFlood244B, AckBitpack9B) with wrap-safe uint16 sequence numbers
against <= 15 KB/s upload and < 0.5% dropped ticks, delivering
PenguinBird_Step2_WANHarness.zip.

## Gates to prove on screen

1. Two windows connect through the lobby
2. BareSingle5B: small, but drops more than 0.5% of ticks
3. StateFlood244B: no drops, but uses more than 15 KB/s
4. AckBitpack9B: passes both limits
5. WINNER: AckBitpack9B and EXIT_CODE: 0, BEFORE exporting the zip

## Command (select with the mouse, copy, paste in Terminal)

sh tools/run_godot.sh wan_harness

## Constants (copy with the mouse)

Framing names:  ["BareSingle5B", "StateFlood244B", "AckBitpack9B"]
Packet sizes:   [5, 244, 9]
