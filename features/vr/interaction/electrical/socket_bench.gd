class_name SocketBench
extends Node3D
## Muro de tomas de prueba: T-01..T-04, T-3F, Q4 y la fuente Live-Dead-Live.
## Geometría provisional en metros (y = altura desde el piso); la sala definitiva es de la Fase 3.

signal changed

const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")
const LEVER_SCENE: PackedScene = preload("res://features/vr/interaction/vr_lever.tscn")
const BREAKER_SCRIPT: Script = preload("res://features/vr/interaction/electrical/electrical_breaker.gd")
const GRABBABLE_SCENE: PackedScene = preload("res://features/vr/interaction/vr_grabbable.tscn")
const LOAD_SCRIPT: Script = preload("res://features/vr/interaction/electrical/plug_load.gd")
## Distancia a la que soltar una carga la enchufa.
const PLUG_REACH: float = 0.28
## Repisa de cargas, relativa al muro de tomas.
const SHELF_CENTER: Vector3 = Vector3(-0.88, 0.7, 1.75)

const WALL_SIZE: Vector3 = Vector3(2.1, 1.9, 0.06)
const POSITIONS: Dictionary[StringName, Vector3] = {
	&"T-01": Vector3(-0.7, 0.35, 0.06),
	&"T-02": Vector3(-0.7, 1.0, 0.06),
	&"T-03": Vector3(0.0, 1.0, 0.06),
	&"T-04": Vector3(0.7, 1.0, 0.06),
	&"T-3F": Vector3(0.45, 1.5, 0.06)
}
const Q4_POSITION: Vector3 = Vector3(-0.75, 1.55, 0.1)
const REFERENCE_POSITION: Vector3 = Vector3(-0.2, 1.5, 0.06)

@onready var electrical: ElectricalSystemController = get_parent().get_node("ElectricalController") as ElectricalSystemController
@onready var multimeter: Multimeter = get_parent().get_node("Multimeter") as Multimeter

var q4: ElectricalBreaker
var regleta_on: bool = true
var _resetting: bool = false
var loads: Dictionary[StringName, StringName] = {}
var _contacts: Dictionary[StringName, Dictionary] = {}
var _conductors: Dictionary[StringName, Area3D] = {}
var devices: Array[PlugLoad] = []
var _cables: Dictionary[PlugLoad, MeshInstance3D] = {}
var _reference_point: Area3D
var _regleta_button: VRButton

func _ready() -> void:
	_build_wall()
	_build_q4()
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		_build_socket(socket_id)
	_build_reference_source()
	_build_loads()
	electrical.scenario_applied.connect(reset_to_scenario)
	electrical.state_changed.connect(refresh)
	multimeter.short_circuit.connect(_on_short_circuit)
	reset_to_scenario()

## Restaura cargas, Q4 y regleta según la partida actual.
func reset_to_scenario() -> void:
	var scenario_loads: Dictionary = electrical.get_scenario_var(&"loads", {})
	_resetting = true
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		loads[socket_id] = &"none"
	for index: int in range(devices.size()):
		var device := devices[index]
		device.socket_id = &""
		device.freeze = false
		device.set_spawn(_shelf_transform(index))
		_cables[device].visible = false
	regleta_on = true
	q4.set_state(ElectricalBreaker.State.ON)
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		var load_id: StringName = scenario_loads.get(socket_id, &"none")
		if load_id != &"none":
			set_load(socket_id, load_id)
	_resetting = false
	# Una sobrecarga que trae el escenario no es infracción del alumno.
	_check_overload(true)
	refresh()

## Conecta una carga del tipo pedido (o ninguna), usando los equipos de la repisa.
func set_load(socket_id: StringName, load_id: StringName) -> void:
	var current := get_device(socket_id)
	if current != null:
		unplug(current, true)
	for device: PlugLoad in devices:
		if device.load_id == load_id and not device.is_plugged() and not is_instance_valid(device.held_by):
			plug(device, socket_id)
			return
	loads[socket_id] = load_id
	_check_overload()
	refresh()

func get_device(socket_id: StringName) -> PlugLoad:
	for device: PlugLoad in devices:
		if device.socket_id == socket_id:
			return device
	return null

