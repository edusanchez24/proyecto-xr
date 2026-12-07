class_name ElectricalSystemController
extends Node3D

signal power_state_changed(is_powered: bool)
signal loto_applied(success: bool)
signal arc_flash_triggered(reason: String)

@onready var mccb_hinge: VRLever = $"../MCCB"
@onready var loto_receiver: Area3D = $"../LOTOReceiver"
@onready var loto_lock: VRGrabbable = $"../LOTOLock"

var is_main_power_on: bool = true
var is_loto_locked: bool = false
var _lock_hazard_reported: bool = false
var _rejecting_mccb: bool = false

func _ready() -> void:
	if mccb_hinge != null:
		mccb_hinge.value_changed.connect(_on_mccb_changed)
		mccb_hinge.set_value(1.0)
	if loto_receiver != null:
		loto_receiver.body_exited.connect(_on_loto_body_exited)
	_update_voltage_points()

func _physics_process(_delta: float) -> void:
	if loto_receiver == null or is_loto_locked:
		return
	for body: Node3D in loto_receiver.get_overlapping_bodies():
		if body == loto_lock and loto_lock != null and not is_instance_valid(loto_lock.held_by):
			_apply_loto()
			return

func _on_mccb_changed(value: float) -> void:
	var new_power_state := value > 0.5
	if is_loto_locked and new_power_state:
		if not _rejecting_mccb:
			_rejecting_mccb = true
			mccb_hinge.set_value(0.0)
			_rejecting_mccb = false
			trigger_hazard("Intento de energizar el MCCB con el candado LOTO colocado.")
		return
	if is_main_power_on == new_power_state:
		return
	is_main_power_on = new_power_state
	power_state_changed.emit(is_main_power_on)
	_update_voltage_points()

func _apply_loto() -> void:
	if is_main_power_on:
		if not _lock_hazard_reported:
			_lock_hazard_reported = true
			trigger_hazard("Intento de bloqueo LOTO con la línea energizada.")
		return
	is_loto_locked = true
	_lock_hazard_reported = false
	loto_applied.emit(true)

func _on_loto_body_exited(body: Node3D) -> void:
	if body == loto_lock:
		_lock_hazard_reported = false
		if is_loto_locked:
			is_loto_locked = false

func _update_voltage_points() -> void:
	var voltage := 220.0 if is_main_power_on else 0.0
	for source_node: Node in get_tree().get_nodes_in_group(&"voltage_source"):
		var source := source_node as Area3D
		if source != null:
			source.set_meta(&"active_voltage", voltage)

func trigger_hazard(reason: String) -> void:
	arc_flash_triggered.emit(reason)

func reset_system() -> void:
	is_main_power_on = true
	is_loto_locked = false
	_lock_hazard_reported = false
	_rejecting_mccb = false
	if mccb_hinge != null:
		mccb_hinge.set_value(1.0)
	_update_voltage_points()
