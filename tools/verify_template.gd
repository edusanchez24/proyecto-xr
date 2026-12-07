extends SceneTree
## Integration verification using the actual Godot/Jolt runtime, no headset required.
var failures: Array[String] = []
var lab: Node3D
var player: VRPlayer

func _init() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func frames(count: int = 3) -> void:
	for index: int in range(count):
		await physics_frame

func run_checks() -> void:
	lab = load("res://examples/interaction_lab/interaction_lab.tscn").instantiate()
	var desktop_controller := lab.get_node("Stations/ElectricalStation/DesktopFPSPlayer") as DesktopFPSController
	check(desktop_controller != null, "Electrical station must include the desktop FPS controller")
	if desktop_controller != null:
		desktop_controller.enabled = false
	root.add_child(lab)
	current_scene = lab
	player = lab.get_node("VRPlayer") as VRPlayer
	await frames(30)
	check(not player.session.xr_active, "Verification must run in desktop mode")
	check(player.is_on_floor(), "Player must settle on the floor")
	check(player.right_hand.grip.tracker == &"right_hand", "Right controller tracker must survive scene serialization")
	check(player.left_hand.grip.tracker == &"left_hand", "Left tracker")
	check(player.left_hand.grip.pose == &"grip" and player.right_hand.aim.pose == &"aim", "Separate grip and aim poses")
	var key := lab.get_node("Stations/Key") as VRGrabbable
	check(key.color.g > key.color.r, "Key color must survive scene serialization")
	var electrical := lab.get_node("Stations/ElectricalStation/ElectricalController") as ElectricalSystemController
	var station := electrical.get_parent()
	var mccb := station.get_node("MCCB") as ElectricalBreaker
	var q1 := station.get_node("Q1") as ElectricalBreaker
	var q2 := station.get_node("Q2") as ElectricalBreaker
	var q3 := station.get_node("Q3") as ElectricalBreaker
	var cabinet_door := station.get_node("CabinetDoor") as ElectricalCabinetDoor
	var loto_lock := station.get_node("LOTOLock") as VRGrabbable
	var voltage_source := electrical.get_parent().get_node("VoltageSource") as Area3D
	check(electrical.is_main_power_on and is_equal_approx(float(voltage_source.get_meta(&"active_voltage", 0.0)), 220.0), "Electrical station starts energized")
	check(
		q1.state == ElectricalBreaker.State.ON
		and q2.state == ElectricalBreaker.State.ON
		and q3.state == ElectricalBreaker.State.ON,
		"Q1, Q2 and Q3 start in the available state"
	)
	check(station.has_node("WorkshopTablet") and station.has_node("WorkshopTable"), "3D training tablet and workbench are generated")
	cabinet_door.toggle_open()
	check(cabinet_door.opened, "Electrical cabinet door opens through its hinge controller")
	cabinet_door.toggle_open()
	mccb.use(player.right_hand.hold_point)
	await frames(2)
	check(not electrical.is_main_power_on and is_zero_approx(float(voltage_source.get_meta(&"active_voltage", 220.0))), "MCCB interaction must remove voltage from the test point")
	var vfd := electrical.get_parent().get_node("VFDController") as VFDController
	vfd.set_frequency(30.0)
	check(is_equal_approx(vfd.frequency_hz, 30.0), "VFD frequency control")
	var meter := electrical.get_parent().get_node("Multimeter") as Multimeter
	var ground_point := electrical.get_parent().get_node("GroundPoint") as Area3D
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	check(is_zero_approx(meter.get_reading()), "Desktop probes must read the live de-energized circuit")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE, "Multimeter selects AC voltage after OFF")
	check(is_zero_approx(meter.get_reading()), "Multimeter reads 0 V after the MCCB is opened")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.CONTINUITY, "Multimeter continuity mode")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.OFF, "Multimeter cycles back to OFF")
	meter.clear_desktop_probe_targets()
	electrical.reset_system()
	vfd.reset_vfd()
	vfd.set_frequency(30.0)
	check(electrical.can_start_vfd(), "VFD startup interlock is satisfied after all breakers are restored")
	var vfd_reset := electrical.get_parent().get_node("VFDPanel/Reset") as VRButton
	(electrical.get_parent().get_node("VFDPanel/Run") as VRButton).use(player.right_hand.hold_point)
	check(vfd.running, "VFD run/stop button")
	(electrical.get_parent().get_node("VFDPanel/Stop") as VRButton).use(player.right_hand.hold_point)
	check(not vfd.running, "Separate VFD stop button")
	vfd_reset.use(player.right_hand.hold_point)
	check(is_zero_approx(vfd.frequency_hz) and not vfd.running, "VFD reset button")
	await frames(30)
	electrical.reset_system()
	vfd.reset_vfd()
	electrical.activate_f002()
	check(q3.state == ElectricalBreaker.State.TRIP, "F002 trips Q3")
	mccb.use(player.right_hand.hold_point)
	meter.cycle_mode()
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	check(electrical.f002_step == ElectricalSystemController.F002Step.APPLY_LOTO, "F002 requires zero-voltage verification")
	electrical._apply_loto()
	check(electrical.is_loto_locked and electrical.f002_step == ElectricalSystemController.F002Step.REARM_Q3, "F002 accepts LOTO only after isolation and zero volts")
	q3.use(player.right_hand.hold_point)
	check(q3.state == ElectricalBreaker.State.ON, "F002 rearms Q3 only while locked out")
	electrical._on_loto_body_exited(loto_lock)
	mccb.use(player.right_hand.hold_point)
	check(electrical.f002_step == ElectricalSystemController.F002Step.RESET_VFD, "F002 requires safe re-energization before VFD reset")
	vfd_reset.use(player.right_hand.hold_point)
	check(not electrical.f002_active and not vfd.fault_active, "F002 clears after the VFD reset")
	loto_lock.reset_object()
	meter.clear_desktop_probe_targets()
	await frames(2)
	# Inject actual XRServer trackers using the names produced by the OpenXR runtime.
	var left_tracker := XRControllerTracker.new()
	left_tracker.name = &"left_hand"
	left_tracker.hand = XRPositionalTracker.TRACKER_HAND_LEFT
	var right_tracker := XRControllerTracker.new()
	right_tracker.name = &"right_hand"
	right_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	XRServer.add_tracker(left_tracker)
	XRServer.add_tracker(right_tracker)
	var pose_transform := Transform3D(Basis.IDENTITY, Vector3(0.2, 1.3, -0.5))
	left_tracker.set_pose(&"grip", pose_transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	left_tracker.set_pose(&"aim", pose_transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	right_tracker.set_pose(&"grip", pose_transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	right_tracker.set_pose(&"aim", pose_transform, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	left_tracker.set_input(&"primary", Vector2(0.0, 1.0))
	right_tracker.set_input(&"primary", Vector2(1.0, 0.0))
	right_tracker.set_input(&"grip", 0.9)
	right_tracker.set_input(&"trigger", 0.8)
	right_tracker.set_input(&"ax_button", true)
	player.set_physics_process(false)
	await frames(3)
	check(player.right_hand.grip.get_has_tracking_data(), "Real XRNode tracking from synthetic runtime tracker")
	check(player.origin.to_local(player.right_hand.grip.global_position).distance_to(pose_transform.origin) < 0.001, "Nested XR hand transforms must be relative to origin")
	player.input_adapter.xr_active = true
	check(player.input_adapter.move_vector().y < 0.0, "OpenXR forward thumbstick must map to forward movement")
	check(player.input_adapter.turn_value() > 0.5, "OpenXR turn thumbstick")
	check(player.input_adapter.grip_value(player.right_hand) > 0.8, "OpenXR analog grip")
	check(player.input_adapter.use_value(player.right_hand) > 0.7, "OpenXR trigger")
	check(player.input_adapter.teleport_pressed(), "OpenXR A button teleport")
	right_tracker.invalidate_pose(&"grip")
	await frames(2)
	check(player.input_adapter.grip_value(player.right_hand) == 0.0, "Lost controller tracking must suppress input")
	player.input_adapter.xr_active = false
	XRServer.remove_tracker(left_tracker)
	XRServer.remove_tracker(right_tracker)
	player.set_physics_process(true)
	await frames(2)
	# Actual input adapter maps desktop actions to the same grip state as OpenXR.
	Input.action_press(&"desktop_grab_left")
	check(player.input_adapter.grip_value(player.left_hand) == 1.0, "Desktop grip adapter")
	Input.action_release(&"desktop_grab_left")
	# Snapshot camera position during rotation and off-center teleport.
	var head_before := player.camera.global_position
	player.locomotion.snap_turn(30.0)
	check(player.camera.global_position.distance_to(head_before) < 0.002, "Snap turning must pivot around head")
	player.camera.position.x = 0.4
	player.locomotion.teleport_to(Vector3(0.0, 0.0, 3.0))
	check(Vector2(player.camera.global_position.x, player.camera.global_position.z).distance_to(Vector2(0.0, 3.0)) < 0.002, "Teleport must account for room-scale head offset")
	player.camera.position.x = 0.0
	# Collision-sensitive movement against a real wall.
	player.settings.continuous_movement = true
	player.locomotion.teleport_to(Vector3(7.5, 0.0, 3.0))
	player.rotation = Vector3.ZERO
	for index: int in range(80):
		player.locomotion.tick(1.0 / 90.0, Vector2.RIGHT, 0.0)
		await physics_frame
	check(player.camera.global_position.x < 7.9, "Locomotion must not pass through wall")
	player.settings.continuous_movement = false
	var stopped := player.global_position
	player.locomotion.tick(0.1, Vector2.RIGHT, 0.0)
	check(Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(stopped.x, stopped.z)) < 0.01, "Teleport-only mode must disable continuous movement")
	player.reset_player()
	await frames(5)
	var floor_node := lab.get_node("World/Floor")
	check(player.teleport.validate_destination(Vector3(1.5, 0.0, 3.0), Vector3.UP, floor_node), "Open floor teleport")
	check(not player.teleport.validate_destination(Vector3(7.95, 0.0, 3.0), Vector3.UP, floor_node), "Wall clearance teleport rejection")
	check(not player.teleport.validate_destination(Vector3(8.0, 0.0, 6.0), Vector3.UP, floor_node), "Unsupported footprint teleport rejection")
	check(not player.teleport.validate_destination(Vector3(1.0, 0.0, 3.0), Vector3.RIGHT, floor_node), "Steep normal rejection")
	check(not player.teleport.validate_destination(Vector3(0.0, 1.0, 0.0), Vector3.UP, lab.get_node("Stations/ControlPanel")), "Non-teleportable table rejection")
	# End-to-end release-to-teleport using the real adapter, arc and player loop.
	player.locomotion.teleport_to(Vector3(5.4, 0.0, 4.0))
	player.rotation = Vector3.ZERO
	player.camera.rotation.x = -0.4
	await frames(5)
	Input.action_press(&"desktop_teleport")
	await frames(5)
	check(player.teleport.target_valid, "Arc must locate a valid destination")
	var expected_destination := player.teleport.destination
	Input.action_release(&"desktop_teleport")
	await frames(5)
	check(Vector2(player.camera.global_position.x, player.camera.global_position.z).distance_to(Vector2(expected_destination.x, expected_destination.z)) < 0.03, "Releasing teleport input moves the player to the arc marker")
	player.camera.rotation.x = 0.0
	player.reset_player()
	await frames(5)
	player.camera.global_position = Vector3(7.99, 1.5, 3.0)
	player.head_collision.tick()
	check(player.head_collision.obstructed, "Physical head movement into a wall must trigger fade")
	player.camera.position = Vector3(0.0, 1.7, 0.0)
	player.head_collision.tick()
	check(not player.head_collision.obstructed, "Head fade clears after exiting a solid")
	# Held state persists while input remains pressed and is exclusive to one hand.
	player.set_physics_process(false)
	player.right_hand.grip.global_position = key.global_position + Vector3(0.0, 0.0, 0.04)
	player.right_hand.aim.global_transform = player.right_hand.grip.global_transform
	await frames(3)
	# Disable automatic player polling while driving the component through its public API.
	player.set_physics_process(false)
	player.right_hand.tick(1.0 / 90.0, 1.0, 0.0)
	check(player.right_hand.held == key, "Near grab through hand detection")
	check(not key.begin_grab(player.left_hand.hold_point), "A held object cannot be stolen by another hand")
	await frames(3)
	player.right_hand.tick(1.0 / 90.0, 1.0, 0.0)
	check(player.right_hand.held == key and key.held_by != null, "Grip hold must not auto-release next frame")
	player.right_hand.tick(1.0 / 90.0, 0.0, 0.0)
	check(key.held_by == null and player.right_hand.held == null, "Grip release")
	# Movable props accompany teleport without gaining artificial throw speed.
	key.begin_grab(player.right_hand.hold_point)
	player.right_hand.held = key
	var key_before := key.global_position
	player.right_hand.move_held_with_player(Vector3(1.0, 0.0, 0.0))
	await frames(2)
	check(key.global_position.x > key_before.x + 0.4, "Held prop relocation during teleport")
	player.right_hand.release_held(false)
	key.end_grab(Vector3(100.0, 0.0, 0.0))
	check(key.linear_velocity.length() <= key.maximum_throw_speed + 0.01, "Throw velocity clamp")
	var socket := lab.get_node("Stations/KeySocket") as VRSocket
	var cube := lab.get_node("Stations/Cube1") as VRGrabbable
	check(not socket.insert_item(cube), "Socket rejects wrong item")
	check(socket.insert_item(key), "Socket accepts key")
	check(key.freeze and socket.occupant == key, "Socket locks key")
	check((lab.get_node("Stations/SlidingDoor") as VRDoor).opened, "Key opens door through signals")
	check(key.begin_grab(player.left_hand.hold_point), "Key removable from socket")
	check(socket.occupant == null and not key.freeze, "Removing key releases socket")
	key.end_grab(Vector3.ZERO)
	var flashlight := lab.get_node("Stations/Flashlight") as VRFlashlight
	flashlight.use(player.right_hand.hold_point)
	check(flashlight.light.visible, "Held tool trigger activates flashlight")
	flashlight.use(player.right_hand.hold_point)
	check(not flashlight.light.visible, "Flashlight toggle")
	var lever := lab.get_node("Stations/Lever") as VRLever
	lever.set_value(5.0)
	check(is_equal_approx(lever.value, 1.0), "Lever clamps value")
	var button := lab.get_node("Stations/MovementButton") as VRButton
	button.use(player.right_hand.hold_point)
	check(player.settings.continuous_movement, "World-space button toggles movement")
	# Focus cancellation prevents retained grips, and restores pre-existing pause/mute.
	key.begin_grab(player.right_hand.hold_point)
	player.right_hand.held = key
	player.session._lose_focus()
	check(paused and key.held_by == null, "Focus loss pauses simulation and releases objects")
	player.session._gain_focus()
	check(not paused, "Focus gain resumes")
	paused = true
	player.session._lose_focus()
	player.session._gain_focus()
	check(paused, "Session must preserve an unrelated pause")
	paused = false
	lab.reset_lab()
	player.set_physics_process(true)
	await frames(20)
	check(not player.settings.continuous_movement and socket.occupant == null, "Demo reset restores comfort mode and socket")
	check(key.global_position.distance_to(Vector3(-2.5, 1.0, 0.3)) < 0.25, "Demo reset restores props")
	# F6: each reusable scene can run without a lab singleton.
	for path: String in ["player/vr_player.tscn", "hands/vr_hand.tscn", "interaction/vr_grabbable.tscn", "interaction/vr_button.tscn", "interaction/vr_lever.tscn", "interaction/vr_socket.tscn", "interaction/vr_door.tscn", "interaction/vr_flashlight.tscn", "locomotion/vr_teleport.tscn"]:
		var instance := (load("res://features/vr/" + path) as PackedScene).instantiate()
		root.add_child(instance)
		await frames(2)
		instance.queue_free()
		await process_frame
	lab.queue_free()
	await process_frame
	var desktop_station := (load("res://features/vr/interaction/electrical/electrical_station.tscn") as PackedScene).instantiate() as Node3D
	desktop_station.position.y = 1.1
	root.add_child(desktop_station)
	current_scene = desktop_station
	await frames(3)
	var desktop_player := desktop_station.get_node("DesktopFPSPlayer") as DesktopFPSController
	var desktop_camera := desktop_player.get_node("Camera3D") as Camera3D
	check(desktop_camera.current, "Desktop station selects its FPS camera without OpenXR")
	check(absf(desktop_camera.global_position.y - 1.65) < 0.05, "Desktop FPS camera starts at eye height")
	check(absf(desktop_player.global_position.z - 1.2) < 0.01, "Desktop FPS player spawns in front of the cabinet")
	desktop_station.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: VR template integration checks")
	else:
		print("FAIL: ", failures)
	quit(0 if failures.is_empty() else 1)
