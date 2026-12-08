extends Node
## Global signal hub. Systems talk to each other only through these signals,
## so the world, the UI, audio and persistence never hold references to each other.

@warning_ignore_start("unused_signal")

# --- Requests (UI / input -> game flow) ---------------------------------------
signal start_requested
signal pause_requested(paused: bool)
signal menu_requested
signal sound_toggle_requested

# --- Game flow (Main -> everyone) ---------------------------------------------
signal state_changed(state: int)
signal run_started
signal run_ended(score: int, best: int, is_new_best: bool)

# --- Gameplay (World -> UI / audio) -------------------------------------------
signal score_changed(score: int)
signal lane_switched(lane: int)
signal gem_collected(at: Vector2, points: int)
signal near_miss(at: Vector2, combo: int, points: int)
signal player_crashed(at: Vector2, final_score: int)

# --- Settings / persistence ---------------------------------------------------
signal best_score_changed(best: int)
signal sound_enabled_changed(enabled: bool)
