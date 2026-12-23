class_name ElectricalSystemController
extends Node3D

signal power_state_changed(is_powered: bool)
signal loto_applied(success: bool)
signal arc_flash_triggered(reason: String)
signal safety_event(reason: String, corrective_action: String)
signal f002_activated
signal f002_cleared
signal state_changed
signal scenario_applied

enum F002Step { INACTIVE, SWITCH_OFF, VERIFY_ZERO, APPLY_LOTO, REARM_Q3, REMOVE_LOTO, SWITCH_ON, RESET_VFD }

const LIVE_VOLTAGE: float = 220.0
const LIVE_VOLTAGE_THRESHOLD: float = 50.0

const SCENARIOS: Dictionary[StringName, Dictionary] = {
	&"nominal": {
		&"label": "Operación Estándar",
		&"v_l1": 220.0,
		&"v_l2": 220.0,
		&"v_l3": 220.0,
		&"pe_connected": true,
		&"fuse_f1_blown": false,
		&"km1_welded": false,
		&"q3_tripped": false,
		&"f002_active": false,
		&"winding_fault": "none",
		&"probe_red_damaged": false,
		&"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm",
		&"loto_padlock_on": false,
		&"loto_tag_on": false,
		&"estop_latched": false,
		&"vfd_analog_ref_open": false
	},
	&"f002_trip": {
		&"label": "Falla F002 - Disparo Q3",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": true, &"f002_active": true, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"false_zero_probe": {
		&"label": "Falso Cero por Punta Dañada",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": true, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"f1_blown_live_power": {
		&"label": "F1 Abierto con Potencia Viva",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": true, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"km1_welded": {
		&"label": "Contactor KM1 Soldado",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": true,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"floating_pe": {
		&"label": "Tierra Flotante / PE Desconectada",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": false, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"analog_ref_open": {
		&"label": "Falla Lazo Analógico 0-10 V",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": true
	},
	&"phase_loss_l2": {
		&"label": "Pérdida de fase L2",
		&"v_l1": 220.0, &"v_l2": 0.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"socket_fault": {
		&"label": "Falla en toma T-03",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	},
	&"overload_socket": {
		&"label": "Sobrecarga de enchufes",
		&"v_l1": 220.0, &"v_l2": 220.0, &"v_l3": 220.0,
		&"pe_connected": true, &"fuse_f1_blown": false, &"km1_welded": false,
		&"q3_tripped": false, &"f002_active": false, &"winding_fault": "none",
		&"probe_red_damaged": false, &"meter_fuse_10a_blown": false,
		&"active_jack": "VOhm", &"loto_padlock_on": false, &"loto_tag_on": false,
		&"estop_latched": false, &"vfd_analog_ref_open": false
	}
}

var scenario_vars: Dictionary[StringName, Variant] = {}
var scenario_name: StringName = &"nominal"
var random_exam_active: bool = false
var hidden_exam_scenario: StringName = &""
var seed_value: int = 0
var _seed_vars: Dictionary[StringName, Variant] = {}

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
@onready var contactor_visual: MeshInstance3D = get_parent().get_node_or_null("Contactor/Visual") as MeshInstance3D
@onready var contactor_label: Label3D = get_parent().get_node_or_null("ContactorLabel") as Label3D
@onready var emergency_stop_button: VRButton = get_parent().get_node_or_null("EmergencyStop") as VRButton
@onready var emergency_release_button: VRButton = get_parent().get_node_or_null("EmergencyRelease") as VRButton
@onready var emergency_state_label: Label3D = get_parent().get_node_or_null("EmergencyStateLabel") as Label3D
@onready var emergency_release_ring: Node3D = get_parent().get_node_or_null("EmergencyRelease/RingVisual") as Node3D

var is_main_power_on: bool = true
var is_loto_locked: bool = false
var emergency_stop_active: bool = false
var f1_open: bool = false
var f2_open: bool = false
var phase_l2_open: bool = false
var rcd_tripped: bool = false
var safety_relay_reset: bool = true
var plc_enabled: bool = false
var control_mode: StringName = &"manual"
var active_fault_scenario: StringName = &""
var f002_active: bool = false
var f002_step: F002Step = F002Step.INACTIVE
var q3_tripped: bool = false
var km1_welded: bool = false
var winding_fault: String = "none"
var last_hazard: String = ""
var last_corrective_action: String = ""
var _lock_hazard_reported: bool = false
var _rejecting_mccb: bool = false
var _zero_voltage_verified: bool = false
var _verified_zero_phases: Dictionary[StringName, bool] = {}
var _unsafe_touch_reported: bool = false
var _arc_light: OmniLight3D
var _arc_particles: CPUParticles3D
var _arc_audio: AudioStreamPlayer3D
var _arc_generator: AudioStreamGenerator
var _contactor_material: StandardMaterial3D
var _dynamic_test_points: Array[Area3D] = []

func _ready() -> void:
	apply_scenario(&"nominal")
	if mccb != null:
		mccb.state_changed.connect(_on_mccb_state_changed)
		mccb.blocked_interaction.connect(_on_mccb_blocked_interaction)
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
		multimeter.phase_measurement_validated.connect(_on_phase_measurement_validated)
		multimeter.short_circuit.connect(_on_short_circuit)
	if vfd_controller != null:
		vfd_controller.system_controller = self
		vfd_controller.running_changed.connect(_on_vfd_running_changed)
		vfd_controller.set_fault_active(false)
	if emergency_stop_button != null:
		emergency_stop_button.activated.connect(_on_emergency_stop_pressed)
	if emergency_release_button != null:
		emergency_release_button.activated.connect(_on_emergency_release_turned)
	if contactor_visual != null:
		_contactor_material = contactor_visual.material_override.duplicate() as StandardMaterial3D
		contactor_visual.material_override = _contactor_material
	_create_measurement_points()
	is_main_power_on = mccb != null and mccb.state == ElectricalBreaker.State.ON
	_setup_arc_feedback()
	_update_voltage_points()
	_sync_vfd_supply()
	_sync_emergency_stop_visuals()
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
		_lock_hazard_reported = false
		_zero_voltage_verified = false
		_verified_zero_phases.clear()
		if f002_active and f002_step == F002Step.SWITCH_OFF:
			f002_step = F002Step.VERIFY_ZERO
	else:
		_verified_zero_phases.clear()
		if f002_active and f002_step == F002Step.SWITCH_ON:
			f002_step = F002Step.RESET_VFD
		_zero_voltage_verified = false
	power_state_changed.emit(is_main_power_on)
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _on_mccb_blocked_interaction(_state: ElectricalBreaker.State) -> void:
	trigger_hazard(
		"Intento de energizar el MCCB con el bloqueo LOTO instalado.",
		"Mantenga el MCCB en OFF y retire el candado solo después de verificar ausencia de tensión."
	)

func _on_auxiliary_breaker_changed(_state: ElectricalBreaker.State) -> void:
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _on_vfd_running_changed(is_running: bool) -> void:
	if contactor_label != null:
		contactor_label.text = "CONTACTOR · CERRADO" if is_running else "CONTACTOR · ABIERTO"
	if _contactor_material != null:
		_contactor_material.emission_enabled = is_running
		_contactor_material.emission = Color(0.08, 0.6, 0.2, 1.0) if is_running else Color.BLACK
	_update_voltage_points()

func _on_q3_state_changed(state: ElectricalBreaker.State) -> void:
	if state == ElectricalBreaker.State.TRIP and vfd_controller != null:
		vfd_controller.set_fault_active(true)
	if state == ElectricalBreaker.State.ON:
		q3_tripped = false
		scenario_vars[&"q3_tripped"] = false
	_update_voltage_points()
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
	if not _zero_voltage_verified:
		if not _lock_hazard_reported:
			_lock_hazard_reported = true
			trigger_hazard(
				"Intento de colocar el bloqueo LOTO sin verificar 0 V con el multímetro.",
				"Con el MCCB en OFF, mida fase contra N/PE en modo V~ AC y confirme 0 V antes de aplicar LOTO."
			)
			if loto_lock != null:
				loto_lock.reset_object()
		return
	is_loto_locked = true
	scenario_vars[&"loto_padlock_on"] = true
	scenario_vars[&"loto_tag_on"] = true
	loto_lock.freeze = true
	if mccb != null:
		mccb.set_locked(true)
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
	scenario_vars[&"loto_padlock_on"] = false
	scenario_vars[&"loto_tag_on"] = false
	if mccb != null:
		mccb.set_locked(false)
	if f002_active and f002_step == F002Step.REMOVE_LOTO:
		f002_step = F002Step.SWITCH_ON
	_sync_vfd_supply()
	state_changed.emit()

## Cortocircuito en el tablero. Las tomas de la sala las protege SocketBench (Q4).
func _on_short_circuit(red: Area3D, _black: Area3D) -> void:
	if red.has_meta(&"sanctioned_live"):
		return
	if mccb != null:
		mccb.set_state(ElectricalBreaker.State.OFF)
	trigger_hazard(
		"CORTOCIRCUITO: borne 10 A conectado en paralelo a un punto energizado del tablero.",
		"Pase la punta roja al borne VΩmA antes de medir tensión; luego revise y reponga el MCCB."
	)

func _on_meter_reading(reading: float, grounded: bool) -> void:
	if multimeter != null and multimeter.is_on_sanctioned_point():
		return
	if not grounded or absf(reading) > 0.1:
		if absf(reading) > LIVE_VOLTAGE_THRESHOLD and not is_loto_locked and not _unsafe_touch_reported:
			_unsafe_touch_reported = true
			trigger_hazard(
				"Contacto de prueba con fase energizada sin bloqueo LOTO.",
				"Retire las puntas, desenergice el circuito y aplique el procedimiento LOTO."
			)
		return
	_unsafe_touch_reported = false
func _on_phase_measurement_validated(
	phase_id: StringName,
	reading: float,
	correct_test_points: bool
) -> void:
	if not correct_test_points:
		if f002_active and f002_step == F002Step.VERIFY_ZERO:
			_verified_zero_phases.clear()
			_zero_voltage_verified = false
			state_changed.emit()
		return
	if absf(reading) > 0.1:
		_verified_zero_phases.clear()
		_zero_voltage_verified = false
		state_changed.emit()
		return
	if phase_id == &"L1" or phase_id == &"L2" or phase_id == &"L3":
		_verified_zero_phases[phase_id] = true
	_zero_voltage_verified = _verified_zero_phases.size() == 3
	if _zero_voltage_verified:
		_lock_hazard_reported = false
		if f002_active and f002_step == F002Step.VERIFY_ZERO:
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
	var voltage := float(scenario_vars.get(&"v_l1", LIVE_VOLTAGE)) if is_main_power_on else 0.0
	var l1_voltage := float(scenario_vars.get(&"v_l1", 220.0)) if is_main_power_on else 0.0
	var l2_voltage := float(scenario_vars.get(&"v_l2", 220.0)) if is_main_power_on and not phase_l2_open else 0.0
	var l3_voltage := float(scenario_vars.get(&"v_l3", 220.0)) if is_main_power_on else 0.0
	var pe_connected := bool(scenario_vars.get(&"pe_connected", true))
	var km1_welded := bool(scenario_vars.get(&"km1_welded", false))
	for source_node: Node in get_parent().get_children():
		var source := source_node as Area3D
		if source != null and source.is_in_group(&"voltage_source"):
			var source_voltage := voltage
			if source.has_meta(&"phase_id"):
				match source.get_meta(&"phase_id"):
					&"L1": source_voltage = l1_voltage
					&"L2": source_voltage = l2_voltage
					&"L3": source_voltage = l3_voltage
			if source.is_in_group(&"control_24v"):
				source_voltage = _control_voltage()
			source.set_meta(&"active_voltage", source_voltage)
			source.set_meta(&"phase_voltage_rms", source_voltage)
	var earth_point := get_parent().get_node_or_null("EarthTestPoint") as Area3D
	if earth_point != null:
		earth_point.set_meta(&"active_voltage", 0.0)
		earth_point.set_meta(&"electrical_net", &"protective_earth")
		earth_point.set_meta(&"pe_connected", pe_connected)
		earth_point.set_meta(&"phase_to_pe_voltage", l1_voltage if pe_connected else 0.0)
	var l1_point := get_parent().get_node_or_null("VoltageSource") as Area3D
	if l1_point != null:
		l1_point.set_meta(&"active_voltage", l1_voltage)
	var phase_l2_point := get_parent().get_node_or_null("PhaseL2TestPoint") as Area3D
	if phase_l2_point != null:
		phase_l2_point.set_meta(&"active_voltage", l2_voltage)
	var phase_l3_point := get_parent().get_node_or_null("PhaseL3TestPoint") as Area3D
	if phase_l3_point != null:
		phase_l3_point.set_meta(&"active_voltage", l3_voltage)
	for point: Area3D in _dynamic_test_points:
		if not is_instance_valid(point):
			continue
		var point_voltage := 0.0
		if point.is_in_group(&"voltage_source"):
			point_voltage = voltage
			match point.get_meta(&"phase_id", &""):
				&"L1": point_voltage = l1_voltage
				&"L2": point_voltage = l2_voltage
				&"L3": point_voltage = l3_voltage
		if point.is_in_group(&"plc_digital_enable"):
			point_voltage = _control_voltage() if plc_enabled and _control_voltage() > 0.0 else 0.0
		elif point.is_in_group(&"control_24v_source"):
			point_voltage = _control_source_voltage()
		elif point.is_in_group(&"control_24v_protected"):
			point_voltage = _control_protected_voltage()
		elif point.is_in_group(&"control_24v"):
			point_voltage = _control_voltage()
		if point.is_in_group(&"meter_proving_point"):
			point_voltage = 0.0 if f2_open else float(point.get_meta(&"expected_reading", 24.0))
		if point.is_in_group(&"analog_0_10v"):
			point_voltage = (
				vfd_controller.frequency_hz / vfd_controller.maximum_frequency_hz * 10.0
				if vfd_controller != null and _control_voltage() > 0.0
				and not bool(scenario_vars.get(&"vfd_analog_ref_open", false))
				else 0.0
			)
		if point.is_in_group(&"vfd_output"):
			point_voltage = (
				l1_voltage
				if is_main_power_on and (_breaker_is_on(breaker_q3) or km1_welded) and not phase_l2_open
				else 0.0
			)
		point.set_meta(&"active_voltage", point_voltage)
		if point.get_meta(&"component_id", &"") == &"fuse_f1":
			point.set_meta(&"component_open", f1_open)

func register_external_test_point(point: Area3D) -> void:
	if point == null:
		return
	if not _dynamic_test_points.has(point):
		_dynamic_test_points.append(point)
	_update_voltage_points()

func refresh_voltage_points() -> void:
	_update_voltage_points()

func apply_scenario(scenario_id: StringName) -> void:
	if not SCENARIOS.has(scenario_id):
		push_error("Escenario eléctrico desconocido: %s" % scenario_id)
		return
	scenario_name = scenario_id
	scenario_vars.clear()
	for key: StringName in SCENARIOS[scenario_id]:
		scenario_vars[key] = SCENARIOS[scenario_id][key]
	_overlay_seed_vars(scenario_id)
	if multimeter != null:
		multimeter.active_jack = str(scenario_vars.get(&"active_jack", "VOhm"))
	if bool(scenario_vars.get(&"f002_active", false)):
		f002_step = F002Step.SWITCH_OFF
		active_fault_scenario = &"f002"
	recalculate_electrical_state()
	scenario_applied.emit()

## Fija la partida: la misma semilla produce las mismas tensiones, tomas, cargas y falla.
func set_seed(value: int, scenario_id: StringName = &"", advanced: bool = false) -> Array[StringName]:
	seed_value = value
	_seed_vars = ScenarioGenerator.generate(value, scenario_id, advanced)
	return _seed_vars[&"scenarios"]

## Aplica una partida completa (la práctica debe reiniciarse antes).
func start_game(value: int, scenario_id: StringName = &"", advanced: bool = false) -> void:
	var scenarios := set_seed(value, scenario_id, advanced)
	apply_scenario(scenarios[0])

func _overlay_seed_vars(scenario_id: StringName) -> void:
	scenario_vars.merge(ScenarioGenerator.nominal_values(), true)
	if _seed_vars.is_empty():
		if scenario_id == &"socket_fault":
			(scenario_vars[&"sockets"] as Dictionary)[&"T-03"] = &"reversed_polarity"
		elif scenario_id == &"overload_socket":
			(scenario_vars[&"loads"] as Dictionary)[&"T-02"] = &"heater"
			(scenario_vars[&"loads"] as Dictionary)[&"T-04"] = &"heater"
		return
	# Otro escenario usa los datos de la misma semilla sin pisar la partida guardada.
	var data := _seed_vars
	if not (data[&"scenarios"] as Array).has(scenario_id):
		data = ScenarioGenerator.generate(seed_value, scenario_id)
	var scenarios: Array = data[&"scenarios"]
	for extra: StringName in scenarios:
		if extra == scenario_id or not SCENARIOS.has(extra):
			continue
		# Modo avanzado: se suman solo las diferencias de la segunda falla.
		for key: StringName in SCENARIOS[extra]:
			if key != &"label" and SCENARIOS[extra][key] != SCENARIOS[&"nominal"][key]:
				scenario_vars[key] = SCENARIOS[extra][key]
	scenario_vars.merge(data.duplicate(true), true)

func apply_random_failure_exam() -> StringName:
	var failures: Array[StringName] = [
		&"f002_trip",
		&"false_zero_probe",
		&"f1_blown_live_power",
		&"km1_welded",
		&"floating_pe",
		&"analog_ref_open"
	]
	var selected := failures[randi() % failures.size()]
	random_exam_active = true
	hidden_exam_scenario = selected
	apply_scenario(selected)
	return selected

func get_scenario_var(key: StringName, default: Variant = null) -> Variant:
	return scenario_vars.get(key, default)

func set_scenario_var(key: StringName, value: Variant) -> void:
	scenario_vars[key] = value
	recalculate_electrical_state()

func recalculate_electrical_state() -> void:
	if scenario_vars.is_empty():
		return
	f1_open = bool(scenario_vars.get(&"fuse_f1_blown", false))
	f2_open = bool(scenario_vars.get(&"meter_fuse_10a_blown", false))
	phase_l2_open = float(scenario_vars.get(&"v_l2", 220.0)) <= 0.1
	emergency_stop_active = bool(scenario_vars.get(&"estop_latched", false))
	safety_relay_reset = not emergency_stop_active
	f002_active = bool(scenario_vars.get(&"f002_active", false))
	q3_tripped = bool(scenario_vars.get(&"q3_tripped", false))
	km1_welded = bool(scenario_vars.get(&"km1_welded", false))
	winding_fault = str(scenario_vars.get(&"winding_fault", "none"))
	is_loto_locked = bool(scenario_vars.get(&"loto_padlock_on", false))
	if multimeter != null:
		multimeter.probe_red_damaged = bool(scenario_vars.get(&"probe_red_damaged", false))
		multimeter.meter_fuse_10a_blown = bool(scenario_vars.get(&"meter_fuse_10a_blown", false))
		multimeter.update_instrument_integrity()
	if mccb != null:
		mccb.set_locked(is_loto_locked)
	if breaker_q3 != null:
		if q3_tripped or f002_active:
			breaker_q3.set_state(ElectricalBreaker.State.TRIP)
		elif breaker_q3.state == ElectricalBreaker.State.TRIP:
			breaker_q3.set_state(ElectricalBreaker.State.ON)
	_update_voltage_points()
	_sync_vfd_supply()
	_sync_emergency_stop_visuals()
	state_changed.emit()

func set_rcd_tripped(tripped: bool) -> void:
	if rcd_tripped == tripped:
		return
	rcd_tripped = tripped
	_sync_vfd_supply()
	state_changed.emit()

func set_control_mode(mode: StringName) -> void:
	if mode != &"manual" and mode != &"off" and mode != &"auto":
		push_error("Modo de control no válido: %s" % mode)
		return
	control_mode = mode
	state_changed.emit()

func set_plc_enabled(enabled: bool) -> void:
	plc_enabled = enabled
	_update_voltage_points()
	state_changed.emit()

func set_safety_relay_reset(reset: bool) -> void:
	safety_relay_reset = reset and not emergency_stop_active
	_update_voltage_points()
	_sync_vfd_supply()
	_sync_emergency_stop_visuals()
	state_changed.emit()

func acknowledge_hazard() -> void:
	last_hazard = ""
	last_corrective_action = ""
	state_changed.emit()

func get_control_voltage() -> float:
	return _control_voltage()

func get_control_source_voltage() -> float:
	return _control_source_voltage()

func _create_measurement_points() -> void:
	var phase_l1 := get_parent().get_node_or_null("VoltageSource") as Area3D
	if phase_l1 != null:
		phase_l1.set_meta(&"phase_id", &"L1")
		phase_l1.set_meta(&"phase_voltage_rms", LIVE_VOLTAGE)

	_add_measurement_point(
		&"PhaseL2TestPoint", Vector3(-0.65, -0.78, 0.28), "L2 · FASE",
		[&"voltage_source"], &"phase_l2", Color(0.9, 0.55, 0.08),
		{&"phase_id": &"L2", &"phase_voltage_rms": LIVE_VOLTAGE}
	)
	_add_measurement_point(
		&"PhaseL3TestPoint", Vector3(-0.35, -0.78, 0.28), "L3 · FASE",
		[&"voltage_source"], &"phase_l3", Color(0.9, 0.55, 0.08),
		{&"phase_id": &"L3", &"phase_voltage_rms": LIVE_VOLTAGE}
	)
	_add_measurement_point(
		&"Control24VTestPoint", Vector3(-0.95, -0.78, 0.28), "+24 V DC",
		[&"voltage_source", &"control_24v"], &"control_24v_plus", Color(0.9, 0.12, 0.08),
		{&"measurement_type": &"dc"}
	)
	_add_measurement_point(
		&"Control0VTestPoint", Vector3(-0.95, -1.0, 0.28), "0 V DC",
		[&"ground_point", &"continuity_point", &"control_24v_return"], &"control_24v_0v", Color(0.12, 0.2, 0.85),
		{}
	)
	_add_measurement_point(
		&"MeterProofTestPoint", Vector3(1.0, -0.82, 0.28), "PRUEBA 24 V AC",
		[&"meter_proving_point"], &"meter_proof_ac", Color(0.95, 0.7, 0.1),
		{&"active_voltage": 24.0, &"expected_reading": 24.0}
	)
	_add_measurement_point(
		&"MeterProofReturnPoint", Vector3(1.0, -1.02, 0.28), "RETORNO PRUEBA",
		[&"ground_point", &"meter_proving_return"], &"meter_proof_return", Color(0.15, 0.3, 0.85),
		{}
	)
	_add_measurement_point(
		&"FuseF1Input", Vector3(-1.25, -0.72, 0.28), "F1 · ENTRADA",
		[&"continuity_point", &"control_24v_source", &"control_24v"], &"fuse_f1_input", Color(0.8, 0.72, 0.2),
		{&"component_id": &"fuse_f1", &"component_resistance_ohms": 0.1}
	)
	_add_measurement_point(
		&"FuseF1Output", Vector3(-1.25, -0.92, 0.28), "F1 · SALIDA",
		[&"continuity_point", &"control_24v_protected", &"control_24v"], &"fuse_f1_output", Color(0.8, 0.72, 0.2),
		{&"component_id": &"fuse_f1", &"component_resistance_ohms": 0.1}
	)
	_add_measurement_point(
		&"ContactorCoilA1", Vector3(1.22, -0.55, 0.28), "BOBINA A1",
		[&"continuity_point", &"control_24v"], &"contactor_coil_a1", Color(0.85, 0.55, 0.08),
		{&"component_id": &"contactor_coil", &"component_resistance_ohms": 38.0}
	)
	_add_measurement_point(
		&"FreewheelDiodeAnode", Vector3(1.34, -0.68, 0.28), "D1 · ÁNODO",
		[&"continuity_point", &"control_24v"], &"freewheel_diode_anode", Color(0.82, 0.5, 0.08),
		{
			&"component_id": &"freewheel_diode",
			&"component_resistance_ohms": 0.7,
			&"diode_terminal": &"anode",
			&"diode_forward_voltage": 0.68
		}
	)
	_add_measurement_point(
		&"FreewheelDiodeCathode", Vector3(1.34, -0.88, 0.28), "D1 · CÁTODO",
		[&"continuity_point", &"control_24v"], &"freewheel_diode_cathode", Color(0.12, 0.35, 0.82),
		{
			&"component_id": &"freewheel_diode",
			&"component_resistance_ohms": 0.7,
			&"diode_terminal": &"cathode",
			&"diode_forward_voltage": 0.68
		}
	)
	_add_measurement_point(
		&"ContactorCoilA2", Vector3(1.22, -0.76, 0.28), "BOBINA A2",
		[&"continuity_point", &"control_24v"], &"contactor_coil_a2", Color(0.85, 0.55, 0.08),
		{&"component_id": &"contactor_coil", &"component_resistance_ohms": 38.0}
	)
	for phase: String in ["U", "V", "W"]:
		var offset := float(["U", "V", "W"].find(phase)) * 0.24
		_add_measurement_point(
			StringName("Motor%s1" % phase), Vector3(0.38 + offset, -1.02, 0.28), "MOTOR %s1" % phase,
			[&"continuity_point", &"vfd_output"], StringName("motor_%s1" % phase.to_lower()), Color(0.72, 0.74, 0.76),
			{&"component_id": StringName("motor_winding_%s" % phase.to_lower()), &"component_resistance_ohms": 1.8}
		)
		_add_measurement_point(
			StringName("Motor%s2" % phase), Vector3(0.38 + offset, -1.2, 0.28), "MOTOR %s2" % phase,
			[&"continuity_point", &"vfd_output"], StringName("motor_%s2" % phase.to_lower()), Color(0.72, 0.74, 0.76),
			{&"component_id": StringName("motor_winding_%s" % phase.to_lower()), &"component_resistance_ohms": 1.8}
		)
	_update_voltage_points()

func _add_measurement_point(
	point_name: StringName,
	point_position: Vector3,
	label_text: String,
	groups: Array[StringName],
	electrical_net: StringName,
	color: Color,
	extra_metadata: Dictionary
) -> Area3D:
	var point := Area3D.new()
	point.name = point_name
	point.position = point_position
	point.collision_layer = 32
	point.collision_mask = 0
	point.monitorable = true
	point.set_meta(&"electrical_net", electrical_net)
	for group_name: StringName in groups:
		point.add_to_group(group_name)
	for metadata_key: Variant in extra_metadata:
		point.set_meta(metadata_key, extra_metadata[metadata_key])

	var visual := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	visual.mesh = sphere
	visual.material_override = material
	point.add_child(visual)

	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.1
	collision.shape = shape
	point.add_child(collision)

	var label := Label3D.new()
	label.text = label_text
	label.position = Vector3(0.0, 0.12, 0.04)
	label.font_size = 12
	label.outline_size = 3
	label.pixel_size = 0.0015
	point.add_child(label)

	get_parent().add_child.call_deferred(point)
	_dynamic_test_points.append(point)
	return point

func _sync_vfd_supply() -> void:
	var supply_available := (
		is_main_power_on
		and not is_loto_locked
		and not rcd_tripped
		and not emergency_stop_active
		and not bool(scenario_vars.get(&"fuse_f1_blown", f1_open))
		and safety_relay_reset
		and _breaker_is_on(breaker_q1)
		and _breaker_is_on(breaker_q2)
		and _breaker_is_on(breaker_q3)
		and not f002_active
		and not phase_l2_open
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
	var reason := ""
	if is_loto_locked:
		reason = "Arranque bloqueado: hay un bloqueo LOTO instalado."
	elif not is_main_power_on:
		reason = "Arranque bloqueado: el MCCB principal está en OFF."
	elif emergency_stop_active:
		reason = "Arranque bloqueado: la parada de emergencia está enclavada; gírela para desenclavar."
	elif rcd_tripped:
		reason = "Arranque bloqueado: el interruptor diferencial ID está disparado; investigue la fuga y rearme."
	elif f1_open:
		reason = "Arranque bloqueado: el fusible de control F1 está abierto; diagnostique 24 V DC."
	elif phase_l2_open:
		reason = "Arranque bloqueado: falta la fase L2; mida tensiones entre fases antes de operar."
	elif (
		not _breaker_is_on(breaker_q1)
		or not _breaker_is_on(breaker_q2)
		or not _breaker_is_on(breaker_q3)
	):
		reason = "Arranque bloqueado: compruebe que Q1, Q2 y Q3 estén en ON."
	elif f002_active:
		reason = "Arranque bloqueado: la falla F002 requiere una secuencia segura de rearme."
	elif not safety_relay_reset:
		reason = "Arranque bloqueado: el relé de seguridad SR1 no está rearmado."
	elif control_mode == &"off":
		reason = "Arranque bloqueado: el selector de control está en 0."
	elif control_mode == &"auto" and not plc_enabled:
		reason = "Arranque bloqueado: el PLC no tiene habilitada la salida digital de marcha."
	return reason

func vfd_reset_block_reason() -> String:
	if emergency_stop_active:
		return "Rearme bloqueado: desenclave la parada de emergencia girando el aro y restablezca el circuito de control."
	if rcd_tripped:
		return "Rearme bloqueado: investigue la fuga a tierra y rearme el interruptor diferencial ID."
	if f1_open:
		return "Rearme bloqueado: F1 está abierto; diagnostique el circuito de 24 V DC antes de rearmar."
	if phase_l2_open:
		return "Rearme bloqueado: falta L2; compruebe la alimentación trifásica antes de rearmar."
	if (
		not is_main_power_on
		or is_loto_locked
		or rcd_tripped
		or emergency_stop_active
		or f1_open
		or not safety_relay_reset
		or not _breaker_is_on(breaker_q1)
		or not _breaker_is_on(breaker_q2)
		or not _breaker_is_on(breaker_q3)
	):
		return "Rearme bloqueado: energice el MCCB y restaure Q1, Q2 y Q3 a ON sin LOTO."
	if f002_active and f002_step != F002Step.RESET_VFD:
		return "Rearme prematuro del VFD durante F002."
	return ""

func vfd_reset_succeeded() -> void:
	if not f002_active:
		return
	f002_active = false
	q3_tripped = false
	scenario_vars[&"f002_active"] = false
	scenario_vars[&"q3_tripped"] = false
	f002_step = F002Step.INACTIVE
	active_fault_scenario = &""
	_zero_voltage_verified = false
	_verified_zero_phases.clear()
	if vfd_controller != null:
		vfd_controller.set_fault_active(false)
		_on_vfd_running_changed(false)
	_sync_vfd_supply()
	f002_cleared.emit()
	state_changed.emit()

func activate_f002() -> void:
	if f002_active:
		return
	active_fault_scenario = &"f002"
	f002_active = true
	q3_tripped = true
	scenario_vars[&"f002_active"] = true
	scenario_vars[&"q3_tripped"] = true
	f002_step = F002Step.SWITCH_OFF
	_zero_voltage_verified = false
	_verified_zero_phases.clear()
	if breaker_q3 != null:
		breaker_q3.set_state(ElectricalBreaker.State.TRIP)
	if vfd_controller != null:
		vfd_controller.set_fault_active(true)
	_sync_vfd_supply()
	f002_activated.emit()
	state_changed.emit()

func get_voltage_at_test_point() -> float:
	return float(scenario_vars.get(&"v_l1", LIVE_VOLTAGE)) if is_main_power_on else 0.0

func set_fault_scenario(scenario: StringName) -> void:
	if scenario == active_fault_scenario:
		clear_fault_scenario()
		return
	_clear_fault_state()
	active_fault_scenario = scenario
	match scenario:
		&"f002":
			activate_f002()
			return
		&"f1_open":
			f1_open = true
		&"f2_open":
			f2_open = true
		&"l2_open":
			phase_l2_open = true
		&"red_lead_open":
			if multimeter != null:
				multimeter.set_instrument_fault(Multimeter.InstrumentFault.RED_LEAD_OPEN)
		_:
			active_fault_scenario = &""
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func clear_fault_scenario() -> void:
	if active_fault_scenario.is_empty():
		return
	_clear_fault_state()
	active_fault_scenario = &""
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _clear_fault_state() -> void:
	var had_f002 := f002_active
	f002_active = false
	q3_tripped = false
	scenario_vars[&"f002_active"] = false
	scenario_vars[&"q3_tripped"] = false
	f002_step = F002Step.INACTIVE
	f1_open = false
	f2_open = false
	phase_l2_open = false
	_zero_voltage_verified = false
	_verified_zero_phases.clear()
	if had_f002 and breaker_q3 != null and breaker_q3.state == ElectricalBreaker.State.TRIP:
		breaker_q3.set_state(ElectricalBreaker.State.ON)
	if vfd_controller != null:
		vfd_controller.set_fault_active(false)
	if multimeter != null:
		multimeter.set_instrument_fault(Multimeter.InstrumentFault.NONE)
	if had_f002:
		f002_cleared.emit()

func _control_source_voltage() -> float:
	return float(scenario_vars.get(&"v_control_dc", 24.0)) if is_main_power_on and _breaker_is_on(breaker_q1) else 0.0

func _control_protected_voltage() -> float:
	return _control_source_voltage() if not f1_open else 0.0

func _control_voltage() -> float:
	return _control_protected_voltage() if not emergency_stop_active and safety_relay_reset else 0.0

func _on_emergency_stop_pressed() -> void:
	if emergency_stop_active:
		return
	emergency_stop_active = true
	scenario_vars[&"estop_latched"] = true
	safety_relay_reset = false
	_sync_emergency_stop_visuals()
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _on_emergency_release_turned() -> void:
	if not emergency_stop_active:
		return
	emergency_stop_active = false
	scenario_vars[&"estop_latched"] = false
	safety_relay_reset = false
	if emergency_release_ring != null:
		var tween := create_tween()
		tween.tween_property(emergency_release_ring, "rotation:z", emergency_release_ring.rotation.z + TAU * 0.25, 0.25)
	_sync_emergency_stop_visuals()
	_update_voltage_points()
	_sync_vfd_supply()
	state_changed.emit()

func _sync_emergency_stop_visuals() -> void:
	if emergency_stop_button != null:
		emergency_stop_button.set_active(emergency_stop_active)
	if emergency_release_button != null:
		emergency_release_button.set_active(emergency_stop_active)
	if emergency_state_label != null:
		emergency_state_label.text = (
			"EMERGENCIA · ENCLAVADA"
			if emergency_stop_active
			else (
				"EMERGENCIA LIBERADA · REARME SR1"
				if not safety_relay_reset
				else "EMERGENCIA · REARMADA"
			)
		)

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

## Lugar donde saltan las chispas del próximo evento.
func set_arc_origin(global_point: Vector3) -> void:
	if _arc_light == null:
		return
	var local := to_local(global_point)
	_arc_light.position = local
	_arc_particles.position = local
	_arc_audio.position = local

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
	_clear_fault_state()
	active_fault_scenario = &""
	emergency_stop_active = false
	rcd_tripped = false
	safety_relay_reset = true
	plc_enabled = false
	control_mode = &"manual"
	_zero_voltage_verified = false
	_verified_zero_phases.clear()
	is_loto_locked = false
	_lock_hazard_reported = false
	_rejecting_mccb = false
	_unsafe_touch_reported = false
	if mccb != null:
		mccb.set_locked(false)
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
	_on_vfd_running_changed(false)
	random_exam_active = false
	hidden_exam_scenario = &""
	apply_scenario(&"nominal")
	_update_voltage_points()
	_sync_vfd_supply()
	_sync_emergency_stop_visuals()
	state_changed.emit()
