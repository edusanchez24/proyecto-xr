class_name WorkshopRoom
extends Node3D
## Sala de 6 x 5 x 3 m: muros, demarcación, luces con interruptor, pizarra y zona de práctica.

const GRABBABLE_SCENE: PackedScene = preload("res://features/vr/interaction/vr_grabbable.tscn")
const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")

const HALF_WIDTH: float = 3.05
const BACK_Z: float = -0.17
const FRONT_Z: float = 4.85
const HEIGHT: float = 3.0
## Borde de la zona segura: a 1 m de la puerta cerrada del tablero.
const SAFE_LINE_Z: float = 1.19

var lights_on: bool = true
var light_switch: VRButton
var _lamps: Array[OmniLight3D] = []
var _lamp_material: StandardMaterial3D

func _ready() -> void:
	_build_shell()
	_build_floor_markings()
	_build_lights()
	_build_board()
	_build_practice_area()

func set_lights(on: bool) -> void:
	lights_on = on
	for lamp: OmniLight3D in _lamps:
		lamp.visible = on
	_lamp_material.emission_enabled = on
	light_switch.set_active(on)

func _build_shell() -> void:
	var depth := FRONT_Z - BACK_Z
	var middle_z := (FRONT_Z + BACK_Z) * 0.5
	var wall := Color(0.82, 0.83, 0.8)
	var plinth := Color(0.38, 0.4, 0.42)
	_wall("BackWall", Vector3(0.0, HEIGHT * 0.5, BACK_Z - 0.05), Vector3(HALF_WIDTH * 2.0 + 0.2, HEIGHT, 0.1), wall)
	_wall("FrontWall", Vector3(0.0, HEIGHT * 0.5, FRONT_Z + 0.05), Vector3(HALF_WIDTH * 2.0 + 0.2, HEIGHT, 0.1), wall)
	for side: float in [-1.0, 1.0]:
		_wall("SideWall", Vector3(side * (HALF_WIDTH + 0.05), HEIGHT * 0.5, middle_z), Vector3(0.1, HEIGHT, depth), wall)
		_box(Vector3(side * (HALF_WIDTH - 0.005), 0.45, middle_z), Vector3(0.01, 0.9, depth), plinth)
		for window: int in range(2):
			var pane := _box(Vector3(side * (HALF_WIDTH - 0.01), 2.45, 1.0 + 2.0 * float(window)), Vector3(0.01, 0.5, 1.3), Color(0.65, 0.82, 0.95))
			var material := pane.material_override as StandardMaterial3D
			material.emission_enabled = true
			material.emission = Color(0.35, 0.5, 0.65)
	var ceiling := _box(Vector3(0.0, HEIGHT + 0.03, middle_z), Vector3(HALF_WIDTH * 2.0, 0.06, depth), Color(0.9, 0.9, 0.9))
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(Vector3(0.0, 0.002, middle_z), Vector3(HALF_WIDTH * 2.0, 0.004, depth), Color(0.42, 0.45, 0.47))

func _build_floor_markings() -> void:
	var yellow := Color(1.0, 0.78, 0.05)
	var black := Color(0.04, 0.04, 0.04)
	for index: int in range(18):
		var color := yellow if index % 2 == 0 else black
		_box(Vector3(-0.85 + 0.1 * float(index), 0.006, SAFE_LINE_Z), Vector3(0.1, 0.004, 0.09), color)
	for side: float in [-0.92, 0.92]:
		for index: int in range(10):
			var color := yellow if index % 2 == 0 else black
			_box(Vector3(side, 0.006, 0.19 + 0.1 * float(index)), Vector3(0.05, 0.004, 0.1), color)
	var label := _label(Vector3(0.0, 0.012, SAFE_LINE_Z + 0.14), "ZONA DE TRABAJO SEGURO · 1 m", 40, Color(0.1, 0.1, 0.1))
	label.rotation.x = -PI * 0.5

