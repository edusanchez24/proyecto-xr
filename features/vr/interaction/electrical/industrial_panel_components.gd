class_name IndustrialPanelComponents
extends Node3D

const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")

const CONTROL_BAY_LEFT: float = 1.42
const CONTROL_BAY_CENTER: float = 2.33
const CONTROL_BAY_WIDTH: float = 1.82
const BUTTON_COLUMNS: Array[float] = [1.9, 2.55]
const BUTTON_ROWS: Array[float] = [0.65, 0.32, -0.01, -0.34, -0.67, -1.0]
const BUTTON_ACTIONS: Array[StringName] = [
	&"local_start",
	&"local_stop",
	&"mode",
	&"rcd",
	&"f1",
	&"f2",
	&"phase_monitor",
	&"thermal_test",
	&"plc_enable",
	&"safety_reset",
	&"km2_direction",
	&"hmi_ack"
]
const MODULE_LABELS: Array[String] = [
	"START",
	"STOP",
	"MAN / 0 / AUTO",
	"RCD · TEST / RESET",
	"F1 · MANDO",
	"F2 · MEDICIÓN",
	"RELÉ DE FASE",
	"RELÉ TÉRMICO",
	"PLC · DI ENABLE",
	"RELÉ DE SEGURIDAD",
	"KM2 · INVERSIÓN",
	"HMI · ACK ALARMA"
]
const BUTTON_CAPTIONS: Array[String] = [
	"ARRANCAR",
	"PARAR",
	"MANUAL",
	"RCD · TEST",
	"F1 · FUSIBLE",
	"F2 · FUSIBLE",
	"RELÉ FASE",
	"OL1 · TEST",
	"PLC · DI",
	"SR1 · RESET",
	"KM2 · GIRO",
	"ACK · ALARMA"
]

@onready var electrical: ElectricalSystemController = get_parent().get_node("ElectricalController") as ElectricalSystemController
@onready var vfd: VFDController = get_parent().get_node("VFDController") as VFDController

var control_bay_door: ElectricalCabinetDoor
var operator_display: Label3D
var safety_state_label: Label3D
var _buttons: Dictionary[StringName, VRButton] = {}
var _module_status: Dictionary[StringName, MeshInstance3D] = {}
var _module_labels: Dictionary[StringName, Label3D] = {}
var _motor_conductor: Area3D
var _encoder_status: MeshInstance3D
var _supply_status: MeshInstance3D
var _mode_index: int = 0
var _refresh_elapsed: float = 0.0

func _ready() -> void:
	_build_control_bay()
	_build_auxiliary_hardware()
	_build_terminal_identification()
	_build_buttons()
	_build_test_points()
	_build_motor_conductor()
	_build_encoder()
	electrical.state_changed.connect(_refresh_panel)
	vfd.frequency_changed.connect(_refresh_panel.unbind(1))
	vfd.running_changed.connect(_refresh_panel.unbind(1))
	_refresh_panel()

func _process(delta: float) -> void:
	_refresh_elapsed += delta
	if _refresh_elapsed < 0.25:
		return
	_refresh_elapsed = 0.0
	_refresh_panel()

