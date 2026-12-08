class_name Autopilot
extends RefCounted
## Tiny bot used by the headless tests and the README capture.
## It only reads world state and answers "which lane do I want?".


## `world` is the GameWorld node (untyped to keep this class free of scene dependencies).
func choose_lane(world: Node2D) -> int:
	var py: float = world.player_y()
	var speed: float = world.current_speed
	var look := speed * 0.42 + 120.0
	var cur: int = world.lane
	var other := 1 - cur
	if lane_blocked(world, cur, py - look, py + world.PLAYER_RADIUS + 12.0):
		if not lane_blocked(world, other, py - speed * 0.16 - 60.0, py + world.PLAYER_RADIUS + 12.0):
			return other
		return cur
	# Safe where we are: grab a gem in the other lane if the path there is clear.
	for g: Variant in world.gems:
		if g.lane == other and g.y > py - look and g.y < py:
			if not lane_blocked(world, other, g.y - 40.0, py + world.PLAYER_RADIUS + 12.0):
				return other
	return cur


func lane_blocked(world: Node2D, lane_index: int, top: float, bottom: float) -> bool:
	var half_h: float = world.OBSTACLE_SIZE.y * 0.5
	for o: Variant in world.obstacles:
		if o.lane == lane_index and o.y + half_h > top and o.y - half_h < bottom:
			return true
	return false
