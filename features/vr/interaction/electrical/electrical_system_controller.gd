class_name ElectricalSystemController
extends Node3D

signal power_state_changed(is_powered: bool)
signal loto_applied(success: bool)
signal arc_flash_triggered(reason: String)
signal safety_event(reason: String, corrective_action: String)
signal f002_activated
signal f002_cleared
signal state_changed

enum F002Step { INACTIVE, SWITCH_OFF, VERIFY_ZERO, APPLY_LOTO, REARM_Q3, REMOVE_LOTO, SWITCH_ON, RESET_VFD }

const LIVE_VOLTAGE: float = 220.0
const LIVE_VOLTAGE_THRESHOLD: float = 50.0

@onready var mccb: ElectricalBreaker = get_parent().get_node_or_null("MCCB") as ElectricalBreaker
@onready var breaker_q1: ElectricalBreaker = get_parent().get_node_or_null("Q1") as ElectricalBreaker
@onready var breaker_q2: ElectricalBreaker = get_parent().get_node_or_null("Q2") as ElectricalBreaker
@onready var breaker_q3: ElectricalBreaker = get_parent().get_node_or_null("Q3") as ElectricalBreaker
@onready var loto_receiver: Area3D = get_parent().get_node_or_null("LOTOReceiver") as Area3D
@onready var loto_lock: VRGrabbable = get_parent().get_node_or_null("LOTOLock") as VRGrabbable
@onready var multimeter: Multimeter = get_parent().get_node_or_null("Multimeter") as Multimeter
@onready var vfd_controller: VFDController = get_parent().get_node_or_null("VFDController") as VFDController
@onready var availability_pilot: MeshInstance3D = get_parent().get_node_or_null("AvailabilityPilot") as MeshInstance3D
@onready var pilot_label: Label3D = get_parent().get_node_or_null("PilotLabel") as Label3D

var is_main_power_on: bool = true
var is_loto_locked: bool = false
var f002_active: bool = false
var f002_step: F002Step = F002Step.INACTIVE
var last_hazard: String = ""
var last_corrective_action: String = ""
var _lock_hazard_reported: bool = false
var _rejecting_mccb: bool = false
var _zero_voltage_verified: bool = false
var _unsafe_touch_reported: bool = false
var _arc_light: OmniLight3D
var _arc_particles: CPUParticles3D
var _arc_audio: AudioStreamPlayer3D
var _arc_generator: AudioStreamGenerator

func _ready() -> void:
	if mccb != null:
		mccb.state_changed.connect(_on_mccb_state_changed)
		mccb.set_state(mccb.initial_state, false)
	if breaker_q1 != null:
		breaker_q1.state_changed.connect(_on_auxiliary_breaker_changed)
	if breaker_q2 != null:
		breaker_q2.state_changed.connect(_on_auxiliary_breaker_changed)
	if breaker_q3 != null:
		breaker_q3.state_changed.connect(_on_q3_state_changed)
		breaker_q3.rearm_requested.connect(_on_q3_rearm_requested)
	if loto_receiver != null:
		loto_receiver.body_exited.connect(_on_loto_body_exited)
	if multimeter != null:
		multimeter.reading_changed.connect(_on_meter_reading)
		multimeter.live_phase_contact.connect(_on_live_phase_contact)
	if vfd_controller != null:
		vfd_controller.system_controller = self
		vfd_controller.set_fault_active(false)
	is_main_power_on = mccb != null and mccb.state == ElectricalBreaker.State.ON
	_setup_arc_feedback()
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _physics_process(_delta: float) -> void:
	if loto_receiver == null or is_loto_locked:
		return
	for body: Node3D in loto_receiver.get_overlapping_bodies():
		if body == loto_lock and loto_lock != null and not is_instance_valid(loto_lock.held_by):
			_apply_loto()
			return

func _on_mccb_state_changed(state: ElectricalBreaker.State) -> void:
	if _rejecting_mccb:
		return
	var wants_power := state == ElectricalBreaker.State.ON
	if wants_power and is_loto_locked:
		_rejecting_mccb = true
		mccb.set_state(ElectricalBreaker.State.OFF)
		_rejecting_mccb = false
		trigger_hazard(
			"Intento de energizar el MCCB con el bloqueo LOTO instalado.",
			"Mantenga el MCCB en OFF y retire el candado solo después de verificar ausencia de tensión."
		)
		return
	if wants_power and f002_active and f002_step != F002Step.SWITCH_ON and f002_step != F002Step.RESET_VFD:
		_rejecting_mccb = true
		mccb.set_state(ElectricalBreaker.State.OFF)
		_rejecting_mccb = false
		trigger_hazard(
			"Intento de energizar antes de completar la secuencia segura de F002.",
			"Verifique 0 V, aplique LOTO, rearme Q3 y retire el bloqueo antes de energizar."
		)
		return
	if is_main_power_on == wants_power:
		return
	is_main_power_on = wants_power
	if not is_main_power_on:
		_unsafe_touch_reported = false
		if f002_active and f002_step == F002Step.SWITCH_OFF:
			f002_step = F002Step.VERIFY_ZERO
	else:
		if f002_active and f002_step == F002Step.SWITCH_ON:
			f002_step = F002Step.RESET_VFD
		_zero_voltage_verified = false
	power_state_changed.emit(is_main_power_on)
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _on_auxiliary_breaker_changed(_state: ElectricalBreaker.State) -> void:
	_sync_vfd_supply()
	state_changed.emit()