func _build_control_bay() -> void:
	var enclosure := StaticBody3D.new()
	enclosure.name = "ControlBay"
	enclosure.position = Vector3(2.33, 0.0, 0.04)
	enclosure.collision_layer = 1
	enclosure.collision_mask = 0
	add_child(enclosure)
	_add_box(enclosure, "Shell", Vector3.ZERO, Vector3(CONTROL_BAY_WIDTH, 2.32, 0.16), Color(0.2, 0.24, 0.27), 0.7, 0.4)
	var enclosure_collision := CollisionShape3D.new()
	var enclosure_shape := BoxShape3D.new()
	enclosure_shape.size = Vector3(CONTROL_BAY_WIDTH, 2.32, 0.16)
	enclosure_collision.shape = enclosure_shape
	enclosure.add_child(enclosure_collision)
	_add_box(enclosure, "GalvanizedBackplate", Vector3(0.0, 0.0, 0.09), Vector3(1.68, 2.16, 0.025), Color(0.49, 0.54, 0.56), 0.72, 0.38)
	_add_box(enclosure, "PowerPartition", Vector3(-0.2, 0.0, 0.12), Vector3(0.025, 1.88, 0.025), Color(0.88, 0.22, 0.08), 0.2, 0.72)
	_add_label("PowerSectionLabel", Vector3(1.72, 1.03, 0.26), "CONTROL 24 V DC", 14)
	_add_label("ControlSectionLabel", Vector3(2.72, 1.03, 0.26), "PLC / SEÑALES", 14)
	for rail_y: float in [0.54, 0.0, -0.54]:
		_add_box(enclosure, "DINRail_%s" % str(rail_y), Vector3(0.0, rail_y, 0.15), Vector3(1.55, 0.045, 0.09), Color(0.68, 0.71, 0.73), 0.82, 0.28)
	_add_box(enclosure, "ControlWireDuctTop", Vector3(0.0, 0.93, 0.15), Vector3(1.58, 0.12, 0.14), Color(0.13, 0.17, 0.19), 0.12, 0.8)
	_add_box(enclosure, "ControlWireDuctBottom", Vector3(0.0, -1.03, 0.15), Vector3(1.58, 0.12, 0.14), Color(0.13, 0.17, 0.19), 0.12, 0.8)
	for index: int in range(10):
		var slot := MeshInstance3D.new()
		slot.name = "DuctSlot_%02d" % index
		var slot_mesh := BoxMesh.new()
		slot_mesh.size = Vector3(0.025, 0.06, 0.012)
		slot.mesh = slot_mesh
		slot.position = Vector3(-0.72 + float(index) * 0.16, 0.93, 0.23)
		slot.material_override = _material(Color(0.025, 0.035, 0.04), 0.0, 0.9)
		enclosure.add_child(slot)

	_add_box(enclosure, "AnalyzerHousing", Vector3(0.0, 1.02, 0.19), Vector3(1.42, 0.31, 0.07), Color(0.045, 0.065, 0.07), 0.24, 0.42)
	operator_display = Label3D.new()
	operator_display.name = "NetworkAnalyzerHMI"
	operator_display.position = Vector3(2.33, 1.02, 0.25)
	operator_display.font_size = 12
	operator_display.pixel_size = 0.0015
	operator_display.outline_size = 2
	operator_display.modulate = Color(0.45, 1.0, 0.62)
	operator_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	operator_display.text = "ANALIZADOR · HMI"
	add_child(operator_display)

	safety_state_label = Label3D.new()
	safety_state_label.name = "SafetyRelayState"
	safety_state_label.position = Vector3(2.33, -1.2, 0.25)
	safety_state_label.font_size = 12
	safety_state_label.pixel_size = 0.0015
	safety_state_label.outline_size = 2
	add_child(safety_state_label)

	_add_control_bay_door()

