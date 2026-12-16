extends SceneTree
## Support file for Phase 3 (prepared before recording).
## Quick checks to run after each live file is written:
##   sh tools/run_godot.sh phase3_checks inputs
##   sh tools/run_godot.sh phase3_checks authority
##   sh tools/run_godot.sh phase3_checks rollback
## Uses load() so this file has no errors before the live files exist.

const CFG: Array = [900, 420, 300, 150, 300, 152, 7919]
var _fails := 0

func _initialize() -> void:
	var which := OS.get_cmdline_user_args()
	if _missing(which, {"inputs": ["net_inputs"], "authority": ["net_authority"], "rollback": ["net_inputs", "net_authority", "net_rollback"]}):
		return
	if which.is_empty() or "inputs" in which:
		_check_inputs(load("res://Scripts/Net/net_inputs.gd"))
	if which.is_empty() or "authority" in which:
		_check_authority(load("res://Scripts/Net/net_authority.gd"))
	if which.is_empty() or "rollback" in which:
		_check_rollback()
	print("CHECKS: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)

func _check_inputs(script: Variant) -> void:
	var host: InputLog = script.new(0)
	var client: InputLog = script.new(1)
	for t in 10:
		client.write_local(t, t == 4) # Client flaps on tick 4.
	var w := client.encode()
	_expect("client sends ticks 0..9 in one packet: start=0 count=10", w[0] == 0 and w[1] == 10)
	var rewind := host.decode(w[0], w[1], w[2], w[3], 8)
	_expect("ticks 0..9 newly confirmed -> rewind to 0 to re-check deaths (got %d)" % rewind, rewind == 0)
	_expect("confirmed advances to 10", host.confirmed == 10)
	_expect("duplicate packet changes nothing", host.decode(w[0], w[1], w[2], w[3], 8) == InputLog.NEVER)
	var host2: InputLog = script.new(0)
	var r1 := host2.decode(5, 5, 1 << 2, 0, 20) # Ticks 5..9 arrive first, flap at tick 7.
	_expect("gap: ticks 0..4 missing keeps confirmed at 0", host2.confirmed == 0)
	_expect("late flap at tick 7 -> rewind to 7 (got %d)" % r1, r1 == 7)
	var r2 := host2.decode(0, 10, 1 << 7, 0, 20) # The resend fills the gap.
	_expect("gap filled -> confirmed 10, rewind to first newly confirmed tick 0 (got %d)" % r2, r2 == 0 and host2.confirmed == 10)
	_expect("tick 7 kept as flap, tick 3 as no flap", host2.at(1, 7) == 1 and host2.at(1, 3) == 0)

func _check_authority(script: Variant) -> void:
	var a: AuthorityBase = script.new(NetcodeController.ROLLBACK)
	a.request_mode(NetcodeController.LAG_COMP)
	a.schedule_switch(100)
	_expect("switch requested at tick 100 takes effect at 130", a.mode_at(129) == NetcodeController.ROLLBACK
			and a.mode_at(130) == NetcodeController.LAG_COMP)
	a.request_mode(NetcodeController.LOCKSTEP)
	a.schedule_switch(140)
	_expect("cooldown: a second switch 10 ticks later is refused", a.mode_at(200) == NetcodeController.LAG_COMP)
	var sim := NetSim.new(PackedInt64Array(CFG))
	for t in 400:
		sim.save()
		sim.step_tick(t, 0, 0, 0) # Nobody flaps: both birds fall to the ground.
	var judged := a.judge_hits(sim, 130, 400)
	_expect("lag-comp verdict: both birds judged dead on a past tick", a.kills[0] >= 130 and a.kills[1] >= 130)
	_expect("host asks for a rewind to the verdict tick", a.take_rewind() == mini(a.kills[0], a.kills[1]))
	print("  kills at ticks %s, judged up to %d" % [a.kills, judged])

func _check_rollback() -> void:
	var ctl := NetcodeController.new()
	var wan := WanEmulator.new()
	wan.name = "WanEmulator"
	ctl.add_child(wan)
	root.add_child(ctl)
	var cfg := PackedInt64Array(CFG)
	cfg.append(NetcodeController.ROLLBACK)
	ctl.begin(1, true, cfg)
	var rb: Variant = load("res://Scripts/Net/net_rollback.gd")
	for t in 30:
		ctl.inputs.write_local(t, false)
		if rb.can_advance(ctl, NetcodeController.ROLLBACK):
			rb.advance(ctl)
			ctl.tick += 1
	_expect("predicts ahead with no remote input, capped at max_rollback_ticks (20)", ctl.tick == 20)
	var predicted := ctl.sim.state.duplicate()
	ctl.inputs.decode(0, 20, 1 << 5, 0, ctl.tick) # Remote flapped at tick 5.
	rb.apply_rewind(ctl, 5)
	_expect("late remote flap -> state corrected after rewind", ctl.sim.state != predicted)
	var gold := NetSim.new(cfg)
	for t in 20:
		gold.step_tick(t, 0, NetSim.FLAP if t == 5 else 0)
	_expect("corrected state == a sim that knew the input all along", ctl.sim.state == gold.state)
	ctl.free()

func _expect(label: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_fails += 1

## Fails clearly (exit code 1) when a live file for the selected checks isn't written yet.
func _missing(which: PackedStringArray, needs: Dictionary) -> bool:
	var gone: Array[String] = []
	for group: String in needs:
		if which.is_empty() or group in which:
			for f: String in needs[group]:
				if not ResourceLoader.exists("res://Scripts/Net/%s.gd" % f) and not f in gone:
					gone.append(f)
	for f in gone:
		print("  [FAIL] Scripts/Net/%s.gd is not written yet" % f)
	if gone.is_empty():
		return false
	print("CHECKS: FAIL (%d live file(s) missing)" % gone.size())
	quit(1)
	return true
