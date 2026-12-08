extends Node2D
## Gameplay: two lanes, the player orb, falling blocks and gems.
## All simulation happens in step(delta) so tests can drive it deterministically.

const FloatText := preload("res://game/float_text.gd")

const PLAYER_RADIUS := 30.0
const OBSTACLE_SIZE := Vector2(160.0, 58.0)
const GEM_RADIUS := 22.0
const SWITCH_TIME := 0.11
const SPAWN_Y := -120.0
const TRAIL_LENGTH := 9
const STAR_COUNT := 46
## A switch away from a block this close (in seconds of travel) counts as a near miss.
const NEAR_MISS_SECONDS := 0.2
const IDLE_SCROLL_SPEED := 140.0


class Obstacle:
	var lane: int
	var y: float
	var passed := false
	var near_candidate := false


class Gem:
	var lane: int
	var y: float
	var phase: float


@export var curve: DifficultyCurve = preload("res://data/default_difficulty.tres")

var running := false
## Tests set this and call step() themselves.
var manual_stepping := false
var autopilot_enabled := false
## Capture helper: the autopilot stops dodging after this many seconds (< 0 = never).
var autopilot_crash_after := -1.0

var rng := RandomNumberGenerator.new()
var scorer := ScoreKeeper.new()
var elapsed := 0.0
var current_speed := 0.0
var lane := 0
var obstacles: Array[Obstacle] = []
var gems: Array[Gem] = []

var _from_x := 0.0
var _switch_t := 1.0
var _player_x := 0.0
var _player_visible := true
var _spawn_timer := 0.0
var _last_obstacle_lane := 0
var _last_score := -1
var _scroll := 0.0
var _shake := 0.0
var _squash := 0.0
var _time := 0.0
var _trail: Array[float] = []
var _stars: Array[Vector3] = []
var _autopilot := Autopilot.new()
var _block_box := StyleBoxFlat.new()
var _shade_box := StyleBoxFlat.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for box: StyleBoxFlat in [_block_box, _shade_box]:
		box.set_corner_radius_all(16)
		box.anti_aliasing = true
	_block_box.bg_color = Palette.OBSTACLE
	_shade_box.bg_color = Palette.OBSTACLE_SHADE
	var size := view_size()
	for i in STAR_COUNT:
		_stars.append(Vector3(randf() * size.x, randf() * size.y, randf_range(0.15, 1.0)))
	_player_x = lane_x(lane)
	_from_x = _player_x
	EventBus.run_started.connect(start_run)
	EventBus.state_changed.connect(_on_state_changed)


func _process(delta: float) -> void:
	if not manual_stepping:
		step(minf(delta, 1.0 / 20.0))


func _unhandled_input(event: InputEvent) -> void:
	if not running or autopilot_enabled:
		return
	var mb := event as InputEventMouseButton
	var tapped: bool = mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if tapped or event.is_action_pressed(&"flip"):
		switch_lane()
	elif event.is_action_pressed(&"lane_left") and lane != 0:
		switch_lane()
	elif event.is_action_pressed(&"lane_right") and lane != 1:
		switch_lane()
	else:
		return
	get_viewport().set_input_as_handled()


# --- Public API ----------------------------------------------------------------