func _add_control_bay_door() -> void:
	control_bay_door = ElectricalCabinetDoor.new()
	control_bay_door.name = "ControlBayDoor"
	control_bay_door.position = Vector3(CONTROL_BAY_LEFT, -1.16, 0.36)
	control_bay_door.open_angle_degrees = 105.0
	control_bay_door.duration = 0.8
	add_child(control_bay_door)

	var door_material := _material(Color(0.26, 0.3, 0.33), 0.82, 0.36)
	var panel := MeshInstance3D.new()
	panel.name = "DoorPanel"
	panel.position = Vector3(CONTROL_BAY_WIDTH * 0.5, 1.16, 0.0)
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(CONTROL_BAY_WIDTH, 2.32, 0.075)
	panel.mesh = panel_mesh
	panel.material_override = door_material
	control_bay_door.add_child(panel)
	var door_collision := CollisionShape3D.new()
	door_collision.name = "DoorCollision"
	door_collision.position = panel.position
	var door_shape := BoxShape3D.new()
	door_shape.size = panel_mesh.size
	door_collision.shape = door_shape
	control_bay_door.add_child(door_collision)

	_add_box(control_bay_door, "Handle", Vector3(1.68, 1.16, 0.055), Vector3(0.055, 0.3, 0.06), Color(0.7, 0.73, 0.76), 0.72, 0.3)
	_add_box(control_bay_door, "QuarterTurnLock", Vector3(1.68, 1.78, 0.06), Vector3(0.11, 0.11, 0.035), Color(0.78, 0.68, 0.28), 0.62, 0.35)
	_add_box(control_bay_door, "DrawingPocket", Vector3(0.78, 0.66, 0.055), Vector3(0.62, 0.42, 0.025), Color(0.12, 0.15, 0.17), 0.28, 0.7)
	var sign := Label3D.new()
	sign.name = "SafetySign"
	sign.position = Vector3(1.2, 1.87, 0.055)
	sign.text = "PELIGRO · CONTROL\n24 V DC · IP54"
	sign.font_size = 13
	sign.pixel_size = 0.0018
	sign.modulate = Color(1.0, 0.72, 0.12)
	sign.outline_size = 3
	control_bay_door.add_child(sign)
	var hinge_mesh := CylinderMesh.new()
	hinge_mesh.top_radius = 0.025
	hinge_mesh.bottom_radius = 0.025
	hinge_mesh.height = 2.08
	for hinge_y: float in [0.16, 2.16]:
		var hinge := MeshInstance3D.new()
		hinge.name = "Hinge"
		hinge.position = Vector3(0.0, hinge_y, 0.0)
		hinge.mesh = hinge_mesh
		hinge.material_override = door_material
		control_bay_door.add_child(hinge)

	var state_label := Label3D.new()
	state_label.name = "ControlBayDoorState"
	state_label.position = Vector3(2.33, 1.17, 0.42)
	state_label.text = "CONTROL · PUERTA CERRADA"
	state_label.font_size = 14
	state_label.pixel_size = 0.0018
	state_label.outline_size = 3
	add_child(state_label)
	control_bay_door.state_label = state_label

func _build_buttons() -> void:
	for index: int in range(BUTTON_ACTIONS.size()):
		var column := index % 2
		var row := int(index / 2)
		var button := BUTTON_SCENE.instantiate() as VRButton
		button.name = "Control_%s" % str(BUTTON_ACTIONS[index])
		button.position = Vector3(BUTTON_COLUMNS[column], BUTTON_ROWS[row], 0.25)
		button.caption = BUTTON_CAPTIONS[index]
		button.collision_layer = 8
		button.collision_mask = 0
		button.active_color = Color(0.12, 0.72, 0.32)
		button.inactive_color = Color(0.16, 0.28, 0.34)
		if BUTTON_ACTIONS[index] == &"local_start":
			button.inactive_color = Color(0.08, 0.58, 0.19)
		elif BUTTON_ACTIONS[index] == &"local_stop":
			button.inactive_color = Color(0.72, 0.08, 0.06)
		add_child(button)
		button.activated.connect(_on_component_activated.bind(BUTTON_ACTIONS[index]))
		_buttons[BUTTON_ACTIONS[index]] = button
		_add_module(BUTTON_ACTIONS[index], MODULE_LABELS[index], Vector3(BUTTON_COLUMNS[column], BUTTON_ROWS[row], 0.18), index)

