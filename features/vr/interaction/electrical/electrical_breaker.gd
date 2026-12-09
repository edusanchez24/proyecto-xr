class_name ElectricalBreaker
extends VRLever

signal state_changed(state: State)
signal rearm_requested
signal blocked_interaction(state: State)

enum State { OFF, ON, TRIP }

@export var initial_state: State = State.OFF
@export var state_label: Label3D

var state: State = State.OFF
var locked: bool = false
var _state_initialized: bool = false
var _blocked_attempt_reported: bool = false

func _ready() -> void:
	super._ready()
	set_state(initial_state, false)

func set_state(new_state: State, notify: bool = true) -> void:
	if locked and new_state == State.ON and state != State.ON:
		if not _blocked_attempt_reported:
			_blocked_attempt_reported = true
			blocked_interaction.emit(state)
		return
	if _state_initialized and state == new_state:
		return
	state = new_state
	_state_initialized = true
	match state:
		State.OFF:
			super.set_value(0.0)
			_set_state_label("OFF", Color(0.8, 0.85, 0.9))
		State.ON:
			super.set_value(1.0)
			_set_state_label("ON", Color(0.25, 1.0, 0.35))
		State.TRIP:
			super.set_value(0.5)
			_set_state_label("TRIP", Color(1.0, 0.2, 0.12))
	if notify:
		state_changed.emit(state)

func set_locked(new_locked: bool) -> void:
	locked = new_locked
	_blocked_attempt_reported = false

func set_value(new_value: float) -> void:
	if state == State.TRIP:
		super.set_value(0.5)
		return
	set_state(State.ON if new_value > 0.5 else State.OFF)

func use(_anchor: Node3D) -> void:
	if state == State.TRIP:
		rearm_requested.emit()
		return
	set_state(State.OFF if state == State.ON else State.ON)

func get_prompt() -> String:
	if locked:
		return str(name) + " · BLOQUEADO LOTO · No energizar"
	if state == State.TRIP:
		return str(name) + " · TRIP · Clic: solicitar rearme"
	return str(name) + " · " + ("ON" if state == State.ON else "OFF") + " · Clic: conmutar"

func _set_state_label(text: String, color: Color) -> void:
	if state_label == null:
		return
	state_label.text = text
	state_label.modulate = color
