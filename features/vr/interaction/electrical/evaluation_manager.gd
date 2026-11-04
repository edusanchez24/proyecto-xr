class_name EvaluationManager
extends Node

signal completed

@export var system_controller: ElectricalSystemController
@export var multimeter: Multimeter
@export var status_label: Label3D

enum Step { POWER_OFF, MEASURE_ZERO, APPLY_LOTO, COMPLETED }
var current_step: Step = Step.POWER_OFF

func _ready() -> void:
	if system_controller != null:
		system_controller.power_state_changed.connect(_on_power_changed)
		system_controller.loto_applied.connect(_on_loto_applied)
		system_controller.arc_flash_triggered.connect(_on_hazard)
	if multimeter != null:
		multimeter.reading_changed.connect(_on_meter_reading)
	_update_ui()

func _on_power_changed(is_powered: bool) -> void:
	if current_step == Step.POWER_OFF and not is_powered:
		current_step = Step.MEASURE_ZERO
		_update_ui()

func _on_meter_reading(reading: float, grounded: bool) -> void:
	if current_step == Step.MEASURE_ZERO and grounded and is_zero_approx(reading):
		current_step = Step.APPLY_LOTO
		_update_ui()

func _on_loto_applied(success: bool) -> void:
	if current_step == Step.APPLY_LOTO and success:
		current_step = Step.COMPLETED
		_update_ui()
		completed.emit()

func _on_hazard(reason: String) -> void:
	if status_label != null:
		status_label.text = "ERROR CRÍTICO: " + reason + "\nCorrija la condición y continúe."

func _update_ui() -> void:
	if status_label == null:
		return
	match current_step:
		Step.POWER_OFF:
			status_label.text = "LOTO 1/3\nAbra el gabinete y baje el MCCB."
		Step.MEASURE_ZERO:
			status_label.text = "LOTO 2/3\nMida 0.0 V AC entre fase y tierra."
		Step.APPLY_LOTO:
			status_label.text = "LOTO 3/3\nColoque el candado en el MCCB."
		Step.COMPLETED:
			status_label.text = "LOTO COMPLETADO\nCircuito bloqueado y verificado."

func reset_evaluation() -> void:
	current_step = Step.POWER_OFF
	_update_ui()
