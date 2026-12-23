class_name WorkshopEnhancements
extends Node3D

const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")

enum Practice { LOTO, VFD, F002 }

const FAULT_SCENARIOS: Array[StringName] = [
	&"f002",
	&"f1_open",
	&"f2_open",
	&"l2_open",
	&"red_lead_open"
]
const FAULT_LABELS: Array[String] = [
	"F002 · disparo de Q3",
	"F1 abierto · pérdida de 24 V DC",
	"F2 abierto · fuente de prueba aislada",
	"L2 abierta · pérdida de fase",
	"Punta roja abierta · Live-Dead-Live"
]
const FAULT_INSTRUCTIONS: Dictionary[StringName, String] = {
	&"f1_open": "Aísle MCCB, verifique 0 V y compruebe continuidad entre entrada/salida de F1.",
	&"f2_open": "Compruebe el fusible F2 de la fuente de prueba con el circuito aislado y verifique el multímetro en una referencia conocida.",
	&"l2_open": "Mida L1-L2, L2-L3, L1-L3 y cada fase contra N; compare las tres lecturas.",
	&"red_lead_open": "Haga Live-Dead-Live en la fuente conocida; una punta abierta invalida la lectura."
}

@onready var electrical: ElectricalSystemController = get_parent().get_node("ElectricalController") as ElectricalSystemController
@onready var vfd: VFDController = get_parent().get_node("VFDController") as VFDController
@onready var meter: Multimeter = get_parent().get_node("Multimeter") as Multimeter
@onready var evaluation: EvaluationManager = get_parent().get_node("EvaluationManager") as EvaluationManager

var selected_practice: int = Practice.LOTO
var elapsed_seconds: float = 0.0
var _tablet_label: Label
var _practice_buttons: Array[VRButton] = []
var _fault_previous_button: VRButton
var _fault_apply_button: VRButton
var _fault_next_button: VRButton
var _reset_button: VRButton
var _fault_selection_index: int = 0
var _diagnostic: String = "Seleccione una práctica en la tablet."
var _vfd_has_run: bool = false
var _vfd_stopped_after_run: bool = false
var _ui_refresh_time: float = 0.0
var _hazard_counts: Dictionary[String, int] = {}
var _coaching_message: String = ""
var _coaching_attempt: int = 0
var _meter_proven_before: bool = false
var _meter_proven_after: bool = false
var _scenario_ids: Array[StringName] = [
	&"nominal",
	&"f002_trip",
	&"false_zero_probe",
	&"f1_blown_live_power",
	&"km1_welded",
	&"floating_pe",
	&"analog_ref_open",
	&"phase_loss_l2",
	&"socket_fault",
	&"overload_socket"
]
var _scenario_index: int = 0
var _scenario_previous_button: VRButton
var _scenario_apply_button: VRButton
var _scenario_next_button: VRButton
var _random_exam_button: VRButton
var _repair_probe_button: VRButton
var _repair_f1_button: VRButton
var _repair_km1_button: VRButton
var _repair_pe_button: VRButton
var _repair_analog_button: VRButton
var _repair_f002_button: VRButton
var _exam_hidden: bool = false
var _exam_reveal_name: String = ""
var _exam_completed: bool = false
## En práctica guiada y examen, GameFlow escribe la tablet.
var tablet_override: Callable

func _ready() -> void:
	_build_tablet()
	electrical.power_state_changed.connect(_on_power_state_changed)
	electrical.loto_applied.connect(_on_loto_applied)
	electrical.state_changed.connect(_on_electrical_state_changed)
	electrical.safety_event.connect(_on_safety_event)
	electrical.f002_activated.connect(_on_f002_activated)
	electrical.f002_cleared.connect(_on_f002_cleared)
	vfd.frequency_changed.connect(_on_frequency_changed)
	vfd.running_changed.connect(_on_running_changed)
	meter.phase_measurement_validated.connect(_on_phase_measurement_validated)
	meter.meter_proof_validated.connect(_on_meter_proof_validated)
	evaluation.completed.connect(_on_loto_completed)
	_update_tablet()

func _process(delta: float) -> void:
	if not _exam_completed:
		elapsed_seconds += delta
	_ui_refresh_time -= delta
	if _ui_refresh_time <= 0.0:
		_ui_refresh_time = 0.25
		_update_tablet()

