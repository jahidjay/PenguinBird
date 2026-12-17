class_name RollbackBase extends RefCounted
## Support file for Phase 3 (prepared before recording, used from Phase 3 on).
## Collision-filter, step and replay helpers for net_rollback.gd (5 lines).

## Collision mask for the current sim tick: 0 in lag-comp, 3 if confirmed, local-only if predicted.
static func collide_mask(c: NetcodeController) -> int:
	var t: int = c.sim.state[NetSim.TICK]
	if c.rules.mode_at(t) == NetcodeController.LAG_COMP:
		return 0
	return 3 if t < c.inputs.confirmed else 1 << c.inputs.me

## Saves the current snapshot, steps one deterministic tick with `mask`, and marks telemetry.
static func step_one(c: NetcodeController, mask: int) -> void:
	var t: int = c.sim.state[NetSim.TICK]
	c.sim.save()
	c.sim.step_tick(t, c.input_for(0, t), c.input_for(1, t), mask)
	c.stats.mark_action(t)

## Restores `to_tick` from the ring buffer, replays up to `c.tick` via `step_fn`, and logs error.
static func replay_from(c: NetcodeController, to_tick: int, step_fn: Callable) -> void:
	if to_tick >= c.tick:
		return
	var before := c.sim.state.duplicate()
	c.sim.load_tick(to_tick)
	while c.sim.state[NetSim.TICK] < c.tick:
		step_fn.call(c)
	c.stats.record_rewind(before, c.sim)
