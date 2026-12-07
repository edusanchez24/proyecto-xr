class_name Multimeter
extends VRGrabbable

signal reading_changed(reading: float, grounded: bool)

enum Mode { OFF, AC_VOLTAGE, CONTINUITY }

@export var display_label: Label3D
@export var red_probe_area: Area3D
@export var black_probe_area: Area3D

var mode: Mode = Mode.AC_VOLTAGE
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

func cycle_mode() -> void:
	mode = (mode + 1) % Mode.size()
	_update_reading()

func set_desktop_probe_targets(source: Area3D, ground: Area3D) -> void:
	_red_source = source
	positive_voltage = float(source.get_meta(&"active_voltage", 0.0)) if source != null else 0.0
	is_black_grounded = source != null and ground != null
	negative_voltage = float(ground.get_meta(&"active_voltage", 0.0)) if is_black_grounded else 0.0
	_update_reading()

func clear_desktop_probe_targets() -> void:
	_red_source = null
	positive_voltage = 0.0
	negative_voltage = 0.0
	is_black_grounded = false
	_update_reading()

func _update_reading() -> void:
	if mode == Mode.OFF:
		if display_label != null:
			display_label.text = "OFF"
		return
	if mode == Mode.CONTINUITY:
		var continuity_found := is_black_grounded and is_zero_approx(positive_voltage - negative_voltage)
		if display_label != null:
			display_label.text = "CONTINUIDAD\nOK" if continuity_found else "CONTINUIDAD\n---"
		return
	var reading := positive_voltage - negative_voltage if is_black_grounded else 0.0
	if display_label != null:
		display_label.text = ("%.1f V AC" % reading) if is_black_grounded else "--- V"
	reading_changed.emit(reading, is_black_grounded)

func get_reading() -> float:
	return positive_voltage - negative_voltage if mode == Mode.AC_VOLTAGE and is_black_grounded else 0.0

func reset_meter() -> void:
	mode = Mode.AC_VOLTAGE
	positive_voltage = 0.0
	negative_voltage = 0.0
	is_black_grounded = false
	_red_source = null
	_update_reading()
