class_name ElectricalCabinetDoor
extends AnimatableBody3D

signal opened_changed(opened: bool)

@export_range(45.0, 140.0) var open_angle_degrees: float = 105.0
@export_range(0.1, 3.0) var duration: float = 0.8
@export var state_label: Label3D

var opened: bool = false
var _closed_rotation: float
var _tween: Tween

func _ready() -> void:
	_closed_rotation = rotation.y

func set_open(new_opened: bool) -> void:
	if opened == new_opened:
		return
	opened = new_opened
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var target_angle := _closed_rotation - deg_to_rad(open_angle_degrees) * (1.0 if opened else 0.0)
	_tween.tween_property(self, "rotation:y", target_angle, duration).set_trans(Tween.TRANS_SINE)
	if state_label != null:
		state_label.text = "PUERTA ABIERTA" if opened else "PUERTA CERRADA"
	opened_changed.emit(opened)

func toggle_open() -> void:
	set_open(not opened)

func use(_anchor: Node3D) -> void:
	toggle_open()

func get_prompt() -> String:
	return "Puerta del gabinete · Clic: " + ("cerrar" if opened else "abrir")
