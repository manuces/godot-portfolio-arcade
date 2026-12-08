extends Node
## Procedural sound effects: short PCM clips synthesized at startup (no audio files).
## Listens to gameplay signals on the EventBus; nobody calls it directly.

const MIX_RATE := 22050
const VOICES := 6

var _streams: Dictionary[StringName, AudioStreamWAV] = {}
var _players: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_streams[&"swap"] = _synth(520.0, 820.0, 0.07, 0.0, 0.35, false)
	_streams[&"gem"] = _arpeggio([880.0, 1318.5, 1760.0], 0.05, 0.3)
	_streams[&"near"] = _synth(300.0, 1200.0, 0.16, 0.55, 0.3, false)
	_streams[&"crash"] = _synth(180.0, 40.0, 0.45, 0.7, 0.55, true)
	_streams[&"start"] = _arpeggio([523.25, 659.25, 783.99], 0.07, 0.28)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_enabled = SaveStore.sound_enabled
	EventBus.sound_enabled_changed.connect(func(on: bool) -> void: _enabled = on)
	EventBus.lane_switched.connect(func(_lane: int) -> void: play(&"swap", randf_range(0.95, 1.05)))
	EventBus.gem_collected.connect(func(_at: Vector2, _pts: int) -> void: play(&"gem"))
	EventBus.near_miss.connect(func(_at: Vector2, combo: int, _pts: int) -> void:
		play(&"near", 1.0 + 0.08 * mini(combo, 6)))
	EventBus.player_crashed.connect(func(_at: Vector2, _score: int) -> void: play(&"crash"))
	EventBus.run_started.connect(func() -> void: play(&"start"))


func play(id: StringName, pitch: float = 1.0) -> void:
	if not _enabled or not _streams.has(id):
		return
	var p := _players[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	p.stream = _streams[id]
	p.pitch_scale = pitch
	p.play()


## Frequency sweep with exponential decay; optional noise mix and square wave.
func _synth(f_from: float, f_to: float, seconds: float, noise: float, volume: float, square: bool) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var k := float(i) / n
		phase += TAU * lerpf(f_from, f_to, k) / MIX_RATE
		var wave := signf(sin(phase)) * 0.6 if square else sin(phase)
		var s := lerpf(wave, randf_range(-1.0, 1.0), noise)
		var env := minf(1.0, i / (0.004 * MIX_RATE)) * exp(-4.0 * k)
		data.encode_s16(i * 2, int(clampf(s * env * volume, -1.0, 1.0) * 32767.0))
	return _wav(data)


func _arpeggio(notes: Array[float], note_seconds: float, volume: float) -> AudioStreamWAV:
	var per := int(note_seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(per * notes.size() * 2)
	var phase := 0.0
	for j in notes.size():
		for i in per:
			phase += TAU * notes[j] / MIX_RATE
			var k := float(i) / per
			var env := minf(1.0, i / (0.003 * MIX_RATE)) * (1.0 - k * 0.7)
			var s := (sin(phase) + 0.3 * sin(phase * 2.0)) * env * volume
			data.encode_s16((j * per + i) * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w
