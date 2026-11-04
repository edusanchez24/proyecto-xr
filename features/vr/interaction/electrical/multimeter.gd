class_name Multimeter
extends VRGrabbable

signal reading_changed(reading: float, grounded: bool)

@export var display_label: Label3D
@export var red_probe_area: Area3D
@export var black_probe_area: Area3D

var positive_voltage: float = 0.0
var negative_voltage: float = 0.0
var is_black_grounded: bool = false
var _red_source: Area3D

func _ready() -> void:
	super._ready()
	if red_probe_area != null:
		red_probe_area.area_entered.connect(_on_red_probe_entered)
		red_probe_area.area_exited.connect(_on_red_probe_exited)
	if black_probe_area != null:
		black_probe_area.area_entered.connect(_on_black_probe_entered)
		black_probe_area.area_exited.connect(_on_black_probe_exited)
	_update_reading()

func _physics_process(delta: float) -> void:
	_update_reading()

func _on_red_probe_entered(area: Area3D) -> void:
	if area.is_in_group(&"voltage_source"):
		_red_source = area
		positive_voltage = float(area.get_meta(&"active_voltage", 0.0))

func _on_red_probe_exited(area: Area3D) -> void:
	if area == _red_source:
		_red_source = null
		positive_voltage = 0.0

func _on_black_probe_entered(area: Area3D) -> void:
	if area.is_in_group(&"ground_point"):
		is_black_grounded = true
		negative_voltage = float(area.get_meta(&"active_voltage", 0.0))

func _on_black_probe_exited(area: Area3D) -> void:
	if area.is_in_group(&"ground_point"):
		is_black_grounded = false
		negative_voltage = 0.0

func _update_reading() -> void:
	var reading := positive_voltage - negative_voltage if is_black_grounded else 0.0
	if display_label != null:
		display_label.text = ("%.1f V AC" % reading) if is_black_grounded else "--- V"
	reading_changed.emit(reading, is_black_grounded)

func get_reading() -> float:
	return positive_voltage - negative_voltage if is_black_grounded else 0.0

func reset_meter() -> void:
	positive_voltage = 0.0
	negative_voltage = 0.0
	is_black_grounded = false
	_red_source = null
	_update_reading()