func _build_tablet() -> void:
	var table := StaticBody3D.new()
	table.name = "WorkshopTable"
	table.position = Vector3(5.0, -0.35, 0.5)
	table.collision_layer = 1
	table.collision_mask = 0
	var table_mesh := BoxMesh.new()
	table_mesh.size = Vector3(2.4, 0.1, 1.0)
	var table_visual := MeshInstance3D.new()
	table_visual.name = "Visual"
	table_visual.mesh = table_mesh
	var table_material := StandardMaterial3D.new()
	table_material.albedo_color = Color(0.18, 0.24, 0.28)
	table_material.metallic = 0.35
	table_visual.material_override = table_material
	table.add_child(table_visual)
	var table_shape := CollisionShape3D.new()
	var table_box := BoxShape3D.new()
	table_box.size = table_mesh.size
	table_shape.shape = table_box
	table.add_child(table_shape)
	get_parent().add_child.call_deferred(table)

	var tablet := Node3D.new()
	tablet.name = "WorkshopTablet"
	tablet.position = Vector3(5.0, 0.4, 0.5)
	get_parent().add_child.call_deferred(tablet)
	var panel := StaticBody3D.new()
	panel.name = "TabletPanel"
	panel.collision_layer = 1
	panel.collision_mask = 0
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(2.45, 1.45, 0.08)
	var panel_visual := MeshInstance3D.new()
	panel_visual.name = "Visual"
	panel_visual.mesh = panel_mesh
	var panel_material := StandardMaterial3D.new()
	panel_material.albedo_color = Color(0.035, 0.055, 0.075)
	panel_material.metallic = 0.35
	panel_visual.material_override = panel_material
	panel.add_child(panel_visual)
	var panel_shape := CollisionShape3D.new()
	var panel_box := BoxShape3D.new()
	panel_box.size = panel_mesh.size
	panel_shape.shape = panel_box
	panel.add_child(panel_shape)
	tablet.add_child(panel)

	var viewport := SubViewport.new()
	viewport.name = "TabletViewport"
	viewport.size = Vector2i(640, 380)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tablet.add_child(viewport)
	var ui_root := Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui_root)
	var background := ColorRect.new()
	background.color = Color(0.025, 0.055, 0.075)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(background)
	_tablet_label = Label.new()
	_tablet_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tablet_label.offset_left = 18.0
	_tablet_label.offset_top = 14.0
	_tablet_label.offset_right = -18.0
	_tablet_label.offset_bottom = -12.0
	_tablet_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tablet_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tablet_label.add_theme_font_size_override("font_size", 17)
	_tablet_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.75))
	ui_root.add_child(_tablet_label)

	var screen := MeshInstance3D.new()
	screen.name = "TabletScreen"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.05, 0.82)
	screen.mesh = quad
	screen.position = Vector3(0.0, 0.3, 0.052)
	var screen_material := StandardMaterial3D.new()
	screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_material.albedo_texture = viewport.get_texture()
	screen.material_override = screen_material
	tablet.add_child(screen)

	_add_tablet_button(tablet, "PracticeLOTO", "1 · LOTO", Vector3(-0.6, -0.25, 0.1))
	_add_tablet_button(tablet, "PracticeVFD", "2 · VFD", Vector3(0.0, -0.25, 0.1))
	_add_tablet_button(tablet, "PracticeF002", "3 · F002", Vector3(0.6, -0.25, 0.1))
	_fault_previous_button = _add_tablet_button(tablet, "PreviousFault", "< FALLA", Vector3(-0.9, -0.55, 0.1))
	_fault_apply_button = _add_tablet_button(tablet, "ApplyFault", "APLICAR", Vector3(-0.3, -0.55, 0.1))
	_fault_next_button = _add_tablet_button(tablet, "NextFault", "FALLA >", Vector3(0.3, -0.55, 0.1))
	_reset_button = _add_tablet_button(tablet, "ResetPractice", "REINICIAR", Vector3(0.9, -0.55, 0.1))
	_scenario_previous_button = _add_tablet_button(tablet, "ScenarioPrevious", "< ESCENARIO", Vector3(-0.9, -0.82, 0.1))
	_scenario_apply_button = _add_tablet_button(tablet, "ScenarioApply", "APLICAR ESC.", Vector3(-0.3, -0.82, 0.1))
	_scenario_next_button = _add_tablet_button(tablet, "ScenarioNext", "ESCENARIO >", Vector3(0.3, -0.82, 0.1))
	_random_exam_button = _add_tablet_button(tablet, "RandomExam", "EXAMEN ALEATORIO", Vector3(0.9, -0.82, 0.1))
	_repair_probe_button = _add_tablet_button(tablet, "RepairProbe", "REEMPLAZAR PUNTAS", Vector3(-0.98, -1.08, 0.1))
	_repair_f1_button = _add_tablet_button(tablet, "RepairF1", "REPONER F1", Vector3(-0.49, -1.08, 0.1))
	_repair_km1_button = _add_tablet_button(tablet, "RepairKM1", "DESENCLAVAR KM1", Vector3(0.0, -1.08, 0.1))
	_repair_pe_button = _add_tablet_button(tablet, "RepairPE", "RECONECTAR PE", Vector3(0.49, -1.08, 0.1))
	_repair_analog_button = _add_tablet_button(tablet, "RepairAnalog", "REPARAR LAZO 0-10V", Vector3(0.98, -1.08, 0.1))
	_repair_f002_button = _add_tablet_button(tablet, "RepairF002", "REARMAR Q3", Vector3(0.0, -1.32, 0.1))
	for index: int in range(_practice_buttons.size()):
		_practice_buttons[index].activated.connect(_select_practice.bind(index))
	_fault_previous_button.activated.connect(_cycle_fault.bind(-1))
	_fault_apply_button.activated.connect(_activate_fault)
	_fault_next_button.activated.connect(_cycle_fault.bind(1))
	_reset_button.activated.connect(_restart_practice)
	_scenario_previous_button.activated.connect(_cycle_scenario.bind(-1))
	_scenario_apply_button.activated.connect(_apply_selected_scenario)
	_scenario_next_button.activated.connect(_cycle_scenario.bind(1))
	_random_exam_button.activated.connect(_activate_random_exam)
	_repair_probe_button.activated.connect(_repair_probe)
	_repair_f1_button.activated.connect(_repair_f1)
	_repair_km1_button.activated.connect(_repair_km1)
	_repair_pe_button.activated.connect(_repair_pe)
	_repair_analog_button.activated.connect(_repair_analog)
	_repair_f002_button.activated.connect(_repair_f002)

