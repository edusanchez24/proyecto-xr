class_name Multimeter
extends VRGrabbable

signal reading_changed(reading: float, grounded: bool)
signal live_phase_contact(voltage: float)
signal voltage_measurement_validated(reading: float, correct_test_points: bool)
signal meter_proof_validated(reading: float, valid: bool)
signal phase_measurement_validated(phase_id: StringName, reading: float, correct_test_points: bool)
signal short_circuit(red: Area3D, black: Area3D)
signal measurement_taken(red: Area3D, black: Area3D, mode_name: String, value: String)

enum Mode { OFF, AC_VOLTAGE, DC_VOLTAGE, CONTINUITY, DIODE_TEST }
enum InstrumentFault { NONE, RED_LEAD_OPEN }

const LIVE_VOLTAGE_THRESHOLD: float = 50.0
const CABLE_SEGMENTS: int = 14
const CABLE_SIDES: int = 5

@export var display_label: Label3D
@export var lcd_viewport: SubViewport
@export var lcd_label: Label
@export var lcd_screen: MeshInstance3D
@export var selector_knob: Node3D
@export var mode_label: Label3D
@export var red_probe_area: Area3D
@export var black_probe_area: Area3D
@export var red_probe_tip: Node3D
@export var black_probe_tip: Node3D
@export var red_cable_start: Node3D
@export var black_cable_start: Node3D
@export var red_cable: MeshInstance3D
@export var black_cable: MeshInstance3D
@export var voltage_port: MeshInstance3D
@export var current_port: MeshInstance3D
@export var common_port: MeshInstance3D

var mode: int = Mode.OFF
var instrument_fault: InstrumentFault = InstrumentFault.NONE
var positive_voltage: float = 0.0
var negative_voltage: float = 0.0
var probe_red_damaged: bool = false
var meter_fuse_10a_blown: bool = false
var active_jack: String = "VOhm"
var _red_source: Area3D
var _black_ground_point: Area3D
var _red_cable_mesh: ImmediateMesh
var _black_cable_mesh: ImmediateMesh
var _red_cable_material: StandardMaterial3D
var _black_cable_material: StandardMaterial3D
var _selector_tween: Tween
var _last_measurement_signature: String = ""
var _short_signature: String = ""
## Con las puntas apoyadas desde el escritorio, mover el instrumento no las despega.
var _probes_latched: bool = false
const CABLE_REACH: float = 2.5
## Las puntas en reposo acompañan el tamaño del instrumento.
var probe_rest_scale: float = 1.0
var _log_signature: String = ""
var _voltage_port_material: StandardMaterial3D
var _current_port_material: StandardMaterial3D
var _common_port_material: StandardMaterial3D

func _ready() -> void:
	super._ready()
	if red_probe_area != null:
		red_probe_area.area_entered.connect(_on_red_probe_entered)
		red_probe_area.area_exited.connect(_on_red_probe_exited)
	if black_probe_area != null:
		black_probe_area.area_entered.connect(_on_black_probe_entered)
		black_probe_area.area_exited.connect(_on_black_probe_exited)
	if selector_knob != null:
		selector_knob.rotation.z = -deg_to_rad(90.0)
	_setup_lcd()
	_setup_cables()
	_setup_port_highlights()
	_update_port_highlights()
	_update_reading()

func _physics_process(_delta: float) -> void:
	# Alejarse más que el largo de los cables retira las puntas.
	if _probes_latched and is_instance_valid(_red_source) and global_position.distance_to(_red_source.global_position) > CABLE_REACH:
		clear_desktop_probe_targets()
	if is_instance_valid(_red_source):
		positive_voltage = float(_red_source.get_meta(&"active_voltage", 0.0))
	if is_instance_valid(_black_ground_point):
		negative_voltage = float(_black_ground_point.get_meta(&"active_voltage", 0.0))
	_update_cable_mesh(_red_cable_mesh, red_cable, red_cable_start, red_probe_tip, _red_source)
	_update_cable_mesh(_black_cable_mesh, black_cable, black_cable_start, black_probe_tip, _black_ground_point)
	_update_reading()

