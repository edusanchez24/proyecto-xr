class_name EvaluationManager
extends Node

signal completed
signal penalized(points: int, reason: String)

@export var system_controller: ElectricalSystemController
@export var multimeter: Multimeter
@export var status_label: Label3D
@export var cabinet_door: ElectricalCabinetDoor

enum Step { OPEN_DOOR, PROVE_METER_BEFORE, POWER_OFF, MEASURE_ZERO, APPLY_LOTO, PROVE_METER_AFTER, COMPLETED }
var current_step: Step = Step.OPEN_DOOR
var cabinet_opened_for_procedure: bool = false
var _verified_phases: Dictionary[StringName, bool] = {}
## Cada medición real del usuario, para validar objetivos y armar el reporte final.
var measurement_log: Array[Dictionary] = []
var safety_score: int = 100
var infractions: Array[String] = []

func _ready() -> void:
	if system_controller != null:
		system_controller.power_state_changed.connect(_on_power_changed)
		system_controller.loto_applied.connect(_on_loto_applied)
		system_controller.arc_flash_triggered.connect(_on_hazard)
	if multimeter != null:
		multimeter.meter_proof_validated.connect(_on_meter_proof_validated)
		multimeter.phase_measurement_validated.connect(_on_phase_measurement_validated)
	if multimeter != null:
		multimeter.measurement_taken.connect(_on_measurement_taken)
	if cabinet_door != null:
		cabinet_door.opened_changed.connect(_on_door_opened_changed)
	_update_ui()

func _on_measurement_taken(red: Area3D, black: Area3D, mode_name: String, value: String) -> void:
	measurement_log.append({
		&"time_ms": Time.get_ticks_msec(),
		&"red": str(red.name),
		&"black": str(black.name),
		&"mode": mode_name,
		&"value": value
	})

func _on_door_opened_changed(opened: bool) -> void:
	if not opened or current_step != Step.OPEN_DOOR:
		return
	cabinet_opened_for_procedure = true
	current_step = Step.PROVE_METER_BEFORE
	_update_ui()

func _on_meter_proof_validated(_reading: float, valid: bool) -> void:
	if not valid:
		if current_step == Step.PROVE_METER_BEFORE or current_step == Step.PROVE_METER_AFTER:
			if status_label != null:
				status_label.text = "PRUEBA FALLIDA\nRevise el modo V~ AC, el borne COM y ambas puntas."
		return
	if current_step == Step.PROVE_METER_BEFORE:
		current_step = Step.POWER_OFF
		if system_controller != null and not system_controller.is_main_power_on:
			current_step = Step.MEASURE_ZERO
	elif current_step == Step.PROVE_METER_AFTER:
		current_step = Step.COMPLETED
		completed.emit()
	_update_ui()

func _on_power_changed(is_powered: bool) -> void:
	if current_step == Step.POWER_OFF and not is_powered:
		_verified_phases.clear()
		current_step = Step.MEASURE_ZERO
		_update_ui()

func _on_phase_measurement_validated(
	phase_id: StringName,
	reading: float,
	correct_test_points: bool
) -> void:
	if current_step != Step.MEASURE_ZERO:
		return
	if not correct_test_points or not is_zero_approx(reading):
		_verified_phases.clear()
		_update_ui()
		return
	if phase_id == &"L1" or phase_id == &"L2" or phase_id == &"L3":
		_verified_phases[phase_id] = true
	if _verified_phases.size() == 3:
		current_step = Step.APPLY_LOTO
	_update_ui()

func _on_loto_applied(success: bool) -> void:
	if current_step == Step.APPLY_LOTO and success:
		current_step = Step.PROVE_METER_AFTER
		_update_ui()

## Descuenta puntaje de seguridad y deja registro de la causa.
func penalize(points: int, reason: String) -> void:
	safety_score = maxi(0, safety_score - points)
	infractions.append(reason)
	penalized.emit(points, reason)

func _on_hazard(reason: String) -> void:
	penalize(10, reason)
	if status_label != null:
		status_label.text = "ERROR CRÍTICO: " + reason + "\nCorrija la condición y continúe."

func _update_ui() -> void:
	if status_label == null:
		return
	match current_step:
		Step.OPEN_DOOR:
			status_label.text = "LOTO 1/6\nAbra la puerta del gabinete eléctrico."
		Step.PROVE_METER_BEFORE:
			status_label.text = "LOTO 2/6\nPruebe el multímetro en la fuente de referencia 24 V AC."
		Step.POWER_OFF:
			status_label.text = "LOTO 3/6\nBaje el MCCB y confirme que quede en OFF."
		Step.MEASURE_ZERO:
			status_label.text = (
				"LOTO 4/6\nMida 0.0 V AC fase-N/PE: L1 %s · L2 %s · L3 %s."
				% [
					"OK" if _verified_phases.has(&"L1") else "pendiente",
					"OK" if _verified_phases.has(&"L2") else "pendiente",
					"OK" if _verified_phases.has(&"L3") else "pendiente"
				]
			)
		Step.APPLY_LOTO:
			status_label.text = "LOTO 5/6\nColoque el candado y la tarjeta en el MCCB."
		Step.PROVE_METER_AFTER:
			status_label.text = "LOTO 6/6\nVuelva a probar el multímetro en la fuente de referencia."
		Step.COMPLETED:
			status_label.text = "LOTO COMPLETADO\nCircuito bloqueado y verificado."

func reset_evaluation() -> void:
	current_step = Step.OPEN_DOOR
	cabinet_opened_for_procedure = false
	_verified_phases.clear()
	measurement_log.clear()
	safety_score = 100
	infractions.clear()
	if cabinet_door != null:
		cabinet_door.set_open(false)
	_update_ui()
