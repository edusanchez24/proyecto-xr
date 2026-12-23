class_name WorkshopLayout
extends Node3D
## Distribución 1:1 de la estación. Medidas en metros; "h" es altura sobre el piso.
## Los nodos funcionales conservan nombre y padre: aquí solo se colocan y dimensionan.
## Debe ser el último hijo de la estación, para ejecutarse cuando los demás ya crearon los suyos.

const FLOOR_Y: float = -1.1
## Gabinete principal: ancho, alto, y altura de su borde inferior.
const CABINET_WIDTH: float = 1.6
const CABINET_HEIGHT: float = 1.6
const CABINET_BOTTOM: float = 0.55
const BACK_Z: float = -0.12
const DOOR_Z: float = 0.17
const DOOR_OPEN_DEGREES: float = 108.0

## nombre del nodo -> [x, h, z, escala]
const BREAKERS: Dictionary[StringName, Array] = {
	&"MCCB": [-0.62, 1.82, 0.0, 0.34],
	&"Q1": [-0.38, 1.84, 0.0, 0.26],
	&"Q2": [-0.19, 1.84, 0.0, 0.26],
	&"Q3": [0.0, 1.84, 0.0, 0.26]
}
## Puntos de medición: [x, h, z, texto]
const TEST_POINTS: Dictionary[StringName, Array] = {
	&"FuseF1Input": [-0.66, 1.56, 0.02, "F1 IN"],
	&"FuseF1Output": [-0.66, 1.42, 0.02, "F1 OUT"],
	&"ContactorCoilA1": [0.02, 1.54, 0.02, "A1"],
	&"ContactorCoilA2": [0.02, 1.40, 0.02, "A2"],
	&"FreewheelDiodeAnode": [0.16, 1.54, 0.02, "D1 +"],
	&"FreewheelDiodeCathode": [0.16, 1.40, 0.02, "D1 -"],
	&"Control24VTestPoint": [-0.66, 1.08, 0.02, "+24V"],
	&"Control0VTestPoint": [-0.53, 1.08, 0.02, "0V"],
	&"VoltageSource": [-0.34, 1.08, 0.02, "L1"],
	&"PhaseL2TestPoint": [-0.21, 1.08, 0.02, "L2"],
	&"PhaseL3TestPoint": [-0.08, 1.08, 0.02, "L3"],
	&"MeterProofTestPoint": [0.14, 1.08, 0.02, "24V AC"],
	&"MeterProofReturnPoint": [0.28, 1.08, 0.02, "RET"],
	&"GroundPoint": [-0.45, 0.80, 0.02, "N"],
	&"NeutralTestPoint": [-0.31, 0.80, 0.02, "N"],
	&"EarthTestPoint": [-0.08, 0.80, 0.02, "PE"],
	&"MotorU1": [1.78, 0.62, 0.34, "U1"],
	&"MotorV1": [1.89, 0.62, 0.34, "V1"],
	&"MotorW1": [2.0, 0.62, 0.34, "W1"],
	&"MotorU2": [1.78, 0.47, 0.34, "U2"],
	&"MotorV2": [1.89, 0.47, 0.34, "V2"],
	&"MotorW2": [2.0, 0.47, 0.34, "W2"]
}
## Interfaz montada en la cara exterior de la puerta: [x desde la bisagra, h, escala]
const DOOR_MOUNTED: Dictionary[StringName, Array] = {
	&"EmergencyStop": [1.38, 1.52, 0.3],
	&"EmergencyRelease": [1.38, 1.36, 0.3],
	&"EmergencyStateLabel": [1.36, 1.64, 1.0],
	&"IndustrialPanelComponents/Control_local_start": [1.12, 1.52, 0.3],
	&"IndustrialPanelComponents/Control_local_stop": [1.12, 1.36, 0.3],
	&"AvailabilityPilot": [1.12, 1.68, 0.4],
	&"PilotLabel": [1.12, 1.76, 1.0]
}
const TABLE_CENTER: Vector3 = Vector3(2.62, 0.82, 1.7)
const TABLE_SIZE: Vector3 = Vector3(1.6, 0.05, 0.66)
## Centro del compartimento de control ya escalado.
const BAY_CENTER: Vector3 = Vector3(1.36, 1.45, -0.02)
const BAY_SCALE: float = 0.5
const BAY_SOURCE: Vector3 = Vector3(2.33, 0.0, 0.04)
const SOCKET_WALL_X: float = -1.92
const MOTOR_POSITION: Vector3 = Vector3(1.35, 0.42, 0.12)

