extends SceneTree
## Fase 2: semilla reproducible, tomas, cargas, borne 10 A y escenarios. Sin visor.
var failures: Array[String] = []

func _init() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func frames(count: int = 3) -> void:
	for index: int in range(count):
		await physics_frame

func run_checks() -> void:
	_check_generator()
	var scene := load("res://examples/electrical_training/electrical_training.tscn").instantiate() as Node
	root.add_child(scene)
	current_scene = scene
	await frames(10)
	var station := scene.get_node("ElectricalStation")
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	var bench := station.get_node("SocketBench") as SocketBench
	var meter := station.get_node("Multimeter") as Multimeter
	var clamp := station.get_node("ClampMeter") as ClampMeter
	var mccb := station.get_node("MCCB") as ElectricalBreaker
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	var session := scene.get_node("GameSession") as GameSession
	check(electrical.seed_value > 0, "The main scene starts a seeded game")

	session.start(4242)
	await frames(3)
	var first := electrical.scenario_vars.duplicate(true)
	session.start(999)
	session.start(4242)
	await frames(3)
	check(electrical.seed_value == 4242 and electrical.scenario_vars == first, "The same seed rebuilds the same game")

	# Valores nominales exactos para las comprobaciones de medición.
	electrical.seed_value = 0
	electrical._seed_vars.clear()
	electrical.reset_system()
	await frames(3)
	meter.cycle_mode()
	var f := bench.get_contact(&"T-02", &"F")
	var n := bench.get_contact(&"T-02", &"N")
	var pe := bench.get_contact(&"T-02", &"PE")
	electrical.last_hazard = ""
	meter.set_desktop_probe_targets(f, n)
	check(absf(meter.get_reading() - 220.0) < 0.1, "A healthy socket reads 220 V F-N")
	check(electrical.last_hazard.is_empty(), "Measuring a socket correctly is not a hazard")
	meter.set_desktop_probe_targets(n, pe)
	check(absf(meter.get_reading()) < 0.1, "N-PE reads 0 V on a healthy socket")

	var sockets: Dictionary = electrical.get_scenario_var(&"sockets")
	sockets[&"T-03"] = &"reversed_polarity"
	bench.refresh()
	meter.set_desktop_probe_targets(bench.get_contact(&"T-03", &"F"), bench.get_contact(&"T-03", &"PE"))
	check(absf(meter.get_reading()) < 0.1, "Reversed polarity: F-PE reads 0 V")
	meter.set_desktop_probe_targets(bench.get_contact(&"T-03", &"N"), bench.get_contact(&"T-03", &"PE"))
	check(absf(meter.get_reading() - 220.0) < 0.1, "Reversed polarity: N-PE reads 220 V")
	sockets[&"T-03"] = &"no_ground"
	bench.refresh()
	meter.set_desktop_probe_targets(bench.get_contact(&"T-03", &"F"), bench.get_contact(&"T-03", &"PE"))
	check(absf(meter.get_reading()) < 0.1, "Open ground: F-PE reads 0 V")
	meter.set_desktop_probe_targets(bench.get_contact(&"T-03", &"F"), bench.get_contact(&"T-03", &"N"))
	check(absf(meter.get_reading() - 220.0) < 0.1, "Open ground: F-N still reads 220 V")
	sockets[&"T-03"] = &"normal"
	bench.refresh()
	meter.set_desktop_probe_targets(bench.get_contact(&"T-3F", &"L1"), bench.get_contact(&"T-3F", &"L2"))
	check(absf(meter.get_reading() - 381.05) < 0.1, "Three-phase socket reads 381 V L-L")

	mccb.set_state(ElectricalBreaker.State.OFF)
	await frames(3)
	var reference := bench.get_reference_point()
	meter.set_desktop_probe_targets(reference, reference.get_meta(&"return_point") as Area3D)
	check(absf(meter.get_reading() - 220.0) < 0.1, "Live reference survives an open MCCB")
	meter.set_desktop_probe_targets(f, n)
	check(absf(meter.get_reading() - 220.0) < 0.1, "Room sockets do not depend on the cabinet MCCB")
	mccb.set_state(ElectricalBreaker.State.ON)
	check(not evaluation.measurement_log.is_empty() and evaluation.measurement_log[-1][&"mode"] == "V~ AC", "Measurements are logged")

	# Cargas y pinza.
	bench.set_load(&"T-02", &"heater")
	var expected := 1600.0 / 220.0
	clamp.set_jaws_closed(true)
	clamp.set_measurement_target(bench.get_conductor(&"T-02"))
	check(absf(clamp.get_reading() - expected) < 0.01, "Clamp meter reads I = P / V")
	bench.set_load(&"T-04", &"lamp")
	check(bench.q4.state == ElectricalBreaker.State.ON, "Heater plus lamp stays below Q4 rating")
	bench.set_load(&"T-04", &"heater")
	check(bench.q4.state == ElectricalBreaker.State.TRIP, "Two heaters trip Q4")
	check(bench.get_socket_voltage(&"T-02") == 0.0 and clamp.get_reading() == 0.0, "Tripped Q4 removes voltage and current")
	bench.set_load(&"T-04", &"none")
	bench.q4.use(null)
	check(bench.q4.state == ElectricalBreaker.State.ON, "Q4 rearms once the overload is removed")

	# Borne 10 A en paralelo.
	meter.clear_desktop_probe_targets()
	meter.toggle_jack()
	electrical.last_hazard = ""
	meter.set_desktop_probe_targets(f, n)
	check(bench.q4.state == ElectricalBreaker.State.TRIP and electrical.last_hazard.contains("CORTOCIRCUITO"), "10 A across a socket trips Q4")
	check(mccb.state == ElectricalBreaker.State.ON, "A socket short does not open the MCCB")
	meter.clear_desktop_probe_targets()
	bench.q4.use(null)
	meter.set_desktop_probe_targets(station.get_node("VoltageSource") as Area3D, station.get_node("EarthTestPoint") as Area3D)
	check(mccb.state == ElectricalBreaker.State.OFF, "10 A on the cabinet trips the MCCB")
	meter.clear_desktop_probe_targets()
	meter.toggle_jack()

	# Los diez escenarios, con tensiones sembradas.
	for index: int in ScenarioGenerator.SCENARIO_IDS.size():
		var id := ScenarioGenerator.SCENARIO_IDS[index]
		electrical.set_seed(5000 + index, id)
		electrical.reset_system()
		electrical.apply_scenario(id)
		await frames(2)
		var l2 := float(electrical.get_scenario_var(&"v_l2"))
		check((l2 == 0.0) == (id == &"phase_loss_l2"), "Phase loss only in its scenario: %s" % id)
		check(electrical.f002_active == (id == &"f002_trip"), "F002 only in its scenario: %s" % id)
		if id == &"f002_trip":
			check(electrical.f002_step == ElectricalSystemController.F002Step.SWITCH_OFF, "F002 scenario starts its safe sequence")
		if id == &"socket_fault":
			check(bench.get_condition(&"T-03") != &"normal", "Socket fault affects T-03")
		if id == &"overload_socket":
			check(bench.q4.state == ElectricalBreaker.State.TRIP, "Overload scenario starts with Q4 tripped")

	electrical.set_seed(77, &"f1_blown_live_power", true)
	electrical.reset_system()
	electrical.apply_scenario(&"f1_blown_live_power")
	check((electrical.get_scenario_var(&"scenarios") as Array).size() == 2 and electrical.f1_open, "Advanced games combine two faults")

	if failures.is_empty():
		print("PASS: phase 2 checks")
	else:
		print("FAIL: ", failures)
	scene.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _check_generator() -> void:
	var seen: Dictionary = {}
	for seed_value: int in range(1, 2001):
		var data := ScenarioGenerator.generate(seed_value)
		check(data == ScenarioGenerator.generate(seed_value), "Generator must be deterministic")
		var profile: StringName = data[&"grid_profile"]
		var v := float(data[&"v_l1"])
		seen[profile] = true
		seen[data[&"scenarios"][0]] = true
		match profile:
			&"undervoltage": check(v >= 182.0 and v <= 198.0, "Undervoltage range")
			&"overvoltage": check(v >= 244.0 and v <= 258.0, "Overvoltage range")
			_: check(v >= 212.0 and v <= 231.0, "Normal range")
		var control := float(data[&"v_control_dc"])
		check(control >= 23.2 and control <= 24.6, "Control voltage range")
	for id: StringName in ScenarioGenerator.SCENARIO_IDS:
		check(seen.has(id), "Every scenario is reachable: %s" % id)
	check(absf(ScenarioGenerator.line_voltage(220.0, 220.0) - 381.05) < 0.01, "Line voltage is sqrt(3) times phase")