func _on_q3_state_changed(state: ElectricalBreaker.State) -> void:
	if state == ElectricalBreaker.State.TRIP and vfd_controller != null:
		vfd_controller.set_fault_active(true)
	_sync_vfd_supply()
	if f002_active and f002_step == F002Step.REARM_Q3 and state == ElectricalBreaker.State.ON:
		f002_step = F002Step.REMOVE_LOTO
	state_changed.emit()

func _on_q3_rearm_requested() -> void:
	if (
		f002_active
		and f002_step == F002Step.REARM_Q3
		and not is_main_power_on
		and _zero_voltage_verified
		and is_loto_locked
	):
		breaker_q3.set_state(ElectricalBreaker.State.ON)
		return
	trigger_hazard(
		"Intento de rearme de Q3 sin completar la verificación segura.",
		"Baje el MCCB, mida 0 V con ambas puntas, aplique LOTO y vuelva a solicitar el rearme."
	)

func _apply_loto() -> void:
	if is_main_power_on or get_voltage_at_test_point() > LIVE_VOLTAGE_THRESHOLD:
		if not _lock_hazard_reported:
			_lock_hazard_reported = true
			trigger_hazard(
				"Intento de colocar el bloqueo LOTO con tensión activa.",
				"Retire el candado, baje el MCCB y confirme 0 V antes de aplicar LOTO."
			)
			if loto_lock != null:
				loto_lock.reset_object()
		return
	is_loto_locked = true
	loto_lock.freeze = true
	_lock_hazard_reported = false
	if f002_active and f002_step == F002Step.APPLY_LOTO:
		f002_step = F002Step.REARM_Q3
	loto_applied.emit(true)
	_sync_vfd_supply()
	state_changed.emit()

func _on_loto_body_exited(body: Node3D) -> void:
	if body != loto_lock:
		return
	_lock_hazard_reported = false
	if not is_loto_locked:
		return
	is_loto_locked = false
	if f002_active and f002_step == F002Step.REMOVE_LOTO:
		f002_step = F002Step.SWITCH_ON
	_sync_vfd_supply()
	state_changed.emit()

func _on_meter_reading(reading: float, grounded: bool) -> void:
	if not grounded or absf(reading) > 0.1:
		if absf(reading) > LIVE_VOLTAGE_THRESHOLD and not is_loto_locked and not _unsafe_touch_reported:
			_unsafe_touch_reported = true
			trigger_hazard(
				"Contacto de prueba con fase energizada sin bloqueo LOTO.",
				"Retire las puntas, desenergice el circuito y aplique el procedimiento LOTO."
			)
		return
	_unsafe_touch_reported = false
	if f002_active and f002_step == F002Step.VERIFY_ZERO:
		_zero_voltage_verified = true
		f002_step = F002Step.APPLY_LOTO
		state_changed.emit()

func _on_live_phase_contact(voltage: float) -> void:
	if voltage > LIVE_VOLTAGE_THRESHOLD and not is_loto_locked and not _unsafe_touch_reported:
		_unsafe_touch_reported = true
		trigger_hazard(
			"Contacto de prueba con fase energizada sin bloqueo LOTO.",
			"Retire las puntas, desenergice el circuito y aplique el procedimiento LOTO."
		)

func _update_voltage_points() -> void:
	var voltage := LIVE_VOLTAGE if is_main_power_on else 0.0
	for source_node: Node in get_parent().get_children():
		var source := source_node as Area3D
		if source != null and source.is_in_group(&"voltage_source"):
			source.set_meta(&"active_voltage", voltage)

func _sync_vfd_supply() -> void:
	var supply_available := (
		is_main_power_on
		and not is_loto_locked
		and _breaker_is_on(breaker_q1)
		and _breaker_is_on(breaker_q2)
		and _breaker_is_on(breaker_q3)
		and not f002_active
	)
	if vfd_controller != null:
		vfd_controller.set_supply_available(supply_available)
	if availability_pilot != null:
		availability_pilot.visible = supply_available
	if pilot_label != null:
		pilot_label.text = "DISPONIBLE" if supply_available else "SIN DISPONIBILIDAD"

func _breaker_is_on(breaker: ElectricalBreaker) -> bool:
	return breaker != null and breaker.state == ElectricalBreaker.State.ON

func can_start_vfd() -> bool:
	return vfd_start_block_reason().is_empty()

