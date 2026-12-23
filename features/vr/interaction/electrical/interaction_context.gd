class_name InteractionContext
extends RefCounted
## Traduce lo apuntado a: nombre + estado, acciones válidas ahora y color de la mira.
## En modo examen no revela estados eléctricos que delaten la falla.

const NEUTRAL: StringName = &"neutral"
const READY: StringName = &"ready"
const TOOL: StringName = &"tool"
const DANGER: StringName = &"danger"

static func describe(target: Node, held: VRGrabbable, station: Node, exam: bool, reference: String = "") -> Dictionary:
	if target == null:
		return _make("", [], TOOL if held != null else NEUTRAL)
	if target is ElectricalCabinetDoor:
		return _door(target as ElectricalCabinetDoor)
	if target is ElectricalBreaker:
		return _breaker(target as ElectricalBreaker, held, station)
	if target is VRButton:
		return _button(target as VRButton, station)
	if target is VRGrabbable:
		return _grabbable(target as VRGrabbable, held, station)
	if target is Area3D:
		var area := target as Area3D
		if area.is_in_group(&"current_carrying_conductor"):
			return _conductor(area, held)
		return _terminal(area, held, station, exam, reference)
	if target.has_method("get_prompt"):
		return _make(str(target.name), ["[Clic Izq] Accionar"], READY)
	return _make(str(target.name), [], NEUTRAL)

static func _make(title: String, actions: Array, tone: StringName) -> Dictionary:
	var list := PackedStringArray()
	for action: String in actions:
		list.append(action)
	return {&"title": title, &"actions": list, &"tone": tone}

static func _door(door: ElectricalCabinetDoor) -> Dictionary:
	var title := "Puerta de control" if door.name == &"ControlBayDoor" else "Puerta del tablero"
	return _make(
		"%s [%s]" % [title, "Abierta" if door.opened else "Cerrada"],
		["[Clic Izq] " + ("Cerrar" if door.opened else "Abrir")],
		READY
	)

static func _breaker(breaker: ElectricalBreaker, held: VRGrabbable, station: Node) -> Dictionary:
	var state: String = ["OFF", "ON", "TRIP"][breaker.state]
	var title := str(breaker.name)
	if breaker.locked:
		return _make("%s [%s · Bloqueado LOTO]" % [title, state], ["Retire el candado para operar"], DANGER)
	var actions: Array = []
	if held != null and held.item_id == &"loto_lock" and title == "MCCB":
		actions.append("[E] Acoplar candado LOTO")
	match breaker.state:
		ElectricalBreaker.State.ON:
			actions.append("[Clic Izq] Bajar a OFF")
		ElectricalBreaker.State.TRIP:
			actions.append("[Clic Izq] Solicitar rearme")
		_:
			actions.append("[Clic Izq] Subir a ON")
	return _make("%s [%s]" % [title, state], actions, TOOL if held != null else READY)

static func _button(button: VRButton, station: Node) -> Dictionary:
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	if button.name == &"EmergencyStop":
		if electrical.emergency_stop_active:
			return _make("Seta de emergencia [ENCLAVADA]", ["[E] Girar para desenclavar"], DANGER)
		return _make("Seta de emergencia [Libre]", ["[Clic Izq] Pulsar y enclavar"], READY)
	if button.name == &"EmergencyRelease":
		if electrical.emergency_stop_active:
			return _make("Aro de desenclavamiento", ["[Clic Izq / E] Girar"], READY)
		return _make("Aro de desenclavamiento [Sin uso]", [], NEUTRAL)
	if button.name == &"LightSwitch":
		var room := button.get_parent() as WorkshopRoom
		return _make("Interruptor de luces [%s]" % ("Encendidas" if room.lights_on else "Apagadas"), ["[Clic Izq] Cambiar"], READY)
	return _make("Pulsador " + button.caption, ["[Clic Izq] Pulsar"], READY)

static func _grabbable(item: VRGrabbable, held: VRGrabbable, station: Node) -> Dictionary:
	if item == held:
		return _make(item.display_name + " [En mano]", ["[G] Soltar", "[Q] Lanzar"], TOOL)
	var title := item.display_name
	var verb := "[Clic Izq] Tomar"
	var load := item as PlugLoad
	if load != null:
		title += " [%s]" % ("Conectado a %s" % load.socket_id if load.is_plugged() else "Desenchufado")
		if load.is_plugged():
			verb = "[Clic Izq] Desenchufar y tomar"
	if item.item_id == &"loto_lock":
		var electrical := station.get_node("ElectricalController") as ElectricalSystemController
		if electrical.is_loto_locked:
			title += " [Instalado]"
			verb = "[Clic Izq] Retirar candado"
	return _make(title, [verb], READY)

static func _conductor(area: Area3D, held: VRGrabbable) -> Dictionary:
	var title := str(area.get_meta(&"display_name", "Conductor L1 del motor"))
	var clamp_meter := held as ClampMeter
	if clamp_meter == null:
		return _make(title, ["Use la pinza amperimétrica para medir corriente"], NEUTRAL)
	if not clamp_meter.jaws_closed:
		return _make(title, ["[E] Cerrar mordaza"], TOOL)
	return _make(title, ["[F / Clic Der] Medir corriente"], TOOL)

static func _terminal(area: Area3D, held: VRGrabbable, station: Node, exam: bool, reference: String) -> Dictionary:
	var voltage := absf(float(area.get_meta(&"active_voltage", 0.0)))
	var power_terminal := area.is_in_group(&"voltage_source") or area.is_in_group(&"vfd_output")
	# En examen todo borne de potencia se trata como energizado hasta demostrar lo contrario.
	var dangerous := power_terminal and (exam or voltage > 50.0)
	var title := str(area.get_meta(&"display_name", ""))
	if title.is_empty():
		title = "Borne " + _terminal_text(area)
	if not exam and power_terminal:
		title += " [%s]" % ("Energizado" if voltage > 1.0 else "Sin tensión")
	var actions: Array = []
	var socket_id: StringName = area.get_meta(&"socket_id", &"")
	var bench := station.get_node("SocketBench") as SocketBench
	var load := held as PlugLoad
	var meter := held as Multimeter
	if not socket_id.is_empty() and load != null:
		actions.append("[F / Clic Der] Enchufar carga en %s" % socket_id)
		return _make(title, actions, TOOL)
	if meter != null:
		if meter.mode == Multimeter.Mode.OFF:
			actions.append("[E] Seleccionar modo en el dial")
		elif meter.active_jack == "10A":
			actions.append("⚠ Borne 10 A: [B] vuelva a VΩmA antes de medir")
			dangerous = true
		else:
			actions.append("[F / Clic Der] Medir con %s (Ref: %s)" % [meter._mode_name(), reference])
		return _make(title, actions, DANGER if dangerous else TOOL)
	if not socket_id.is_empty() and held == null and bench.get_device(socket_id) != null:
		actions.append("[F / Clic Der] Desenchufar %s" % bench.get_device(socket_id).display_name)
	else:
		actions.append("Tome el multímetro para medir")
	return _make(title, actions, DANGER if dangerous else NEUTRAL)

static func _terminal_text(area: Area3D) -> String:
	for child: Node in area.get_children():
		var label := child as Label3D
		if label != null:
			return label.text
	return str(area.name)
