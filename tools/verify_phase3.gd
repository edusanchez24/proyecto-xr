extends SceneTree
## Fase 3: la sala no tiene piezas atravesadas, todo se puede apuntar y las herramientas quedan en la mesa.
var failures: Array[String] = []
var station: Node3D
var player: DesktopFPSController

func _init() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func frames(count: int = 3) -> void:
	for index: int in range(count):
		await physics_frame

## Posición en coordenadas de sala (y = altura sobre el piso).
func room(node: Node3D) -> Vector3:
	return node.global_position

func aim_from(eye: Vector3, target: Node3D) -> Node:
	var camera := player.get_node("Camera3D") as Camera3D
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(eye.x, 0.0, eye.z)
	camera.position.y = eye.y
	# Las palancas giran sobre su eje: se apunta a la parte que se ve.
	var point := target.global_position
	if target is ElectricalBreaker:
		point = (target.get_node("CollisionShape") as Node3D).global_position
	var direction := point - camera.global_position
	player.rotation.y = atan2(-direction.x, -direction.z)
	camera.rotation.x = atan2(direction.y, Vector2(direction.x, direction.z).length())
	var ray := camera.get_node("RayCast3D") as RayCast3D
	var cast := camera.get_node("ShapeCast3D") as ShapeCast3D
	ray.force_raycast_update()
	cast.force_shapecast_update()
	return player._get_aim_target()

func check_reachable(paths: Array, eye_z: float, context: String) -> void:
	for path: String in paths:
		var target := station.get_node(path) as Node3D
		var eye := Vector3(target.global_position.x, clampf(target.global_position.y, 0.95, 1.65), eye_z)
		var hit := aim_from(eye, target)
		check(hit == target, "%s: %s must be aimable, got %s" % [context, path, hit.name if hit != null else "nothing"])

func run_checks() -> void:
	var scene := load("res://examples/electrical_training/electrical_training.tscn").instantiate() as Node
	root.add_child(scene)
	current_scene = scene
	await frames(120)
	station = scene.get_node("ElectricalStation") as Node3D
	player = station.get_node("DesktopFPSPlayer") as DesktopFPSController
	player.set_physics_process(false)
	var door := station.get_node("CabinetDoor") as ElectricalCabinetDoor
	var bay_door := station.get_node("IndustrialPanelComponents/ControlBayDoor") as ElectricalCabinetDoor
	var bay := station.get_node("IndustrialPanelComponents") as Node3D

	# Herramientas apoyadas en la mesa tras la física.
	for path: String in ["Multimeter", "ClampMeter", "LOTOLock"]:
		var tool_node := station.get_node(path) as VRGrabbable
		var at := room(tool_node)
		check(at.y > 0.82 and at.y < 1.0 and absf(at.x - 2.62) < 0.33 and at.z > 0.9 and at.z < 2.5, "%s rests on the table: %s" % [path, at])

	# Nada del interior atraviesa la puerta cerrada.
	var door_inner := door.global_position.z - 0.015
	for node: Node in station.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if door.is_ancestor_of(mesh) or not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var box := mesh.global_transform * mesh.mesh.get_aabb()
		var behind_door := box.position.x < 0.78 and box.end.x > -0.78 and box.position.y < 2.13 and box.end.y > 0.57 and box.position.z < door_inner
		var mounted := false
		for name: String in ["EmergencyStop", "EmergencyRelease", "AvailabilityPilot", "Control_local_start", "Control_local_stop"]:
			mounted = mounted or str(station.get_path_to(mesh)).contains(name)
		if behind_door and not mounted:
			check(box.end.z <= door_inner + 0.001, "%s pierces the closed door" % station.get_path_to(mesh))

	var inside := ["MCCB", "Q1", "Q2", "Q3", "VFDPanel/Increase", "VFDPanel/Decrease", "VFDPanel/Run", "VFDPanel/Stop", "VFDPanel/Reset"]
	for path: String in inside:
		var target := station.get_node(path) as Node3D
		var hit := aim_from(Vector3(target.global_position.x, 1.5, 1.4), target)
		# Delante solo puede estar la puerta o un mando montado en su cara exterior.
		var mounted: bool = hit is VRButton and hit.global_position.z > door.global_position.z
		check(hit == door or mounted, "Closed door blocks %s, got %s" % [path, hit.name if hit != null else "nothing"])
	var door_controls := ["EmergencyStop", "EmergencyRelease", "IndustrialPanelComponents/Control_local_start", "IndustrialPanelComponents/Control_local_stop"]
	check_reachable(door_controls, 1.2, "Closed door")
	check(bay_door.global_position.distance_to(bay.to_global(bay_door.position)) < 0.01, "Control bay door follows its enclosure")

	door.set_open(true)
	await frames(100)
	check_reachable(inside, 1.1, "Open door")
	# El candado se sigue acoplando al apuntar al MCCB.
	var lock := station.get_node("LOTOLock") as VRGrabbable
	var mccb := station.get_node("MCCB") as Node3D
	player._set_held_item(lock)
	aim_from(Vector3(mccb.global_position.x, 1.5, 1.1), mccb)
	player._snap_held_loto_lock()
	check(lock.global_position.distance_to((station.get_node("LOTOReceiver") as Node3D).global_position) < 0.05, "LOTO lock snaps onto the MCCB")
	await frames(3)
	lock.reset_object()

	var points: Array = []
	for name: StringName in WorkshopLayout.TEST_POINTS:
		if not String(name).begins_with("Motor"):
			points.append(String(name))
	check_reachable(points, 1.1, "Open door")
	var stop := station.get_node("EmergencyStop") as Node3D
	check(stop.global_position.x < -0.8 and stop.global_position.z > 0.5, "Door controls swing with the door")

	check_reachable(["MotorU1", "MotorV1", "MotorW1", "MotorU2", "MotorV2", "MotorW2", "MotorPhaseL1Conductor"], 1.2, "Motor")
	bay_door.set_open(true)
	await frames(100)
	check_reachable(["IndustrialPanelComponents/Control_mode", "IndustrialPanelComponents/Control_rcd", "IndustrialPanelComponents/Control_safety_reset", "PLC_AO_0_10V", "PLC_DI_Enable"], 1.2, "Control bay")
	check_reachable(["SocketBench/Q4", "SocketBench/T-01/T-01_F", "SocketBench/T-02/T-02_F", "SocketBench/T-3F/T-3F_L1", "SocketBench/LiveReference/LiveReferencePoint"], 1.1, "Sockets")

	# El jugador no atraviesa muros ni el tablero.
	for step: Array in [[Vector3(0, 0, 2.2), Vector3(0, 0, -6)], [Vector3(0, 0, 3.5), Vector3(6, 0, 0)], [Vector3(-1, 0, 3.0), Vector3(-6, 0, 0)], [Vector3(0, 0, 3.0), Vector3(0, 0, 6)]]:
		player.global_position = step[0]
		await frames(2)
		player.move_and_collide(step[1])
		var end := player.global_position
		check(absf(end.x) < 3.0 and end.z > 0.1 and end.z < 4.85, "Player stays inside the room: %s" % end)

	var lights := scene.get_node("WorkshopRoom") as WorkshopRoom
	lights.light_switch.use(player)
	check(not lights.lights_on, "Wall switch turns the room lights off")

	if failures.is_empty():
		print("PASS: phase 3 checks")
	else:
		print("FAIL: ", failures.size(), " problems")
	quit(0 if failures.is_empty() else 1)