func _add_module(module_id: StringName, caption: String, module_position: Vector3, index: int) -> void:
	var housing := StaticBody3D.new()
	housing.name = "Module_%s" % str(module_id)
	housing.position = module_position
	housing.collision_layer = 1
	housing.collision_mask = 0
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.56, 0.25, 0.16)
	var housing_visual := MeshInstance3D.new()
	housing_visual.name = "Housing"
	housing_visual.mesh = housing_mesh
	housing_visual.material_override = _material(_module_color(index), 0.32, 0.55)
	housing.add_child(housing_visual)
	var housing_collision := CollisionShape3D.new()
	var housing_shape := BoxShape3D.new()
	housing_shape.size = housing_mesh.size
	housing_collision.shape = housing_shape
	housing.add_child(housing_collision)
	add_child(housing)

	var identifier := Label3D.new()
	identifier.name = "ID_%s" % str(module_id)
	identifier.position = Vector3(module_position.x, module_position.y + 0.17, 0.29)
	identifier.text = caption
	identifier.font_size = 11
	identifier.pixel_size = 0.00135
	identifier.outline_size = 2
	identifier.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(identifier)
	_module_labels[module_id] = identifier

	var status := MeshInstance3D.new()
	status.name = "Status_%s" % str(module_id)
	status.position = Vector3(module_position.x + 0.21, module_position.y + 0.055, 0.245)
	var led_mesh := SphereMesh.new()
	led_mesh.radius = 0.025
	led_mesh.height = 0.05
	status.mesh = led_mesh
	var status_material := _material(Color(0.25, 0.32, 0.32), 0.0, 0.42)
	status_material.emission_enabled = true
	status_material.emission = Color(0.0, 0.0, 0.0)
	status.material_override = status_material
	add_child(status)
	_module_status[module_id] = status

func _build_terminal_identification() -> void:
	_add_label("X1PowerTerminalLabel", Vector3(-0.34, -0.53, 0.34), "X1 · POTENCIA · L1 / L2 / L3", 13)
	_add_label("X2ControlTerminalLabel", Vector3(-0.98, -0.59, 0.34), "X2 · MANDO · +24 / 0 V", 12)
	_add_label("X3SignalTerminalLabel", Vector3(2.34, -1.12, 0.24), "X3 · AO 0–10 V / DI", 12)
	for terminal_index: int in range(3):
		var terminal := MeshInstance3D.new()
		terminal.name = "X1_Terminal_%d" % (terminal_index + 1)
		terminal.position = Vector3(-0.68 + float(terminal_index) * 0.3, -0.72, 0.23)
		var terminal_mesh := BoxMesh.new()
		terminal_mesh.size = Vector3(0.19, 0.16, 0.13)
		terminal.mesh = terminal_mesh
		terminal.material_override = _material([
			Color(0.11, 0.12, 0.13),
			Color(0.35, 0.18, 0.09),
			Color(0.43, 0.45, 0.47)
		][terminal_index], 0.58, 0.38)
		add_child(terminal)
		_add_label(
			"X1_Marker_%d" % (terminal_index + 1),
			Vector3(terminal.position.x, -0.82, 0.32),
			"L%d" % (terminal_index + 1),
			11
		)

func _build_test_points() -> void:
	_add_test_point(
		"PLC_AO_0_10V",
		Vector3(2.82, -0.82, 0.26),
		"PLC · AO 0–10 V",
		[&"voltage_source", &"analog_0_10v"],
		&"plc_analog_output",
		Color(0.92, 0.52, 0.08),
		{&"measurement_type": &"dc"}
	)
	_add_test_point(
		"PLC_DI_Enable",
		Vector3(3.05, -0.82, 0.26),
		"PLC · DI ENABLE 24 V",
		[&"voltage_source", &"control_24v", &"plc_digital_enable"],
		&"plc_digital_enable",
		Color(0.88, 0.12, 0.06),
		{&"measurement_type": &"dc"}
	)

func _add_test_point(
	point_name: String,
	point_position: Vector3,
	label_text: String,
	groups: Array[StringName],
	electrical_net: StringName,
	color: Color,
	extra_metadata: Dictionary
) -> void:
	var point := Area3D.new()
	point.name = point_name
	point.position = point_position
	point.collision_layer = 32
	point.collision_mask = 0
	point.monitorable = true
	point.set_meta(&"electrical_net", electrical_net)
	for group_name: StringName in groups:
		point.add_to_group(group_name)
	for key: Variant in extra_metadata:
		point.set_meta(key, extra_metadata[key])
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.055
	mesh.height = 0.11
	visual.mesh = mesh
	visual.material_override = _material(color, 0.25, 0.38)
	point.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.09
	collision.shape = shape
	point.add_child(collision)
	var label := Label3D.new()
	label.text = label_text
	label.position = Vector3(0.0, 0.1, 0.04)
	label.font_size = 10
	label.pixel_size = 0.0012
	label.outline_size = 2
	point.add_child(label)
	get_parent().add_child.call_deferred(point)
	electrical.register_external_test_point(point)