func _add_tablet_button(parent: Node3D, node_name: String, caption: String, button_position: Vector3) -> VRButton:
	var button := BUTTON_SCENE.instantiate() as VRButton
	button.name = node_name
	button.position = button_position
	button.caption = caption
	parent.add_child(button)
	if node_name.begins_with("Practice"):
		_practice_buttons.append(button)
	return button

func _select_practice(index: int) -> void:
	selected_practice = index
	elapsed_seconds = 0.0
	_diagnostic = "Siga el checklist y confirme cada paso en el equipo."
	_vfd_has_run = false
	_vfd_stopped_after_run = false
	_hazard_counts.clear()
	_coaching_message = ""
	_coaching_attempt = 0
	_meter_proven_before = false
	_meter_proven_after = false
	_exam_hidden = false
	_exam_completed = false
	_exam_reveal_name = ""
	_update_tablet()

func _activate_fault() -> void:
	var scenario: StringName = FAULT_SCENARIOS[_fault_selection_index]
	electrical.set_fault_scenario(scenario)
	if scenario == &"f002" and electrical.f002_active:
		selected_practice = Practice.F002
		elapsed_seconds = 0.0
		_diagnostic = "F002 activada: Q3 disparado. Inicie el aislamiento seguro."
	elif electrical.active_fault_scenario == scenario:
		_diagnostic = "Falla activa: %s. Diagnostique con el multímetro y el procedimiento seguro." % FAULT_LABELS[_fault_selection_index]
	else:
		_diagnostic = "Falla desactivada. Seleccione otra o reinicie la práctica."
	_update_tablet()

func _cycle_fault(direction: int) -> void:
	_fault_selection_index = posmod(_fault_selection_index + direction, FAULT_SCENARIOS.size())
	_diagnostic = "Escenario seleccionado: %s." % FAULT_LABELS[_fault_selection_index]
	_update_tablet()

