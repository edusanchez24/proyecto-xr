class_name WorkshopEnhancements
extends Node3D

const BUTTON_SCENE: PackedScene = preload("res://features/vr/interaction/vr_button.tscn")

enum Practice { LOTO, VFD, F002 }

@onready var electrical: ElectricalSystemController = get_parent().get_node("ElectricalController") as ElectricalSystemController
@onready var vfd: VFDController = get_parent().get_node("VFDController") as VFDController
@onready var meter: Multimeter = get_parent().get_node("Multimeter") as Multimeter
@onready var evaluation: EvaluationManager = get_parent().get_node("EvaluationManager") as EvaluationManager

var selected_practice: int = Practice.LOTO
var elapsed_seconds: float = 0.0
var _tablet_label: Label
var _practice_buttons: Array[VRButton] = []
var _fault_button: VRButton
var _reset_button: VRButton
var _diagnostic: String = "Seleccione una práctica en la tablet."
var _vfd_has_run: bool = false
var _vfd_stopped_after_run: bool = false
var _ui_refresh_time: float = 0.0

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
	meter.reading_changed.connect(_on_meter_reading)
	evaluation.completed.connect(_on_loto_completed)
	_update_tablet()

func _process(delta: float) -> void:
	elapsed_seconds += delta
	_ui_refresh_time -= delta
	if _ui_refresh_time <= 0.0:
		_ui_refresh_time = 0.25
		_update_tablet()

func _build_tablet() -> void:
	var table := StaticBody3D.new()
	table.name = "WorkshopTable"
	table.position = Vector3(2.15, -0.35, 0.5)
	table.collision_layer = 1
	table.collision_mask = 0
	var table_mesh := BoxMesh.new()
	table_mesh.size = Vector3(1.7, 0.1, 0.9)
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
	get_parent().add_child(table)

	var tablet := Node3D.new()
	tablet.name = "WorkshopTablet"
	tablet.position = Vector3(2.15, 0.4, 0.5)
	get_parent().add_child(tablet)
	var panel := StaticBody3D.new()
	panel.name = "TabletPanel"
	panel.collision_layer = 1
	panel.collision_mask = 0
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(1.75, 1.45, 0.08)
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
	_tablet_label.add_theme_font_size_override("font_size", 20)
	_tablet_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.75))
	ui_root.add_child(_tablet_label)

	var screen := MeshInstance3D.new()
	screen.name = "TabletScreen"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.38, 0.82)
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
	_fault_button = _add_tablet_button(tablet, "SimulateF002", "SIMULAR F002", Vector3(-0.3, -0.55, 0.1))
	_reset_button = _add_tablet_button(tablet, "ResetPractice", "REINICIAR", Vector3(0.3, -0.55, 0.1))
	for index: int in range(_practice_buttons.size()):
		_practice_buttons[index].activated.connect(_select_practice.bind(index))
	_fault_button.activated.connect(_activate_fault)
	_reset_button.activated.connect(_restart_practice)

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
	_update_tablet()

func _activate_fault() -> void:
	selected_practice = Practice.F002
	elapsed_seconds = 0.0
	_diagnostic = "F002 activada: Q3 disparado. Inicie el aislamiento seguro."
	electrical.activate_f002()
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
	_update_tablet()

func _on_power_state_changed(_is_powered: bool) -> void:
	_update_tablet()

func _on_loto_applied(_success: bool) -> void:
	_update_tablet()

func _on_electrical_state_changed() -> void:
	_update_tablet()

func _on_safety_event(reason: String, corrective_action: String) -> void:
	_diagnostic = "RIESGO: %s\nCORRECCIÓN: %s" % [reason, corrective_action]
	_update_tablet()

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
	elif _vfd_has_run:
		_vfd_stopped_after_run = true
	_update_tablet()

func _on_meter_reading(reading: float, grounded: bool) -> void:
	if selected_practice == Practice.LOTO and evaluation.current_step == EvaluationManager.Step.APPLY_LOTO:
		_diagnostic = "Tensión comprobada: %.1f V AC. Instale el bloqueo LOTO." % reading if grounded else "Mida entre fase y barra N/PE."
	elif selected_practice == Practice.F002 and grounded and is_zero_approx(reading):
		_diagnostic = "0 V confirmado. Aplique el candado LOTO antes de rearmar Q3."
	_update_tablet()

func _on_loto_completed() -> void:
	_diagnostic = "Práctica LOTO completada: energía aislada y bloqueo verificado."
	_update_tablet()

func _update_tablet() -> void:
	if _tablet_label == null:
		return
	var lines := PackedStringArray(["TALLER ELÉCTRICO · PRÁCTICAS"])
	match selected_practice:
		Practice.LOTO:
			lines.append("1 · DESENERGIZACIÓN Y BLOQUEO LOTO")
			lines.append(_mark(not electrical.is_main_power_on) + " MCCB en OFF")
			lines.append(_mark(evaluation.current_step >= EvaluationManager.Step.APPLY_LOTO) + " 0 V medido en fase y N/PE")
			lines.append(_mark(electrical.is_loto_locked) + " Candado aplicado")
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
			lines.append("Q3: " + _breaker_state("Q3"))
			lines.append(_mark(not electrical.f002_active) + " Rearme VFD completado")
	lines.append("Tiempo: %02d:%02d" % [int(elapsed_seconds / 60.0), int(elapsed_seconds) % 60])
	lines.append("")
	lines.append("DIAGNÓSTICO")
	lines.append(_diagnostic)
	_tablet_label.text = "\n".join(lines)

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
			return "Verificar 0 V AC"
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