func _build_motor_conductor() -> void:
	_motor_conductor = Area3D.new()
	_motor_conductor.name = "MotorPhaseL1Conductor"
	_motor_conductor.position = Vector3(3.3, -0.58, 0.48)
	_motor_conductor.collision_layer = 32
	_motor_conductor.collision_mask = 0
	_motor_conductor.monitorable = true
	_motor_conductor.add_to_group(&"current_carrying_conductor")
	_motor_conductor.set_meta(&"phase_id", &"L1")
	_motor_conductor.set_meta(&"active_current_a", 0.0)
	var conductor_mesh := BoxMesh.new()
	conductor_mesh.size = Vector3(0.16, 0.075, 0.075)
	var conductor_visual := MeshInstance3D.new()
	conductor_visual.name = "L1_Conductor"
	conductor_visual.mesh = conductor_mesh
	conductor_visual.material_override = _material(Color(0.11, 0.12, 0.13), 0.12, 0.52)
	_motor_conductor.add_child(conductor_visual)
	var sensor := CollisionShape3D.new()
	var sensor_shape := BoxShape3D.new()
	sensor_shape.size = Vector3(0.3, 0.18, 0.18)
	sensor.shape = sensor_shape
	_motor_conductor.add_child(sensor)
	get_parent().add_child.call_deferred(_motor_conductor)

func _build_auxiliary_hardware() -> void:
	_add_box(get_parent(), "PowerSupply24V", Vector3(1.52, -0.72, 0.18), Vector3(0.2, 0.22, 0.14), Color(0.1, 0.17, 0.22), 0.48, 0.5)
	_add_label("PowerSupply24VLabel", Vector3(1.52, -0.55, 0.27), "PS1 · 230 / 24 V DC", 10)
	_supply_status = MeshInstance3D.new()
	_supply_status.name = "PowerSupplyDCOK"
	_supply_status.position = Vector3(1.52, -0.72, 0.265)
	var supply_led_mesh := SphereMesh.new()
	supply_led_mesh.radius = 0.025
	supply_led_mesh.height = 0.05
	_supply_status.mesh = supply_led_mesh
	var supply_led_material := _material(Color(0.12, 0.9, 0.3), 0.0, 0.38)
	supply_led_material.emission_enabled = true
	_supply_status.material_override = supply_led_material
	get_parent().add_child.call_deferred(_supply_status)

	_add_box(get_parent(), "EthernetSwitchHousing", Vector3(3.0, -0.45, 0.18), Vector3(0.32, 0.27, 0.13), Color(0.075, 0.11, 0.14), 0.38, 0.48)
	_add_label("EthernetSwitchLabel", Vector3(3.0, -0.24, 0.27), "SW1 · ETHERNET", 10)
	for port_index: int in range(4):
		var port := MeshInstance3D.new()
		port.name = "EthernetPort_%d" % (port_index + 1)
		port.position = Vector3(2.88 + float(port_index) * 0.075, -0.45, 0.255)
		var port_mesh := BoxMesh.new()
		port_mesh.size = Vector3(0.06, 0.08, 0.025)
		port.mesh = port_mesh
		port.material_override = _material(Color(0.015, 0.025, 0.03), 0.16, 0.52)
		get_parent().add_child.call_deferred(port)