func plug(device: PlugLoad, socket_id: StringName) -> void:
	var previous := get_device(socket_id)
	if previous != null and previous != device:
		unplug(previous, true)
	device.socket_id = socket_id
	loads[socket_id] = device.load_id
	var anchor := get_node(String(socket_id)) as Node3D
	var rest := anchor.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.2, 0.09))
	device.freeze = true
	device.linear_velocity = Vector3.ZERO
	device.angular_velocity = Vector3.ZERO
	device.global_transform = rest
	var cable := _cables[device]
	cable.visible = true
	cable.global_transform = anchor.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.1, 0.05))
	_check_overload()
	refresh()

func unplug(device: PlugLoad, return_to_shelf: bool = false) -> void:
	if not device.is_plugged():
		return
	loads[device.socket_id] = &"none"
	device.socket_id = &""
	device.freeze = false
	device.set_powered(false)
	_cables[device].visible = false
	if return_to_shelf:
		device.set_spawn(_shelf_transform(devices.find(device)))
	refresh()

func nearest_socket(point: Vector3) -> StringName:
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		if (get_node(String(socket_id)) as Node3D).global_position.distance_to(point) <= PLUG_REACH:
			return socket_id
	return &""

func _on_device_released(_velocity: Vector3, device: PlugLoad) -> void:
	var socket_id := nearest_socket(device.global_position)
	if not socket_id.is_empty() and get_device(socket_id) == null:
		plug.call_deferred(device, socket_id)

func _shelf_transform(index: int) -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, SHELF_CENTER + Vector3(0.0, 0.11, -0.26 + 0.26 * float(index)))

func _build_loads() -> void:
	var shelf := StaticBody3D.new()
	shelf.name = "LoadShelf"
	shelf.position = SHELF_CENTER
	shelf.collision_layer = 1
	shelf.collision_mask = 0
	_add_box(shelf, Vector3.ZERO, Vector3(0.34, 0.03, 0.82), Color(0.3, 0.32, 0.35))
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.34, 0.03, 0.82)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	shelf.add_child(collision)
	_add_box(shelf, Vector3(0.0, -0.35, 0.0), Vector3(0.05, 0.68, 0.05), Color(0.2, 0.21, 0.23))
	_add_label(shelf, Vector3(0.18, -0.06, 0.0), "CARGAS", 22)
	(shelf.get_child(shelf.get_child_count() - 1) as Label3D).rotation.y = PI * 0.5
	add_child(shelf)
	var specs: Array = [
		[&"lamp", "Lámpara de prueba", Vector3(0.1, 0.17, 0.1), Color(0.95, 0.9, 0.7)],
		[&"heater", "Calefactor A", Vector3(0.18, 0.15, 0.12), Color(0.82, 0.3, 0.1)],
		[&"heater", "Calefactor B", Vector3(0.18, 0.15, 0.12), Color(0.6, 0.18, 0.08)]
	]
	for spec: Array in specs:
		_build_load(spec[0], spec[1], spec[2], spec[3])

func _build_load(load_id: StringName, title: String, size: Vector3, color: Color) -> void:
	var body := GRABBABLE_SCENE.instantiate() as Node
	body.set_script(LOAD_SCRIPT)
	var device := body as PlugLoad
	device.name = title.replace(" ", "")
	device.load_id = load_id
	device.display_name = title
	device.item_id = &"plug_load"
	device.color = color
	var mesh := BoxMesh.new()
	mesh.size = size
	(device.get_node("Visual") as MeshInstance3D).mesh = mesh
	var shape := BoxShape3D.new()
	shape.size = size
	(device.get_node("CollisionShape") as CollisionShape3D).shape = shape
	var indicator := _add_box(device, Vector3(0.0, size.y * 0.25, size.z * 0.5 + 0.004), Vector3(0.03, 0.03, 0.008), Color(0.15, 0.15, 0.16))
	(indicator.material_override as StandardMaterial3D).emission = Color(1.0, 0.45, 0.05)
	device.indicator = indicator
	if load_id == &"lamp":
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 0.05, 0.14)
		light.light_color = Color(1.0, 0.85, 0.55)
		light.light_energy = 0.9
		light.omni_range = 1.2
		light.shadow_enabled = false
		light.visible = false
		device.add_child(light)
		device.light = light
	add_child(device)
	device.grabbed.connect(func(_anchor: Node3D) -> void: unplug(device))
	device.released.connect(_on_device_released.bind(device))
	devices.append(device)
	var cable := _add_box(self, Vector3.ZERO, Vector3(0.012, 0.14, 0.012), Color(0.05, 0.05, 0.05))
	cable.visible = false
	_cables[device] = cable