var built: bool = false
var _door: ElectricalCabinetDoor
var _mounted: Array[Node3D] = []
var _mounted_offsets: Array[Transform3D] = []

@onready var station: Node3D = get_parent() as Node3D

func _ready() -> void:
	_build.call_deferred()

## Convierte coordenadas de sala (altura sobre el piso) a coordenadas de la estación.
static func at(x: float, height: float, z: float) -> Vector3:
	return Vector3(x, height + FLOOR_Y, z)

func _physics_process(_delta: float) -> void:
	_follow_door()

func _build() -> void:
	_door = station.get_node("CabinetDoor") as ElectricalCabinetDoor
	_build_cabinet()
	_build_door()
	_place_breakers()
	_place_test_points()
	_place_cabinet_devices()
	_place_control_bay()
	_place_door_interface()
	_place_motor()
	_place_table_and_tools()
	_place_tablet()
	_apply_finishes()
	var bench := station.get_node("SocketBench") as SocketBench
	bench.position = at(SOCKET_WALL_X, 0.0, BACK_Z + 0.04)
	bench.reset_to_scenario()
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	electrical.set_arc_origin((station.get_node("MCCB") as Node3D).global_position + Vector3(0.0, 0.1, 0.1))
	built = true
	_follow_door()

func _build_cabinet() -> void:
	var middle := CABINET_BOTTOM + CABINET_HEIGHT * 0.5
	var half := CABINET_WIDTH * 0.5
	var shell := Color(0.55, 0.58, 0.6)
	_solid("CabinetBack", at(0.0, middle, BACK_Z), Vector3(CABINET_WIDTH, CABINET_HEIGHT, 0.04), shell)
	for side: float in [-1.0, 1.0]:
		_solid("CabinetSide", at(side * (half + 0.015), middle, 0.02), Vector3(0.03, CABINET_HEIGHT, 0.28), shell)
	_solid("CabinetTop", at(0.0, CABINET_BOTTOM + CABINET_HEIGHT + 0.015, 0.02), Vector3(CABINET_WIDTH + 0.06, 0.03, 0.28), shell)
	_solid("CabinetBottom", at(0.0, CABINET_BOTTOM - 0.015, 0.02), Vector3(CABINET_WIDTH + 0.06, 0.03, 0.28), shell)
	_box(self, at(0.0, middle, BACK_Z + 0.025), Vector3(1.5, 1.5, 0.008), Color(0.72, 0.74, 0.75), 0.6)
	for rail_h: float in [1.84, 1.46, 0.80]:
		_box(self, at(-0.22, rail_h, BACK_Z + 0.045), Vector3(1.05, 0.035, 0.015), Color(0.8, 0.81, 0.82), 0.8)
	# Canaletas: separan fuerza (izquierda) de control.
	var duct := Color(0.45, 0.48, 0.5)
	for duct_h: float in [2.08, 1.66, 1.24, 0.66]:
		_box(self, at(-0.22, duct_h, BACK_Z + 0.05), Vector3(1.08, 0.055, 0.03), duct)
	_box(self, at(-0.75, 1.35, BACK_Z + 0.05), Vector3(0.05, 1.45, 0.03), duct)
	_box(self, at(0.3, 1.35, BACK_Z + 0.05), Vector3(0.05, 1.45, 0.03), duct)
	var wire_colors: Array[Color] = [Color(0.04, 0.04, 0.04), Color(0.35, 0.18, 0.08), Color(0.45, 0.46, 0.48)]
	for index: int in range(3):
		var x := -0.34 + 0.13 * float(index)
		_box(self, at(x, 1.19, BACK_Z + 0.04), Vector3(0.012, 0.13, 0.012), wire_colors[index])
	_box(self, at(-0.38, 0.80, BACK_Z + 0.06), Vector3(0.26, 0.03, 0.012), Color(0.15, 0.4, 0.85))
	_box(self, at(-0.08, 0.80, BACK_Z + 0.06), Vector3(0.18, 0.03, 0.012), Color(0.35, 0.75, 0.15))
	_text(self, at(-0.21, 0.95, 0.0), "X1 · POTENCIA", 16)
	_text(self, at(-0.6, 0.95, 0.0), "X2 · 24 V", 16)
	_text(self, at(-0.22, 0.71, 0.0), "BARRAS N / PE", 16)

