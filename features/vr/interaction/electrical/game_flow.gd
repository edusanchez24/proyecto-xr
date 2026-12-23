class_name GameFlow
extends Node
## Ciclo de juego: modalidad, objetivos, diagnóstico, reparación, éxito o fallo y reporte.
## Se opera desde la tablet 3D (PC y VR).

signal started(mode: StringName)
signal finished(success: bool, report: String)

const GUIDED: StringName = &"guided"
const EXAM: StringName = &"exam"
const FREE: StringName = &"free"
const MODE_NAMES: Dictionary[StringName, String] = {
	&"guided": "PRÁCTICA GUIADA",
	&"exam": "EXAMEN ALEATORIO",
	&"free": "LABORATORIO LIBRE"
}
const EXAM_MINIMUM_SCORE: int = 60
const WRONG_DIAGNOSIS_PENALTY: int = 15
const MAX_WRONG_DIAGNOSES: int = 3
const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")

const DIAGNOSIS_NAMES: Dictionary[StringName, String] = {
	&"nominal": "Sin falla: instalación normal",
	&"f002_trip": "F002 · Q3 disparado",
	&"false_zero_probe": "Punta de prueba dañada (falso cero)",
	&"f1_blown_live_power": "Fusible F1 abierto",
	&"km1_welded": "Contactor KM1 soldado",
	&"floating_pe": "Tierra PE desconectada",
	&"analog_ref_open": "Lazo 0-10 V abierto",
	&"phase_loss_l2": "Pérdida de fase L2",
	&"socket_fault": "Falla en la toma T-03",
	&"overload_socket": "Sobrecarga del circuito de enchufes"
}
## Fallas que exigen intervenir el tablero con LOTO.
const CABINET_REPAIRS: Array[StringName] = [
	&"f1_blown_live_power", &"km1_welded", &"floating_pe", &"analog_ref_open", &"phase_loss_l2"
]

var mode: StringName = EXAM
var active: bool = false
var result: StringName = &""
var report: String = ""
var scenarios: Array[StringName] = []
var confirmed: Array[StringName] = []
var repaired: Array[StringName] = []
var selection: int = 0
var wrong_diagnoses: int = 0
var message: String = ""
var _verified_after_restore: bool = false
var _socket_zero_verified: bool = false
var _nominal_socket_measured: bool = false
var _meter_proven_after_repair: bool = false
var _motor_ran: bool = false
var _flow_buttons: Array[VRButton] = []
var _mode_buttons: Array[VRButton] = []

@onready var station: Node3D = get_parent() as Node3D
@onready var electrical: ElectricalSystemController = station.get_node("ElectricalController") as ElectricalSystemController
@onready var workshop: WorkshopEnhancements = station.get_node("WorkshopEnhancements") as WorkshopEnhancements
@onready var evaluation: EvaluationManager = station.get_node("EvaluationManager") as EvaluationManager
@onready var bench: SocketBench = station.get_node("SocketBench") as SocketBench
@onready var meter: Multimeter = station.get_node("Multimeter") as Multimeter
@onready var vfd: VFDController = station.get_node("VFDController") as VFDController

func _ready() -> void:
	_setup.call_deferred()

func _setup() -> void:
	meter.measurement_taken.connect(_on_measurement)
	meter.meter_proof_validated.connect(_on_meter_proof)
	vfd.running_changed.connect(func(running: bool) -> void: _motor_ran = _motor_ran or running)
	electrical.safety_event.connect(_on_safety_event)
	evaluation.penalized.connect(_on_penalized)
	_build_tablet_buttons()

## Inicia una partida nueva. La SEED reproduce tensiones, tomas y falla.
func start(new_mode: StringName, seed_value: int = 0, advanced: bool = false) -> void:
	var value := seed_value if seed_value > 0 else ScenarioGenerator.random_seed_value()
	mode = new_mode
	active = false
	result = &""
	report = ""
	confirmed.clear()
	repaired.clear()
	selection = 0
	wrong_diagnoses = 0
	workshop.start_seeded_practice(value, advanced, &"nominal" if mode == FREE else &"")
	workshop.set_exam_hidden(mode == EXAM)
	scenarios.assign(electrical.get_scenario_var(&"scenarios", [&"nominal"]) as Array)
	if mode == FREE:
		scenarios = [&"nominal"]
	elif scenarios.size() > 1:
		scenarios.erase(&"nominal")
	_verified_after_restore = false
	_socket_zero_verified = false
	_nominal_socket_measured = false
	_meter_proven_after_repair = false
	_motor_ran = false
	message = "Inspeccione, mida y confirme su diagnóstico."
	if mode == FREE:
		message = "Exploración libre: use los selectores de la tablet."
	active = true
	_sync_tablet()
	started.emit(mode)

