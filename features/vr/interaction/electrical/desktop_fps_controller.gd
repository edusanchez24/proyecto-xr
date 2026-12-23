class_name DesktopFPSController
extends CharacterBody3D

const WALK_SPEED: float = 3.5
const SPRINT_SPEED: float = 6.5
const GRAVITY: float = 9.8
const MOUSE_SENSITIVITY: float = 0.002
const MAX_PITCH: float = 1.4
const FALL_RECOVERY_DISTANCE: float = 4.0
const INITIAL_PITCH: float = -0.3
const STAND_EYE_HEIGHT: float = 1.65
const CROUCH_EYE_HEIGHT: float = 0.95
const CROUCH_TRANSITION_SPEED: float = 3.0
const CROUCH_SPEED: float = 1.8
const INTERACTION_HINTS: String = "WASD mover · Shift correr · C/Ctrl agacharse · Clic izq.: accionar · Espacio: tomar/soltar instrumento apuntado\nE: modo / LOTO · B: borne · R: reubicar · T: referencia de medida · F o clic der.: medir · COM negra, VΩ roja; 10 A nunca en paralelo · Esc: cursor"

@export var enabled: bool = true

@onready var fps_camera: Camera3D = $Camera3D
@onready var aim_ray: RayCast3D = $Camera3D/RayCast3D
@onready var aim_shape_cast: ShapeCast3D = $Camera3D/ShapeCast3D
@onready var hold_anchor: Marker3D = $Camera3D/HoldAnchor
@onready var loto_receiver: Area3D = get_parent().get_node_or_null("LOTOReceiver") as Area3D

var _desktop_active: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _spawn_position: Vector3
var _held_item: VRGrabbable
var _ground_point: Area3D
var _control_0v_point: Area3D
var _proof_return_point: Area3D
var _measurement_references: Array[Area3D] = []
var _measurement_reference_index: int = 0
var _pending_primary: bool = false
var _pending_grab: bool = false
var _pending_mode: bool = false
var _pending_measurement: bool = false
var _target_label: Label
var _crosshair: Label
var _legacy_player: VRPlayer
var _legacy_player_visible: bool
var _legacy_player_physics: bool
var _legacy_input_enabled: bool
var _held_collision_layer: int
var _held_collision_mask: int
var _held_was_frozen: bool
var _held_local_transform: Transform3D = Transform3D.IDENTITY

func _ready() -> void:
	if not enabled:
		return
	if _is_openxr_active() or OS.has_feature("android"):
		queue_free()
		return

	_desktop_active = true
	_spawn_position = global_position
	_yaw = rotation.y
	_pitch = INITIAL_PITCH
	fps_camera.rotation.x = _pitch
	aim_ray.add_exception(self)
	aim_ray.collide_with_bodies = true
	aim_ray.collide_with_areas = true
	aim_shape_cast.add_exception(self)
	# La zona de acople del candado es invisible y no debe tapar al MCCB.
	if loto_receiver != null:
		aim_ray.add_exception(loto_receiver)
		aim_shape_cast.add_exception(loto_receiver)
	aim_shape_cast.collide_with_bodies = true
	aim_shape_cast.collide_with_areas = true
	# Los puntos de medición se agregan diferidos; se cachean después de ellos.
	_cache_ground_point.call_deferred()
	_create_hud()
	_disable_legacy_desktop_player()
	_make_fps_camera_current()
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _process(_delta: float) -> void:
	if not _desktop_active:
		return
	if _is_openxr_active():
		_desktop_active = false
		_restore_legacy_desktop_player()
		fps_camera.current = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		queue_free()
		return
	_disable_other_cameras(get_tree().root)
	_make_fps_camera_current()