func _build_door() -> void:
	_door.position = at(-CABINET_WIDTH * 0.5, 0.0, DOOR_Z)
	_door.open_angle_degrees = DOOR_OPEN_DEGREES
	var center := Vector3(CABINET_WIDTH * 0.5, CABINET_BOTTOM + CABINET_HEIGHT * 0.5, 0.0)
	var size := Vector3(CABINET_WIDTH, CABINET_HEIGHT, 0.03)
	var panel := _door.get_node("DoorPanel") as MeshInstance3D
	panel.position = center
	var mesh := BoxMesh.new()
	mesh.size = size
	panel.mesh = mesh
	var collision := _door.get_node("DoorCollision") as CollisionShape3D
	collision.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	_box(_door, Vector3(1.5, 1.2, 0.03), Vector3(0.03, 0.14, 0.03), Color(0.12, 0.12, 0.13), 0.5)
	for hinge_h: float in [0.75, 1.95]:
		_box(_door, Vector3(0.0, hinge_h, 0.02), Vector3(0.03, 0.14, 0.03), Color(0.3, 0.31, 0.33), 0.8)
	_box(_door, Vector3(0.55, 1.72, 0.017), Vector3(0.42, 0.2, 0.004), Color(1.0, 0.8, 0.05))
	_text(_door, Vector3(0.55, 1.72, 0.022), "PELIGRO\nRIESGO ELÉCTRICO\n380 V", 28, Color(0.05, 0.05, 0.05))
	_text(_door, Vector3(0.8, 2.06, 0.022), "TABLERO TG-01 · FUERZA Y CONTROL", 24, Color(0.05, 0.05, 0.05))
	# Portaplanos interior con esquema unifilar simplificado.
	_box(_door, Vector3(0.55, 1.15, -0.022), Vector3(0.5, 0.4, 0.006), Color(0.93, 0.93, 0.9))
	var drawing := _text(_door, Vector3(0.55, 1.15, -0.027), "UNIFILAR\nRED 380 V\n│\nMCCB ─ RCD\n├ Q1 ─ 24 V DC\n├ Q2 ─ VFD\n└ Q3 ─ MOTOR M1", 18, Color(0.05, 0.05, 0.05))
	drawing.rotation.y = PI

func _place_breakers() -> void:
	for node_name: StringName in BREAKERS:
		var data: Array = BREAKERS[node_name]
		var breaker := station.get_node(String(node_name)) as ElectricalBreaker
		var basis := Basis.from_scale(Vector3.ONE * float(data[3]))
		breaker.set_rest_transform(Transform3D(basis, at(data[0], data[1], data[2])))
		var x := float(data[0])
		_place_label("%sLabel" % node_name, at(x, data[1] + 0.21, 0.02), 18, String(node_name))
		_place_label("%sState" % node_name, at(x, data[1] - 0.05, 0.05), 18)
	var mccb := station.get_node("MCCB") as Node3D
	var receiver := station.get_node("LOTOReceiver") as Area3D
	receiver.position = mccb.position + Vector3(0.0, 0.05, 0.03)
	_scale_children(receiver, 0.36)

func _place_test_points() -> void:
	for node_name: StringName in TEST_POINTS:
		var data: Array = TEST_POINTS[node_name]
		var point := station.get_node(String(node_name)) as Area3D
		point.position = at(data[0], data[1], data[2])
		var factor := 0.42
		point.scale = Vector3.ONE * factor
		var has_label := false
		for child: Node in point.get_children():
			var label := child as Label3D
			if label != null:
				has_label = true
				label.text = data[3]
				label.position = Vector3(0.0, 0.13, 0.02)
				label.font_size = 18
				label.pixel_size = 0.0011 / factor
		if not has_label:
			# Los puntos que venían de la escena no traen etiqueta propia.
			_text(point, Vector3(0.0, 0.13, 0.02), data[3], 18).pixel_size = 0.0011 / factor
	# La fase L1 y la tierra venían de la escena con malla grande.
	for legacy: String in ["VoltageSource", "GroundPoint", "NeutralTestPoint", "EarthTestPoint"]:
		for child: Node in station.get_node(legacy).get_children():
			if child is MeshInstance3D:
				var sphere := SphereMesh.new()
				sphere.radius = 0.07
				sphere.height = 0.14
				(child as MeshInstance3D).mesh = sphere
			elif child is CollisionShape3D:
				var shape := SphereShape3D.new()
				shape.radius = 0.1
				(child as CollisionShape3D).shape = shape
				(child as CollisionShape3D).position = Vector3.ZERO
			if child is Node3D and not child is Label3D:
				(child as Node3D).position = Vector3.ZERO

