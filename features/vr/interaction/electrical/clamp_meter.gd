class_name ClampMeter
extends VRGrabbable

@export var reading_display: Label3D
@export var jaw_left: Node3D
@export var jaw_right: Node3D
@export var jaw_sensor: Area3D

var jaws_closed: bool = false
## Escala de la pinza; las mordazas fijan su posición al animarse.
var visual_scale: float = 1.0
var _target_conductor: Area3D
var _manual_target: bool = false

func _ready() -> void:
	super._ready()
	if jaw_sensor != null:
		jaw_sensor.area_entered.connect(_on_sensor_area_entered)
	_update_jaws()
	_update_reading()

func _physics_process(_delta: float) -> void:
	if not jaws_closed:
		_target_conductor = null
		_manual_target = false
	elif not _manual_target and jaw_sensor != null:
		_target_conductor = null
		for area: Area3D in jaw_sensor.get_overlapping_areas():
			if area.is_in_group(&"current_carrying_conductor"):
				_target_conductor = area
				break
	_update_reading()

func use(_anchor: Node3D) -> void:
	set_jaws_closed(not jaws_closed)

func set_jaws_closed(closed: bool) -> void:
	jaws_closed = closed
	_manual_target = false
	if not closed:
		_target_conductor = null
	_update_jaws()
	_update_reading()

func set_measurement_target(target: Node) -> void:
	_manual_target = false
	_target_conductor = null
	if target is Area3D and (target as Area3D).is_in_group(&"current_carrying_conductor"):
		_target_conductor = target as Area3D
		_manual_target = true
	_update_reading()

func get_reading() -> float:
	if not jaws_closed or not is_instance_valid(_target_conductor):
		return 0.0
	return float(_target_conductor.get_meta(&"active_current_a", 0.0))

func get_prompt() -> String:
	return "Pinza amperimétrica · Espacio/Grip: tomar · E/Gatillo: abrir o cerrar mordaza"

func _on_sensor_area_entered(area: Area3D) -> void:
	if jaws_closed and area.is_in_group(&"current_carrying_conductor"):
		_target_conductor = area
		_manual_target = false
		_update_reading()

func _update_jaws() -> void:
	if jaw_left == null or jaw_right == null:
		return
	var closed_offset := 0.0 if jaws_closed else 0.055
	jaw_left.position.x = (-0.07 - closed_offset) * visual_scale
	jaw_right.position.x = (0.07 + closed_offset) * visual_scale

func _update_reading() -> void:
	if reading_display == null:
		return
	if not jaws_closed:
		reading_display.text = "ABRIR"
		reading_display.modulate = Color(0.65, 0.85, 0.9)
	elif not is_instance_valid(_target_conductor):
		reading_display.text = "--- A"
		reading_display.modulate = Color(0.65, 0.85, 0.9)
	else:
		var current := get_reading()
		reading_display.text = "%.2f A AC" % current
		reading_display.modulate = Color(1.0, 0.2, 0.08) if current > 0.1 else Color(0.3, 1.0, 0.48)