func select(direction: int) -> void:
	selection = posmod(selection + direction, ScenarioGenerator.SCENARIO_IDS.size())
	message = "Diagnóstico seleccionado: %s. Pulse CONFIRMAR." % DIAGNOSIS_NAMES[ScenarioGenerator.SCENARIO_IDS[selection]]
	_sync_tablet()

func confirm_diagnosis() -> void:
	if not active or mode == FREE:
		return
	var chosen := ScenarioGenerator.SCENARIO_IDS[selection]
	if evaluation.measurement_log.is_empty():
		message = "Mida antes de diagnosticar."
	elif confirmed.has(chosen):
		message = "Ese diagnóstico ya está confirmado."
	elif scenarios.has(chosen):
		confirmed.append(chosen)
		message = "Diagnóstico correcto: %s." % DIAGNOSIS_NAMES[chosen]
	else:
		wrong_diagnoses += 1
		evaluation.penalize(WRONG_DIAGNOSIS_PENALTY, "Diagnóstico incorrecto: %s." % DIAGNOSIS_NAMES[chosen])
		message = "Diagnóstico incorrecto (%d/%d). Vuelva a medir." % [wrong_diagnoses, MAX_WRONG_DIAGNOSES]
		if wrong_diagnoses >= MAX_WRONG_DIAGNOSES:
			_finish(false, "Tres diagnósticos incorrectos.")
	_sync_tablet()

## Repara lo diagnosticado, siempre que las condiciones de seguridad se cumplan.
func repair() -> void:
	if not active or mode == FREE:
		return
	var pending: Array[StringName] = confirmed.filter(func(id: StringName) -> bool: return not _is_repaired(id))
	if pending.is_empty():
		message = "Confirme primero un diagnóstico pendiente."
		_sync_tablet()
		return
	var id := pending[0]
	if id in CABINET_REPAIRS:
		if not workshop.repair_safety_gate("de " + DIAGNOSIS_NAMES[id]):
			return
		match id:
			&"f1_blown_live_power":
				electrical.set_scenario_var(&"fuse_f1_blown", false)
			&"km1_welded":
				electrical.set_scenario_var(&"km1_welded", false)
			&"floating_pe":
				electrical.set_scenario_var(&"pe_connected", true)
			&"analog_ref_open":
				electrical.set_scenario_var(&"vfd_analog_ref_open", false)
			&"phase_loss_l2":
				electrical.set_scenario_var(&"v_l2", electrical.get_scenario_var(&"v_l1", 220.0))
		repaired.append(id)
		message = "Reparado. Retire el LOTO, restablezca y verifique con el multímetro."
	elif id == &"false_zero_probe":
		meter.replace_red_probe()
		electrical.set_scenario_var(&"probe_red_damaged", false)
		repaired.append(id)
		message = "Puntas reemplazadas. Compruebe el instrumento en PRUEBA VIVA."
	elif id == &"socket_fault":
		if bench.q4.state == ElectricalBreaker.State.ON:
			electrical.trigger_hazard("Intento de reparar la toma T-03 con Q4 energizado.", "Baje Q4 y verifique 0 V en T-03.")
		elif not _socket_zero_verified:
			message = "Verifique 0 V en F y N de T-03 antes de intervenir."
		else:
			(electrical.get_scenario_var(&"sockets") as Dictionary)[&"T-03"] = &"normal"
			bench.refresh()
			repaired.append(id)
			message = "Toma reparada. Suba Q4 y verifique con el multímetro."
	elif id == &"f002_trip":
		message = "F002 se despeja con la secuencia física: MCCB OFF, 0 V, LOTO, Q3, MCCB ON y RESET."
	elif id == &"overload_socket":
		message = "Desenchufe una carga y rearme Q4."
	else:
		message = "No hay nada que reparar."
	_sync_tablet()

## Energía restablecida sin bloqueos ni protecciones abiertas.
func is_restored() -> bool:
	if not electrical.is_main_power_on or electrical.is_loto_locked or electrical.emergency_stop_active or electrical.rcd_tripped:
		return false
	for breaker_name: String in ["Q1", "Q2", "Q3"]:
		if (station.get_node(breaker_name) as ElectricalBreaker).state != ElectricalBreaker.State.ON:
			return false
	return bench.q4.state == ElectricalBreaker.State.ON

func _is_repaired(id: StringName) -> bool:
	match id:
		&"nominal":
			return _nominal_socket_measured and evaluation.current_step == EvaluationManager.Step.COMPLETED and _motor_ran
		&"f002_trip":
			return not electrical.f002_active
		&"overload_socket":
			return bench.q4.state == ElectricalBreaker.State.ON and bench.get_total_current() <= ScenarioGenerator.Q4_RATING_A
		&"false_zero_probe":
			return repaired.has(id) and _meter_proven_after_repair
		_:
			return repaired.has(id)