func _build_encoder() -> void:
	_add_box(get_parent(), "EncoderMount", Vector3(3.72, -0.62, 0.65), Vector3(0.16, 0.16, 0.18), Color(0.18, 0.22, 0.24), 0.6, 0.4)
	_add_box(get_parent(), "InductiveSensor", Vector3(3.61, -0.62, 0.65), Vector3(0.08, 0.095, 0.09), Color(0.05, 0.07, 0.08), 0.12, 0.45)
	_add_label("MotorEncoderLabel", Vector3(3.45, -0.14, 0.65), "B1 · ENCODER / SENSOR INDUCTIVO", 12)
	_encoder_status = MeshInstance3D.new()
	_encoder_status.name = "EncoderSignalLED"
	_encoder_status.position = Vector3(3.61, -0.5, 0.72)
	var led_mesh := SphereMesh.new()
	led_mesh.radius = 0.025
	led_mesh.height = 0.05
	_encoder_status.mesh = led_mesh
	var led_material := _material(Color(0.18, 0.2, 0.2), 0.0, 0.4)
	led_material.emission_enabled = true
	_encoder_status.material_override = led_material
	get_parent().add_child.call_deferred(_encoder_status)

func _on_component_activated(action: StringName) -> void:
	match action:
		&"local_start":
			_request_local_start()
		&"local_stop":
			vfd.stop_button.use(self)
		&"mode":
			_cycle_control_mode()
		&"rcd":
			electrical.set_rcd_tripped(not electrical.rcd_tripped)
		&"f1":
			_toggle_fault(&"f1_open")
		&"f2":
			_toggle_fault(&"f2_open")
		&"phase_monitor":
			_toggle_fault(&"l2_open")
		&"thermal_test":
			if electrical.f002_active:
				electrical.trigger_hazard(
					"Intento de anular el disparo del relé térmico sin completar el rearme seguro.",
					"Siga la secuencia F002 en la tablet; rearme Q3 solo después de comprobar ausencia de tensión."
				)
			elif electrical.is_main_power_on:
				electrical.set_fault_scenario(&"f002")
			else:
				electrical.trigger_hazard(
					"Intento de prueba del relé térmico con el MCCB aislado.",
					"Restaure la alimentación antes de ejecutar la prueba TEST del relé térmico."
				)
		&"plc_enable":
			electrical.set_plc_enabled(not electrical.plc_enabled)
		&"safety_reset":
			if electrical.emergency_stop_active:
				electrical.trigger_hazard(
					"Intento de rearme del relé de seguridad con la seta enclavada.",
					"Desenclave la seta de emergencia girando el aro y confirme ambos canales antes de rearmar."
				)
			else:
				electrical.set_safety_relay_reset(true)
		&"km2_direction":
			vfd.set_reverse_direction(not vfd.reverse_direction)
		&"hmi_ack":
			electrical.acknowledge_hazard()
	_refresh_panel()

func _request_local_start() -> void:
	if electrical.control_mode == &"off":
		electrical.trigger_hazard(
			"Intento de arranque con el selector de mando en 0.",
			"Seleccione MANUAL para mando local o AUTO y habilite la salida digital del PLC."
		)
		return
	if electrical.control_mode == &"auto" and not electrical.plc_enabled:
		electrical.trigger_hazard(
			"Arranque automático rechazado: la salida digital del PLC está deshabilitada.",
			"Compruebe el estado de la DI/DO de habilitación del VFD y habilite el PLC."
		)
		return
	vfd.run_button.use(self)

func _cycle_control_mode() -> void:
	_mode_index = (_mode_index + 1) % 3
	var modes: Array[StringName] = [&"manual", &"off", &"auto"]
	electrical.set_control_mode(modes[_mode_index])

func _toggle_fault(scenario: StringName) -> void:
	if electrical.active_fault_scenario == scenario:
		electrical.clear_fault_scenario()
	else:
		electrical.set_fault_scenario(scenario)

