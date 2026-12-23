class_name GameSession
extends Node
## Inicia cada partida con una SEED. N: nueva · Shift+N: avanzada · M: escribir semilla.
## Arranque con semilla fija: `-- --seed=123456`.

@export var station_path: NodePath = ^"../ElectricalStation"

var _label: Label
var _input: LineEdit
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

@onready var station: Node = get_node(station_path)

func _ready() -> void:
	_create_hud()
	var initial_seed := 0
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			initial_seed = argument.get_slice("=", 1).to_int()
	# Los hermanos de la estación agregan nodos diferidos; la partida parte después.
	start.call_deferred(initial_seed)

func start(seed_value: int = 0, advanced: bool = false) -> void:
	var value := seed_value if seed_value > 0 else ScenarioGenerator.random_seed_value()
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	var workshop := station.get_node("WorkshopEnhancements") as WorkshopEnhancements
	workshop.start_seeded_practice(value, advanced)
	_label.text = "SEED %d%s\nN nueva · Shift+N avanzada · M ingresar" % [
		electrical.seed_value, " · AVANZADA" if advanced else ""
	]

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _input.visible:
		return
	if key.physical_keycode == KEY_N:
		start(0, key.shift_pressed)
	elif key.physical_keycode == KEY_M:
		_previous_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_input.text = ""
		_input.visible = true
		_input.grab_focus()
		get_viewport().set_input_as_handled()

func _create_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_label = Label.new()
	_label.position = Vector2(16.0, 12.0)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_constant_override("outline_size", 4)
	canvas.add_child(_label)
	_input = LineEdit.new()
	_input.placeholder_text = "SEED (Enter para iniciar · vacío cancela)"
	_input.position = Vector2(16.0, 64.0)
	_input.custom_minimum_size = Vector2(340.0, 0.0)
	_input.visible = false
	_input.text_submitted.connect(_on_seed_submitted)
	canvas.add_child(_input)

func _on_seed_submitted(text: String) -> void:
	_input.visible = false
	Input.mouse_mode = _previous_mouse_mode
	if text.strip_edges().is_valid_int() and text.to_int() > 0:
		start(text.to_int())
