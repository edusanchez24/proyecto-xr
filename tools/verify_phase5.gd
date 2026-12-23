extends SceneTree
## Fase 5: cada escenario se juega de principio a fin con las mismas acciones del alumno.
var failures: Array[String] = []
var scene: Node
var station: Node3D
var electrical: ElectricalSystemController
var flow: GameFlow
var session: GameSession
var meter: Multimeter
var bench: SocketBench
var lock: VRGrabbable
var mccb: ElectricalBreaker

func _init() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func frames(count: int = 3) -> void:
	for index: int in range(count):
		await physics_frame

func node(path: String) -> Node3D:
	return station.get_node(path) as Node3D

func press(path: String) -> void:
	await frames(30)
	(node(path) as VRButton).use(null)
	await frames(4)

func measure(red: Area3D, black: Area3D) -> void:
	meter.set_desktop_probe_targets(red, black)
	await frames(3)
	meter.clear_desktop_probe_targets()

func measure_socket(socket_id: StringName) -> void:
	await measure(bench.get_contact(socket_id, &"F"), bench.get_contact(socket_id, &"N"))

func prove_meter() -> void:
	var reference := bench.get_reference_point()
	await measure(reference, reference.get_meta(&"return_point") as Area3D)

## MCCB OFF, 0 V en las tres fases y candado puesto, como lo hace el alumno.
func isolate() -> void:
	mccb.use(null)
	await frames(5)
	for point: String in ["VoltageSource", "PhaseL2TestPoint", "PhaseL3TestPoint"]:
		await measure(node(point) as Area3D, node("EarthTestPoint") as Area3D)
	lock.global_transform = (node("LOTOReceiver")).global_transform
	await frames(10)
	check(electrical.is_loto_locked, "Padlock applies after verifying 0 V")

func restore() -> void:
	lock.reset_object()
	await frames(10)
	mccb.use(null)
	await frames(5)

func seed_for(scenario: StringName) -> int:
	for value: int in range(1000, 5000):
		if ScenarioGenerator.generate(value)[&"scenarios"][0] == scenario:
			return value
	return 0

func diagnose(scenario: StringName) -> void:
	flow.selection = ScenarioGenerator.SCENARIO_IDS.find(scenario)
	await press("WorkshopTablet/FlowConfirm")

func begin(mode: StringName, scenario: StringName) -> void:
	session.menu.close()
	flow.start(mode, seed_for(scenario))
	await frames(20)
	meter.reset_meter()
	meter.cycle_mode()
	(node("CabinetDoor") as ElectricalCabinetDoor).set_open(true)
	await frames(5)

func play(scenario: StringName) -> void:
	await begin(GameFlow.GUIDED, scenario)
	check(flow.scenarios == [scenario], "Seed leads to %s, got %s" % [scenario, flow.scenarios])
	await press("WorkshopTablet/FlowDeliver")
	check(flow.active, "%s cannot be delivered untouched" % scenario)
	await measure_socket(&"T-02")
	await diagnose(scenario)
	check(flow.confirmed == [scenario], "%s diagnosis accepted: %s" % [scenario, flow.message])
	match scenario:
		&"nominal":
			await prove_meter()
			await isolate()
			await prove_meter()
			await restore()
			var vfd := node("VFDController") as VFDController
			vfd.set_frequency(30.0)
			await press("VFDPanel/Run")
			await press("VFDPanel/Stop")
		&"f002_trip":
			await isolate()
			(node("Q3") as ElectricalBreaker).use(null)
			await frames(5)
			await restore()
			await press("VFDPanel/Reset")
		&"overload_socket":
			bench.unplug(bench.get_device(&"T-04"), true)
			bench.q4.use(null)
			await frames(5)
		&"socket_fault":
			bench.q4.set_state(ElectricalBreaker.State.OFF)
			await measure_socket(&"T-03")
			await press("WorkshopTablet/FlowRepair")
			bench.q4.set_state(ElectricalBreaker.State.ON)
		&"false_zero_probe":
			await press("WorkshopTablet/FlowRepair")
			await prove_meter()
		_:
			await isolate()
			await press("WorkshopTablet/FlowRepair")
			check(flow.repaired.has(scenario), "%s repaired: %s" % [scenario, flow.message])
			await restore()
	await measure_socket(&"T-02")
	await press("WorkshopTablet/FlowDeliver")
	var missing: Array = flow.checklist().filter(func(step: Array) -> bool: return not step[1])
	check(flow.result == &"success", "%s ends in success; missing %s" % [scenario, missing])

