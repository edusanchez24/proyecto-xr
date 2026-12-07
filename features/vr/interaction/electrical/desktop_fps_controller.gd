class_name DesktopFPSController
extends CharacterBody3D

const WALK_SPEED: float = 3.5
const SPRINT_SPEED: float = 6.5
const GRAVITY: float = 9.8
const MOUSE_SENSITIVITY: float = 0.002
const MAX_PITCH: float = 1.4
const FALL_RECOVERY_DISTANCE: float = 4.0
const INTERACTION_HINTS: String = "WASD mover · Shift correr · Clic izquierdo: puerta, MCCB, Q1–Q3, VFD (+/−, RUN, STOP, RESET), tablet y herramientas\nE: multímetro OFF → V~ AC → continuidad / acoplar LOTO · F o clic derecho: fase a N/PE · Esc: cursor"

@export var enabled: bool = true

@onready var fps_camera: Camera3D = $Camera3D
@onready var aim_ray: RayCast3D = $Camera3D/RayCast3D
@onready var hold_anchor: Marker3D = $Camera3D/HoldAnchor
@onready var loto_receiver: Area3D = get_parent().get_node_or_null("LOTOReceiver") as Area3D

var _desktop_active: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _spawn_position: Vector3
var _held_item: VRGrabbable
var _ground_point: Area3D
var _pending_primary: bool = false
var _pending_mode: bool = false
var _pending_measurement: bool = false
var _target_label: Label
var _legacy_player: VRPlayer
var _legacy_player_visible: bool
var _legacy_player_physics: bool
var _legacy_input_enabled: bool

func _ready() -> void:
	if not enabled:
		return
	if _is_openxr_active() or OS.has_feature("android"):
		queue_free()
		return

	_desktop_active = true
	_spawn_position = global_position
	_yaw = rotation.y
	aim_ray.add_exception(self)
	_cache_ground_point()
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
	_update_target_label()
	if _pending_primary:
		_interact()
		_pending_primary = false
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
			KEY_F:
				_pending_measurement = true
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
	for node: Node in get_parent().get_children():
		var ground_point := node as Area3D
		if ground_point != null and ground_point.is_in_group(&"ground_point"):
			_ground_point = ground_point
			return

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
	var target := aim_ray.get_collider() as Node
	_target_label.text = _get_target_prompt(target) if target != null else ""

func _get_target_prompt(target: Node) -> String:
	if target is VRGrabbable:
		return (target as VRGrabbable).display_name + " · Clic: tomar / soltar"
	if target is VRButton:
		return (target as VRButton).caption + " · Clic: activar"
	if target.has_method("get_prompt"):
		return str(target.call("get_prompt"))
	if target is VRLever:
		return str(target.name) + " · Clic: accionar"
	if target.has_method("toggle_open"):
		return str(target.name) + " · Clic: abrir / cerrar"
	if target is Area3D and (target as Area3D).is_in_group(&"voltage_source"):
		return "Borne de fase · AC"
	if target is Area3D and (target as Area3D).is_in_group(&"ground_point"):
		return "Barra N / PE"
	return str(target.name)

func _interact() -> void:
	var target := aim_ray.get_collider() as Node
	if target is VRGrabbable:
		var item := target as VRGrabbable
		if item == _held_item:
			_drop_held_item()
			return
		_drop_held_item()
		if item.begin_grab(hold_anchor):
			_held_item = item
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

func _drop_held_item() -> void:
	if not is_instance_valid(_held_item):
		_held_item = null
		return
	if _held_item is Multimeter:
		(_held_item as Multimeter).clear_desktop_probe_targets()
	_held_item.end_grab(Vector3.ZERO)
	_held_item = null

func _change_held_item_mode() -> void:
	if _held_item is Multimeter:
		(_held_item as Multimeter).cycle_mode()
	elif _held_item != null and _held_item.item_id == &"loto_lock":
		_snap_held_loto_lock()

func _snap_held_loto_lock() -> void:
	if loto_receiver == null or not aim_ray.is_colliding():
		return
	var hit_position := aim_ray.get_collision_point()
	if aim_ray.get_collider() != loto_receiver and hit_position.distance_to(loto_receiver.global_position) > 0.6:
		return
	_held_item.global_transform = loto_receiver.global_transform
	_held_item.end_grab(Vector3.ZERO)
	_held_item = null

func _measure_with_held_multimeter() -> void:
	if not _held_item is Multimeter:
		return
	var source := aim_ray.get_collider() as Area3D
	if source == null or not source.is_in_group(&"voltage_source"):
		source = null
	(_held_item as Multimeter).set_desktop_probe_targets(source, _ground_point if source != null else null)