## Pasos pendientes: [texto, cumplido].
func checklist() -> Array:
	var diagnosed := confirmed.size() == scenarios.size()
	var fixed := diagnosed and scenarios.all(_is_repaired)
	var steps: Array = [
		["Inspeccionar: abrir el tablero", evaluation.cabinet_opened_for_procedure],
		["Medir con el multímetro", not evaluation.measurement_log.is_empty()],
		["Diagnosticar y CONFIRMAR", diagnosed]
	]
	if scenarios.has(&"nominal"):
		steps.append(["Medir una toma sana", _nominal_socket_measured])
		steps.append(["LOTO completo (6 pasos)", evaluation.current_step == EvaluationManager.Step.COMPLETED])
		steps.append(["Arrancar el motor", _motor_ran])
	else:
		if scenarios.any(func(id: StringName) -> bool: return id in CABINET_REPAIRS or id == &"f002_trip"):
			steps.append(["Aislar con LOTO y verificar 0 V", evaluation.current_step >= EvaluationManager.Step.PROVE_METER_AFTER or not repaired.is_empty() or fixed])
		steps.append(["Corregir la falla", fixed])
	steps.append(["Restablecer la energía", is_restored() and fixed])
	steps.append(["Verificar midiendo tras restablecer", _verified_after_restore])
	return steps

## El alumno entrega cuando cree haber terminado.
func deliver() -> void:
	if not active or mode == FREE:
		return
	var missing: Array[String] = []
	for step: Array in checklist():
		if not bool(step[1]):
			missing.append(step[0])
	if missing.is_empty():
		_finish(true, "Misión completada.")
	else:
		message = "Aún falta: %s." % (missing[0] if mode == GUIDED else "%d condiciones" % missing.size())
		_sync_tablet()

func _finish(success: bool, reason: String) -> void:
	if not active:
		return
	if success and mode == EXAM and evaluation.safety_score < EXAM_MINIMUM_SCORE:
		success = false
		reason = "Seguridad insuficiente: se exige %d puntos." % EXAM_MINIMUM_SCORE
	active = false
	result = &"success" if success else &"failure"
	report = _build_report(success, reason)
	_save_report()
	message = reason
	workshop.stop_timer()
	workshop.set_exam_hidden(false)
	_sync_tablet()
	finished.emit(success, report)

func _build_report(success: bool, reason: String) -> String:
	var lines := PackedStringArray([
		"%s · %s" % [MODE_NAMES[mode], "APROBADO" if success else "NO APROBADO"],
		reason,
		"SEED %d · Tiempo %s · Seguridad %d/100" % [electrical.seed_value, _clock(), evaluation.safety_score],
		"Falla(s): " + ", ".join(scenarios.map(func(id: StringName) -> String: return DIAGNOSIS_NAMES[id])),
		"Diagnósticos incorrectos: %d · Mediciones: %d" % [wrong_diagnoses, evaluation.measurement_log.size()]
	])
	for step: Array in checklist():
		lines.append("%s %s" % ["[OK]" if step[1] else "[  ]", step[0]])
	if evaluation.infractions.is_empty():
		lines.append("Sin infracciones de seguridad.")
	else:
		lines.append("Infracciones:")
		for index: int in range(mini(4, evaluation.infractions.size())):
			lines.append("- " + evaluation.infractions[index])
		if evaluation.infractions.size() > 4:
			lines.append("… y %d más." % (evaluation.infractions.size() - 4))
	return "\n".join(lines)