func _cycle_scenario(direction: int) -> void:
	_scenario_index = posmod(_scenario_index + direction, _scenario_ids.size())
	_exam_hidden = false
	_exam_completed = false
	var id := _scenario_ids[_scenario_index]
	_diagnostic = "Escenario seleccionado: %s." % str(ElectricalSystemController.SCENARIOS[id].get(&"label", id))
	_update_tablet()

func _apply_selected_scenario() -> void:
	var id := _scenario_ids[_scenario_index]
	_exam_hidden = false
	_exam_completed = false
	elapsed_seconds = 0.0
	electrical.reset_system()
	electrical.apply_scenario(id)
	electrical.active_fault_scenario = id if id != &"nominal" else &""
	_diagnostic = "Escenario activo: %s." % str(ElectricalSystemController.SCENARIOS[id].get(&"label", id))
	_update_tablet()

func _activate_random_exam() -> void:
	var selected := electrical.apply_random_failure_exam()
	_scenario_index = _scenario_ids.find(selected)
	_exam_hidden = true
	_exam_completed = false
	_exam_reveal_name = ""
	elapsed_seconds = 0.0
	_diagnostic = "MODO EXAMEN: Diagnostica y resuelve la falla de forma segura"
	_update_tablet()

func _repair_safety_gate(action_name: String) -> bool:
	if electrical.is_main_power_on:
		electrical.trigger_hazard(
			"Intento de reparación %s con el MCCB energizado." % action_name,
			"Baje el MCCB, mida 0 V y aplique el candado LOTO antes de intervenir."
		)
		return false
	if not electrical._zero_voltage_verified:
		electrical.trigger_hazard(
			"Intento de reparación %s sin verificación de 0 V." % action_name,
			"Mida L1, L2 y L3 contra N/PE y confirme las tres lecturas en cero."
		)
		return false
	if not electrical.is_loto_locked:
		electrical.trigger_hazard(
			"Intento de reparación %s sin bloqueo LOTO." % action_name,
			"Aplicando el candado y la tarjeta antes de abrir o reparar el tablero."
		)
		return false
	return true

func _complete_exam_repair(name: String, measurements: String) -> void:
	if _exam_hidden:
		_exam_hidden = false
		_exam_reveal_name = name
		_exam_completed = true
		_diagnostic = "FALLA REVELADA: %s\n%s\nTiempo detenido: %02d:%02d" % [
			name,
			measurements,
			int(elapsed_seconds / 60.0),
			int(elapsed_seconds) % 60
		]
	_update_tablet()

func _repair_probe() -> void:
	meter.replace_red_probe()
	electrical.set_scenario_var(&"probe_red_damaged", false)
	_diagnostic = "Puntas reemplazadas. Repita Live-Dead-Live en una fuente viva y muerta."
	if _exam_hidden and electrical.hidden_exam_scenario == &"false_zero_probe":
		_complete_exam_repair(
			"Falso cero por punta roja dañada",
			"Prueba Live-Dead-Live: falla el 220 V conocido y muestra 0 V."
		)
	_update_tablet()

func _repair_f1() -> void:
	if not _repair_safety_gate("del fusible F1"):
		return
	electrical.set_scenario_var(&"fuse_f1_blown", false)
	electrical.active_fault_scenario = &""
	_diagnostic = "F1 repuesto con aislamiento y LOTO verificados."
	if _exam_hidden and electrical.hidden_exam_scenario == &"f1_blown_live_power":
		_complete_exam_repair(
			"Fusible F1 abierto",
			"Potencia 380 V presente; control 24 V ausente; continuidad OL en F1."
		)
	_update_tablet()

func _repair_km1() -> void:
	if not _repair_safety_gate("del contactor KM1"):
		return
	electrical.set_scenario_var(&"km1_welded", false)
	electrical.active_fault_scenario = &""
	_diagnostic = "KM1 desenclavado y reemplazado con aislamiento y LOTO verificados."
	if _exam_hidden and electrical.hidden_exam_scenario == &"km1_welded":
		_complete_exam_repair(
			"Contactor KM1 soldado",
			"T1-T3 permanecen vivos después de STOP; caida el MCCB elimina la tensión."
		)
	_update_tablet()