func run_checks() -> void:
	scene = load("res://examples/electrical_training/electrical_training.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await frames(60)
	station = scene.get_node("ElectricalStation") as Node3D
	electrical = node("ElectricalController") as ElectricalSystemController
	flow = station.get_node("GameFlow") as GameFlow
	session = scene.get_node("GameSession") as GameSession
	meter = node("Multimeter") as Multimeter
	bench = node("SocketBench") as SocketBench
	lock = node("LOTOLock") as VRGrabbable
	mccb = node("MCCB") as ElectricalBreaker

	# Pantalla de inicio: bloquea el juego hasta elegir.
	check(session.is_menu_open(), "The start menu is shown on launch")
	var player := node("DesktopFPSPlayer")
	var before := player.global_position
	var walk := InputEventKey.new()
	walk.keycode = KEY_W
	walk.physical_keycode = KEY_W
	walk.pressed = true
	Input.parse_input_event(walk)
	await frames(20)
	check(player.global_position.distance_to(before) < 0.01, "The player cannot walk behind the menu")
	walk = walk.duplicate()
	walk.pressed = false
	Input.parse_input_event(walk)
	session.menu.seed_input.text = "4242"
	var guided := session.menu.panel.find_child("Start_guided", true, false) as Button
	guided.pressed.emit()
	await frames(10)
	check(not session.is_menu_open() and flow.mode == GameFlow.GUIDED and electrical.seed_value == 4242, "Menu starts guided mode with the typed SEED")

	for scenario: StringName in ScenarioGenerator.SCENARIO_IDS:
		await play(scenario)

	check(session.is_menu_open() and session.menu.panel.visible, "The report screen opens at the end")
	check(flow.report.contains("APROBADO") and flow.report.contains("SEED"), "Report content")
	check(FileAccess.file_exists("user://reporte_%d.txt" % electrical.seed_value), "Report saved to disk")

	# Examen: tres diagnósticos equivocados.
	await begin(GameFlow.EXAM, &"km1_welded")
	await measure_socket(&"T-02")
	for wrong: StringName in [&"nominal", &"f002_trip", &"floating_pe"]:
		await diagnose(wrong)
	check(flow.result == &"failure" and flow.wrong_diagnoses == 3, "Three wrong diagnoses fail the exam")

	# Examen: cortocircuito con el borne de 10 A.
	await begin(GameFlow.EXAM, &"nominal")
	meter.toggle_jack()
	await measure_socket(&"T-02")
	await frames(5)
	check(flow.result == &"failure" and flow.report.contains("cortocircuito"), "A short circuit is an immediate exam failure")
	meter.toggle_jack()

	# La tablet de examen no nombra la falla ni ofrece inyectar otras.
	await begin(GameFlow.EXAM, &"f1_blown_live_power")
	var tablet := station.get_node("GameFlow") as GameFlow
	check(tablet.tablet_text().contains("encontrar y corregir") and not tablet.tablet_text().contains("Misión: Fusible"), "Exam mission stays hidden")
	check(not (node("WorkshopTablet/ScenarioApply") as Node3D).visible and (node("WorkshopTablet/FlowConfirm") as Node3D).visible, "Exam tablet shows only mission buttons")
	await press("WorkshopTablet/FlowRepair")
	check(flow.repaired.is_empty(), "Nothing is repaired without a diagnosis")

	# Modo avanzado: dos fallas que corregir.
	flow.start(GameFlow.GUIDED, seed_for(&"f1_blown_live_power"), true)
	await frames(10)
	check(flow.scenarios.size() == 2, "Advanced game has two faults: %s" % [flow.scenarios])

	# Laboratorio libre.
	await press("WorkshopTablet/ModeFree")
	check(flow.mode == GameFlow.FREE and (node("WorkshopTablet/ScenarioApply") as Node3D).visible, "Free lab restores the lab selectors")
	check(not (node("WorkshopTablet/FlowConfirm") as Node3D).visible, "Free lab has no mission buttons")

	if failures.is_empty():
		print("PASS: phase 5 checks")
	else:
		print("FAIL: ", failures.size(), " problems")
	quit(0 if failures.is_empty() else 1)