func _place_cabinet_devices() -> void:
	var vfd_panel := station.get_node("VFDPanel") as Node3D
	vfd_panel.position = at(0.55, 1.62, -0.05)
	vfd_panel.scale = Vector3.ONE * 0.4
	_text(self, at(0.55, 2.09, 0.02), "VFD · VARIADOR", 18)
	var contactor := station.get_node("Contactor") as Node3D
	contactor.position = at(-0.16, 1.45, -0.04)
	contactor.scale = Vector3.ONE * 0.45
	_place_label("ContactorLabel", at(-0.16, 1.58, 0.05), 14)
	var supply := station.get_node("PowerSupply24V") as Node3D
	supply.position = at(-0.45, 1.46, -0.05)
	var led := station.get_node("PowerSupplyDCOK") as Node3D
	led.position = supply.position + Vector3(0.05, 0.06, 0.08)
	_text(self, at(-0.45, 1.61, 0.04), "PS1 · 24 V DC", 14)
	var panel := station.get_node("IndustrialPanelComponents")
	for hidden_name: String in [
		"X1PowerTerminalLabel", "X2ControlTerminalLabel", "PowerSupply24VLabel",
		"X1_Marker_1", "X1_Marker_2", "X1_Marker_3", "X1_Terminal_1", "X1_Terminal_2", "X1_Terminal_3",
		"EthernetSwitchLabel", "MotorEncoderLabel"
	]:
		var node := panel.get_node_or_null(hidden_name) as Node3D
		if node != null:
			node.visible = false

## El compartimento de control se mueve como un bloque; PLC y Ethernet lo acompañan.
func _place_control_bay() -> void:
	var panel := station.get_node("IndustrialPanelComponents") as Node3D
	var offset := at(BAY_CENTER.x, BAY_CENTER.y, BAY_CENTER.z) - BAY_SOURCE * BAY_SCALE
	var bay := Transform3D(Basis.from_scale(Vector3.ONE * BAY_SCALE), offset)
	# Con sync_to_physics la puerta se quedaría en su sitio original al mover el bloque.
	var bay_door := panel.get_node("ControlBayDoor") as ElectricalCabinetDoor
	var bay_door_rest := bay_door.transform
	bay_door.sync_to_physics = false
	panel.transform = bay
	bay_door.transform = bay_door_rest
	# Las bisagras venían de 2,08 m cada una y sobresalían del gabinete.
	for child: Node in bay_door.get_children():
		var hinge := child as MeshInstance3D
		if hinge != null and hinge.mesh is CylinderMesh:
			(hinge.mesh as CylinderMesh).height = 0.24
	# Marcha y parada viven en la puerta principal: sus módulos interiores sobran.
	for action: String in ["local_start", "local_stop"]:
		for prefix: String in ["Module_", "ID_", "Status_"]:
			var leftover := panel.get_node_or_null(prefix + action) as Node3D
			if leftover != null:
				leftover.visible = false
				for shape: Node in leftover.find_children("*", "CollisionShape3D", true, false):
					(shape as CollisionShape3D).disabled = true
	for node_name: String in [
		"PLC_AO_0_10V", "PLC_DI_Enable", "EthernetSwitchHousing",
		"EthernetPort_1", "EthernetPort_2", "EthernetPort_3", "EthernetPort_4"
	]:
		var node := station.get_node(node_name) as Node3D
		node.transform = bay * node.transform
	_solid("BayShellBack", at(BAY_CENTER.x, BAY_CENTER.y, BACK_Z), Vector3(0.91, 1.16, 0.04), Color(0.55, 0.58, 0.6))

