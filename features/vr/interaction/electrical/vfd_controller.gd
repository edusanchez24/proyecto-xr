class_name VFDController
extends Node3D

signal frequency_changed(frequency_hz: float)
signal running_changed(running: bool)
signal fault_reset_completed
signal direction_changed(reversed: bool)

@export var increase_button: VRButton
@export var decrease_button: VRButton
@export var run_button: VRButton
@export var stop_button: VRButton
@export var reset_button: VRButton
@export var display_label: Label3D
@export var lcd_viewport: SubViewport
@export var lcd_label: Label
@export var lcd_screen: MeshInstance3D
@export var motor_rotor: Node3D
@export_range(1.0, 120.0) var maximum_frequency_hz: float = 60.0
@export_range(0.5, 20.0) var frequency_step_hz: float = 5.0
@export_range(1.0, 30.0) var acceleration_rate_hz_per_second: float = 8.0
@export_range(1.0, 50.0) var deceleration_rate_hz_per_second: float = 12.0

var frequency_hz: float = 0.0
var output_frequency_hz: float = 0.0
var running: bool = false
var fault_active: bool = false
var reverse_direction: bool = false
var _supply_available: bool = false
var _system_controller: Node
var _audio_player: AudioStreamPlayer3D
var _audio_generator: AudioStreamGenerator
var _audio_phase: float = 0.0

var system_controller: Node:
	get:
		return _system_controller
	set(value):
		_system_controller = value

func _ready() -> void:
	if increase_button != null:
		increase_button.activated.connect(_increase_frequency)
	if decrease_button != null:
		decrease_button.activated.connect(_decrease_frequency)
	if run_button != null:
		run_button.activated.connect(_request_start)
	if stop_button != null:
		stop_button.activated.connect(_request_stop)
	if reset_button != null:
		reset_button.activated.connect(_request_reset)
	if lcd_viewport != null:
		lcd_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if lcd_viewport != null and lcd_screen != null:
		var screen_material := StandardMaterial3D.new()
		screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		screen_material.albedo_texture = lcd_viewport.get_texture()
		lcd_screen.material_override = screen_material
	_setup_motor_audio()
	_update_display()

func _physics_process(delta: float) -> void:
	if not _supply_available or fault_active:
		_stop_immediately()
		return
	var target_frequency := frequency_hz if running else 0.0
	if system_controller != null:
		var analog_open := bool(system_controller.call("get_scenario_var", &"vfd_analog_ref_open", false))
		if analog_open:
			target_frequency = 0.0
	var ramp_rate := acceleration_rate_hz_per_second if target_frequency > output_frequency_hz else deceleration_rate_hz_per_second
	output_frequency_hz = move_toward(output_frequency_hz, target_frequency, ramp_rate * delta)
	if is_zero_approx(output_frequency_hz):
		output_frequency_hz = 0.0
	_update_display()

func _process(delta: float) -> void:
	if motor_rotor != null and output_frequency_hz > 0.0:
		# A four-pole motor turns at half the electrical frequency in revolutions per second.
		var rotation_sign := -1.0 if reverse_direction else 1.0
		motor_rotor.rotation.z = wrapf(
			motor_rotor.rotation.z + rotation_sign * TAU * output_frequency_hz * delta / 2.0,
			0.0,
			TAU
		)
	_update_motor_sound()

func _increase_frequency() -> void:
	set_frequency(frequency_hz + frequency_step_hz)

func _decrease_frequency() -> void:
	set_frequency(frequency_hz - frequency_step_hz)

func _request_start() -> void:
	if running:
		return
	var block_reason := ""
	if system_controller != null:
		block_reason = str(system_controller.call("vfd_start_block_reason"))
	elif not _supply_available or fault_active:
		block_reason = "Arranque bloqueado: falta alimentación o existe una falla activa."
	if not block_reason.is_empty():
		if system_controller != null:
			system_controller.call(
				"trigger_hazard",
				block_reason,
				"Energice el circuito y confirme MCCB, Q1, Q2 y Q3 en ON; corrija la falla antes de arrancar."
			)
		return
	if frequency_hz <= 0.0:
		if system_controller != null:
			system_controller.call(
				"trigger_hazard",
				"Intento de arranque del VFD con referencia de frecuencia en 0 Hz.",
				"Seleccione una frecuencia positiva con + antes de pulsar ARRANCAR."
			)
		return
	running = true
	running_changed.emit(true)
	_update_display()