func _repair_pe() -> void:
	if not _repair_safety_gate("de la tierra PE"):
		return
	electrical.set_scenario_var(&"pe_connected", true)
	electrical.active_fault_scenario = &""
	_diagnostic = "PE reconectado con aislamiento y LOTO verificados."
	if _exam_hidden and electrical.hidden_exam_scenario == &"floating_pe":
		_complete_exam_repair(
			"Tierra flotante PE desconectada",
			"Fase-PE = 0 V engañoso; fase-N = 220 V real."
		)
	_update_tablet()

func _repair_analog() -> void:
	if not _repair_safety_gate("del lazo analógico 0-10 V"):
		return
	electrical.set_scenario_var(&"vfd_analog_ref_open", false)
	electrical.active_fault_scenario = &""
	_diagnostic = "Lazo 0-10 V reparado con aislamiento y LOTO verificados."
	if _exam_hidden and electrical.hidden_exam_scenario == &"analog_ref_open":
		_complete_exam_repair(
			"Circuito analógico 0-10 V abierto",
			"VFD en RUN con señal 0 V DC y frecuencia de salida 0.0 Hz."
		)
	_update_tablet()

func _repair_f002() -> void:
	if not _repair_safety_gate("de la protección Q3"):
		return
	electrical.set_scenario_var(&"q3_tripped", false)
	electrical.set_scenario_var(&"f002_active", false)
	electrical.f002_active = false
	electrical.f002_step = ElectricalSystemController.F002Step.INACTIVE
	electrical.active_fault_scenario = &""
	_diagnostic = "Q3 rearme seguro completado."
	if _exam_hidden and electrical.hidden_exam_scenario == &"f002_trip":
		_complete_exam_repair(
			"Falla térmica/magnética F002",
			"Q3 TRIP; secuencia exigió MCCB OFF, 0 V, LOTO y rearme."
		)
	_update_tablet()

func _restart_practice() -> void:
	electrical.reset_system()
	vfd.reset_vfd()
	meter.reset_meter()
	evaluation.reset_evaluation()
	elapsed_seconds = 0.0
	_diagnostic = "Práctica reiniciada. El MCCB está energizado y los interruptores listos."
	_vfd_has_run = false
	_vfd_stopped_after_run = false
	_hazard_counts.clear()
	_coaching_message = ""
	_coaching_attempt = 0
	_meter_proven_before = false
	_meter_proven_after = false
	_exam_hidden = false
	_exam_completed = false
	_exam_reveal_name = ""
	_update_tablet()

## Partida nueva con semilla: reinicia la práctica y oculta qué falla salió.
func start_seeded_practice(value: int, advanced: bool = false, forced: StringName = &"") -> void:
	var scenarios := electrical.set_seed(value, forced, advanced)
	_restart_practice()
	electrical.apply_scenario(scenarios[0])
	_scenario_index = _scenario_ids.find(scenarios[0])
	_exam_hidden = scenarios[0] != &"nominal"
	electrical.hidden_exam_scenario = scenarios[0] if _exam_hidden else &""
	_diagnostic = "SEED %d. Inspeccione, mida y diagnostique de forma segura." % value
	_update_tablet()

func _on_power_state_changed(_is_powered: bool) -> void:
	_update_tablet()

func _on_loto_applied(_success: bool) -> void:
	_update_tablet()

func _on_electrical_state_changed() -> void:
	_update_tablet()

func _on_safety_event(reason: String, corrective_action: String) -> void:
	var attempt := int(_hazard_counts.get(reason, 0)) + 1
	_hazard_counts[reason] = attempt
	_diagnostic = "RIESGO: %s\nCORRECCIÓN: %s" % [reason, corrective_action]
	if attempt >= 2:
		_coaching_message = _coaching_for_hazard(reason)
		_coaching_attempt = attempt
	_update_tablet()

