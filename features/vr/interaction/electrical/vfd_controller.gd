class_name VFDController
extends Node3D

signal frequency_changed(frequency_hz: float)
signal running_changed(running: bool)

@export var increase_button: VRButton
@export var decrease_button: VRButton
@export var run_button: VRButton
@export var reset_button: VRButton
@export var display_label: Label3D
@export_range(1.0, 120.0) var maximum_frequency_hz: float = 60.0
@export_range(0.5, 20.0) var frequency_step_hz: float = 5.0

var frequency_hz: float = 0.0
var running: bool = false

func _ready() -> void:
	if increase_button != null:
		increase_button.activated.connect(_increase_frequency)
	if decrease_button != null:
		decrease_button.activated.connect(_decrease_frequency)
	if run_button != null:
		run_button.activated.connect(_toggle_running)
	if reset_button != null:
		reset_button.activated.connect(reset_vfd)
	_update_display()

func _increase_frequency() -> void:
	set_frequency(frequency_hz + frequency_step_hz)

func _decrease_frequency() -> void:
	set_frequency(frequency_hz - frequency_step_hz)

func _toggle_running() -> void:
	running = not running
	running_changed.emit(running)
	_update_display()

func set_frequency(new_frequency_hz: float) -> void:
	frequency_hz = clampf(new_frequency_hz, 0.0, maximum_frequency_hz)
	frequency_changed.emit(frequency_hz)
	_update_display()

func _update_display() -> void:
	if display_label != null:
		display_label.text = "VFD\n%05.1f Hz\n%s" % [frequency_hz, "RUN" if running else "STOP"]

func reset_vfd() -> void:
	frequency_hz = 0.0
	running = false
	_update_display()