func _request_stop() -> void:
	if not running:
		return
	running = false
	running_changed.emit(false)
	_update_display()

func _request_reset() -> void:
	if system_controller != null:
		var block_reason := str(system_controller.call("vfd_reset_block_reason"))
		if not block_reason.is_empty():
			system_controller.call(
				"trigger_hazard",
				block_reason,
				"Energice el MCCB, restaure Q1, Q2 y Q3 a ON, retire LOTO y complete la secuencia F002 antes de rearmar."
			)
			return
	reset_vfd()
	if system_controller != null:
		system_controller.call("vfd_reset_succeeded")
	fault_reset_completed.emit()

func set_frequency(new_frequency_hz: float) -> void:
	frequency_hz = clampf(new_frequency_hz, 0.0, maximum_frequency_hz)
	frequency_changed.emit(frequency_hz)
	_update_display()

func set_supply_available(available: bool) -> void:
	_supply_available = available
	if not available:
		_stop_immediately()
	else:
		_update_display()

func set_fault_active(active: bool) -> void:
	fault_active = active
	if active:
		_stop_immediately()
	else:
		_update_display()

func set_reverse_direction(reversed: bool) -> void:
	if reverse_direction == reversed:
		return
	reverse_direction = reversed
	direction_changed.emit(reverse_direction)
	_update_display()

func _stop_immediately() -> void:
	if running:
		running = false
		running_changed.emit(false)
	output_frequency_hz = 0.0
	_update_display()

func _update_display() -> void:
	var status := "F002 · TRIP" if fault_active else ("RUN" if running or output_frequency_hz > 0.0 else "STOP")
	var direction := "REV" if reverse_direction else "FWD"
	var text := "VFD\n%05.1f Hz\n%s · %s" % [output_frequency_hz, status, direction]
	if display_label != null:
		display_label.text = text
		display_label.modulate = Color(1.0, 0.2, 0.12) if fault_active else Color(0.4, 1.0, 0.55)
	if lcd_label != null:
		lcd_label.text = text
		lcd_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.12) if fault_active else Color(0.35, 1.0, 0.55))

func _setup_motor_audio() -> void:
	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.name = "MotorSound"
	_audio_player.volume_db = -24.0
	_audio_player.max_distance = 8.0
	_audio_generator = AudioStreamGenerator.new()
	_audio_generator.mix_rate = 22050.0
	_audio_generator.buffer_length = 0.2
	_audio_player.stream = _audio_generator
	add_child(_audio_player)

func _update_motor_sound() -> void:
	if _audio_player == null:
		return
	if output_frequency_hz < 0.1:
		if _audio_player.playing:
			_audio_player.stop()
		return
	if not _audio_player.playing:
		_audio_player.play()
	_audio_player.volume_db = lerpf(-38.0, -18.0, clampf(output_frequency_hz / maximum_frequency_hz, 0.0, 1.0))
	var playback := _audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var sample_count := playback.get_frames_available()
	var tone_hz := 70.0 + output_frequency_hz * 7.0
	for _index: int in range(sample_count):
		var sample := sin(_audio_phase) * 0.08
		_audio_phase = fmod(_audio_phase + TAU * tone_hz / _audio_generator.mix_rate, TAU)
		playback.push_frame(Vector2(sample, sample))

func reset_vfd() -> void:
	frequency_hz = 0.0
	running = false
	output_frequency_hz = 0.0
	fault_active = false
	reverse_direction = false
	frequency_changed.emit(frequency_hz)
	running_changed.emit(false)
	_update_display()