func vfd_start_block_reason() -> String:
	if not is_main_power_on:
		return "Arranque bloqueado: el MCCB principal está en OFF."
	if is_loto_locked:
		return "Arranque bloqueado: hay un bloqueo LOTO instalado."
	if not _breaker_is_on(breaker_q1) or not _breaker_is_on(breaker_q2) or not _breaker_is_on(breaker_q3):
		return "Arranque bloqueado: compruebe que Q1, Q2 y Q3 estén en ON."
	if f002_active:
		return "Arranque bloqueado: la falla F002 requiere una secuencia segura de rearme."
	return ""

func vfd_reset_block_reason() -> String:
	if f002_active and f002_step != F002Step.RESET_VFD:
		return "Rearme prematuro del VFD durante F002."
	return ""

func vfd_reset_succeeded() -> void:
	if not f002_active:
		return
	f002_active = false
	f002_step = F002Step.INACTIVE
	_zero_voltage_verified = false
	if vfd_controller != null:
		vfd_controller.set_fault_active(false)
	_sync_vfd_supply()
	f002_cleared.emit()
	state_changed.emit()

func activate_f002() -> void:
	if f002_active:
		return
	f002_active = true
	f002_step = F002Step.SWITCH_OFF
	_zero_voltage_verified = false
	if breaker_q3 != null:
		breaker_q3.set_state(ElectricalBreaker.State.TRIP)
	if vfd_controller != null:
		vfd_controller.set_fault_active(true)
	_sync_vfd_supply()
	f002_activated.emit()
	state_changed.emit()

func get_voltage_at_test_point() -> float:
	return LIVE_VOLTAGE if is_main_power_on else 0.0

func trigger_hazard(reason: String, corrective_action: String = "Detenga la maniobra y siga el procedimiento seguro antes de continuar.") -> void:
	last_hazard = reason
	last_corrective_action = corrective_action
	arc_flash_triggered.emit(reason)
	safety_event.emit(reason, corrective_action)
	_play_arc_flash()

func _setup_arc_feedback() -> void:
	_arc_light = OmniLight3D.new()
	_arc_light.name = "ArcFlashLight"
	_arc_light.position = Vector3(-0.75, 0.3, 0.42)
	_arc_light.light_color = Color(1.0, 0.45, 0.12)
	_arc_light.light_energy = 0.0
	_arc_light.omni_range = 3.2
	_arc_light.shadow_enabled = false
	add_child(_arc_light)

	_arc_particles = CPUParticles3D.new()
	_arc_particles.name = "ArcSparks"
	_arc_particles.position = _arc_light.position
	_arc_particles.amount = 28
	_arc_particles.lifetime = 0.35
	_arc_particles.one_shot = true
	_arc_particles.emitting = false
	_arc_particles.direction = Vector3(0.0, 1.0, 0.0)
	_arc_particles.spread = 85.0
	_arc_particles.gravity = Vector3(0.0, -5.0, 0.0)
	_arc_particles.initial_velocity_min = 1.0
	_arc_particles.initial_velocity_max = 3.5
	_arc_particles.scale_amount_min = 0.015
	_arc_particles.scale_amount_max = 0.04
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.025
	spark_mesh.height = 0.05
	_arc_particles.mesh = spark_mesh
	add_child(_arc_particles)

	_arc_audio = AudioStreamPlayer3D.new()
	_arc_audio.name = "ArcDischargeSound"
	_arc_audio.position = _arc_light.position
	_arc_generator = AudioStreamGenerator.new()
	_arc_generator.mix_rate = 22050.0
	_arc_generator.buffer_length = 0.3
	_arc_audio.stream = _arc_generator
	_arc_audio.volume_db = -10.0
	add_child(_arc_audio)

func _play_arc_flash() -> void:
	if _arc_light != null:
		_arc_light.light_energy = 3.5
		var tween := create_tween()
		tween.tween_property(_arc_light, "light_energy", 0.0, 0.3)
	if _arc_particles != null:
		_arc_particles.restart()
		_arc_particles.emitting = true
	if _arc_audio == null:
		return
	_arc_audio.play()
	var playback := _arc_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var sample_count := int(_arc_generator.mix_rate * 0.12)
	for index: int in range(sample_count):
		var envelope := exp(-float(index) / 420.0)
		var noise := randf_range(-1.0, 1.0) * envelope * 0.45
		playback.push_frame(Vector2(noise, noise))

func reset_system() -> void:
	f002_active = false
	f002_step = F002Step.INACTIVE
	_zero_voltage_verified = false
	is_loto_locked = false
	_lock_hazard_reported = false
	_rejecting_mccb = false
	_unsafe_touch_reported = false
	if mccb != null:
		mccb.set_state(ElectricalBreaker.State.ON)
	if breaker_q1 != null:
		breaker_q1.set_state(ElectricalBreaker.State.ON)
	if breaker_q2 != null:
		breaker_q2.set_state(ElectricalBreaker.State.ON)
	if breaker_q3 != null:
		breaker_q3.set_state(ElectricalBreaker.State.ON)
	if loto_lock != null:
		loto_lock.reset_object()
	is_main_power_on = true
	if vfd_controller != null:
		vfd_controller.set_fault_active(false)
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()