func _coaching_for_hazard(reason: String) -> String:
	var normalized := reason.to_lower()
	var coaching := "Deténgase, lea el paso activo de la tablet y repita la maniobra en el orden indicado."
	if normalized.contains("f1") or normalized.contains("fusible"):
		coaching = "Aísle, verifique 0 V y mida continuidad entre F1 · ENTRADA y F1 · SALIDA."
	elif normalized.contains("l2"):
		coaching = "Compare L1-L2, L2-L3 y L1-L3; luego mida cada fase contra N."
	elif normalized.contains("punta") or normalized.contains("instrumento"):
		coaching = "Inspeccione las puntas y repita Live-Dead-Live en una fuente conocida."
	elif normalized.contains("multímetro") or normalized.contains("tensión") or normalized.contains("fase"):
		coaching = "Compruebe COM, VΩ y el rango. Para LOTO pruebe el instrumento antes/después y mida L1/L2/L3 contra N/PE."
	elif normalized.contains("loto") or normalized.contains("bloqueo"):
		coaching = "Retire el candado solo con el circuito aislado; mida fase contra N/PE antes de aplicarlo."
	elif normalized.contains("q3") or normalized.contains("rearme"):
		coaching = "Siga F002: MCCB OFF, 0 V, LOTO, Q3 ON, retire LOTO, MCCB ON y RESET."
	elif normalized.contains("arranque") or normalized.contains("vfd"):
		coaching = "Confirme MCCB y Q1–Q3 en ON, sin LOTO/F002, y seleccione una frecuencia mayor que 0 Hz."
	return coaching

func _on_f002_activated() -> void:
	_diagnostic = "F002: Q3 en TRIP. Desenergice, mida 0 V, aplique LOTO y complete el rearme seguro."
	_update_tablet()

func _on_f002_cleared() -> void:
	_diagnostic = "F002 despejada. Secuencia de rearme segura completada."
	_update_tablet()

func _on_frequency_changed(_frequency_hz: float) -> void:
	_update_tablet()

func _on_running_changed(is_running: bool) -> void:
	if is_running:
		_vfd_has_run = true
	elif _vfd_has_run and electrical.can_start_vfd():
		_vfd_stopped_after_run = true
	_update_tablet()

func _on_phase_measurement_validated(
	phase_id: StringName,
	reading: float,
	correct_test_points: bool
) -> void:
	var waiting_for_loto_measurement := (
		selected_practice == Practice.LOTO
		and (
			evaluation.current_step == EvaluationManager.Step.MEASURE_ZERO
			or evaluation.current_step == EvaluationManager.Step.APPLY_LOTO
		)
	)
	var waiting_for_f002_measurement := (
		selected_practice == Practice.F002
		and electrical.f002_step == ElectricalSystemController.F002Step.VERIFY_ZERO
	)
	if not waiting_for_loto_measurement and not waiting_for_f002_measurement:
		return
	if not correct_test_points:
		_diagnostic = "Medición no válida en %s: punta roja en esa fase y negra en N/PE." % phase_id
	elif absf(reading) > 0.1:
		_diagnostic = "Se detecta tensión: %.1f V AC. No aplique LOTO; desenergice y vuelva a medir." % reading
	else:
		var verified_count := (
			evaluation._verified_phases.size()
			if waiting_for_loto_measurement
			else electrical._verified_zero_phases.size()
		)
		_diagnostic = "0 V confirmado en %s (%d/3)." % [phase_id, verified_count]
		if verified_count < 3:
			_diagnostic += " Mida las fases restantes contra N/PE."
		elif waiting_for_loto_measurement:
			_diagnostic += " Ahora aplique el bloqueo LOTO."
		else:
			_diagnostic += " Aplique LOTO antes de rearmar Q3."
	_update_tablet()

func _on_meter_proof_validated(reading: float, valid: bool) -> void:
	if not valid:
		_diagnostic = "Prueba del instrumento fallida: revise el modo V~ AC, borne COM y cables."
	elif (
		not _meter_proven_before
		and evaluation.current_step == EvaluationManager.Step.POWER_OFF
	):
		_meter_proven_before = true
		_diagnostic = "Multímetro verificado antes del trabajo: %.1f V AC. Continúe con MCCB OFF." % reading
	elif evaluation.current_step == EvaluationManager.Step.COMPLETED:
		_meter_proven_after = true
		_diagnostic = "Multímetro verificado de nuevo: %.1f V AC. Procedimiento completado." % reading
	else:
		_diagnostic = "La prueba es válida, pero complete el paso de seguridad activo antes de continuar."
	_update_tablet()

func _on_loto_completed() -> void:
	_diagnostic = "Práctica LOTO completada: energía aislada y bloqueo verificado."
	_update_tablet()

