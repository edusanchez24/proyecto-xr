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
const THROW_CHARGE_SECONDS: float = 1.0
const MIN_THROW_SPEED: float = 2.0
const MAX_THROW_SPEED: float = 8.0
const INSPECT_DISTANCE: float = 0.3
const SNAP_DISTANCE: float = 0.3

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
var _pending_place: bool = false
var hud: InteractionHud
var context: Dictionary = {}
var _inspecting: bool = false
var _inspect_locked: bool = false
var _charging: bool = false
var _charge: float = 0.0
var _shake_time: float = 0.0
var _ghost: MeshInstance3D
var _highlighted: Node3D
var _highlight_meshes: Array[MeshInstance3D] = []
var _highlight_material: StandardMaterial3D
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
	if _is_menu_open():
		_pending_primary = false
		_pending_measurement = false
		hud.visible = false
		return
	hud.visible = true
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
	_update_ghost()
	_update_effects(delta)
	if _pending_primary:
		_interact()
		_pending_primary = false
	if _pending_place:
		_place_held_item()
		_pending_place = false
	if _pending_grab:
		_grab_or_drop_aimed_item()
		_pending_grab = false
	if _pending_mode:
		_change_held_item_mode()
		_pending_mode = false
	if _pending_measurement:
		_measure_with_held_multimeter()
		_pending_measurement = false

func _is_menu_open() -> bool:
	var session := get_tree().current_scene.get_node_or_null("GameSession") as GameSession if get_tree().current_scene != null else null
	return session != null and session.is_menu_open()

func _input(event: InputEvent) -> void:
	if not _desktop_active or _is_menu_open():
		return
	if event is InputEventKey:
		_handle_key(event as InputEventKey)
	elif event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		rotation.y = _yaw
		fps_camera.rotation.x = _pitch
	elif event is InputEventMouseButton:
		_handle_mouse(event as InputEventMouseButton)

func _handle_key(event: InputEventKey) -> void:
	if event.echo:
		return
	var key := event.physical_keycode
	if not event.pressed:
		if key == KEY_Q or (key == KEY_G and _charging):
			_release_throw()
		elif key == KEY_Z:
			_inspecting = false
		return
	match key:
		KEY_ESCAPE:
			_charging = false
			hud.charge_bar.visible = false
			Input.set_mouse_mode(
				Input.MOUSE_MODE_VISIBLE
				if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
				else Input.MOUSE_MODE_CAPTURED
			)
		KEY_E:
			_pending_mode = true
		KEY_SPACE:
			_pending_grab = true
		KEY_G:
			if event.shift_pressed:
				_start_throw()
			elif _held_item != null:
				_pending_place = true
		KEY_Q:
			_start_throw()
		KEY_F:
			_pending_measurement = true
		KEY_Z:
			_inspecting = _held_item != null
		KEY_TAB:
			_inspect_locked = _held_item != null and not _inspect_locked
		KEY_H:
			hud.toggle_help()
		KEY_R:
			_return_to_spawn()
		KEY_B:
			if _held_item is Multimeter:
				(_held_item as Multimeter).toggle_jack()
		KEY_T:
			_cycle_measurement_reference()
		_:
			return
	get_viewport().set_input_as_handled()

func _handle_mouse(event: InputEventMouseButton) -> void:
	if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			get_viewport().set_input_as_handled()
		return
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			_start_throw()
		else:
			_release_throw()
	elif not event.pressed:
		return
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_pending_primary = true
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_pending_measurement = true
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _held_item is Multimeter:
		(_held_item as Multimeter).toggle_jack()
	else:
		return
	get_viewport().set_input_as_handled()

func _start_throw() -> void:
	if _held_item != null:
		_charging = true
		_charge = 0.0

func _release_throw() -> void:
	if not _charging or _held_item == null:
		return
	var speed := lerpf(MIN_THROW_SPEED, MAX_THROW_SPEED, _charge)
	_inspecting = false
	_release_held_item(-fps_camera.global_transform.basis.z * speed)

## Dónde quedaría el objeto si se suelta ahora: {} si no hay superficie válida.
func placement_for_held() -> Dictionary:
	if _held_item == null or not aim_ray.is_colliding():
		return {}
	var point := aim_ray.get_collision_point()
	var spawn := _held_item.get_spawn()
	var size := _held_size()
	if point.distance_to(spawn.origin) < SNAP_DISTANCE:
		return {&"transform": spawn, &"size": size, &"snap": true}
	if aim_ray.get_collision_normal().y < 0.7:
		return {}
	var flat := spawn.basis.orthonormalized()
	var height := (absf(flat.x.y) * size.x + absf(flat.y.y) * size.y + absf(flat.z.y) * size.z) * 0.5
	return {&"transform": Transform3D(flat, point + Vector3(0.0, height + 0.005, 0.0)), &"size": size, &"snap": false}