func set_regleta_on(on: bool) -> void:
	regleta_on = on
	_check_overload()
	refresh()

func get_condition(socket_id: StringName) -> StringName:
	var conditions: Dictionary = electrical.get_scenario_var(&"sockets", {})
	return conditions.get(socket_id, &"normal")

## Tensión fase-neutro disponible en la toma (0 si está sin alimentación).
func get_socket_voltage(socket_id: StringName) -> float:
	if q4.state != ElectricalBreaker.State.ON or get_condition(socket_id) == &"dead_breaker":
		return 0.0
	if socket_id == &"T-04" and not regleta_on:
		return 0.0
	if get_condition(socket_id) == &"high_voltage":
		return 251.0
	return float(electrical.get_scenario_var(&"v_l1", 220.0))

## Corriente de la carga conectada: I = P / V, con la tolerancia de la partida.
func get_load_current(socket_id: StringName) -> float:
	var voltage := get_socket_voltage(socket_id)
	var load_id: StringName = loads.get(socket_id, &"none")
	if voltage <= 0.0 or load_id == &"none":
		return 0.0
	var tolerances: Dictionary = electrical.get_scenario_var(&"load_tolerance", {})
	return ScenarioGenerator.LOAD_WATTS[load_id] * float(tolerances.get(load_id, 1.0)) / voltage

func get_total_current() -> float:
	var total := 0.0
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		total += get_load_current(socket_id)
	return total

func get_contact(socket_id: StringName, terminal: StringName) -> Area3D:
	return _contacts[socket_id][terminal]

func get_conductor(socket_id: StringName) -> Area3D:
	return _conductors[socket_id]

func get_reference_point() -> Area3D:
	return _reference_point

func refresh() -> void:
	for socket_id: StringName in ScenarioGenerator.SOCKET_IDS:
		_refresh_socket(socket_id)
	var reference_voltage := float(electrical.get_scenario_var(&"v_reference", 220.0))
	_reference_point.set_meta(&"active_voltage", reference_voltage)
	_reference_point.set_meta(&"expected_reading", reference_voltage)
	if _regleta_button != null:
		_regleta_button.set_caption("REGLETA " + ("ON" if regleta_on else "OFF"))
		_regleta_button.set_active(regleta_on)
	changed.emit()

func _refresh_socket(socket_id: StringName) -> void:
	var voltage := get_socket_voltage(socket_id)
	var condition := get_condition(socket_id)
	var contacts: Dictionary = _contacts[socket_id]
	var pe := contacts[&"PE"] as Area3D
	pe.set_meta(&"active_voltage", 0.0)
	pe.set_meta(&"pe_connected", condition != &"no_ground")
	if socket_id == &"T-3F":
		var keys: Dictionary[StringName, StringName] = {&"L1": &"v_l1", &"L2": &"v_l2", &"L3": &"v_l3"}
		for line: StringName in keys:
			var line_value := float(electrical.get_scenario_var(keys[line], 220.0)) if voltage > 0.0 else 0.0
			(contacts[line] as Area3D).set_meta(&"active_voltage", line_value)
		(contacts[&"N"] as Area3D).set_meta(&"active_voltage", 0.0)
	else:
		var reversed := condition == &"reversed_polarity"
		(contacts[&"F"] as Area3D).set_meta(&"active_voltage", 0.0 if reversed else voltage)
		(contacts[&"N"] as Area3D).set_meta(&"active_voltage", voltage if reversed else 0.0)
	var load_id: StringName = loads.get(socket_id, &"none")
	_conductors[socket_id].set_meta(&"active_current_a", get_load_current(socket_id))
	var device := get_device(socket_id)
	if device != null:
		device.set_powered(voltage > 0.0)

func _check_overload(silent: bool = false) -> void:
	if _resetting:
		return
	if q4.state == ElectricalBreaker.State.ON and get_total_current() > ScenarioGenerator.Q4_RATING_A:
		var total := get_total_current()
		q4.set_state(ElectricalBreaker.State.TRIP)
		if silent:
			return
		electrical.set_arc_origin(q4.global_position)
		electrical.trigger_hazard(
			"Sobrecarga en enchufes: %.1f A superan los %.0f A de Q4." % [total, ScenarioGenerator.Q4_RATING_A],
			"Desconecte una de las cargas y vuelva a rearmar Q4."
		)