func _on_red_probe_entered(area: Area3D) -> void:
	if not _probes_latched and _is_test_point(area):
		_red_source = area
		positive_voltage = float(area.get_meta(&"active_voltage", 0.0))
		if positive_voltage > LIVE_VOLTAGE_THRESHOLD and not area.has_meta(&"sanctioned_live"):
			live_phase_contact.emit(positive_voltage)

func _on_red_probe_exited(area: Area3D) -> void:
	if area == _red_source and not _probes_latched:
		_red_source = null
		positive_voltage = 0.0

func _on_black_probe_entered(area: Area3D) -> void:
	if _probes_latched:
		return
	if (
		area.is_in_group(&"ground_point")
		or area.is_in_group(&"continuity_point")
		or area.is_in_group(&"voltage_source")
	):
		_black_ground_point = area
		negative_voltage = float(area.get_meta(&"active_voltage", 0.0))

func _on_black_probe_exited(area: Area3D) -> void:
	if area == _black_ground_point and not _probes_latched:
		_black_ground_point = null
		_last_measurement_signature = ""
		negative_voltage = 0.0

func cycle_mode() -> void:
	mode = (mode + 1) % Mode.size()
	if selector_knob != null:
		if _selector_tween != null and _selector_tween.is_valid():
			_selector_tween.kill()
		_selector_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_selector_tween.tween_property(
			selector_knob,
			"rotation:z",
			-deg_to_rad(90.0) + float(mode) * deg_to_rad(72.0),
			0.2
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_update_port_highlights()
	_update_reading()

func use(anchor: Node3D) -> void:
	if held_by == anchor:
		cycle_mode()

func get_prompt() -> String:
	return "Multímetro · Grip: tomar / gatillo: cambiar modo"

func set_instrument_fault(fault: InstrumentFault) -> void:
	instrument_fault = fault
	_last_measurement_signature = ""
	_update_port_highlights()
	_update_reading()

func update_instrument_integrity() -> void:
	_last_measurement_signature = ""
	_update_port_highlights()
	_update_reading()

func is_on_sanctioned_point() -> bool:
	return is_instance_valid(_red_source) and _red_source.has_meta(&"sanctioned_live")

func toggle_jack() -> void:
	set_active_jack("VOhm" if active_jack == "10A" else "10A")

## Borne 10 A entre dos puntos con diferencia de potencial = cortocircuito, en cualquier rango del dial.
func _check_short_circuit() -> void:
	if active_jack != "10A" or not is_instance_valid(_red_source) or not is_instance_valid(_black_ground_point):
		_short_signature = ""
		return
	var difference := absf(positive_voltage - negative_voltage)
	var red_line := _line_of(_red_source)
	var black_line := _line_of(_black_ground_point)
	if not red_line.is_empty() and not black_line.is_empty() and red_line != black_line:
		difference = ScenarioGenerator.line_voltage(absf(positive_voltage), absf(negative_voltage))
	if difference <= LIVE_VOLTAGE_THRESHOLD:
		return
	var signature := "%d:%d" % [_red_source.get_instance_id(), _black_ground_point.get_instance_id()]
	if signature != _short_signature:
		_short_signature = signature
		short_circuit.emit(_red_source, _black_ground_point)

func _line_of(point: Area3D) -> StringName:
	return point.get_meta(&"phase_id", point.get_meta(&"line_id", &""))

func set_active_jack(jack_name: String) -> void:
	active_jack = "10A" if jack_name == "10A" else "VOhm"
	_update_port_highlights()
	_update_reading()

func replace_red_probe() -> void:
	probe_red_damaged = false
	instrument_fault = InstrumentFault.NONE
	_last_measurement_signature = ""
	_update_port_highlights()
	_update_reading()

func set_desktop_probe_targets(source: Area3D, ground: Area3D) -> void:
	if source == null:
		clear_desktop_probe_targets()
		return
	var newly_contacted_live_phase := source != null and source != _red_source
	_red_source = source
	_black_ground_point = ground if source != null else null
	_probes_latched = true
	positive_voltage = float(source.get_meta(&"active_voltage", 0.0)) if source != null else 0.0
	negative_voltage = float(ground.get_meta(&"active_voltage", 0.0)) if source != null and ground != null else 0.0
	if red_probe_tip != null and source != null:
		red_probe_tip.global_position = source.global_position
	if black_probe_tip != null and ground != null:
		black_probe_tip.global_position = ground.global_position
	if newly_contacted_live_phase and positive_voltage > LIVE_VOLTAGE_THRESHOLD and not source.has_meta(&"sanctioned_live"):
		live_phase_contact.emit(positive_voltage)
	_update_reading()

func clear_desktop_probe_targets() -> void:
	_probes_latched = false
	_red_source = null
	_black_ground_point = null
	positive_voltage = 0.0
	negative_voltage = 0.0
	if red_probe_tip != null:
		red_probe_tip.position = Vector3(-0.2, -0.4, 0.0) * probe_rest_scale
	if black_probe_tip != null:
		black_probe_tip.position = Vector3(0.2, -0.4, 0.0) * probe_rest_scale
	_update_reading()

func _update_reading() -> void:
	_check_short_circuit()
	var contacts_valid := is_instance_valid(_red_source) and is_instance_valid(_black_ground_point)
	var instrument_operational := instrument_fault == InstrumentFault.NONE
	var false_zero_voltage := probe_red_damaged and contacts_valid
	var voltage_contacts_valid := (
		contacts_valid
		and instrument_operational
		and (false_zero_voltage or (_is_voltage_pair_valid()))
	)
	var voltage := _measured_voltage() if voltage_contacts_valid else 0.0
	var lcd_text: String
	var voltage_mode := mode == Mode.AC_VOLTAGE or mode == Mode.DC_VOLTAGE
	match mode:
		Mode.OFF:
			lcd_text = "OFF"
		Mode.AC_VOLTAGE:
			if not instrument_operational:
				lcd_text = _instrument_fault_text()
			elif _touches_vfd_output():
				lcd_text = "VFD PWM\nMEDICIÓN ESPECIAL"
			elif is_instance_valid(_red_source) and _red_source.is_in_group(&"control_24v"):
				lcd_text = "SELECCIONE\nV DC"
			else:
				lcd_text = "%.1f V AC" % absf(voltage) if voltage_contacts_valid else "--- V AC"
		Mode.DC_VOLTAGE:
			lcd_text = (
				_instrument_fault_text()
				if not instrument_operational
				else (
					"PLC AO · %.2f V DC" % voltage
					if voltage_contacts_valid and _red_source.is_in_group(&"analog_0_10v")
					else ("%.1f V DC" % voltage if voltage_contacts_valid else "--- V DC")
				)
			)
		Mode.CONTINUITY:
			if not instrument_operational:
				lcd_text = _instrument_fault_text()
			elif not contacts_valid:
				lcd_text = "CONTINUIDAD\n--- Ω"
			elif _continuity_voltage_present():
				lcd_text = "PELIGRO\nTENSIÓN"
			elif _same_electrical_net():
				lcd_text = "CONTINUIDAD\n0.3 Ω"
			elif _component_is_open():
				lcd_text = "CONTINUIDAD\nOL"
			elif _same_tested_component():
				lcd_text = "CONTINUIDAD\n%.1f Ω" % _component_resistance()
			else:
				lcd_text = "CONTINUIDAD\nOL"
		Mode.DIODE_TEST:
			if not instrument_operational:
				lcd_text = _instrument_fault_text()
			elif not contacts_valid:
				lcd_text = "DIODO\n---"
			elif _continuity_voltage_present():
				lcd_text = "PELIGRO\nTENSIÓN"
			else:
				lcd_text = _diode_reading_text()
	if mode_label != null:
		mode_label.text = _mode_name()
		mode_label.modulate = (
			Color(1.0, 0.18, 0.08)
			if _continuity_voltage_present() or _touches_vfd_output()
			else Color.WHITE
		)
	if display_label != null:
		display_label.text = lcd_text
		display_label.modulate = _reading_color(voltage, voltage_contacts_valid, voltage_mode)
	if lcd_label != null:
		lcd_label.text = lcd_text
		lcd_label.add_theme_color_override("font_color", _reading_color(voltage, voltage_contacts_valid, voltage_mode))
	if contacts_valid and mode != Mode.OFF:
		var log_signature := "%d:%d:%d:%s" % [
			_red_source.get_instance_id(), _black_ground_point.get_instance_id(), mode, lcd_text
		]
		if log_signature != _log_signature:
			_log_signature = log_signature
			measurement_taken.emit(_red_source, _black_ground_point, _mode_name(), lcd_text.replace("\n", " "))
	else:
		_log_signature = ""
	reading_changed.emit(
		voltage if voltage_mode and voltage_contacts_valid else 0.0,
		voltage_mode and voltage_contacts_valid
	)
	if mode == Mode.AC_VOLTAGE and contacts_valid:
		var is_phase_source := (
			_red_source.is_in_group(&"voltage_source")
			and _red_source.has_meta(&"phase_id")
		)
		var correct_test_points := (
			is_phase_source
			and voltage_contacts_valid
			and _black_ground_point.is_in_group(&"ground_point")
		)
		var signature := "%d:%d:%.1f:%d" % [
			_red_source.get_instance_id(),
			_black_ground_point.get_instance_id(),
			voltage if voltage_contacts_valid else 0.0,
			mode
		]
		if signature != _last_measurement_signature:
			_last_measurement_signature = signature
			voltage_measurement_validated.emit(
				voltage if voltage_contacts_valid else 0.0,
				correct_test_points and instrument_operational
			)
			if is_phase_source:
				var measured_phase: StringName = _red_source.get_meta(&"phase_id", &"")
				phase_measurement_validated.emit(measured_phase, voltage, correct_test_points)
			if (
				_red_source.is_in_group(&"meter_proving_point")
				and _black_ground_point.is_in_group(&"meter_proving_return")
			):
				var expected_reading := float(_red_source.get_meta(&"expected_reading", 24.0))
				meter_proof_validated.emit(
					voltage if voltage_contacts_valid else 0.0,
					instrument_operational and absf(voltage - expected_reading) <= 2.0
				)
	else:
		_last_measurement_signature = ""

func _reading_color(voltage: float, contacts_valid: bool, voltage_mode: bool) -> Color:
	var color := Color(0.25, 1.0, 0.55)
	if mode == Mode.OFF:
		color = Color(0.45, 0.5, 0.52)
	elif instrument_fault != InstrumentFault.NONE:
		color = Color(1.0, 0.55, 0.12)
	elif _touches_vfd_output():
		color = Color(1.0, 0.18, 0.08)
	elif contacts_valid and (
		(voltage_mode and absf(voltage) > LIVE_VOLTAGE_THRESHOLD)
		or (mode == Mode.CONTINUITY and _continuity_voltage_present())
	):
		color = Color(1.0, 0.18, 0.08)
	elif mode == Mode.CONTINUITY and contacts_valid and _same_electrical_net():
		color = Color(0.25, 1.0, 0.55)
	elif mode == Mode.DIODE_TEST and contacts_valid and not _continuity_voltage_present():
		color = Color(0.25, 1.0, 0.55) if _diode_is_forward_biased() else Color(1.0, 0.72, 0.15)
	elif mode == Mode.CONTINUITY and contacts_valid:
		color = Color(1.0, 0.72, 0.15)
	return color

func _is_test_point(area: Area3D) -> bool:
	return (
		area.is_in_group(&"voltage_source")
		or area.is_in_group(&"ground_point")
		or area.is_in_group(&"continuity_point")
		or area.is_in_group(&"meter_proving_point")
		or area.is_in_group(&"analog_0_10v")
	)

func _continuity_voltage_present() -> bool:
	return absf(positive_voltage) > 1.0 or absf(negative_voltage) > 1.0

func _is_voltage_pair_valid() -> bool:
	if instrument_fault != InstrumentFault.NONE or probe_red_damaged or meter_fuse_10a_blown or active_jack == "10A" or _touches_vfd_output():
		return false
	var red_is_source := (
		_red_source.is_in_group(&"voltage_source")
		or _red_source.is_in_group(&"meter_proving_point")
	)
	if mode == Mode.DC_VOLTAGE:
		var is_control_rail := _red_source.is_in_group(&"control_24v")
		var is_plc_analog_output := _red_source.is_in_group(&"analog_0_10v")
		return (
			(is_control_rail or is_plc_analog_output)
			and _black_ground_point.is_in_group(&"ground_point")
		)
	var black_is_ground := _black_ground_point.is_in_group(&"ground_point")
	var is_phase_to_phase := (
		_red_source.is_in_group(&"voltage_source")
		and not _line_of(_red_source).is_empty()
		and _black_ground_point.is_in_group(&"voltage_source")
		and not _line_of(_black_ground_point).is_empty()
	)
	return red_is_source and (black_is_ground or is_phase_to_phase) and not _red_source.is_in_group(&"control_24v")

func _touches_vfd_output() -> bool:
	return (
		(is_instance_valid(_red_source) and _red_source.is_in_group(&"vfd_output"))
		or (
			is_instance_valid(_black_ground_point)
			and _black_ground_point.is_in_group(&"vfd_output")
		)
	)

func _measured_voltage() -> float:
	if probe_red_damaged or meter_fuse_10a_blown or active_jack == "10A":
		return 0.0
	if (
		is_instance_valid(_black_ground_point)
		and _black_ground_point.is_in_group(&"ground_point")
		and _black_ground_point.get_meta(&"electrical_net", &"") == &"protective_earth"
		and not bool(_black_ground_point.get_meta(&"pe_connected", true))
	):
		return 0.0
	if (
		mode == Mode.AC_VOLTAGE
		and _red_source.is_in_group(&"voltage_source")
		and _black_ground_point.is_in_group(&"voltage_source")
	):
		var red_phase := _line_of(_red_source)
		var black_phase := _line_of(_black_ground_point)
		if not red_phase.is_empty() and not black_phase.is_empty() and red_phase != black_phase:
			var red_voltage := absf(positive_voltage)
			var black_voltage := absf(negative_voltage)
			return ScenarioGenerator.line_voltage(red_voltage, black_voltage)
	return positive_voltage - negative_voltage

func _same_electrical_net() -> bool:
	if not is_instance_valid(_red_source) or not is_instance_valid(_black_ground_point):
		return false
	var red_net: StringName = _red_source.get_meta(&"electrical_net", &"")
	var black_net: StringName = _black_ground_point.get_meta(&"electrical_net", &"")
	return not red_net.is_empty() and red_net == black_net

func _same_tested_component() -> bool:
	if not is_instance_valid(_red_source) or not is_instance_valid(_black_ground_point):
		return false
	var red_component: StringName = _red_source.get_meta(&"component_id", &"")
	var black_component: StringName = _black_ground_point.get_meta(&"component_id", &"")
	return (
		not red_component.is_empty()
		and red_component == black_component
		and is_equal_approx(
			float(_red_source.get_meta(&"component_resistance_ohms", 0.0)),
			float(_black_ground_point.get_meta(&"component_resistance_ohms", 0.0))
		)
	)

func _component_is_open() -> bool:
	var motor_open := false
	var controller := get_parent().get_node_or_null("ElectricalController") as ElectricalSystemController
	if controller != null and controller.winding_fault == "ground":
		motor_open = (
			is_instance_valid(_red_source)
			and str(_red_source.get_meta(&"component_id", &"")).begins_with("motor_winding")
		)
	return motor_open or (
		is_instance_valid(_red_source)
		and is_instance_valid(_black_ground_point)
		and (
			bool(_red_source.get_meta(&"component_open", false))
			or bool(_black_ground_point.get_meta(&"component_open", false))
		)
	)

func _diode_is_forward_biased() -> bool:
	if not _same_tested_component():
		return false
	var red_is_anode: bool = _red_source.get_meta(&"diode_terminal", &"") == &"anode"
	var black_is_cathode: bool = _black_ground_point.get_meta(&"diode_terminal", &"") == &"cathode"
	return red_is_anode and black_is_cathode

func _diode_reading_text() -> String:
	if not _same_tested_component():
		return "DIODO\nOL"
	if not _diode_is_forward_biased():
		return "DIODO\nOL"
	var forward_voltage := float(_red_source.get_meta(&"diode_forward_voltage", 0.68))
	return "DIODO\n%.2f V" % forward_voltage

func _instrument_fault_text() -> String:
	match instrument_fault:
		InstrumentFault.RED_LEAD_OPEN:
			return "PUNTA ROJA\nABIERTA"
		_:
			return "INSTRUMENTO\nNO DISPONIBLE"

func _component_resistance() -> float:
	if not is_instance_valid(_red_source):
		return 0.0
	var controller := get_parent().get_node_or_null("ElectricalController") as ElectricalSystemController
	if controller != null and str(_red_source.get_meta(&"component_id", &"")).begins_with("motor_winding"):
		if controller.winding_fault == "short":
			return 0.0
		if controller.winding_fault == "ground":
			return 999999.0
	return float(_red_source.get_meta(&"component_resistance_ohms", 0.0))

func _mode_name() -> String:
	match mode:
		Mode.AC_VOLTAGE:
			return "V~ AC"
		Mode.DC_VOLTAGE:
			return "V DC"
		Mode.CONTINUITY:
			return "CONTINUIDAD"
		Mode.DIODE_TEST:
			return "PRUEBA DIODO"
		_:
			return "OFF"

func _setup_lcd() -> void:
	if lcd_viewport != null:
		lcd_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if lcd_screen != null and lcd_viewport != null:
		var lcd_material := StandardMaterial3D.new()
		lcd_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lcd_material.albedo_texture = lcd_viewport.get_texture()
		lcd_screen.material_override = lcd_material

func _setup_cables() -> void:
	_red_cable_mesh = ImmediateMesh.new()
	_black_cable_mesh = ImmediateMesh.new()
	_red_cable_material = _make_cable_material(Color(0.85, 0.08, 0.05))
	_black_cable_material = _make_cable_material(Color(0.06, 0.07, 0.08))
	if red_cable != null:
		red_cable.mesh = _red_cable_mesh
		red_cable.material_override = _red_cable_material
	if black_cable != null:
		black_cable.mesh = _black_cable_mesh
		black_cable.material_override = _black_cable_material

func _setup_port_highlights() -> void:
	if voltage_port != null and voltage_port.material_override is StandardMaterial3D:
		_voltage_port_material = (voltage_port.material_override as StandardMaterial3D).duplicate()
		voltage_port.material_override = _voltage_port_material
	if current_port != null and current_port.material_override is StandardMaterial3D:
		_current_port_material = (current_port.material_override as StandardMaterial3D).duplicate()
		current_port.material_override = _current_port_material
	if common_port != null and common_port.material_override is StandardMaterial3D:
		_common_port_material = (common_port.material_override as StandardMaterial3D).duplicate()
		common_port.material_override = _common_port_material

func _update_port_highlights() -> void:
	var measurement_range := mode != Mode.OFF
	_set_port_highlight(
		_voltage_port_material,
		measurement_range and active_jack == "VOhm",
		Color(0.7, 0.12, 0.035) if instrument_fault == InstrumentFault.NONE else Color(0.95, 0.42, 0.04)
	)
	_set_port_highlight(_common_port_material, measurement_range, Color(0.04, 0.18, 0.65))
	_set_port_highlight(
		_current_port_material,
		active_jack == "10A",
		Color(1.0, 0.18, 0.08) if meter_fuse_10a_blown else Color(0.95, 0.63, 0.04)
	)

func _set_port_highlight(material: StandardMaterial3D, enabled: bool, color: Color) -> void:
	if material == null:
		return
	material.emission_enabled = enabled
	material.emission = color if enabled else Color.BLACK

func _make_cable_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material

func _update_cable_mesh(
	mesh: ImmediateMesh,
	cable: MeshInstance3D,
	cable_start: Node3D,
	probe_tip: Node3D,
	contact: Area3D
) -> void:
	if mesh == null or cable == null or cable_start == null or probe_tip == null:
		return
	var start := cable.to_local(cable_start.global_position)
	var end := cable.to_local(contact.global_position) if is_instance_valid(contact) else cable.to_local(probe_tip.global_position)
	var points := PackedVector3Array()
	for index: int in range(CABLE_SEGMENTS + 1):
		var weight := float(index) / float(CABLE_SEGMENTS)
		var point := start.lerp(end, weight)
		point.y -= sin(weight * PI) * 0.22
		points.append(point)

	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment: int in range(CABLE_SEGMENTS):
		var tangent := (points[segment + 1] - points[segment]).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.01:
			side = tangent.cross(Vector3.RIGHT).normalized()
		var up := tangent.cross(side).normalized()
		for ring: int in range(CABLE_SIDES):
			var next_ring := (ring + 1) % CABLE_SIDES
			var angle_a := TAU * float(ring) / float(CABLE_SIDES)
			var angle_b := TAU * float(next_ring) / float(CABLE_SIDES)
			var radial_a := side * cos(angle_a) + up * sin(angle_a)
			var radial_b := side * cos(angle_b) + up * sin(angle_b)
			var a := points[segment] + radial_a * 0.012
			var b := points[segment] + radial_b * 0.012
			var c := points[segment + 1] + radial_a * 0.012
			var d := points[segment + 1] + radial_b * 0.012
			mesh.surface_set_normal(radial_a)
			mesh.surface_add_vertex(a)
			mesh.surface_set_normal(radial_b)
			mesh.surface_add_vertex(b)
			mesh.surface_set_normal(radial_a)
			mesh.surface_add_vertex(c)
			mesh.surface_set_normal(radial_b)
			mesh.surface_add_vertex(b)
			mesh.surface_set_normal(radial_b)
			mesh.surface_add_vertex(d)
			mesh.surface_set_normal(radial_a)
			mesh.surface_add_vertex(c)
	mesh.surface_end()

func get_reading() -> float:
	return (
		_measured_voltage()
		if (mode == Mode.AC_VOLTAGE or mode == Mode.DC_VOLTAGE)
		and is_instance_valid(_red_source)
		and is_instance_valid(_black_ground_point)
		and _is_voltage_pair_valid()
		else (
			float(_red_source.get_meta(&"diode_forward_voltage", 0.68))
			if mode == Mode.DIODE_TEST
			and is_instance_valid(_red_source)
			and is_instance_valid(_black_ground_point)
			and not _continuity_voltage_present()
			and _diode_is_forward_biased()
			else 0.0
		)
	)

func reset_meter() -> void:
	mode = Mode.OFF
	clear_desktop_probe_targets()
	if selector_knob != null:
		selector_knob.rotation.z = -deg_to_rad(90.0)
	_update_port_highlights()
	if mode_label != null:
		mode_label.text = "OFF"
	_update_reading()