## Deja el reporte y las mediciones en disco como evidencia.
func _save_report() -> void:
	var file := FileAccess.open("user://reporte_%d.txt" % electrical.seed_value, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(report)
	file.store_line("\nMEDICIONES (roja, negra, modo, lectura)")
	for entry: Dictionary in evaluation.measurement_log:
		file.store_line("%s, %s, %s, %s" % [entry[&"red"], entry[&"black"], entry[&"mode"], entry[&"value"]])

func _clock() -> String:
	var seconds := int(workshop.elapsed_seconds)
	return "%02d:%02d" % [int(seconds / 60.0), seconds % 60]

func _on_measurement(red: Area3D, black: Area3D, _mode_name: String, _value: String) -> void:
	if not active:
		return
	var socket_id: StringName = red.get_meta(&"socket_id", &"")
	if not socket_id.is_empty() and socket_id != &"T-03" and bench.get_socket_voltage(socket_id) > 50.0:
		_nominal_socket_measured = true
	if socket_id == &"T-03" and bench.q4.state != ElectricalBreaker.State.ON:
		var other_is_contact: bool = black.get_meta(&"socket_id", &"") == &"T-03"
		_socket_zero_verified = other_is_contact and meter.mode == Multimeter.Mode.AC_VOLTAGE and not meter.probe_red_damaged
	if is_restored() and scenarios.all(_is_repaired_or_waiting_proof):
		_verified_after_restore = true
	_sync_tablet()

func _is_repaired_or_waiting_proof(id: StringName) -> bool:
	return repaired.has(id) if id == &"false_zero_probe" else _is_repaired(id)

func _on_meter_proof(_reading: float, valid: bool) -> void:
	if valid and repaired.has(&"false_zero_probe"):
		_meter_proven_after_repair = true
		_verified_after_restore = is_restored()
		_sync_tablet()

func _on_safety_event(reason: String, _corrective_action: String) -> void:
	# En examen un cortocircuito es fallo crítico inmediato.
	if active and mode == EXAM and reason.begins_with("CORTOCIRCUITO"):
		_finish.call_deferred(false, "Fallo crítico de seguridad: cortocircuito.")

func _on_penalized(_points: int, _reason: String) -> void:
	if active and mode != FREE and evaluation.safety_score <= 0:
		_finish.call_deferred(false, "Puntaje de seguridad agotado.")

## Texto de la tablet en práctica guiada y examen.
func tablet_text() -> String:
	if not report.is_empty():
		return report + "\n\nElija una modalidad para jugar de nuevo."
	var lines := PackedStringArray([
		"%s · SEED %d" % [MODE_NAMES[mode], electrical.seed_value],
		"Seguridad %d/100 · Tiempo %s" % [evaluation.safety_score, _clock()]
	])
	if mode == GUIDED:
		lines.append("Misión: " + ", ".join(scenarios.map(func(id: StringName) -> String: return DIAGNOSIS_NAMES[id])))
	else:
		lines.append("Misión: encontrar y corregir la falla de forma segura.")
	for step: Array in checklist():
		lines.append("%s %s" % ["[OK]" if step[1] else "[  ]", step[0]])
	lines.append("Diagnóstico: < %s >" % DIAGNOSIS_NAMES[ScenarioGenerator.SCENARIO_IDS[selection]])
	lines.append(message)
	return "\n".join(lines)

func _build_tablet_buttons() -> void:
	var tablet := station.get_node("WorkshopTablet") as Node3D
	var actions: Array = [
		["FlowPrevious", "< DIAGNÓSTICO", Vector3(-0.66, -0.27, 0.1), select.bind(-1)],
		["FlowNext", "DIAGNÓSTICO >", Vector3(0.0, -0.27, 0.1), select.bind(1)],
		["FlowConfirm", "CONFIRMAR", Vector3(0.66, -0.27, 0.1), confirm_diagnosis],
		["FlowRepair", "REPARAR", Vector3(-0.33, -0.57, 0.1), repair],
		["FlowDeliver", "ENTREGAR", Vector3(0.33, -0.57, 0.1), deliver]
	]
	for action: Array in actions:
		var button := _add_button(tablet, action[0], action[1], action[2])
		button.activated.connect(action[3])
		_flow_buttons.append(button)
	var modes: Array = [
		["ModeGuided", "GUIADA", -0.66, GUIDED],
		["ModeExam", "EXAMEN", 0.0, EXAM],
		["ModeFree", "LIBRE", 0.66, FREE]
	]
	for entry: Array in modes:
		var button := _add_button(tablet, entry[0], entry[1], Vector3(entry[2], -1.58, 0.1))
		button.activated.connect(start.bind(entry[3]))
		_mode_buttons.append(button)
	_sync_tablet()

func _add_button(parent: Node3D, node_name: String, caption: String, at: Vector3) -> VRButton:
	var button := BUTTON_SCENE.instantiate() as VRButton
	button.name = node_name
	button.caption = caption
	button.position = at
	parent.add_child(button)
	return button

## En guiada y examen la tablet muestra la misión y oculta los selectores de laboratorio.
func _sync_tablet() -> void:
	if _mode_buttons.is_empty():
		return
	var mission := mode != FREE and (active or not report.is_empty())
	for button: VRButton in _flow_buttons:
		_show_button(button, mission and active)
	for node: Node in station.get_node("WorkshopTablet").get_children():
		var button := node as VRButton
		if button != null and not _flow_buttons.has(button) and not _mode_buttons.has(button):
			_show_button(button, not mission)
	workshop.tablet_override = tablet_text if mission else Callable()
	workshop.refresh_tablet()

func _show_button(button: VRButton, shown: bool) -> void:
	button.visible = shown
	(button.get_node("CollisionShape") as CollisionShape3D).disabled = not shown
