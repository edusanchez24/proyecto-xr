class_name ImpactGuard
extends Node
## Detecta golpes fuertes de un instrumento contra el piso o los muros.

signal impacted(speed: float)

const MINIMUM_SPEED: float = 2.6

var _body: VRGrabbable
var _previous_speed: float = 0.0
var _cooldown: float = 0.0

func _ready() -> void:
	_body = get_parent() as VRGrabbable
	_body.contact_monitor = true
	_body.max_contacts_reported = 4
	_body.body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_previous_speed = _body.linear_velocity.length()

func _on_body_entered(_other: Node) -> void:
	if _cooldown > 0.0 or is_instance_valid(_body.held_by):
		return
	# La velocidad del cuadro anterior es la de llegada; la actual ya rebotó.
	var speed := maxf(_previous_speed, _body.linear_velocity.length())
	if speed >= MINIMUM_SPEED:
		_cooldown = 1.0
		impacted.emit(speed)