func _on_q4_state_changed(_state: ElectricalBreaker.State) -> void:
	_check_overload()
	refresh()

func _on_q4_rearm_requested() -> void:
	q4.set_state(ElectricalBreaker.State.ON)

func _on_short_circuit(red: Area3D, _black: Area3D) -> void:
	if not is_ancestor_of(red):
		return
	if red != _reference_point:
		q4.set_state(ElectricalBreaker.State.TRIP)
	electrical.set_arc_origin(red.global_position)
	electrical.trigger_hazard(
		"CORTOCIRCUITO: borne 10 A conectado en paralelo a una toma energizada.",
		"Pase la punta roja al borne VΩmA antes de medir tensión y luego rearme Q4."
	)

func _build_wall() -> void:
	var wall := StaticBody3D.new()
	wall.name = "SocketWall"
	wall.position = Vector3(0.0, WALL_SIZE.y * 0.5, 0.0)
	wall.collision_layer = 1
	wall.collision_mask = 0
	_add_box(wall, Vector3.ZERO, WALL_SIZE, Color(0.62, 0.65, 0.67))
	var shape := BoxShape3D.new()
	shape.size = WALL_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	add_child(wall)
	_add_label(self, Vector3(0.0, 1.82, 0.04), "TOMAS DE PRUEBA · CIRCUITO Q4 (10 A)", 22)

func _build_q4() -> void:
	var lever := LEVER_SCENE.instantiate() as Node3D
	lever.set_script(BREAKER_SCRIPT)
	q4 = lever as ElectricalBreaker
	q4.name = "Q4"
	q4.position = Q4_POSITION
	q4.scale = Vector3.ONE * 0.5
	q4.collision_layer = 8
	q4.collision_mask = 0
	q4.initial_state = ElectricalBreaker.State.ON
	var state := Label3D.new()
	state.name = "Q4State"
	state.position = Q4_POSITION + Vector3(0.0, 0.2, 0.0)
	state.pixel_size = 0.0014
	state.font_size = 20
	add_child(state)
	q4.state_label = state
	add_child(q4)
	var handle := StandardMaterial3D.new()
	handle.albedo_color = Color(0.08, 0.09, 0.1)
	(q4.get_node("Visual") as MeshInstance3D).material_override = handle
	q4.state_changed.connect(_on_q4_state_changed)
	q4.rearm_requested.connect(_on_q4_rearm_requested)
	_add_label(self, Q4_POSITION + Vector3(0.0, -0.2, 0.0), "Q4 · ENCHUFES", 18)

func _build_socket(socket_id: StringName) -> void:
	var socket := Node3D.new()
	socket.name = String(socket_id)
	socket.position = POSITIONS[socket_id]
	add_child(socket)
	var three_phase := socket_id == &"T-3F"
	var terminals: Array[StringName] = [&"F", &"N", &"PE"]
	if three_phase:
		terminals = [&"L1", &"L2", &"L3", &"N", &"PE"]
	var spacing := 0.11
	var width := spacing * float(terminals.size()) + 0.08
	_add_box(socket, Vector3(0.0, 0.0, -0.015), Vector3(width, 0.16, 0.02), Color(0.93, 0.93, 0.9))
	_add_label(socket, Vector3(0.0, 0.14, 0.0), "%s · %s" % [socket_id, "380 V" if three_phase else "220 V"], 20)

	var contacts: Dictionary[StringName, Area3D] = {}
	for index: int in range(terminals.size()):
		var terminal := terminals[index]
		var offset := (float(index) - float(terminals.size() - 1) * 0.5) * spacing
		var groups: Array[StringName] = [&"voltage_source"]
		var color := Color(0.1, 0.08, 0.07)
		if terminal == &"N":
			groups = [&"voltage_source", &"ground_point"]
			color = Color(0.2, 0.5, 0.95)
		elif terminal == &"PE":
			groups = [&"ground_point"]
			color = Color(0.35, 0.75, 0.2)
		var contact := _add_area(socket, "%s_%s" % [socket_id, terminal], Vector3(offset, 0.0, 0.01), groups, 0.04, color)
		contact.set_meta(&"display_name", "%s · %s" % [socket_id, terminal])
		contact.set_meta(&"socket_id", socket_id)
		contact.set_meta(&"sanctioned_live", true)
		var net: StringName = &"protective_earth" if terminal == &"PE" else StringName("%s_%s" % [socket_id, terminal])
		contact.set_meta(&"electrical_net", net)
		if three_phase and terminal != &"N" and terminal != &"PE":
			# line_id y no phase_id: medir una toma no cuenta como verificación LOTO del tablero.
			contact.set_meta(&"line_id", terminal)
		_add_label(socket, Vector3(offset, -0.055, 0.02), String(terminal), 16, Color(0.05, 0.05, 0.05))
		contacts[terminal] = contact
	_contacts[socket_id] = contacts

	var conductor_x := width * 0.5 + 0.05
	var conductor := _add_area(socket, "%s_Conductor" % socket_id, Vector3(conductor_x, 0.0, 0.02), [&"current_carrying_conductor"], 0.045, Color(0.1, 0.1, 0.1))
	conductor.set_meta(&"phase_id", socket_id)
	conductor.set_meta(&"display_name", "Cable de carga %s" % socket_id)
	_add_label(socket, Vector3(conductor_x, -0.07, 0.02), "CABLE", 12)
	_conductors[socket_id] = conductor

	if socket_id == &"T-04":
		_regleta_button = _add_button(socket, "Regleta", Vector3(0.0, -0.27, 0.0))
		_regleta_button.activated.connect(func() -> void: set_regleta_on(not regleta_on))

