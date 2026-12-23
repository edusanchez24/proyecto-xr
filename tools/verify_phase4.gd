extends SceneTree
## Fase 4: controles de teclado y ratón reales, tarjeta contextual, clavijas, lanzar y soltar.
var failures: Array[String] = []
var station: Node3D
var player: DesktopFPSController
var camera: Camera3D

func _init() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func frames(count: int = 3) -> void:
	for index: int in range(count):
		await physics_frame

func key(code: Key, down: bool, shift: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.shift_pressed = shift
	Input.parse_input_event(event)

func tap(code: Key) -> void:
	key(code, true)
	await frames(2)
	key(code, false)
	await frames(2)

func node(path: String) -> Node3D:
	return station.get_node(path) as Node3D

## Coloca al jugador mirando al objetivo desde la distancia z indicada.
func look(target: Vector3, eye_z: float = 1.1) -> void:
	player.global_position = Vector3(target.x, 0.0, eye_z)
	player.velocity = Vector3.ZERO
	camera.position.y = 1.65
	var direction := target - camera.global_position
	player._yaw = atan2(-direction.x, -direction.z)
	player._pitch = atan2(direction.y, Vector2(direction.x, direction.z).length())
	player.rotation.y = player._yaw
	camera.rotation.x = player._pitch
	await frames(3)

func title() -> String:
	return player.context[&"title"]

func actions() -> String:
	return " | ".join(player.context[&"actions"] as PackedStringArray)

func run_checks() -> void:
	var scene := load("res://examples/electrical_training/electrical_training.tscn").instantiate() as Node
	root.add_child(scene)
	current_scene = scene
	await frames(60)
	station = scene.get_node("ElectricalStation") as Node3D
	player = node("DesktopFPSPlayer") as DesktopFPSController
	camera = player.get_node("Camera3D") as Camera3D
	var electrical := node("ElectricalController") as ElectricalSystemController
	var bench := node("SocketBench") as SocketBench
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	var sound := station.get_node("SoundFeedback") as SoundFeedback
	var session := scene.get_node("GameSession") as GameSession
	session.menu.close()
	electrical.seed_value = 0
	electrical._seed_vars.clear()
	(node("WorkshopEnhancements") as WorkshopEnhancements)._restart_practice()
	await frames(10)

	# Puerta y tarjeta contextual.
	await look(node("CabinetDoor").global_position + Vector3(0.6, 1.0, 0.0), 1.3)
	check(title().contains("Puerta del tablero [Cerrada]") and actions() == "[Clic Izq] Abrir", "Door card: %s %s" % [title(), actions()])
	(node("CabinetDoor") as ElectricalCabinetDoor).set_open(true)
	await frames(100)
	var mccb := node("MCCB") as ElectricalBreaker
	await look((node("MCCB/CollisionShape")).global_position)
	check(title() == "MCCB [ON]" and actions() == "[Clic Izq] Bajar a OFF", "MCCB card: %s %s" % [title(), actions()])
	check(not (node("MCCB/Visual") as MeshInstance3D).material_overlay == null, "Focused object is highlighted")

	# Multímetro: tomar, dial, referencia, borne, inspeccionar, soltar sobre la mesa.
	var meter := node("Multimeter") as Multimeter
	await look(meter.global_position, 1.55)
	player.global_position = Vector3(1.9, 0.0, meter.global_position.z)
	camera.rotation.x = atan2(meter.global_position.y - 1.65, 0.72)
	player.rotation.y = -PI * 0.5
	await frames(3)
	check(player._get_aim_target() == meter, "Meter on the table can be aimed")
	player._pending_primary = true
	await frames(3)
	check(player._held_item == meter and meter.freeze, "Left click picks the meter up")
	await tap(KEY_E)
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE and sound.last_sound == &"dial", "E turns the dial with a sound")
	await tap(KEY_B)
	check(meter.active_jack == "10A", "B selects the 10 A jack")
	await tap(KEY_B)
	key(KEY_Z, true)
	await frames(3)
	check(camera.global_position.distance_to(meter.global_position) < 0.35, "Holding Z brings the meter close")
	key(KEY_Z, false)
	await frames(3)
	check(camera.global_position.distance_to(meter.global_position) > 0.5, "Releasing Z returns it to the hand")
	await tap(KEY_H)
	check(player.hud.help_panel.visible, "H shows help")
	await tap(KEY_H)

	await look(bench.get_contact(&"T-02", &"F").global_position)
	check(title().contains("T-02 · F [Energizado]") and actions().contains("Medir con V~ AC"), "Socket card: %s %s" % [title(), actions()])
	check(player.context[&"tone"] == InteractionContext.DANGER, "Live terminal turns the crosshair red")
	await tap(KEY_F)
	check(absf(meter.get_reading() - 220.0) < 0.1, "F measures the socket")
	key(KEY_Z, true)
	await frames(8)
	check(absf(meter.get_reading() - 220.0) < 0.1, "The reading survives bringing the meter close")
	check(not (player.hud.card_title.get_parent().get_parent() as Control).visible, "Inspecting hides the card")
	key(KEY_Z, false)
	await frames(3)
	await tap(KEY_T)
	check(player.hud.instrument.text.contains("N (Neutro)"), "T cycles the black reference")

	# Soltar con G sobre la mesa, sin atravesarla.
	player.global_position = Vector3(1.9, 0.0, 1.5)
	player.rotation.y = -PI * 0.5
	camera.rotation.x = -0.85
	await frames(3)
	check(player._ghost.visible, "Placement preview appears on a surface")
	await tap(KEY_G)
	await frames(60)
	check(player._held_item == null and meter.global_position.y > 0.82, "G puts the meter down on the table: %s" % meter.global_position)

	# Clavijas físicas.
	var lamp := bench.devices[0]
	player.global_position = Vector3(-1.9, 0.0, lamp.global_position.z)
	player.rotation.y = PI * 0.5
	camera.position.y = 1.65
	var drop := lamp.global_position - camera.global_position
	camera.rotation.x = atan2(drop.y, absf(drop.x))
	await frames(3)
	check(player._get_aim_target() == lamp, "Lamp on the shelf can be aimed, got %s" % player._get_aim_target())
	player._pending_primary = true
	await frames(3)
	check(player._held_item == lamp, "Left click picks the lamp up")
	await look(bench.get_contact(&"T-02", &"N").global_position)
	check(actions() == "[F / Clic Der] Enchufar carga en T-02", "Plug card: " + actions())
	await tap(KEY_F)
	check(lamp.socket_id == &"T-02" and lamp.light.visible and lamp.freeze, "F plugs the lamp and it lights up")
	check(absf(bench.get_load_current(&"T-02") - 100.0 / 220.0) < 0.01, "The plugged lamp draws current")
	bench.q4.set_state(ElectricalBreaker.State.OFF)
	check(not lamp.light.visible, "No supply turns the lamp off")
	bench.q4.set_state(ElectricalBreaker.State.ON)
	await look(bench.get_contact(&"T-02", &"F").global_position)
	check(actions().contains("Desenchufar Lámpara"), "Unplug card: " + actions())
	await tap(KEY_F)
	await frames(30)
	check(not lamp.is_plugged() and bench.get_load_current(&"T-02") == 0.0, "F unplugs the lamp")

	# G sin superficie apuntada tampoco golpea el instrumento.
	var before := evaluation.safety_score
	player.global_position = Vector3(0.0, 0.0, 3.0)
	player.rotation.y = 0.0
	camera.rotation.x = 0.6
	player._set_held_item(meter)
	await frames(3)
	await tap(KEY_G)
	await frames(60)
	check(evaluation.safety_score == before and meter.global_position.y < 0.3, "G lays the meter on the floor without a hit: %s" % meter.global_position)

	# Lanzar un bloque no penaliza; lanzar el multímetro contra el muro sí.
	var block := scene.get_node("WorkshopRoom/PracticeBlock1") as VRGrabbable
	player.global_position = Vector3(0.0, 0.0, 3.5)
	player.rotation.y = 0.0
	camera.rotation.x = 0.0
	player._set_held_item(block)
	await frames(3)
	var score := evaluation.safety_score
	key(KEY_Q, true)
	await frames(100)
	check(player.hud.charge_bar.visible and player.hud.charge_bar.value > 0.99, "Holding Q charges the throw")
	key(KEY_Q, false)
	await frames(3)
	check(player._held_item == null and block.linear_velocity.length() > 5.0, "Releasing Q throws: %s" % block.linear_velocity)
	await frames(90)
	check(evaluation.safety_score == score, "Practice blocks can be thrown freely")
	player._set_held_item(meter)
	await frames(3)
	camera.rotation.x = -1.2
	key(KEY_Q, true)
	await frames(100)
	key(KEY_Q, false)
	await frames(90)
	check(evaluation.safety_score == score - 5, "Throwing the meter costs safety points: %d" % evaluation.safety_score)
	check(meter.probe_red_damaged, "A hard hit damages the probes")

	# Seta: se pulsa con clic y se libera con E.
	(node("CabinetDoor") as ElectricalCabinetDoor).set_open(false)
	await frames(100)
	await look(node("EmergencyStop").global_position, 1.2)
	player._pending_primary = true
	await frames(5)
	check(electrical.emergency_stop_active and title().contains("ENCLAVADA"), "Click latches the E-stop: " + title())
	await tap(KEY_E)
	check(not electrical.emergency_stop_active, "E releases the E-stop")

	# Candado: se acopla con E y queda suelto, no flotando, al retirarlo.
	(node("CabinetDoor") as ElectricalCabinetDoor).set_open(true)
	await frames(100)
	var lock := node("LOTOLock") as VRGrabbable
	mccb.set_state(ElectricalBreaker.State.OFF)
	electrical._zero_voltage_verified = true
	player._set_held_item(lock)
	await look(node("MCCB/CollisionShape").global_position)
	check(actions().contains("[E] Acoplar candado LOTO"), "Lock card: " + actions())
	await tap(KEY_E)
	await frames(10)
	check(electrical.is_loto_locked, "E attaches the padlock")
	await look(node("MCCB/CollisionShape").global_position)
	player._set_held_item(lock)
	await frames(5)
	player._set_held_item(null)
	check(not lock.freeze, "A removed padlock does not float")

	# Examen: no se revela si hay tensión.
	session.start(4242)
	await frames(10)
	(node("CabinetDoor") as ElectricalCabinetDoor).set_open(false)
	await frames(100)
	await look(bench.get_contact(&"T-03", &"F").global_position)
	check(not title().contains("Energizado") and not title().contains("Sin tensión"), "Exam mode hides the live state: " + title())
	check(player.hud.objective.text.begins_with("EXAMEN"), "Exam objective is generic")

	if failures.is_empty():
		print("PASS: phase 4 checks")
	else:
		print("FAIL: ", failures.size(), " problems")
	quit(0 if failures.is_empty() else 1)