func _physics_process(delta: float) -> void:
	if not _desktop_active:
		return

	var crouching := Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL)
	fps_camera.position.y = move_toward(
		fps_camera.position.y,
		CROUCH_EYE_HEIGHT if crouching else STAND_EYE_HEIGHT,
		CROUCH_TRANSITION_SPEED * delta
	)
	_update_held_item_transform()
	var input_vector := Vector2.ZERO
	if Input.is_key_pressed(KEY_A):
		input_vector.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		input_vector.x += 1.0
	if Input.is_key_pressed(KEY_W):
		input_vector.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		input_vector.y += 1.0
	input_vector = input_vector.normalized()

	var move_direction := (global_transform.basis * Vector3(input_vector.x, 0.0, input_vector.y)).normalized()
	var speed := SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	velocity.x = move_direction.x * speed
	velocity.z = move_direction.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if global_position.y < _spawn_position.y - FALL_RECOVERY_DISTANCE:
		global_position = _spawn_position
		velocity = Vector3.ZERO
		reset_physics_interpolation()

	aim_ray.force_raycast_update()
	aim_shape_cast.force_shapecast_update()
	_update_target_label()
	if _pending_primary:
		_interact()
		_pending_primary = false
	if _pending_grab:
		_grab_or_drop_aimed_item()
		_pending_grab = false
	if _pending_mode:
		_change_held_item_mode()
		_pending_mode = false
	if _pending_measurement:
		_measure_with_held_multimeter()
		_pending_measurement = false

func _input(event: InputEvent) -> void:
	if not _desktop_active:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		match key_event.physical_keycode:
			KEY_ESCAPE:
				Input.set_mouse_mode(
					Input.MOUSE_MODE_VISIBLE
					if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
					else Input.MOUSE_MODE_CAPTURED
				)
				get_viewport().set_input_as_handled()
			KEY_E:
				_pending_mode = true
				get_viewport().set_input_as_handled()
			KEY_SPACE:
				_pending_grab = true
				get_viewport().set_input_as_handled()
			KEY_F:
				_pending_measurement = true
				get_viewport().set_input_as_handled()
			KEY_R:
				_return_to_spawn()
				get_viewport().set_input_as_handled()
			KEY_B:
				if _held_item is Multimeter:
					(_held_item as Multimeter).toggle_jack()
				get_viewport().set_input_as_handled()
			KEY_T:
				_cycle_measurement_reference()
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		rotation.y = _yaw
		fps_camera.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed:
		var mouse_event := event as InputEventMouseButton
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			if mouse_event.button_index == MOUSE_BUTTON_LEFT:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				get_viewport().set_input_as_handled()
			return
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_pending_primary = true
			get_viewport().set_input_as_handled()
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_pending_measurement = true
			get_viewport().set_input_as_handled()

## Vuelve frente al tablero si el jugador queda mal ubicado.
func _return_to_spawn() -> void:
	global_position = _spawn_position
	velocity = Vector3.ZERO
	_yaw = 0.0
	_pitch = INITIAL_PITCH
	rotation.y = _yaw
	fps_camera.rotation.x = _pitch
	reset_physics_interpolation()

func _is_openxr_active() -> bool:
	return XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()

func _make_fps_camera_current() -> void:
	_disable_other_cameras(get_tree().root)
	if not fps_camera.current:
		fps_camera.make_current()

func _disable_other_cameras(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Camera3D and child != fps_camera:
			(child as Camera3D).current = false
		_disable_other_cameras(child)

func _disable_legacy_desktop_player() -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		scene_root = get_tree().root
	var existing_player := scene_root.find_child("VRPlayer", true, false) as VRPlayer
	if existing_player == null:
		return
	_legacy_player = existing_player
	_legacy_player_visible = existing_player.visible
	_legacy_player_physics = existing_player.is_physics_processing()
	_legacy_input_enabled = existing_player.input_adapter.is_processing_unhandled_input()
	existing_player.set_physics_process(false)
	existing_player.visible = false
	existing_player.camera.current = false
	existing_player.input_adapter.set_process_unhandled_input(false)

func _restore_legacy_desktop_player() -> void:
	if not is_instance_valid(_legacy_player):
		return
	_legacy_player.visible = _legacy_player_visible
	_legacy_player.set_physics_process(_legacy_player_physics)
	_legacy_player.camera.make_current()
	_legacy_player.input_adapter.set_process_unhandled_input(_legacy_input_enabled)

func _cache_ground_point() -> void:
	_measurement_references.clear()
	for node: Node in get_parent().get_children():
		var point := node as Area3D
		if point == null:
			continue
		if point.is_in_group(&"ground_point"):
			if _ground_point == null:
				_ground_point = point
			if point.is_in_group(&"control_24v_return"):
				_control_0v_point = point
		if point.is_in_group(&"meter_proving_return"):
			_proof_return_point = point
	for reference_name: StringName in [&"EarthTestPoint", &"NeutralTestPoint", &"GroundPoint", &"PhaseL2TestPoint", &"PhaseL3TestPoint"]:
		var reference := get_parent().get_node_or_null(str(reference_name)) as Area3D
		if reference != null and not _measurement_references.has(reference):
			_measurement_references.append(reference)
	if _ground_point == null and not _measurement_references.is_empty():
		_ground_point = _measurement_references[0]

func _create_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 20)
	crosshair.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.9))
	center.add_child(crosshair)
	_crosshair = crosshair

	_target_label = Label.new()
	_target_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_target_label.offset_top = -110.0
	_target_label.offset_bottom = -82.0
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.add_theme_font_size_override("font_size", 18)
	_target_label.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(_target_label)

	var instructions := Label.new()
	instructions.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	instructions.offset_top = -80.0
	instructions.offset_bottom = -8.0
	instructions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instructions.text = INTERACTION_HINTS
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.add_theme_font_size_override("font_size", 12)
	instructions.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0, 0.95))
	root.add_child(instructions)

