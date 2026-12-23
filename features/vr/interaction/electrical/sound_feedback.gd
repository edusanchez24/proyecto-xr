class_name SoundFeedback
extends Node
## Sonidos cortos generados por código y cuidado del equipo (golpes). Sirve en PC y VR.

const RATE: int = 22050
const PROBE_DAMAGE_SPEED: float = 4.5

var last_sound: StringName = &""
var _streams: Dictionary[StringName, AudioStreamWAV] = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _tool_state: String = ""
var _step: int = 0

@onready var station: Node3D = get_parent() as Node3D

func _ready() -> void:
	_streams = {
		&"click": _make(900.0, 0.035, 0.1),
		&"door": _make(140.0, 0.16, 0.5),
		&"breaker": _make(260.0, 0.07, 0.6),
		&"dial": _make(1500.0, 0.025, 0.2),
		&"lock": _make(520.0, 0.12, 0.35),
		&"beep": _make(2100.0, 0.18, 0.0),
		&"thud": _make(80.0, 0.14, 0.7),
		&"ok": _make(1150.0, 0.2, 0.0)
	}
	for index: int in range(3):
		var player := AudioStreamPlayer.new()
		player.volume_db = -12.0
		add_child(player)
		_players.append(player)
	_connect_sources.call_deferred()

func play(sound: StringName) -> void:
	last_sound = sound
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _streams[sound]
	player.play()

func _process(_delta: float) -> void:
	var meter := station.get_node("Multimeter") as Multimeter
	var clamp_meter := station.get_node("ClampMeter") as ClampMeter
	var state := "%d %s %s" % [meter.mode, meter.active_jack, clamp_meter.jaws_closed]
	if state != _tool_state:
		if not _tool_state.is_empty():
			play(&"dial")
		_tool_state = state
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	if evaluation.current_step > _step:
		play(&"ok")
	_step = evaluation.current_step

func _connect_sources() -> void:
	for node: Node in station.find_children("*", "", true, false):
		if node is VRButton:
			(node as VRButton).activated.connect(play.bind(&"click"))
		elif node is ElectricalBreaker:
			(node as ElectricalBreaker).state_changed.connect(func(_state: int) -> void: play(&"breaker"))
		elif node is ElectricalCabinetDoor:
			(node as ElectricalCabinetDoor).opened_changed.connect(func(_opened: bool) -> void: play(&"door"))
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	electrical.loto_applied.connect(func(_success: bool) -> void: play(&"lock"))
	(station.get_node("Multimeter") as Multimeter).measurement_taken.connect(_on_measurement)
	for tool_name: String in ["Multimeter", "ClampMeter"]:
		var guard := ImpactGuard.new()
		guard.name = "ImpactGuard"
		station.get_node(tool_name).add_child(guard)
		guard.impacted.connect(_on_impact.bind(tool_name))

func _on_measurement(_red: Area3D, _black: Area3D, mode_name: String, value: String) -> void:
	# Pitido de continuidad solo con menos de 10 ohm.
	if mode_name != "CONTINUIDAD" or not value.ends_with("Ω"):
		return
	var reading := value.trim_prefix("CONTINUIDAD ").trim_suffix(" Ω")
	if reading.is_valid_float() and reading.to_float() < 10.0:
		play(&"beep")

func _on_impact(speed: float, tool_name: String) -> void:
	play(&"thud")
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	var label := "multímetro" if tool_name == "Multimeter" else "pinza"
	evaluation.penalize(5, "Golpe del %s: cuide el equipo de medición." % label)
	if tool_name == "Multimeter" and speed >= PROBE_DAMAGE_SPEED:
		var electrical := station.get_node("ElectricalController") as ElectricalSystemController
		electrical.set_scenario_var(&"probe_red_damaged", true)

func _make(frequency: float, duration: float, noise: float) -> AudioStreamWAV:
	var count := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(frequency)
	for index: int in range(count):
		var envelope := 1.0 - float(index) / float(count)
		var tone := sin(TAU * frequency * float(index) / RATE)
		var sample := lerpf(tone, rng.randf_range(-1.0, 1.0), noise) * envelope * 0.6
		data.encode_s16(index * 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