func _update_tablet() -> void:
	if _tablet_label == null:
		return
	if tablet_override.is_valid():
		var text: String = tablet_override.call()
		# La letra crece cuando hay pocas líneas y se ajusta para que el reporte quepa.
		_tablet_label.add_theme_font_size_override("font_size", clampi(int(250.0 / float(text.count("\n") + 1)), 14, 22))
		_tablet_label.text = text
		return
	var lines := PackedStringArray(["TALLER ELÉCTRICO · PRÁCTICAS"])
	if _exam_hidden:
		lines.append("MODO EXAMEN: Diagnostica y resuelve la falla de forma segura")
	else:
		lines.append("ESCENARIO: %s" % str(ElectricalSystemController.SCENARIOS.get(
			_scenario_ids[_scenario_index],
			{&"label": "Escenario"}
		).get(&"label", "Escenario")))
	lines.append("PUNTAS: negra COM · roja VΩ. Nunca use 10 A en paralelo.")
	lines.append("FALLA: %s%s" % [
		FAULT_LABELS[_fault_selection_index],
		" · ACTIVA" if electrical.active_fault_scenario == FAULT_SCENARIOS[_fault_selection_index] else ""
	])
	if electrical.emergency_stop_active:
		lines.append("SEGURIDAD: emergencia enclavada; gire el aro para rearmar 24 V DC.")
	if electrical.f1_open and not _exam_hidden:
		lines.append("DIAGNÓSTICO: compare F1 entrada/salida en continuidad (circuito aislado).")
	if electrical.f2_open and not _exam_hidden:
		lines.append("DIAGNÓSTICO: F2 abierto; la unidad de prueba está aislada.")
	if electrical.phase_l2_open and not _exam_hidden:
		lines.append("DIAGNÓSTICO: compare tensiones entre fases y cada fase contra N.")
	if meter.instrument_fault != Multimeter.InstrumentFault.NONE:
		lines.append("INSTRUMENTO: punta roja abierta; la prueba Live-Dead-Live debe fallar.")
	match selected_practice:
		Practice.LOTO:
			lines.append("1 · DESENERGIZACIÓN Y BLOQUEO LOTO")
			lines.append(_mark(evaluation.cabinet_opened_for_procedure) + " Puerta del gabinete abierta")
			lines.append(_mark(_meter_proven_before) + " Instrumento probado antes (24 V AC)")
			lines.append(_mark(not electrical.is_main_power_on) + " MCCB en OFF")
			lines.append(_mark(evaluation._verified_phases.size() == 3) + " 0 V en L1, L2 y L3 contra N/PE")
			lines.append(_mark(electrical.is_loto_locked) + " Candado aplicado")
			lines.append(_mark(_meter_proven_after) + " Instrumento probado después (24 V AC)")
		Practice.VFD:
			lines.append("2 · ARRANQUE Y CONTROL DE VELOCIDAD")
			lines.append(_mark(electrical.is_main_power_on) + " MCCB en ON")
			lines.append(_mark(_breaker_on("Q1") and _breaker_on("Q2") and _breaker_on("Q3")) + " Q1, Q2 y Q3 en ON")
			lines.append(_mark(vfd.frequency_hz > 0.0) + " Referencia de frecuencia > 0 Hz")
			lines.append(_mark(_vfd_has_run) + " Motor arrancado")
			lines.append(_mark(_vfd_stopped_after_run and is_zero_approx(vfd.output_frequency_hz)) + " Motor detenido")
			lines.append("Salida actual: %.1f Hz" % vfd.output_frequency_hz)
		Practice.F002:
			lines.append("3 · DIAGNÓSTICO Y REARME F002")
			lines.append(_mark(electrical.f002_active) + " F002 activa / secuencia de seguridad")
			lines.append("Paso: " + _f002_step_name())
			lines.append(
				_mark(electrical._verified_zero_phases.size() == 3)
				+ " 0 V verificado en L1/L2/L3"
			)
			lines.append("Q3: " + _breaker_state("Q3"))
			lines.append(_mark(not electrical.f002_active) + " Rearme VFD completado")
	lines.append("Tiempo: %02d:%02d" % [int(elapsed_seconds / 60.0), int(elapsed_seconds) % 60])
	lines.append("")
	lines.append("DIAGNÓSTICO")
	lines.append(_diagnostic)
	if not _coaching_message.is_empty():
		lines.append("AYUDA · intento %d: %s" % [_coaching_attempt, _coaching_message])
	lines.append("")
	lines.append("SELECTOR DE FALLAS: < FALLA · APLICAR · FALLA >")
	lines.append("SIGUIENTE: " + _next_instruction())
	_tablet_label.text = "\n".join(lines)

