class_name ScoreKeeper
extends RefCounted
## Pure scoring rules (no nodes), so they are unit-testable.
## 1 point per 100 px travelled, gems and near-miss chains give bonuses.

const PX_PER_POINT := 100.0
const GEM_POINTS := 10
const NEAR_MISS_POINTS := 5
## Near misses closer together than this keep the combo alive.
const COMBO_WINDOW := 2.5
const MAX_COMBO := 8

var distance_px: float = 0.0
var bonus: int = 0
var combo: int = 0
var _combo_timer: float = 0.0


var score: int:
	get:
		return int(distance_px / PX_PER_POINT) + bonus


func reset() -> void:
	distance_px = 0.0
	bonus = 0
	combo = 0
	_combo_timer = 0.0


func add_distance(px: float) -> void:
	distance_px += maxf(px, 0.0)


func tick(delta: float) -> void:
	if combo > 0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo = 0


## Returns the points awarded.
func add_gem() -> int:
	bonus += GEM_POINTS
	return GEM_POINTS


## Returns the points awarded; chains multiply the reward.
func add_near_miss() -> int:
	combo = mini(combo + 1, MAX_COMBO)
	_combo_timer = COMBO_WINDOW
	var points := NEAR_MISS_POINTS * combo
	bonus += points
	return points
