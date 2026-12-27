class_name SoundBoard
extends Node
## Mọi tiếng trong game. Tiếng một lần phát qua một nhóm loa dùng chung; tiếng lặp to nhỏ dần cho êm.
## File do tools/make_sounds.py tạo ra.

const FOLDER := "res://assets/sounds/"
## Độ to của từng tiếng so với nhau.
const ONCE: Dictionary[StringName, float] = {
	&"creak": 0.55, &"twang": 0.6, &"thud": 1.0, &"crack": 0.85, &"fall": 0.8, &"puff": 0.6, &"click": 0.3, &"turn": 0.22,
	&"alarm": 0.4, &"drums": 0.7, &"crumble": 0.9, &"win": 0.45, &"lose": 0.4}
const LOOPS: Dictionary[StringName, float] = {&"whoosh": 0.4, &"slide": 0.6, &"wind": 0.32, &"haul": 0.45}
const VOICES := 10
## Tiếng lặp mất chừng này giây để đi hết từ im tới to nhất.
const FADE := 0.25
## Gió mạnh chừng này m/s thì kêu to nhất; lặng gió vẫn còn chút nền.
const FULL_WIND := 12.0
const CALM := 0.12
const REMEMBERED := 40

var last_played := &""
## Các tiếng một lần vừa phát, cũ trước mới sau.
var history: Array[StringName] = []

var _streams: Dictionary[StringName, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _loops: Dictionary[StringName, AudioStreamPlayer] = {}
var _wanted: Dictionary[StringName, float] = {}
var _levels: Dictionary[StringName, float] = {}


func _init() -> void:
	for name in ONCE:
		_streams[name] = load(FOLDER + name + ".wav")
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for name in LOOPS:
		var stream: AudioStreamWAV = load(FOLDER + name + ".wav").duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		_loops[name] = player
		_wanted[name] = 0.0
		_levels[name] = 0.0


## Âm lượng chung, 0 tới 1.
static func set_volume(part: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(part * part, 0.0001)))
	AudioServer.set_bus_mute(0, part <= 0.0)


func play(name: StringName, volume := 1.0, pitch := 1.0) -> void:
	last_played = name
	history.append(name)
	if history.size() > REMEMBERED:
		history.pop_front()
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _streams[name]
	voice.volume_db = linear_to_db(maxf(ONCE[name] * volume, 0.001))
	voice.pitch_scale = pitch
	voice.play()


## Tiếng lặp to `level` (0 tới 1); 0 là tắt dần.
func set_loop(name: StringName, level: float) -> void:
	_wanted[name] = level


## Tắt dần các tiếng lặp của trận, chỉ còn gió.
func hush() -> void:
	for name in _wanted:
		if name != &"wind":
			_wanted[name] = 0.0


func set_wind(speed: float) -> void:
	set_loop(&"wind", lerpf(CALM, 1.0, clampf(speed / FULL_WIND, 0.0, 1.0)))


func looping(name: StringName) -> bool:
	return _levels[name] > 0.0 or _wanted[name] > 0.0


func loop_level(name: StringName) -> float:
	return _levels[name]


## Im ngay mọi tiếng.
func stop_all() -> void:
	for voice in _voices:
		voice.stop()
	for name in _loops:
		_loops[name].stop()
		_wanted[name] = 0.0
		_levels[name] = 0.0
	last_played = &""
	history.clear()


func _exit_tree() -> void:
	stop_all()


func _process(delta: float) -> void:
	for name in _loops:
		if _levels[name] == _wanted[name]:
			continue
		_levels[name] = move_toward(_levels[name], _wanted[name], delta / FADE)
		var player := _loops[name]
		if _levels[name] <= 0.0:
			player.stop()
			continue
		player.volume_db = linear_to_db(LOOPS[name] * _levels[name])
		if not player.playing:
			player.play()
