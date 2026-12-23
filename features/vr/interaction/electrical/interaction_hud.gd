class_name InteractionHud
extends CanvasLayer
## HUD de primera persona: mira, tarjeta contextual, objetivo, instrumento, avisos y ayuda.

const TONE_COLORS: Dictionary[StringName, Color] = {
	&"neutral": Color(1.0, 1.0, 1.0, 0.85),
	&"ready": Color(0.25, 1.0, 0.75),
	&"tool": Color(1.0, 0.85, 0.2),
	&"danger": Color(1.0, 0.2, 0.15)
}
const HELP_TEXT: String = """CONTROLES
WASD mover · Shift correr · C / Ctrl agacharse · R reubicar
Clic izq. usar o tomar · G soltar · Q mantener y soltar: lanzar (Shift+G, clic medio)
F / clic der. medir o enchufar · E dial, mordaza, candado o seta
B borne VΩmA / 10 A · T referencia negra · Z inspeccionar (Tab fija)
N nueva partida · Shift+N avanzada · M escribir SEED · P menú · H ayuda · Esc cursor"""

var crosshair: Label
var card_title: Label
var card_actions: Label
var objective: Label
var instrument: Label
var toast: Label
var help_panel: PanelContainer
var charge_bar: ProgressBar
var _card: PanelContainer
var _toast_time: float = 0.0
var _tone: StringName = &"neutral"
var _time: float = 0.0

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	crosshair = _label(root, 26)
	_place(crosshair, Vector2(0.5, 0.5), Vector2(-20, -20), Vector2(40, 40))
	crosshair.text = "+"
	_card = _panel(root, Vector2(0.5, 1.0), Vector2(-270, -96), Vector2(540, 0))
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	_card.add_child(box)
	card_title = _label(box, 18)
	card_actions = _label(box, 15)
	card_actions.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	objective = _label(root, 15, HORIZONTAL_ALIGNMENT_LEFT)
	_place(objective, Vector2(0.0, 0.0), Vector2(16, 12), Vector2(420, 90))
	toast = _label(root, 16, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(toast, Vector2(1.0, 0.0), Vector2(-456, 12), Vector2(440, 120))
	instrument = _label(root, 15, HORIZONTAL_ALIGNMENT_RIGHT)
	instrument.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place(instrument, Vector2(1.0, 1.0), Vector2(-616, -76), Vector2(600, 62))
	var bar := _label(root, 13, HORIZONTAL_ALIGNMENT_LEFT)
	_place(bar, Vector2(0.0, 1.0), Vector2(16, -28), Vector2(420, 20))
	bar.text = "WASD moverse · C agacharse · H ayuda"
	charge_bar = ProgressBar.new()
	charge_bar.show_percentage = false
	charge_bar.max_value = 1.0
	charge_bar.visible = false
	root.add_child(charge_bar)
	_place(charge_bar, Vector2(0.5, 0.5), Vector2(-60, 14), Vector2(120, 8))
	help_panel = _panel(root, Vector2(0.5, 0.5), Vector2(-330, -200), Vector2(660, 0))
	_label(help_panel, 16).text = HELP_TEXT
	help_panel.visible = false

func _process(delta: float) -> void:
	_time += delta
	_toast_time = maxf(0.0, _toast_time - delta)
	toast.visible = _toast_time > 0.0
	var color: Color = TONE_COLORS[_tone]
	if _tone == &"danger":
		color.a = 0.55 + 0.45 * absf(sin(_time * 5.0))
	crosshair.modulate = color

func show_context(context: Dictionary) -> void:
	_tone = context[&"tone"]
	var title: String = context[&"title"]
	_card.visible = not title.is_empty() and not help_panel.visible
	card_title.text = title
	card_actions.text = "   ".join(context[&"actions"] as PackedStringArray)
	card_actions.visible = not card_actions.text.is_empty()

func show_toast(message: String, warning: bool = true) -> void:
	toast.text = message
	toast.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if warning else Color(0.45, 1.0, 0.6))
	_toast_time = 5.0

func toggle_help() -> void:
	help_panel.visible = not help_panel.visible

func _place(control: Control, anchor: Vector2, offset: Vector2, size: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = offset.x
	control.offset_top = offset.y
	control.offset_right = offset.x + size.x
	control.offset_bottom = offset.y + size.y

func _panel(parent: Control, anchor: Vector2, offset: Vector2, size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.08, 0.82)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	_place(panel, anchor, offset, size)
	return panel

func _label(parent: Node, size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.horizontal_alignment = alignment
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(label)
	return label
