class_name DifficultyCurve
extends Resource
## Tunable difficulty ramp. Designers edit `default_difficulty.tres`; code only samples it.

@export_group("Speed (px/s)")
@export var start_speed: float = 560.0
@export var max_speed: float = 1250.0

@export_group("Spawning (s)")
@export var start_spawn_interval: float = 0.95
@export var min_spawn_interval: float = 0.46

@export_group("Ramp")
## Seconds until the curve reaches its maximum.
@export var ramp_seconds: float = 90.0
## Godot `ease()` curve: < 1 ramps fast early then flattens (ease-out).
@export var ease_curve: float = 0.6
## Chance of a gem appearing next to each obstacle.
@export_range(0.0, 1.0) var gem_chance: float = 0.4
## Chance the next obstacle repeats the previous lane (no switch needed).
@export_range(0.0, 1.0) var repeat_lane_chance: float = 0.3


## 0..1 progress along the ramp at `seconds` into a run.
func progress_at(seconds: float) -> float:
	if ramp_seconds <= 0.0:
		return 1.0
	return ease(clampf(seconds / ramp_seconds, 0.0, 1.0), ease_curve)


func speed_at(seconds: float) -> float:
	return lerpf(start_speed, max_speed, progress_at(seconds))


func spawn_interval_at(seconds: float) -> float:
	return lerpf(start_spawn_interval, min_spawn_interval, progress_at(seconds))