func _place_door_interface() -> void:
	for path: StringName in DOOR_MOUNTED:
		var data: Array = DOOR_MOUNTED[path]
		var node := station.get_node(String(path)) as Node3D
		var scaled := Basis.from_scale(Vector3.ONE * float(data[2]))
		_mounted.append(node)
		# Local a la puerta: la cara exterior está en z = +0.015.
		_mounted_offsets.append(Transform3D(scaled, Vector3(data[0], data[1], 0.033)))
		if node is Label3D:
			(node as Label3D).font_size = 16
			(node as Label3D).pixel_size = 0.00085
	var status := station.get_node("Status") as Label3D
	status.position = at(0.0, 2.45, 0.0)
	status.pixel_size = 0.0016
	var door_state := station.get_node("DoorState") as Label3D
	door_state.position = at(0.0, 2.24, 0.1)
	door_state.pixel_size = 0.0012

func _follow_door() -> void:
	if not built:
		return
	var base := station.global_transform.affine_inverse() * _door.global_transform
	for index: int in range(_mounted.size()):
		var target := base * _mounted_offsets[index]
		# Con el panel escalado, el padre no es la estación: se fija en global.
		_mounted[index].global_transform = station.global_transform * target

func _place_motor() -> void:
	var motor := station.get_node("Motor") as Node3D
	motor.position = at(MOTOR_POSITION.x, MOTOR_POSITION.y, MOTOR_POSITION.z)
	motor.scale = Vector3.ONE * 0.62
	_solid("MotorBase", at(MOTOR_POSITION.x, 0.1, 0.12), Vector3(0.55, 0.2, 0.45), Color(0.3, 0.32, 0.34))
	_solid("MotorTerminalBox", at(1.89, 0.545, 0.25), Vector3(0.36, 0.28, 0.14), Color(0.25, 0.28, 0.32))
	_text(self, at(1.89, 0.73, 0.33), "BORNERA MOTOR", 14)
	_box(self, at(0.95, 0.5, 0.05), Vector3(0.3, 0.05, 0.05), Color(0.6, 0.62, 0.64), 0.7)
	_box(self, at(0.83, 0.62, 0.05), Vector3(0.05, 0.26, 0.05), Color(0.6, 0.62, 0.64), 0.7)
	_place_label("MotorLabel", at(MOTOR_POSITION.x, 0.83, 0.3), 14)
	var conductor := station.get_node("MotorPhaseL1Conductor") as Node3D
	conductor.position = at(1.0, 0.74, 0.22)
	_text(self, at(1.0, 0.8, 0.24), "L1 MOTOR · PINZA", 12)
	var mount := station.get_node("EncoderMount") as Node3D
	mount.position = at(1.68, 0.24, 0.1)
	(station.get_node("InductiveSensor") as Node3D).position = at(1.63, 0.3, 0.14)
	(station.get_node("EncoderSignalLED") as Node3D).position = at(1.68, 0.34, 0.19)

func _place_table_and_tools() -> void:
	var table := station.get_node("WorkshopTable") as Node3D
	table.position = at(TABLE_CENTER.x, TABLE_CENTER.y, TABLE_CENTER.z)
	table.rotation.y = -PI * 0.5
	var mesh := BoxMesh.new()
	mesh.size = TABLE_SIZE
	var shape := BoxShape3D.new()
	shape.size = TABLE_SIZE
	for child: Node in table.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).mesh = mesh
		elif child is CollisionShape3D:
			(child as CollisionShape3D).shape = shape
	for leg_x: float in [-0.75, 0.75]:
		for leg_z: float in [-0.28, 0.28]:
			_box(table, Vector3(leg_x, -TABLE_CENTER.y * 0.5, leg_z), Vector3(0.05, TABLE_CENTER.y, 0.05), Color(0.2, 0.21, 0.23), 0.5)
	var top := TABLE_CENTER.y + TABLE_SIZE.y * 0.5
	_place_tool("Multimeter", at(TABLE_CENTER.x, top + 0.05, 1.3), 0.34)
	_place_tool("ClampMeter", at(TABLE_CENTER.x, top + 0.06, 1.72), 0.7)
	_place_tool("LOTOLock", at(TABLE_CENTER.x, top + 0.05, 2.12), 0.45)

