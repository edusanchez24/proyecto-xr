class_name StartMenu
extends CanvasLayer
## Pantalla de inicio y reporte final en PC.

signal chosen(mode: StringName, seed_value: int)

var panel: PanelContainer
var seed_input: LineEdit
var _title: Label
var _body: Label
var _scroll: ScrollContainer
var _last_seed: int = 0
var _replay_button: Button
var _last_mode: StringName = &"exam"

func _ready() -> void:
	layer = 5
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.09, 0.95)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(620.0, 0.0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_title = _label(box, 22)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_scroll = scroll
	_body = _label(scroll, 14)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_input = LineEdit.new()
	seed_input.placeholder_text = "SEED (opcional: repite un caso)"
	box.add_child(seed_input)
	_button(box, "PRÁCTICA GUIADA · objetivos y pasos visibles", &"guided")
	_button(box, "EXAMEN ALEATORIO · falla oculta, se evalúa la seguridad", &"exam")
	_button(box, "LABORATORIO LIBRE · explorar sin evaluación", &"free")
	_replay_button = Button.new()
	_replay_button.text = "Repetir la misma SEED"
	_replay_button.pressed.connect(func() -> void: chosen.emit(_last_mode, _last_seed))
	box.add_child(_replay_button)
	visible = false

func open_start() -> void:
	_title.text = "SALA DE APRENDIZAJE ELÉCTRICO Y CONTROL INDUSTRIAL XR"
	_body.text = "INACAP Sede Renca. Inspeccione, mida, diagnostique, aísle con LOTO, repare y verifique.\nLa seguridad puntúa. Elija una modalidad (H muestra los controles; P abre este menú)."
	_replay_button.visible = false
	_scroll.custom_minimum_size.y = 96.0
	_open()

func open_report(report: String, mode: StringName, seed_value: int) -> void:
	_last_mode = mode
	_last_seed = seed_value
	_title.text = "REPORTE DE DESEMPEÑO"
	_body.text = report
	_replay_button.visible = true
	# Con muchas infracciones el reporte se desplaza en vez de salirse de la pantalla.
	_scroll.custom_minimum_size.y = 250.0
	_scroll.scroll_vertical = 0
	_open()

func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open() -> void:
	seed_input.text = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _label(parent: Node, size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, mode: StringName) -> void:
	var button := Button.new()
	button.name = "Start_%s" % mode
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 36.0)
	button.pressed.connect(func() -> void: chosen.emit(mode, seed_input.text.strip_edges().to_int()))
	parent.add_child(button)