func _refresh_panel() -> void:
	if not is_instance_valid(electrical) or not is_instance_valid(vfd):
		return
	electrical.refresh_voltage_points()
	var modes: Array[StringName] = [&"manual", &"off", &"auto"]
	_mode_index = modes.find(electrical.control_mode)
	if _mode_index < 0:
		_mode_index = 0
	var mode_text := str(electrical.control_mode).to_upper()
	var l1 := float(electrical.get_scenario_var(&"v_l1", 220.0))
	var l2 := 0.0 if electrical.phase_l2_open else float(electrical.get_scenario_var(&"v_l2", 220.0))
	var l3 := float(electrical.get_scenario_var(&"v_l3", 220.0))
	var current_a := 0.0
	if vfd.output_frequency_hz > 0.0 and electrical.is_main_power_on:
		current_a = (0.8 + 4.2 * vfd.output_frequency_hz / vfd.maximum_frequency_hz) * float(electrical.get_scenario_var(&"motor_tolerance", 1.0))
	if operator_display != null:
		operator_display.text = (
			"ANALIZADOR / HMI\n"
			+ "L1-N %.0f V · L2-N %.0f V · L3-N %.0f V\n" % [l1, l2, l3]
			+ "L1-L2 %.0f V · L2-L3 %.0f V · L1-L3 %.0f V\n" % [
				ScenarioGenerator.line_voltage(l1, l2),
				ScenarioGenerator.line_voltage(l2, l3),
				ScenarioGenerator.line_voltage(l1, l3)
			]
			+ "RED %.2f Hz · VFD %.1f Hz · I≈%.1f A · cosφ≈0.82\n" % [
				float(electrical.get_scenario_var(&"grid_frequency_hz", 50.0)), vfd.output_frequency_hz, current_a
			]
			+ "PLC %s · AO %.1f V · HMI %s" % [
				mode_text,
				vfd.frequency_hz / vfd.maximum_frequency_hz * 10.0,
				"ALARMA" if not electrical.last_hazard.is_empty() else "OK"
			]
		)
	var exam := _is_exam()
	if exam and operator_display != null:
		operator_display.text = "ANALIZADOR / HMI\nBLOQUEADO EN EXAMEN\nMida con sus instrumentos."
	if safety_state_label != null:
		safety_state_label.text = (
			"SR1 · CANALES ABIERTOS"
			if electrical.emergency_stop_active or not electrical.safety_relay_reset
			else "SR1 · SEGURIDAD OK"
		)
	_set_button_state(&"mode", mode_text)
	_set_button_state(&"rcd", "TRIP" if electrical.rcd_tripped else "OK")
	_set_button_state(&"f1", "ABIERTO" if electrical.f1_open else "CERRADO")
	_set_button_state(&"f2", "ABIERTO" if electrical.f2_open else "CERRADO")
	_set_button_state(&"phase_monitor", "L2 FALLA" if electrical.phase_l2_open else "FASES OK")
	_set_button_state(&"thermal_test", "TRIP" if electrical.f002_active else "TEST")
	_set_button_state(&"plc_enable", "HABILITADO" if electrical.plc_enabled else "DESHABILITADO")
	_set_button_state(&"safety_reset", "REARME" if electrical.safety_relay_reset else "RESET")
	_set_button_state(&"km2_direction", "GIRO INVERSO" if vfd.reverse_direction else "GIRO DIRECTO")
	_set_button_state(
		&"hmi_ack",
		"ALARMA PENDIENTE" if not electrical.last_hazard.is_empty() else "SIN ALARMAS"
	)
	_set_module_status(&"rcd", not electrical.rcd_tripped)
	_set_module_status(&"f1", not electrical.f1_open)
	_set_module_status(&"f2", not electrical.f2_open)
	_set_module_status(&"phase_monitor", not electrical.phase_l2_open)
	_set_module_status(&"thermal_test", not electrical.f002_active)
	_set_module_status(&"plc_enable", electrical.plc_enabled)
	_set_module_status(&"safety_reset", electrical.safety_relay_reset and not electrical.emergency_stop_active)
	_set_module_status(&"km2_direction", true)
	_set_module_status(&"hmi_ack", electrical.last_hazard.is_empty())
	if exam:
		# Los estados de diagnóstico se ocultan; los mandos siguen operativos.
		for action: StringName in [&"f1", &"f2", &"phase_monitor", &"thermal_test"]:
			(_module_labels[action] as Label3D).text = MODULE_LABELS[BUTTON_ACTIONS.find(action)]
			_set_module_status(action, true)
			_buttons[action].set_active(true)
	if _motor_conductor != null:
		_motor_conductor.set_meta(&"active_current_a", current_a)
		_motor_conductor.set_meta(&"active_voltage", 0.0 if not electrical.is_main_power_on else l1)
	if _encoder_status != null:
		var encoder_material := _encoder_status.material_override as StandardMaterial3D
		var encoder_active := vfd.output_frequency_hz > 0.0 and fmod(Time.get_ticks_msec() / 1000.0, 0.2) < 0.1
		encoder_material.albedo_color = Color(0.15, 1.0, 0.32) if encoder_active else Color(0.12, 0.18, 0.14)
		encoder_material.emission = Color(0.08, 0.5, 0.12) if encoder_active else Color.BLACK
	if _supply_status != null:
		var supply_material := _supply_status.material_override as StandardMaterial3D
		var supply_ok := electrical.get_control_source_voltage() > 0.0
		supply_material.albedo_color = Color(0.15, 1.0, 0.32) if supply_ok else Color(0.12, 0.18, 0.14)
		supply_material.emission = Color(0.08, 0.5, 0.12) if supply_ok else Color.BLACK