func _build_reference_source() -> void:
	var source := Node3D.new()
	source.name = "LiveReference"
	source.position = REFERENCE_POSITION
	add_child(source)
	_add_box(source, Vector3(0.0, 0.0, -0.015), Vector3(0.3, 0.16, 0.02), Color(0.95, 0.75, 0.1))
	_add_label(source, Vector3(0.0, 0.14, 0.0), "PRUEBA VIVA 220V", 20)
	_reference_point = _add_area(source, "LiveReferencePoint", Vector3(-0.06, 0.0, 0.01), [&"voltage_source", &"meter_proving_point"], 0.04, Color(0.8, 0.1, 0.05))
	var back := _add_area(source, "LiveReferenceReturn", Vector3(0.06, 0.0, 0.01), [&"ground_point", &"meter_proving_return"], 0.04, Color(0.2, 0.5, 0.95))
	_reference_point.set_meta(&"display_name", "Prueba viva 220 V")
	_reference_point.set_meta(&"electrical_net", &"live_reference")
	_reference_point.set_meta(&"sanctioned_live", true)
	_reference_point.set_meta(&"return_point", back)
	back.set_meta(&"display_name", "Retorno prueba viva")
	back.set_meta(&"electrical_net", &"live_reference_return")
	back.set_meta(&"active_voltage", 0.0)
	var pilot := _add_box(source, Vector3(0.0, -0.11, 0.0), Vector3(0.035, 0.035, 0.02), Color(1.0, 0.15, 0.05))
	(pilot.material_override as StandardMaterial3D).emission_enabled = true
	(pilot.material_override as StandardMaterial3D).emission = Color(0.8, 0.08, 0.02)

func _add_area(parent: Node3D, node_name: String, at: Vector3, groups: Array[StringName], radius: float, color: Color) -> Area3D:
	var area := Area3D.new()
	area.name = node_name
	area.position = at
	area.collision_layer = 32
	area.collision_mask = 0
	for group_name: StringName in groups:
		area.add_to_group(group_name)
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.6
	sphere.height = radius * 1.2
	var visual := MeshInstance3D.new()
	visual.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	visual.material_override = material
	area.add_child(visual)
	var shape := SphereShape3D.new()
	shape.radius = radius
	var collision := CollisionShape3D.new()
	collision.shape = shape
	area.add_child(collision)
	parent.add_child(area)
	return area

func _add_box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	visual.material_override = material
	parent.add_child(visual)
	return visual

func _add_button(parent: Node3D, node_name: String, at: Vector3) -> VRButton:
	var button := BUTTON_SCENE.instantiate() as VRButton
	button.name = node_name
	button.position = at
	button.scale = Vector3.ONE * 0.38
	parent.add_child(button)
	# El botón va reducido; el texto se compensa para que siga legible.
	(button.get_node("Caption") as Label3D).pixel_size = 0.0028
	return button

func _add_label(parent: Node3D, at: Vector3, text: String, size: int, color: Color = Color.WHITE) -> void:
	var label := Label3D.new()
	label.position = at
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0014
	label.modulate = color
	label.outline_size = 4 if color == Color.WHITE else 0
	parent.add_child(label)