func _build_lights() -> void:
	_lamp_material = StandardMaterial3D.new()
	_lamp_material.albedo_color = Color(0.95, 0.96, 0.98)
	_lamp_material.emission_enabled = true
	_lamp_material.emission = Color(0.9, 0.93, 1.0)
	for z: float in [0.9, 2.6, 4.0]:
		var fixture := _box(Vector3(0.0, HEIGHT - 0.03, z), Vector3(2.4, 0.04, 0.18), Color.WHITE)
		fixture.material_override = _lamp_material
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, HEIGHT - 0.35, z)
		lamp.omni_range = 4.2
		lamp.light_energy = 0.55
		lamp.shadow_enabled = false
		add_child(lamp)
		_lamps.append(lamp)
	light_switch = BUTTON_SCENE.instantiate() as VRButton
	light_switch.name = "LightSwitch"
	light_switch.caption = "LUCES"
	light_switch.position = Vector3(HALF_WIDTH - 0.03, 1.2, 3.1)
	light_switch.rotation.y = -PI * 0.5
	light_switch.scale = Vector3.ONE * 0.4
	add_child(light_switch)
	(light_switch.get_node("Caption") as Label3D).pixel_size = 0.0028
	light_switch.set_active(true)
	light_switch.activated.connect(func() -> void: set_lights(not lights_on))

func _build_board() -> void:
	var board := Node3D.new()
	board.name = "InfoBoard"
	board.position = Vector3(-HALF_WIDTH + 0.02, 1.55, 2.2)
	board.rotation.y = PI * 0.5
	add_child(board)
	var frame := _box(Vector3.ZERO, Vector3(2.1, 1.25, 0.02), Color(0.25, 0.27, 0.3), board)
	frame.name = "Frame"
	_box(Vector3(0.0, 0.0, 0.012), Vector3(2.0, 1.15, 0.006), Color(0.96, 0.97, 0.95), board)
	_label(Vector3(0.0, 0.47, 0.02), "SALA DE APRENDIZAJE ELÉCTRICO · INACAP RENCA", 34, Color(0.05, 0.2, 0.45), board)
	_label(Vector3(-0.48, 0.12, 0.02), "OBJETIVO\nDiagnosticar y aislar fallas\nsin exponerse a tensión.\n\nVALORES NOMINALES\n220 V F-N · 380 V F-F\n24 V DC mando", 26, Color(0.05, 0.05, 0.05), board)
	_label(Vector3(0.48, 0.12, 0.02), "LIVE - DEAD - LIVE\n1. Probar en fuente viva\n2. Medir el circuito aislado\n3. Volver a probar\n\nLOTO: cortar, verificar,\nbloquear y etiquetar", 26, Color(0.05, 0.05, 0.05), board)
	var legend: Array = [["L1 negro", Color(0.05, 0.05, 0.05)], ["L2 café", Color(0.4, 0.22, 0.1)], ["L3 gris", Color(0.45, 0.46, 0.48)], ["N azul", Color(0.1, 0.35, 0.85)], ["PE verde/amarillo", Color(0.2, 0.55, 0.1)]]
	for index: int in range(legend.size()):
		_label(Vector3(-0.78 + 0.39 * float(index), -0.3, 0.02), legend[index][0], 24, legend[index][1], board)
	_label(Vector3(0.0, -0.46, 0.02), "WASD mover · C agacharse · F medir · E dial · B borne · T referencia · R reubicar · N nueva partida", 22, Color(0.05, 0.05, 0.05), board)

## Bloques aislantes para practicar agarre, soltado y lanzamiento sin riesgo.
func _build_practice_area() -> void:
	_box(Vector3(-2.35, 0.008, 4.0), Vector3(1.1, 0.006, 1.1), Color(0.2, 0.45, 0.3))
	_label(Vector3(-2.35, 0.02, 3.35), "ZONA DE PRÁCTICA", 40, Color(0.05, 0.05, 0.05)).rotation.x = -PI * 0.5
	var colors: Array[Color] = [Color(0.95, 0.45, 0.05), Color(0.1, 0.5, 0.85), Color(0.9, 0.8, 0.1)]
	for index: int in range(3):
		var block := GRABBABLE_SCENE.instantiate() as VRGrabbable
		block.name = "PracticeBlock%d" % (index + 1)
		block.display_name = "Bloque de práctica"
		block.color = colors[index]
		block.position = Vector3(-2.65 + 0.3 * float(index), 0.2, 4.0)
		add_child(block)

func _wall(node_name: String, target: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = target
	body.collision_layer = 1
	body.collision_mask = 0
	var visual := _box(Vector3.ZERO, size, color, body)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body, true)

func _box(target: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = target
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	visual.material_override = material
	var owner_node: Node3D = self if parent == null else parent
	owner_node.add_child(visual)
	return visual

func _label(target: Vector3, text: String, size: int, color: Color, parent: Node3D = null) -> Label3D:
	var label := Label3D.new()
	label.position = target
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0012
	label.modulate = color
	label.outline_size = 0
	var owner_node: Node3D = self if parent == null else parent
	owner_node.add_child(label)
	return label