func _held_size() -> Vector3:
	for child: Node in _held_item.get_children():
		var collision := child as CollisionShape3D
		if collision != null and collision.shape is BoxShape3D:
			return (collision.shape as BoxShape3D).size * collision.scale
	return Vector3(0.15, 0.15, 0.15)

## G: deposita con suavidad en lo apuntado; sin superficie, lo deja caer delante.
func _place_held_item() -> void:
	if _held_item == null:
		return
	if _held_item.item_id == &"loto_lock":
		var lock := _held_item
		_snap_held_loto_lock()
		if _held_item != lock:
			return
	var placement := placement_for_held()
	if placement.is_empty():
		placement = _floor_placement()
	var item := _held_item
	_release_held_item()
	if not placement.is_empty():
		item.global_transform = placement[&"transform"]
		item.linear_velocity = Vector3.ZERO

## Sin superficie apuntada, deja el objeto en el piso un paso adelante.
func _floor_placement() -> Dictionary:
	var ahead := -global_transform.basis.z
	var from := global_position + Vector3(0.0, 1.0, 0.0) + ahead * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -2.0, 0.0), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var flat := _held_item.get_spawn().basis.orthonormalized()
	var size := _held_size()
	var height := (absf(flat.x.y) * size.x + absf(flat.y.y) * size.y + absf(flat.z.y) * size.z) * 0.5
	return {&"transform": Transform3D(flat, (hit.position as Vector3) + Vector3(0.0, height + 0.005, 0.0)), &"size": size, &"snap": false}

func _update_ghost() -> void:
	var placement := placement_for_held()
	_ghost.visible = not placement.is_empty() and not _inspecting and not _inspect_locked
	if _ghost.visible:
		(_ghost.mesh as BoxMesh).size = placement[&"size"]
		_ghost.global_transform = placement[&"transform"]

func _update_effects(delta: float) -> void:
	if _charging:
		_charge = minf(1.0, _charge + delta / THROW_CHARGE_SECONDS)
		hud.charge_bar.visible = true
		hud.charge_bar.value = _charge
	_shake_time = maxf(0.0, _shake_time - delta)
	var strength := 0.035 * _shake_time / 0.45
	fps_camera.h_offset = randf_range(-strength, strength)
	fps_camera.v_offset = randf_range(-strength, strength)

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
	for reference_name: StringName in [&"EarthTestPoint", &"NeutralTestPoint", &"VoltageSource", &"PhaseL2TestPoint", &"PhaseL3TestPoint", &"Control0VTestPoint"]:
		var reference := get_parent().get_node_or_null(str(reference_name)) as Area3D
		if reference != null and not _measurement_references.has(reference):
			_measurement_references.append(reference)
	if _ground_point == null and not _measurement_references.is_empty():
		_ground_point = _measurement_references[0]

func _create_hud() -> void:
	hud = InteractionHud.new()
	hud.name = "Hud"
	add_child(hud)
	var station := get_parent()
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	electrical.safety_event.connect(_on_safety_event)
	(station.get_node("Multimeter") as Multimeter).meter_proof_validated.connect(_on_meter_proof)
	(station.get_node("EvaluationManager") as EvaluationManager).penalized.connect(
		func(points: int, reason: String) -> void: hud.show_toast("-%d seguridad · %s" % [points, reason])
	)
	_ghost = MeshInstance3D.new()
	_ghost.name = "PlacementGhost"
	_ghost.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.85, 0.2, 0.3)
	_ghost.material_override = material
	_ghost.top_level = true
	_ghost.visible = false
	add_child(_ghost)
	_highlight_material = StandardMaterial3D.new()
	_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_material.albedo_color = Color(0.3, 1.0, 0.8, 0.22)

func _on_safety_event(reason: String, _corrective_action: String) -> void:
	var exam := _is_exam()
	hud.show_toast("PELIGRO: " + reason if not exam else "PELIGRO: maniobra insegura. Revise la tablet.")
	if reason.begins_with("CORTOCIRCUITO") or reason.begins_with("Sobrecarga"):
		_shake_time = 0.45

func _on_meter_proof(reading: float, valid: bool) -> void:
	if valid:
		hud.show_toast("Live-Dead-Live: instrumento verificado en %.0f V" % reading, false)

