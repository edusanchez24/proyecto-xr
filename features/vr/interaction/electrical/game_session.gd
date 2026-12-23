class_name GameSession
extends Node
## Arranque y reinicio de partidas en PC: menú, reporte y atajos.
## N: nueva · Shift+N: avanzada · M: escribir SEED · P: menú.
## Para omitir el menú: `-- --seed=123456` o `-- --no-menu`.

@export var station_path: NodePath = ^"../ElectricalStation"

var menu: StartMenu
var _input: LineEdit
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

@onready var station: Node = get_node(station_path)

func _ready() -> void:
	_create_hud()
	menu = StartMenu.new()
	menu.name = "StartMenu"
	add_child(menu)
	menu.chosen.connect(_on_mode_chosen)
	var initial_seed := 0
	var show_menu := true
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			initial_seed = argument.get_slice("=", 1).to_int()
			show_menu = false
		elif argument == "--no-menu":
			show_menu = false
	# Los hermanos de la estación agregan nodos diferidos; la partida parte después.
	_first_start.call_deferred(initial_seed, show_menu)

func _first_start(seed_value: int, show_menu: bool) -> void:
	var flow := _flow()
	flow.finished.connect(_on_finished)
	flow.started.connect(func(_mode: StringName) -> void: menu.close())
	start(seed_value)
	# En visor no hay menú plano: las modalidades se eligen en la tablet.
	if show_menu and not _is_xr():
		menu.open_start()

## Partida nueva en la modalidad actual.
func start(seed_value: int = 0, advanced: bool = false) -> void:
	var flow := _flow()
	flow.start(flow.mode, seed_value, advanced)

func is_menu_open() -> bool:
	return menu.visible

func _flow() -> GameFlow:
	return station.get_node("GameFlow") as GameFlow

func _is_xr() -> bool:
	return XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()

func _on_mode_chosen(mode: StringName, seed_value: int) -> void:
	_flow().start(mode, seed_value)

func _on_finished(_success: bool, report: String) -> void:
	if _is_xr():
		return
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	menu.open_report(report, _flow().mode, electrical.seed_value)

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _input.visible or menu.visible:
		return
	if key.physical_keycode == KEY_N:
		start(0, key.shift_pressed)
	elif key.physical_keycode == KEY_P:
		menu.open_start()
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
	_input = LineEdit.new()
	_input.placeholder_text = "SEED (Enter para iniciar · vacío cancela)"
	_input.position = Vector2(16.0, 108.0)
	_input.custom_minimum_size = Vector2(340.0, 0.0)
	_input.visible = false
	_input.text_submitted.connect(_on_seed_submitted)
	canvas.add_child(_input)

func _on_seed_submitted(text: String) -> void:
	_input.visible = false
	Input.mouse_mode = _previous_mouse_mode
	if text.strip_edges().is_valid_int() and text.to_int() > 0:
		start(text.to_int())