func set_exam_hidden(hidden: bool) -> void:
	_exam_hidden = hidden
	electrical.state_changed.emit()

func stop_timer() -> void:
	_exam_completed = true

func refresh_tablet() -> void:
	_update_tablet()

func repair_safety_gate(action_name: String) -> bool:
	return _repair_safety_gate(action_name)

func is_exam_hidden() -> bool:
	return _exam_hidden

## Objetivo breve para el HUD; en examen no delata la falla.
func current_objective() -> String:
	if _exam_hidden:
		return "EXAMEN · Diagnostique, aísle y repare de forma segura."
	return "OBJETIVO · " + _next_instruction()

func _next_instruction() -> String:
	var fault_instruction := "" if _exam_hidden else str(FAULT_INSTRUCTIONS.get(electrical.active_fault_scenario, ""))
	if not fault_instruction.is_empty():
		return fault_instruction
	if electrical.emergency_stop_active:
		return "Gire el aro de emergencia para restablecer 24 V DC antes de rearmar."
	match selected_practice:
		Practice.LOTO:
			match evaluation.current_step:
				EvaluationManager.Step.OPEN_DOOR:
					return "Abra la puerta del gabinete."
				EvaluationManager.Step.PROVE_METER_BEFORE:
					return "Mida la fuente de prueba 24 V AC y compruebe el multímetro."
				EvaluationManager.Step.POWER_OFF:
					return "Baje el MCCB a OFF."
				EvaluationManager.Step.MEASURE_ZERO:
					return "Compruebe L1, L2 y L3 contra N/PE hasta confirmar 0 V en todas."
				EvaluationManager.Step.APPLY_LOTO:
					return "Acople el candado y su tarjeta al MCCB."
				EvaluationManager.Step.PROVE_METER_AFTER:
					return "Repita la prueba del multímetro en 24 V AC."
				_:
					return "Práctica LOTO completada."
		Practice.VFD:
			if electrical.is_loto_locked:
				return "Retire el bloqueo LOTO de forma segura."
			if not electrical.can_start_vfd():
				return "Compruebe MCCB, Q1, Q2 y Q3 en ON."
			if vfd.frequency_hz <= 0.0:
				return "Ajuste una frecuencia con +."
			if vfd.running:
				return "Pulse PARADA / STOP y observe la rampa."
			if _vfd_has_run and not is_zero_approx(vfd.output_frequency_hz):
				return "Espere a que el rotor termine de frenar."
			if _vfd_has_run and _vfd_stopped_after_run:
				return "Actividad completada."
			return "Pulse ARRANCAR / RUN."
		Practice.F002:
			return _f002_step_name() + "."
	return "Seleccione una actividad."

func _mark(done: bool) -> String:
	return "[OK]" if done else "[  ]"

func _breaker_on(node_name: String) -> bool:
	var breaker := electrical.get_parent().get_node_or_null(node_name) as ElectricalBreaker
	return breaker != null and breaker.state == ElectricalBreaker.State.ON

func _breaker_state(node_name: String) -> String:
	var breaker := electrical.get_parent().get_node_or_null(node_name) as ElectricalBreaker
	if breaker == null:
		return "NO DISPONIBLE"
	match breaker.state:
		ElectricalBreaker.State.ON:
			return "ON"
		ElectricalBreaker.State.TRIP:
			return "TRIP"
		_:
			return "OFF"

func _f002_step_name() -> String:
	match electrical.f002_step:
		ElectricalSystemController.F002Step.SWITCH_OFF:
			return "Bajar MCCB a OFF"
		ElectricalSystemController.F002Step.VERIFY_ZERO:
			return "Verificar 0 V AC en L1, L2 y L3 contra N/PE"
		ElectricalSystemController.F002Step.APPLY_LOTO:
			return "Aplicar bloqueo LOTO"
		ElectricalSystemController.F002Step.REARM_Q3:
			return "Rearmar Q3 a ON"
		ElectricalSystemController.F002Step.REMOVE_LOTO:
			return "Retirar candado LOTO"
		ElectricalSystemController.F002Step.SWITCH_ON:
			return "Subir MCCB a ON"
		ElectricalSystemController.F002Step.RESET_VFD:
			return "Pulsar REARME / RESET"
		_:
			return "Completo"