func _update_target_label() -> void:
	var target := _get_aim_target()
	var prompt := _get_target_prompt(target) if target != null else ""
	if _held_item is Multimeter:
		var reference := _measurement_reference()
		var reference_name := _measurement_reference_name(reference)
		var jack := (_held_item as Multimeter).active_jack
		var meter_hint := "[Espacio] Soltar · [E] Modo · [B] Borne: %s · [T] Referencia: %s · [F / Clic Der] Medir" % [
			"10 A ⚠" if jack == "10A" else "VΩmA", reference_name
		]
		prompt = meter_hint if prompt.is_empty() else prompt + "\n" + meter_hint
	elif _held_item != null and _held_item.item_id == &"loto_lock":
		var loto_hint := "[Espacio] Soltar · [E] Acoplar candado en SnapZone del MCCB"
		prompt = loto_hint if prompt.is_empty() else prompt + "\n" + loto_hint
	elif _held_item is ClampMeter:
		var clamp_hint := "[Espacio] Soltar · [E] Abrir/cerrar mordaza · [F / Clic Der] Medir conductor apuntado"
		prompt = clamp_hint if prompt.is_empty() else prompt + "\n" + clamp_hint
	_target_label.text = prompt
	_crosshair.modulate = Color(0.25, 1.0, 0.65) if target != null else Color.WHITE

func _get_aim_target() -> Node:
	if aim_ray.is_colliding():
		var ray_target := _resolve_interactable(aim_ray.get_collider() as Node)
		if ray_target != null:
			return ray_target
	for index: int in range(aim_shape_cast.get_collision_count()):
		var target := _resolve_interactable(aim_shape_cast.get_collider(index) as Node)
		if target != null:
			return target
	return null

func _resolve_interactable(node: Node) -> Node:
	var candidate := node
	while candidate != null:
		if (
			candidate.has_method("begin_grab")
			or candidate.has_method("use")
			or candidate.has_method("toggle_open")
			or candidate.is_in_group(&"voltage_source")
			or candidate.is_in_group(&"ground_point")
			or candidate.is_in_group(&"continuity_point")
			or candidate.is_in_group(&"meter_proving_point")
			or candidate.is_in_group(&"analog_0_10v")
			or candidate.is_in_group(&"current_carrying_conductor")
		):
			return candidate
		candidate = candidate.get_parent()
	return null