func start_run(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	scorer.reset()
	obstacles.clear()
	gems.clear()
	elapsed = 0.0
	lane = 0
	_switch_t = 0.0  # glide from the idle spot into lane 0
	_player_x = view_size().x * 0.5
	_from_x = _player_x
	_trail.clear()
	_spawn_timer = 1.0
	_last_score = -1
	_player_visible = true
	current_speed = curve.speed_at(0.0)
	running = true


## Back to the idle attract look (menu).
func reset_idle() -> void:
	running = false
	obstacles.clear()
	gems.clear()
	lane = 0
	_switch_t = 1.0
	_player_x = lane_x(0)
	_trail.clear()
	_player_visible = true


func switch_lane() -> void:
	if not running:
		return
	var speed := curve.speed_at(elapsed)
	var py := player_y()
	for o in obstacles:
		var gap := (py - PLAYER_RADIUS) - (o.y + OBSTACLE_SIZE.y * 0.5)
		if o.lane == lane and gap > -OBSTACLE_SIZE.y and gap < speed * NEAR_MISS_SECONDS:
			o.near_candidate = true
	_from_x = _player_x
	lane = 1 - lane
	_switch_t = 0.0
	_squash = 1.0
	EventBus.lane_switched.emit(lane)


func step(delta: float) -> void:
	_time += delta
	if running:
		_step_run(delta)
	else:
		_scroll += IDLE_SCROLL_SPEED * delta
		_move_stars(IDLE_SCROLL_SPEED * delta)
	_update_fx(delta)
	queue_redraw()


func view_size() -> Vector2:
	var size := get_viewport_rect().size if is_inside_tree() else Vector2.ZERO
	return size if size.x > 0.0 else Vector2(720, 1280)


func lane_x(index: int) -> float:
	var w := view_size().x
	return w * 0.5 + (-1.0 if index == 0 else 1.0) * minf(w * 0.22, 170.0)


func player_y() -> float:
	return view_size().y * 0.76


func player_position() -> Vector2:
	return Vector2(_player_x, player_y())


func is_switching() -> bool:
	return _switch_t < 1.0


func _on_state_changed(state: int) -> void:
	if state == GameFlow.State.MENU:
		reset_idle()


# --- Simulation -----------------------------------------------------------------

func _step_run(delta: float) -> void:
	elapsed += delta
	current_speed = curve.speed_at(elapsed)
	var dy := current_speed * delta
	_scroll += dy
	scorer.add_distance(dy)
	scorer.tick(delta)
	_move_stars(dy)

	if autopilot_enabled and not is_switching():
		var want := _autopilot.choose_lane(self)
		if autopilot_crash_after >= 0.0 and elapsed >= autopilot_crash_after:
			want = _nearest_obstacle_lane()
		if want != lane:
			switch_lane()

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_row()
		_spawn_timer += curve.spawn_interval_at(elapsed)

	_switch_t = minf(1.0, _switch_t + delta / SWITCH_TIME)
	_player_x = lerpf(_from_x, lane_x(lane), ease(_switch_t, 0.4))
	_trail.push_front(_player_x)
	if _trail.size() > TRAIL_LENGTH:
		_trail.pop_back()

	var limit := view_size().y + 120.0
	var py := player_y()
	var player := player_position()
	for o in obstacles.duplicate():
		o.y += dy
		if _hits(o, player):
			_crash()
			return
		if not o.passed and o.y - OBSTACLE_SIZE.y * 0.5 > py + PLAYER_RADIUS:
			o.passed = true
			if o.near_candidate:
				var pts := scorer.add_near_miss()
				var at := Vector2(lane_x(o.lane), py)
				EventBus.near_miss.emit(at, scorer.combo, pts)
				_float_text(at + Vector2(0, -60), "NEAR MISS x%d" % scorer.combo, Palette.PLAYER)
				_shake = maxf(_shake, 4.0)
		if o.y > limit:
			obstacles.erase(o)

	for g in gems.duplicate():
		g.y += dy
		g.phase += delta * 5.0
		if Vector2(lane_x(g.lane), g.y).distance_to(player) < PLAYER_RADIUS + GEM_RADIUS:
			gems.erase(g)
			var pts := scorer.add_gem()
			var at := Vector2(lane_x(g.lane), g.y)
			EventBus.gem_collected.emit(at, pts)
			_burst(at, Palette.GEM, 14, 260.0, 0.45)
			_float_text(at + Vector2(0, -40), "+%d" % pts, Palette.GEM)
		elif g.y > limit:
			gems.erase(g)

	var s := scorer.score
	if s != _last_score:
		_last_score = s
		EventBus.score_changed.emit(s)


func _spawn_row() -> void:
	var o := Obstacle.new()
	var repeat := rng.randf() < curve.repeat_lane_chance
	o.lane = _last_obstacle_lane if repeat else 1 - _last_obstacle_lane
	o.y = SPAWN_Y
	obstacles.append(o)
	_last_obstacle_lane = o.lane
	if rng.randf() < curve.gem_chance:
		var g := Gem.new()
		g.lane = 1 - o.lane
		g.y = SPAWN_Y
		g.phase = rng.randf() * TAU
		gems.append(g)


func _hits(o: Obstacle, player: Vector2) -> bool:
	var half := OBSTACLE_SIZE * 0.5
	var c := Vector2(lane_x(o.lane), o.y)
	var closest := Vector2(clampf(player.x, c.x - half.x, c.x + half.x), clampf(player.y, c.y - half.y, c.y + half.y))
	return closest.distance_to(player) < PLAYER_RADIUS * 0.82  # small forgiveness


func _crash() -> void:
	running = false
	_player_visible = false
	_shake = 22.0
	var at := player_position()
	_burst(at, Palette.PLAYER, 46, 620.0, 0.9, 1.8)
	_burst(at, Palette.OBSTACLE, 22, 420.0, 0.7, 1.4)
	EventBus.player_crashed.emit(at, scorer.score)


func _nearest_obstacle_lane() -> int:
	var py := player_y()
	var best := lane
	var best_gap := INF
	for o in obstacles:
		var gap := py - o.y
		if gap > 0.0 and gap < best_gap:
			best_gap = gap
			best = o.lane
	return best


func _move_stars(dy: float) -> void:
	var size := view_size()
	for i in _stars.size():
		var s := _stars[i]
		s.y += dy * s.z * 0.35
		if s.y > size.y:
			s = Vector3(randf() * size.x, s.y - size.y, s.z)
		_stars[i] = s


# --- Juice ------------------------------------------------------------------------

func _update_fx(delta: float) -> void:
	_squash = move_toward(_squash, 0.0, delta * 6.0)
	_shake = lerpf(_shake, 0.0, 1.0 - exp(-delta * 9.0))
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake if _shake > 0.3 else Vector2.ZERO


func _burst(at: Vector2, color: Color, amount: int, speed: float, lifetime: float, size: float = 1.0) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.spread = 180.0
	p.gravity = Vector2(0, 420)
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.scale_amount_min = 4.0 * size
	p.scale_amount_max = 9.0 * size
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.finished.connect(p.queue_free)
	add_child(p)
	p.emitting = true


func _float_text(at: Vector2, text: String, color: Color) -> void:
	var t := FloatText.new()
	t.text = text
	t.color = color
	t.position = at
	add_child(t)


# --- Drawing ----------------------------------------------------------------------

func _draw() -> void:
	var size := view_size()
	var pad := 40.0
	var tl := Vector2(-pad, -pad)
	var br := size + Vector2(pad, pad)
	draw_polygon(
		PackedVector2Array([tl, Vector2(br.x, tl.y), br, Vector2(tl.x, br.y)]),
		PackedColorArray([Palette.BG_TOP, Palette.BG_TOP, Palette.BG_BOTTOM, Palette.BG_BOTTOM]))

	for s in _stars:
		draw_circle(Vector2(s.x, s.y), 1.0 + s.z * 2.0, Color(Palette.STAR, 0.15 + s.z * 0.35))

	var dash := 46.0
	var period := 130.0
	var off := fmod(_scroll, period)
	for i in 2:
		var x := lane_x(i)
		var y := -period + off
		while y < size.y:
			draw_line(Vector2(x, y), Vector2(x, y + dash), Palette.LANE, 6.0)
			y += period

	var half := OBSTACLE_SIZE * 0.5
	for o in obstacles:
		var rect := Rect2(Vector2(lane_x(o.lane), o.y) - half, OBSTACLE_SIZE)
		draw_style_box(_shade_box, rect.grow_individual(0, 0, 0, 8))
		draw_style_box(_block_box, rect)
		draw_line(rect.position + Vector2(18, 12), Vector2(rect.end.x - 18, rect.position.y + 12), Color(1, 1, 1, 0.35), 4.0)

	for g in gems:
		var c := Vector2(lane_x(g.lane), g.y)
		var r := GEM_RADIUS * (1.0 + 0.12 * sin(g.phase))
		draw_circle(c, r * 1.9, Color(Palette.GEM, 0.12))
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, -r * 1.25), c + Vector2(r, 0), c + Vector2(0, r * 1.25), c + Vector2(-r, 0)]), Palette.GEM)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, -r * 1.25), c + Vector2(r * 0.45, -r * 0.1), c + Vector2(-r * 0.2, -r * 0.1)]), Color(1, 1, 1, 0.55))

	if not _player_visible:
		return
	var py := player_y()
	if not running:
		py += sin(_time * 3.0) * 8.0
	for i in range(_trail.size() - 1, 0, -1):
		var k := 1.0 - float(i) / TRAIL_LENGTH
		draw_circle(Vector2(_trail[i], py + i * 14.0), PLAYER_RADIUS * (0.35 + 0.55 * k), Color(Palette.PLAYER, 0.28 * k))
	var px := _player_x if running else size.x * 0.5  # idle: hover between the lanes
	draw_set_transform(Vector2(px, py), 0.0, Vector2(1.0 + _squash * 0.28, 1.0 - _squash * 0.2))
	draw_circle(Vector2.ZERO, PLAYER_RADIUS * 1.6, Color(Palette.PLAYER, 0.12))
	draw_circle(Vector2.ZERO, PLAYER_RADIUS, Palette.PLAYER)
	draw_circle(Vector2(-9, -9), PLAYER_RADIUS * 0.32, Color(1, 1, 1, 0.85))
	draw_set_transform(Vector2.ZERO)
