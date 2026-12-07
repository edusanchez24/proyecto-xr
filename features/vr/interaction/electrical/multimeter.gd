class_name Multimeter
extends VRGrabbable

signal reading_changed(reading: float, grounded: bool)
signal live_phase_contact(voltage: float)

enum Mode { OFF, AC_VOLTAGE, CONTINUITY }

const LIVE_VOLTAGE_THRESHOLD: float = 50.0
const CABLE_SEGMENTS: int = 14
const CABLE_SIDES: int = 5

@export var display_label: Label3D
@export var lcd_viewport: SubViewport
@export var lcd_label: Label
@export var lcd_screen: MeshInstance3D
@export var selector_knob: Node3D
@export var red_probe_area: Area3D
@export var black_probe_area: Area3D
@export var red_probe_tip: Node3D
@export var black_probe_tip: Node3D
@export var red_cable_start: Node3D
@export var black_cable_start: Node3D
@export var red_cable: MeshInstance3D
@export var black_cable: MeshInstance3D

var mode: int = Mode.OFF
var positive_voltage: float = 0.0
var negative_voltage: float = 0.0
var is_black_grounded: bool = false
var _red_source: Area3D
var _black_ground_point: Area3D
var _red_cable_mesh: ImmediateMesh
var _black_cable_mesh: ImmediateMesh
var _red_cable_material: StandardMaterial3D
var _black_cable_material: StandardMaterial3D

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
	_update_reading()

func _physics_process(_delta: float) -> void:
	if is_instance_valid(_red_source):
		positive_voltage = float(_red_source.get_meta(&"active_voltage", 0.0))
	if is_instance_valid(_black_ground_point):
		negative_voltage = float(_black_ground_point.get_meta(&"active_voltage", 0.0))
	_update_cable_mesh(_red_cable_mesh, red_cable, red_cable_start, red_probe_tip, _red_source)
	_update_cable_mesh(_black_cable_mesh, black_cable, black_cable_start, black_probe_tip, _black_ground_point)
	_update_reading()

func _on_red_probe_entered(area: Area3D) -> void:
	if area.is_in_group(&"voltage_source"):
		_red_source = area
		positive_voltage = float(area.get_meta(&"active_voltage", 0.0))
		if positive_voltage > LIVE_VOLTAGE_THRESHOLD:
			live_phase_contact.emit(positive_voltage)

func _on_red_probe_exited(area: Area3D) -> void:
	if area == _red_source:
		_red_source = null
		positive_voltage = 0.0

func _on_black_probe_entered(area: Area3D) -> void:
	if area.is_in_group(&"ground_point"):
		_black_ground_point = area
		is_black_grounded = true
		negative_voltage = float(area.get_meta(&"active_voltage", 0.0))

func _on_black_probe_exited(area: Area3D) -> void:
	if area == _black_ground_point:
		_black_ground_point = null
		is_black_grounded = false
		negative_voltage = 0.0

func cycle_mode() -> void:
	mode = (mode + 1) % Mode.size()
	if selector_knob != null:
		selector_knob.rotation.z = -deg_to_rad(90.0) + float(mode) * deg_to_rad(90.0)
	_update_reading()

func set_desktop_probe_targets(source: Area3D, ground: Area3D) -> void:
	if source == null:
		clear_desktop_probe_targets()
		return
	var newly_contacted_live_phase := source != null and source != _red_source
	_red_source = source
	_black_ground_point = ground if source != null else null
	positive_voltage = float(source.get_meta(&"active_voltage", 0.0)) if source != null else 0.0
	is_black_grounded = source != null and ground != null
	negative_voltage = float(ground.get_meta(&"active_voltage", 0.0)) if is_black_grounded else 0.0
	if red_probe_tip != null and source != null:
		red_probe_tip.global_position = source.global_position
	if black_probe_tip != null and ground != null:
		black_probe_tip.global_position = ground.global_position
	if newly_contacted_live_phase and positive_voltage > LIVE_VOLTAGE_THRESHOLD:
		live_phase_contact.emit(positive_voltage)
	_update_reading()

func clear_desktop_probe_targets() -> void:
	_red_source = null
	_black_ground_point = null
	positive_voltage = 0.0
	negative_voltage = 0.0
	is_black_grounded = false
	if red_probe_tip != null:
		red_probe_tip.position = Vector3(-0.2, -0.4, 0.0)
	if black_probe_tip != null:
		black_probe_tip.position = Vector3(0.2, -0.4, 0.0)
	_update_reading()

func _update_reading() -> void:
	var voltage := positive_voltage - negative_voltage if is_black_grounded else 0.0
	var contacts_valid := is_instance_valid(_red_source) and is_black_grounded
	var lcd_text: String
	var voltage_mode := mode == Mode.AC_VOLTAGE
	match mode:
		Mode.OFF:
			lcd_text = "OFF"
		Mode.AC_VOLTAGE:
			lcd_text = "%.1f V AC" % voltage if contacts_valid else "--- V AC"
		Mode.CONTINUITY:
			if not contacts_valid:
				lcd_text = "CONTINUIDAD\n---"
			elif voltage > LIVE_VOLTAGE_THRESHOLD:
				lcd_text = "PELIGRO\nTENSIÓN"
			else:
				lcd_text = "CONTINUIDAD\nOK"
	if display_label != null:
		display_label.text = lcd_text
		display_label.modulate = _reading_color(voltage, contacts_valid, voltage_mode)
	if lcd_label != null:
		lcd_label.text = lcd_text
		lcd_label.add_theme_color_override("font_color", _reading_color(voltage, contacts_valid, voltage_mode))
	reading_changed.emit(voltage if voltage_mode and contacts_valid else 0.0, voltage_mode and contacts_valid)

func _reading_color(voltage: float, contacts_valid: bool, voltage_mode: bool) -> Color:
	if mode == Mode.OFF:
		return Color(0.45, 0.5, 0.52)
	if contacts_valid and voltage > LIVE_VOLTAGE_THRESHOLD and (voltage_mode or mode == Mode.CONTINUITY):
		return Color(1.0, 0.18, 0.08)
	return Color(0.25, 1.0, 0.55)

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
	return positive_voltage - negative_voltage if mode == Mode.AC_VOLTAGE and is_black_grounded else 0.0

func reset_meter() -> void:
	mode = Mode.OFF
	clear_desktop_probe_targets()
	if selector_knob != null:
		selector_knob.rotation.z = -deg_to_rad(90.0)
	_update_reading()