func _get_target_prompt(target: Node) -> String:
	if target == _held_item:
		return "[Espacio / Clic Izq] Soltar " + _held_item.display_name
	if target is VRGrabbable:
		return "[Espacio / Clic Izq] Tomar " + (target as VRGrabbable).display_name
	if target is VRButton:
		return "[Clic Izq] " + (target as VRButton).caption
	if target is ElectricalBreaker:
		return "[Clic Izq] " + (target as ElectricalBreaker).get_prompt()
	if target is Area3D and target.has_meta(&"display_name"):
		return (
			"[F / Clic Der] Medir " if _held_item is Multimeter or _held_item is ClampMeter else ""
		) + str(target.get_meta(&"display_name"))
	if target is Area3D and (target as Area3D).is_in_group(&"analog_0_10v"):
		return "[F / Clic Der] Medir consigna analógica PLC 0–10 V" if _held_item is Multimeter else "X3 · salida analógica PLC 0–10 V"
	if target is Area3D and (target as Area3D).is_in_group(&"voltage_source"):
		if (target as Area3D).is_in_group(&"control_24v"):
			return "[F / Clic Der] Medir 24 V DC contra 0 V" if _held_item is Multimeter else "+24 V DC · control Q1"
		return "[Clic Der / F] Medir fase contra N/PE" if _held_item is Multimeter else "Borne de fase · tome el multímetro para medir"
	if target is Area3D and (target as Area3D).is_in_group(&"ground_point"):
		return "[Clic Der / F] Contactar N/PE con la punta roja" if _held_item is Multimeter else "Barra de prueba N / PE"
	if target is Area3D and (target as Area3D).is_in_group(&"meter_proving_point"):
		return "[Clic Der / F] Probar el multímetro · fuente segura 24 V AC"
	if target is Area3D and (target as Area3D).is_in_group(&"continuity_point"):
		return "[Clic Der / F] Probar componente: " + str(target.name)
	if target is Area3D and (target as Area3D).is_in_group(&"current_carrying_conductor"):
		return (
			"[F / Clic Der] Medir corriente en %s" % str(target.get_meta(&"phase_id", &"L1"))
			if _held_item is ClampMeter and (_held_item as ClampMeter).jaws_closed
			else "Conductor de fase · tome la pinza y cierre las mordazas para medir"
		)
	if target.has_method("get_prompt"):
		return "[Clic Izq] " + str(target.call("get_prompt"))
	if target is VRLever:
		return "[Clic Izq] Accionar " + str(target.name)
	if target.has_method("toggle_open"):
		return "[Clic Izq] Abrir / cerrar " + str(target.name)
	return str(target.name)

func _interact() -> void:
	var target := _get_aim_target()
	if target is VRGrabbable:
		_set_held_item(target as VRGrabbable)
		return

	if target != null and target.has_method("toggle_open"):
		target.call("toggle_open")
		return
	if target is VRLever:
		(target as VRLever).use(self)
		return
	if target is VRButton:
		(target as VRButton).use(self)
		return
	if target != null and target.has_method("use"):
		target.call("use", self)

func _grab_or_drop_aimed_item() -> void:
	if _held_item != null:
		_set_held_item(null)
		return
	var target := _get_aim_target() as VRGrabbable
	if target != null:
		_set_held_item(target)

func _set_held_item(item: VRGrabbable) -> void:
	if is_instance_valid(_held_item):
		if _held_item == item or item == null:
			_drop_held_item()
			return
		_drop_held_item()
	if item != null:
		_begin_desktop_hold(item)

func _drop_held_item() -> void:
	if not is_instance_valid(_held_item):
		_held_item = null
		return
	_release_held_item()

func _begin_desktop_hold(item: VRGrabbable) -> void:
	_held_collision_layer = item.collision_layer
	_held_collision_mask = item.collision_mask
	_held_was_frozen = item.freeze
	if not item.begin_grab(hold_anchor):
		return
	_held_item = item
	_held_local_transform = (
		Transform3D.IDENTITY
		if item.snap_to_hand
		else hold_anchor.global_transform.affine_inverse() * item.global_transform
	)
	item.freeze = true
	item.collision_layer = 0
	item.collision_mask = 0
	_update_held_item_transform()

func _update_held_item_transform() -> void:
	if not is_instance_valid(_held_item):
		_held_item = null
		return
	if _held_item.held_by != hold_anchor:
		var released_item := _held_item
		_held_item = null
		_restore_desktop_item_physics(released_item)
		return
	_held_item.global_transform = hold_anchor.global_transform * _held_local_transform

func _release_held_item() -> void:
	var item := _held_item
	_held_item = null
	if item is Multimeter:
		(item as Multimeter).clear_desktop_probe_targets()
	elif item is ClampMeter:
		(item as ClampMeter).set_jaws_closed(false)
	if item.held_by == hold_anchor:
		item.end_grab(Vector3.ZERO)
	_restore_desktop_item_physics(item)