## Deja la herramienta acostada sobre la mesa y la registra como su posición de retorno.
func _place_tool(node_name: String, target: Vector3, factor: float) -> void:
	var tool_node := station.get_node(node_name) as VRGrabbable
	if node_name == "ClampMeter":
		# Las mordazas animan su propia posición: se escala la pinza por malla.
		(tool_node as ClampMeter).visual_scale = factor
	_scale_children(tool_node, factor)
	if node_name == "Multimeter":
		(tool_node as Multimeter).probe_rest_scale = factor
		(tool_node as Multimeter).clear_desktop_probe_targets()
	var basis := Basis.from_euler(Vector3(-PI * 0.5, -PI * 0.5, 0.0), EULER_ORDER_YXZ)
	tool_node.set_spawn(station.global_transform * Transform3D(basis, target))

func _place_tablet() -> void:
	var tablet := station.get_node("WorkshopTablet") as Node3D
	tablet.transform = Transform3D(
		Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * 0.45),
		at(2.96, 1.72, 1.7)
	)
	# El panel debe cubrir también las filas de botones inferiores.
	var panel := tablet.get_node("TabletPanel") as Node3D
	panel.position = Vector3(0.0, -0.48, 0.0)
	var size := Vector3(2.55, 2.44, 0.08)
	var mesh := BoxMesh.new()
	mesh.size = size
	(panel.get_node("Visual") as MeshInstance3D).mesh = mesh
	var shape := BoxShape3D.new()
	shape.size = size
	for child: Node in panel.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).shape = shape

## Colores industriales y textos legibles en los mandos de la puerta.
func _apply_finishes() -> void:
	_paint(_door.get_node("DoorPanel"), Color(0.62, 0.65, 0.68), 0.25)
	_paint(station.get_node("IndustrialPanelComponents/ControlBayDoor/DoorPanel"), Color(0.62, 0.65, 0.68), 0.25)
	for node_name: StringName in BREAKERS:
		var handle := Color(0.85, 0.08, 0.05) if node_name == &"MCCB" else Color(0.08, 0.09, 0.1)
		_paint(station.get_node("%s/Visual" % node_name), handle, 0.1)
	_face_button("EmergencyStop", "PULSAR", Color(1.0, 0.8, 0.05), Color(1.0, 0.8, 0.05))
	_face_button("EmergencyRelease", "GIRAR", Color(0.35, 0.37, 0.4), Color(0.55, 0.4, 0.1))
	_face_button("IndustrialPanelComponents/Control_local_start", "MARCHA", Color(0.08, 0.55, 0.18), Color(0.12, 0.8, 0.3))
	_face_button("IndustrialPanelComponents/Control_local_stop", "PARADA", Color(0.72, 0.08, 0.06), Color(0.9, 0.15, 0.1))

func _face_button(path: String, caption: String, idle: Color, pressed: Color) -> void:
	var button := station.get_node(path) as VRButton
	button.inactive_color = idle
	button.active_color = pressed
	button.set_caption(caption)
	button.set_active(button.active)
	(button.get_node("Caption") as Label3D).pixel_size = 0.0032

func _paint(node: Node, color: Color, metallic: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.55
	(node as MeshInstance3D).material_override = material

func _scale_children(node: Node3D, factor: float) -> void:
	for child: Node in node.get_children():
		var spatial := child as Node3D
		if spatial != null:
			spatial.position *= factor
			spatial.scale *= factor

func _place_label(node_name: String, target: Vector3, size: int, text: String = "") -> void:
	var label := station.get_node(node_name) as Label3D
	label.position = target
	label.font_size = size
	label.pixel_size = 0.0011
	if not text.is_empty():
		label.text = text

func _solid(node_name: String, target: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = target
	body.collision_layer = 1
	body.collision_mask = 0
	_box(body, Vector3.ZERO, size, color, 0.35)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body, true)

func _box(parent: Node3D, target: Vector3, size: Vector3, color: Color, metallic: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = target
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.55
	visual.material_override = material
	parent.add_child(visual)

func _text(parent: Node3D, target: Vector3, text: String, size: int, color: Color = Color.WHITE) -> Label3D:
	var label := Label3D.new()
	label.position = target
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0011
	label.modulate = color
	label.outline_size = 5 if color == Color.WHITE else 0
	parent.add_child(label)
	return label