func _is_exam() -> bool:
	var workshop := get_parent().get_node_or_null("WorkshopEnhancements") as WorkshopEnhancements
	return workshop != null and workshop.is_exam_hidden()

func _update_target_label() -> void:
	var station := get_parent()
	var target := _get_aim_target()
	var reference_name := _measurement_reference_name(_measurement_reference())
	context = InteractionContext.describe(target, _held_item, station, _is_exam(), reference_name)
	# Al inspeccionar, nada tapa la pantalla del instrumento.
	hud.show_context(context if not (_inspecting or _inspect_locked) else {&"title": "", &"actions": PackedStringArray(), &"tone": InteractionContext.TOOL})
	_set_highlight(target)
	var workshop := station.get_node("WorkshopEnhancements") as WorkshopEnhancements
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	var electrical := station.get_node("ElectricalController") as ElectricalSystemController
	var seconds := int(workshop.elapsed_seconds)
	hud.objective.text = "%s\nSEED %d · Seguridad %d · %02d:%02d" % [
		workshop.current_objective(), electrical.seed_value, evaluation.safety_score, int(seconds / 60.0), seconds % 60
	]
	hud.instrument.text = _instrument_summary(reference_name)

func _instrument_summary(reference_name: String) -> String:
	if _held_item is Multimeter:
		var meter := _held_item as Multimeter
		return "Multímetro · Modo: %s · Borne: %s · Ref negra: %s\n[E] dial · [B] borne · [T] ref · [Z] inspeccionar · [Q] lanzar · [G] soltar" % [
			meter._mode_name(), "10 A ⚠" if meter.active_jack == "10A" else "VΩmA", reference_name
		]
	if _held_item is ClampMeter:
		return "Pinza · Mordaza %s\n[E] mordaza · [Z] inspeccionar · [Q] lanzar · [G] soltar" % (
			"cerrada" if (_held_item as ClampMeter).jaws_closed else "abierta"
		)
	if _held_item is PlugLoad:
		return "%s\n[F] enchufar · [Q] lanzar · [G] soltar" % _held_item.display_name
	if _held_item != null:
		return "%s\n[Q] lanzar · [G] soltar" % _held_item.display_name
	return ""

## Resalta el objeto enfocado sin tocar sus materiales.
func _set_highlight(target: Node) -> void:
	var node := target as Node3D
	if node == _held_item:
		node = null
	if node == _highlighted:
		return
	for mesh: MeshInstance3D in _highlight_meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	_highlight_meshes.clear()
	_highlighted = node
	if node == null:
		return
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.material_overlay = _highlight_material
		_highlight_meshes.append(mesh)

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
	# Al soltar siempre vuelve la física: un candado o clavija retirados no deben flotar.
	_held_was_frozen = false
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
	if _inspecting or _inspect_locked:
		# El instrumento se acerca al centro, de frente, para leer la pantalla.
		_held_item.global_transform = fps_camera.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -INSPECT_DISTANCE))
		return
	_held_item.global_transform = hold_anchor.global_transform * _held_local_transform

func _release_held_item(velocity_on_release: Vector3 = Vector3.ZERO) -> void:
	var item := _held_item
	_held_item = null
	if item is Multimeter:
		(item as Multimeter).clear_desktop_probe_targets()
	elif item is ClampMeter:
		(item as ClampMeter).set_jaws_closed(false)
	_inspect_locked = false
	_charging = false
	_charge = 0.0
	# Con la primera persona desactivada no hay HUD ni fantasma.
	if hud != null:
		_ghost.visible = false
		hud.charge_bar.visible = false
	# La física se restaura antes de soltar para que el impulso no se pierda.
	_restore_desktop_item_physics(item)
	if item.held_by == hold_anchor:
		item.end_grab(velocity_on_release)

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
	else:
		var target := _get_aim_target()
		if target != null and (target.name == &"EmergencyStop" or target.name == &"EmergencyRelease"):
			(get_parent().get_node("EmergencyRelease") as VRButton).use(self)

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
	var bench := get_parent().get_node("SocketBench") as SocketBench
	var aimed := _get_aim_target()
	var socket_id: StringName = aimed.get_meta(&"socket_id", &"") if aimed != null else &""
	if _held_item is PlugLoad:
		if not socket_id.is_empty():
			var device := _held_item as PlugLoad
			_release_held_item()
			bench.plug(device, socket_id)
		return
	if _held_item == null:
		if not socket_id.is_empty() and bench.get_device(socket_id) != null:
			bench.unplug(bench.get_device(socket_id), true)
		return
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
		return str(phase_id)
	if reference.is_in_group(&"control_24v_return"):
		return "0 V DC"
	return str(reference.name)