func _restore_desktop_item_physics(item: VRGrabbable) -> void:
	item.collision_layer = _held_collision_layer
	item.collision_mask = _held_collision_mask
	item.freeze = _held_was_frozen
	item.angular_velocity = Vector3.ZERO

func _change_held_item_mode() -> void:
	if _held_item is Multimeter:
		(_held_item as Multimeter).cycle_mode()
	elif _held_item is ClampMeter:
		(_held_item as ClampMeter).set_jaws_closed(not (_held_item as ClampMeter).jaws_closed)
	elif _held_item != null and _held_item.item_id == &"loto_lock":
		_snap_held_loto_lock()

func _snap_held_loto_lock() -> void:
	if loto_receiver == null:
		return
	var hit_position := Vector3.ZERO
	if aim_ray.is_colliding():
		hit_position = aim_ray.get_collision_point()
	elif aim_shape_cast.is_colliding():
		hit_position = aim_shape_cast.get_collision_point(0)
	else:
		return
	if _get_aim_target() != loto_receiver and hit_position.distance_to(loto_receiver.global_position) > 0.6:
		return
	_held_item.global_transform = loto_receiver.global_transform
	_release_held_item()

func _measure_with_held_multimeter() -> void:
	if _held_item is ClampMeter:
		(_held_item as ClampMeter).set_measurement_target(_get_aim_target())
		return
	if not _held_item is Multimeter:
		return
	var source := _get_aim_target() as Area3D
	if source == null or not (
		source.is_in_group(&"voltage_source")
		or source.is_in_group(&"ground_point")
		or source.is_in_group(&"continuity_point")
		or source.is_in_group(&"meter_proving_point")
	):
		source = null
	var reference := _measurement_reference()
	if source != null and source.has_meta(&"socket_id"):
		reference = _socket_reference(source, reference)
	elif source != null and source.has_meta(&"return_point"):
		reference = source.get_meta(&"return_point") as Area3D
	elif source != null and source.is_in_group(&"meter_proving_point"):
		reference = _proof_return_point
	elif source != null and source.is_in_group(&"control_24v"):
		reference = _control_0v_point
	elif source != null and source.is_in_group(&"analog_0_10v"):
		reference = _control_0v_point
	(_held_item as Multimeter).set_desktop_probe_targets(source, reference if source != null else null)

## En una toma, la punta negra va a un borne de la misma toma según la referencia elegida con T.
func _socket_reference(source: Area3D, selected: Area3D) -> Area3D:
	var socket := source.get_parent()
	var socket_id := String(source.get_meta(&"socket_id"))
	var terminal := "N"
	if selected != null:
		if selected.get_meta(&"electrical_net", &"") == &"protective_earth":
			terminal = "PE"
		elif source.has_meta(&"line_id") and selected.has_meta(&"phase_id"):
			terminal = String(selected.get_meta(&"phase_id"))
	var reference := socket.get_node_or_null("%s_%s" % [socket_id, terminal]) as Area3D
	if reference == source:
		reference = socket.get_node_or_null("%s_PE" % socket_id) as Area3D
	return reference

func _cycle_measurement_reference() -> void:
	if _measurement_references.is_empty():
		return
	_measurement_reference_index = (_measurement_reference_index + 1) % _measurement_references.size()
	_update_target_label()

func _measurement_reference() -> Area3D:
	if _measurement_references.is_empty():
		return _ground_point
	_measurement_reference_index %= _measurement_references.size()
	return _measurement_references[_measurement_reference_index]

func _measurement_reference_name(reference: Area3D) -> String:
	if reference == null:
		return "N/PE"
	var electrical_net: StringName = reference.get_meta(&"electrical_net", &"")
	if reference.name == &"EarthTestPoint" or electrical_net == &"protective_earth":
		return "PE (Tierra)"
	if reference.name == &"NeutralTestPoint" or reference.name == &"GroundPoint" or electrical_net == &"neutral":
		return "N (Neutro)"
	var phase_id: StringName = reference.get_meta(&"phase_id", &"")
	if not phase_id.is_empty():
		return "Fase vecina %s" % phase_id
	return str(reference.name)