func _is_exam() -> bool:
	var workshop := get_parent().get_node_or_null("WorkshopEnhancements") as WorkshopEnhancements
	return workshop != null and workshop.is_exam_hidden()

func _set_module_status(action: StringName, ready: bool) -> void:
	if not _module_status.has(action):
		return
	var status := _module_status[action]
	var material := status.material_override as StandardMaterial3D
	var color := Color(0.12, 0.9, 0.32) if ready else Color(1.0, 0.12, 0.06)
	material.albedo_color = color
	material.emission = color * 0.35

func _set_button_state(action: StringName, state_text: String) -> void:
	if not _buttons.has(action):
		return
	var button := _buttons[action]
	button.set_caption(BUTTON_CAPTIONS[BUTTON_ACTIONS.find(action)])
	if _module_labels.has(action):
		var label := _module_labels[action]
		label.text = MODULE_LABELS[BUTTON_ACTIONS.find(action)] + "\n" + state_text
	var active := (
		(action == &"mode" and electrical.control_mode != &"off")
		or (action == &"rcd" and not electrical.rcd_tripped)
		or (action == &"f1" and not electrical.f1_open)
		or (action == &"f2" and not electrical.f2_open)
		or (action == &"phase_monitor" and not electrical.phase_l2_open)
		or (action == &"thermal_test" and not electrical.f002_active)
		or (action == &"plc_enable" and electrical.plc_enabled)
		or (action == &"safety_reset" and electrical.safety_relay_reset)
		or (action == &"km2_direction" and not vfd.reverse_direction)
		or (action == &"hmi_ack" and electrical.last_hazard.is_empty())
	)
	button.set_active(active)

func _add_box(
	parent: Node3D,
	node_name: String,
	node_position: Vector3,
	size: Vector3,
	color: Color,
	metallic: float,
	roughness: float
) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = node_name
	visual.position = node_position
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = _material(color, metallic, roughness)
	if parent == get_parent():
		# El padre aún está montando sus hijos durante _ready().
		parent.add_child.call_deferred(visual)
	else:
		parent.add_child(visual)
	return visual

func _add_label(node_name: String, label_position: Vector3, text: String, size: int) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.position = label_position
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0015
	label.outline_size = 3
	add_child(label)
	return label

func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

func _module_color(index: int) -> Color:
	match index:
		0, 1:
			return Color(0.17, 0.24, 0.19)
		2:
			return Color(0.1, 0.13, 0.16)
		3:
			return Color(0.18, 0.2, 0.21)
		4, 5:
			return Color(0.23, 0.22, 0.16)
		6:
			return Color(0.18, 0.2, 0.16)
		7:
			return Color(0.28, 0.19, 0.12)
		8:
			return Color(0.08, 0.2, 0.15)
		9:
			return Color(0.14, 0.2, 0.22)
		10:
			return Color(0.18, 0.2, 0.22)
		_:
			return Color(0.08, 0.15, 0.17)
