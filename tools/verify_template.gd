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
	var training_scene := load("res://examples/electrical_training/electrical_training.tscn") as PackedScene
	var training_preview := training_scene.instantiate()
	check(
		training_preview.has_node("VRPlayer")
		and training_preview.has_node("ElectricalStation")
		and training_preview.has_node("Floor"),
		"Main training scene contains the station, VR player and minimal walkable environment"
	)
	check(
		not training_preview.has_node("Stations")
		and not training_preview.has_node("InteractionLab"),
		"Main training scene excludes unrelated interaction-lab props"
	)
	training_preview.free()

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
	var vfd := station.get_node("VFDController") as VFDController
	var mccb := station.get_node("MCCB") as ElectricalBreaker
	var q1 := station.get_node("Q1") as ElectricalBreaker
	var q2 := station.get_node("Q2") as ElectricalBreaker
	var q3 := station.get_node("Q3") as ElectricalBreaker
	var cabinet_door := station.get_node("CabinetDoor") as ElectricalCabinetDoor
	var loto_lock := station.get_node("LOTOLock") as VRGrabbable
	var meter := station.get_node("Multimeter") as Multimeter
	var ground_point := station.get_node("GroundPoint") as Area3D
	var neutral_test_point := station.get_node("NeutralTestPoint") as Area3D
	var voltage_source := electrical.get_parent().get_node("VoltageSource") as Area3D
	var phase_l2 := station.get_node("PhaseL2TestPoint") as Area3D
	var phase_l3 := station.get_node("PhaseL3TestPoint") as Area3D
	var control_24v := station.get_node("Control24VTestPoint") as Area3D
	var control_0v := station.get_node("Control0VTestPoint") as Area3D
	var meter_proof := station.get_node("MeterProofTestPoint") as Area3D
	var meter_proof_return := station.get_node("MeterProofReturnPoint") as Area3D
	var fuse_input := station.get_node("FuseF1Input") as Area3D
	var fuse_output := station.get_node("FuseF1Output") as Area3D
	var diode_anode := station.get_node("FreewheelDiodeAnode") as Area3D
	var diode_cathode := station.get_node("FreewheelDiodeCathode") as Area3D
	var emergency_stop := station.get_node("EmergencyStop") as VRButton
	var emergency_release := station.get_node("EmergencyRelease") as VRButton
	var workshop := station.get_node("WorkshopEnhancements") as WorkshopEnhancements
	var industrial_panel := station.get_node("IndustrialPanelComponents") as IndustrialPanelComponents
	var clamp_meter := station.get_node("ClampMeter") as ClampMeter
	var next_fault_button := station.get_node("WorkshopTablet/NextFault") as VRButton
	var apply_fault_button := station.get_node("WorkshopTablet/ApplyFault") as VRButton
	var workbench := station.get_node("WorkshopTable") as StaticBody3D
	var coil_a1 := station.get_node("ContactorCoilA1") as Area3D
	var coil_a2 := station.get_node("ContactorCoilA2") as Area3D
	var motor_u1 := station.get_node("MotorU1") as Area3D
	var motor_u2 := station.get_node("MotorU2") as Area3D
	var evaluation := station.get_node("EvaluationManager") as EvaluationManager
	check(electrical.is_main_power_on and is_equal_approx(float(voltage_source.get_meta(&"active_voltage", 0.0)), 220.0), "Electrical station starts energized")
	check(is_equal_approx(float(control_24v.get_meta(&"active_voltage", 0.0)), 24.0), "Q1 supplies a modeled 24 V DC control rail")
	check(
		q1.state == ElectricalBreaker.State.ON
		and q2.state == ElectricalBreaker.State.ON
		and q3.state == ElectricalBreaker.State.ON,
		"Q1, Q2 and Q3 start in the available state"
	)
	check(station.has_node("WorkshopTablet") and station.has_node("WorkshopTable"), "3D training tablet and workbench are generated")
	check(
		industrial_panel.control_bay_door != null
		and industrial_panel.get_node_or_null("Control_f1") is VRButton
		and industrial_panel.get_node_or_null("Control_safety_reset") is VRButton
		and station.has_node("PLC_AO_0_10V")
		and station.has_node("PLC_DI_Enable"),
		"Control bay exposes its hinged door, physical controls and PLC test points"
	)
	industrial_panel.control_bay_door.toggle_open()
	check(industrial_panel.control_bay_door.opened, "Control bay door opens")
	industrial_panel.control_bay_door.toggle_open()
	var plc_ao := station.get_node("PLC_AO_0_10V") as Area3D
	var plc_di := station.get_node("PLC_DI_Enable") as Area3D
	electrical.set_plc_enabled(true)
	check(is_equal_approx(float(plc_di.get_meta(&"active_voltage", 0.0)), 24.0), "PLC enable drives the 24 V digital test point")
	electrical.set_plc_enabled(false)
	vfd.set_frequency(30.0)
	meter.cycle_mode()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(plc_ao, control_0v)
	check(is_equal_approx(meter.get_reading(), 5.0), "PLC analog output models the 0–10 V frequency reference")
	meter.reset_meter()
	meter.clear_desktop_probe_targets()
	var rcd_button := industrial_panel.get_node("Control_rcd") as VRButton
	rcd_button.use(player.right_hand.hold_point)
	check(electrical.rcd_tripped and not electrical.can_start_vfd(), "RCD trip blocks VFD operation")
	await frames(30)
	rcd_button.use(player.right_hand.hold_point)
	check(not electrical.rcd_tripped, "RCD reset restores the protection state")
	check(clamp_meter != null, "A clamp meter is present as a grabbable bench instrument")
	var workbench_size := ((workbench.get_node("Visual") as MeshInstance3D).mesh as BoxMesh).size
	var workbench_meter_position := workbench.to_local(meter.global_position)
	check(
		absf(workbench_meter_position.x) + 0.25 <= workbench_size.x * 0.5
		and absf(workbench_meter_position.z) + 0.09 <= workbench_size.z * 0.5,
		"Multimeter rests within the workbench footprint, clear of the motor"
	)
	var meter_collision_layer := meter.collision_layer
	var meter_collision_mask := meter.collision_mask
	desktop_controller._set_held_item(meter)
	check(
		meter.held_by == desktop_controller.hold_anchor
		and meter.freeze
		and meter.collision_layer == 0
		and meter.collision_mask == 0,
		"Desktop grab holds the multimeter steadily without hand/player collisions"
	)
	desktop_controller._set_held_item(null)
	check(
		meter.held_by == null
		and not meter.freeze
		and meter.collision_layer == meter_collision_layer
		and meter.collision_mask == meter_collision_mask,
		"Desktop drop restores the multimeter physics and interaction layers"
	)
	meter.reset_object()
	await frames(2)
	check(evaluation.current_step == EvaluationManager.Step.OPEN_DOOR, "LOTO evaluation requires opening the cabinet first")
	var closed_door_rotation := cabinet_door.rotation.y
	cabinet_door.toggle_open()
	check(cabinet_door.opened, "Electrical cabinet door opens through its hinge controller")
	check(cabinet_door.open_angle_degrees > 0.0, "Cabinet door uses a full reveal angle")
	await frames(80)
	check(cabinet_door.rotation.y < closed_door_rotation, "Cabinet door swings toward the operator to reveal the components")
	check(evaluation.current_step == EvaluationManager.Step.PROVE_METER_BEFORE, "LOTO procedure first requires a meter proving check")
	check(meter.begin_grab(player.left_hand.hold_point), "Multimeter can be picked up with a VR hand")
	meter.use(player.left_hand.hold_point)
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE, "Trigger cycles multimeter mode while held in VR")
	meter.end_grab(Vector3.ZERO)
	meter.reset_meter()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(meter_proof, meter_proof_return)
	check(is_equal_approx(meter.get_reading(), 24.0), "The proving unit produces its known 24 V AC reading")
	check(evaluation.current_step == EvaluationManager.Step.POWER_OFF, "A valid live check permits the isolation step")
	cabinet_door.toggle_open()
	await frames(80)
	electrical._apply_loto()
	check(electrical.last_hazard.contains("tensión activa"), "LOTO application is rejected while the circuit is energized")
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE, "Multimeter selects AC voltage after OFF")
	meter.set_desktop_probe_targets(voltage_source, phase_l2)
	check(is_equal_approx(meter.get_reading(), 380.0), "Two distinct live phases read nominal 380 V AC")
	meter.set_desktop_probe_targets(control_24v, control_0v)
	check(meter.lcd_label.text.contains("V DC"), "A 24 V DC rail cannot be misreported as AC")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.DC_VOLTAGE, "Multimeter selects DC voltage after AC voltage")
	meter.set_desktop_probe_targets(control_24v, control_0v)
	check(is_equal_approx(meter.get_reading(), 24.0), "Multimeter measures the 24 V DC control supply")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.CONTINUITY, "Multimeter continuity range follows DC voltage")
	meter.set_desktop_probe_targets(fuse_input, fuse_output)
	check(meter.lcd_label.text.contains("PELIGRO"), "Continuity testing is rejected while the control rail is energized")
	meter.cycle_mode()
	meter.cycle_mode()
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE, "Multimeter cycles back to AC voltage")
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	await frames(2)
	check(electrical.last_hazard.contains("fase energizada"), "Live phase contact without LOTO triggers a safety event")
	meter.reset_meter()
	meter.clear_desktop_probe_targets()
	mccb.use(player.right_hand.hold_point)
	await frames(2)
	check(evaluation.current_step == EvaluationManager.Step.MEASURE_ZERO, "Turning MCCB off advances to zero-voltage verification")
	check(not electrical.is_main_power_on and is_zero_approx(float(voltage_source.get_meta(&"active_voltage", 220.0))), "MCCB interaction must remove voltage from the test point")
	check(is_zero_approx(float(control_24v.get_meta(&"active_voltage", 24.0))), "Opening MCCB removes the 24 V DC control supply")
	vfd.set_frequency(30.0)
	check(is_equal_approx(vfd.frequency_hz, 30.0), "VFD frequency control")
	var run_button := electrical.get_parent().get_node("VFDPanel/Run") as VRButton
	run_button.use(player.right_hand.hold_point)
	check(not vfd.running and electrical.last_hazard.contains("MCCB"), "VFD start is rejected without supply")
	electrical.trigger_hazard("Intento de arranque del VFD con tensión ausente.", "Compruebe MCCB, Q1, Q2 y Q3.")
	electrical.trigger_hazard("Intento de arranque del VFD con tensión ausente.", "Compruebe MCCB, Q1, Q2 y Q3.")
	check((station.get_node("WorkshopEnhancements") as WorkshopEnhancements)._coaching_message != "", "Repeated errors reveal additional didactic guidance")
	electrical._apply_loto()
	check(not electrical.is_loto_locked and electrical.last_hazard.contains("verificar 0 V"), "LOTO is rejected until zero voltage is verified")
	meter.cycle_mode()
	meter.set_desktop_probe_targets(neutral_test_point, ground_point)
	check(evaluation.current_step == EvaluationManager.Step.MEASURE_ZERO, "Neutral-to-neutral measurement cannot verify a dead phase")
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	meter.set_desktop_probe_targets(phase_l2, ground_point)
	meter.set_desktop_probe_targets(phase_l3, ground_point)
	check(evaluation.current_step == EvaluationManager.Step.APPLY_LOTO, "LOTO requires zero-voltage checks on all three phases")
	check(is_zero_approx(meter.get_reading()), "Desktop probes must read the live de-energized circuit")
	check(meter.mode == Multimeter.Mode.AC_VOLTAGE, "Multimeter selects AC voltage after OFF")
	check(is_zero_approx(meter.get_reading()), "Multimeter reads 0 V after the MCCB is opened")
	meter.cycle_mode()
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.CONTINUITY, "Multimeter continuity mode")
	check(meter.lcd_label.text.contains("OL"), "Continuity between isolated phase and neutral must read open circuit")
	meter.set_desktop_probe_targets(neutral_test_point, ground_point)
	check(meter.lcd_label.text.contains("0.3 Ω"), "Continuity across the same neutral bus must show low resistance")
	meter.set_desktop_probe_targets(fuse_input, fuse_output)
	check(meter.lcd_label.text.contains("0.1 Ω"), "A de-energized intact fuse reads low resistance")
	meter.set_desktop_probe_targets(coil_a1, coil_a2)
	check(meter.lcd_label.text.contains("38.0 Ω"), "A contactor coil displays its modeled resistance")
	meter.set_desktop_probe_targets(motor_u1, motor_u2)
	check(meter.lcd_label.text.contains("1.8 Ω"), "An isolated motor winding displays its modeled resistance")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.DIODE_TEST, "Multimeter diode-test range follows continuity")
	meter.set_desktop_probe_targets(diode_anode, diode_cathode)
	check(
		meter.lcd_label.text.contains("0.68 V") and is_equal_approx(meter.get_reading(), 0.68),
		"An isolated freewheel diode reads its forward voltage"
	)
	meter.set_desktop_probe_targets(diode_cathode, diode_anode)
	check(meter.lcd_label.text.contains("OL"), "A reverse-biased diode reads open circuit")
	meter.cycle_mode()
	check(meter.mode == Multimeter.Mode.OFF, "Multimeter cycles back to OFF")
	meter.clear_desktop_probe_targets()
	electrical._apply_loto()
	check(electrical.is_loto_locked, "LOTO is accepted after all phases have been verified dead")
	check(evaluation.current_step == EvaluationManager.Step.PROVE_METER_AFTER, "The procedure requires a final meter proving check")
	meter.cycle_mode()
	meter.set_desktop_probe_targets(meter_proof, meter_proof_return)
	check(evaluation.current_step == EvaluationManager.Step.COMPLETED, "The post-measurement proving check completes LOTO")
	electrical.reset_system()
	next_fault_button.use(player.right_hand.hold_point)
	check(workshop._fault_selection_index == 1, "Tablet fault selector advances to F1 open")
	apply_fault_button.use(player.right_hand.hold_point)
	check(electrical.active_fault_scenario == &"f1_open", "Tablet applies the selected F1 fault")
	check(
		is_equal_approx(float(fuse_input.get_meta(&"active_voltage", 0.0)), 24.0)
		and is_zero_approx(float(fuse_output.get_meta(&"active_voltage", 24.0)))
		and is_zero_approx(float(control_24v.get_meta(&"active_voltage", 24.0))),
		"An open F1 leaves its input energized but removes protected 24 V DC"
	)
	check(not electrical.can_start_vfd(), "An open F1 blocks VFD operation")
	meter.reset_meter()
	meter.cycle_mode()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(control_24v, control_0v)
	check(is_zero_approx(meter.get_reading()), "An open F1 removes the modeled control voltage")
	mccb.use(player.right_hand.hold_point)
	meter.cycle_mode()
	meter.set_desktop_probe_targets(fuse_input, fuse_output)
	check(meter.lcd_label.text.contains("OL"), "An isolated open F1 reads open circuit")
	electrical.clear_fault_scenario()
	electrical.reset_system()
	electrical.set_fault_scenario(&"f2_open")
	meter.reset_meter()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(meter_proof, meter_proof_return)
	check(is_zero_approx(meter.get_reading()), "An open F2 disables the meter-proving source")
	electrical.clear_fault_scenario()
	meter.reset_meter()
	meter.clear_desktop_probe_targets()
	electrical.reset_system()
	electrical.set_fault_scenario(&"l2_open")
	check(not electrical.can_start_vfd(), "An open L2 phase blocks VFD operation")
	meter.reset_meter()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(phase_l2, ground_point)
	check(is_zero_approx(meter.get_reading()), "An open L2 phase reads 0 V to neutral/earth")
	meter.set_desktop_probe_targets(voltage_source, phase_l2)
	check(is_zero_approx(meter.get_reading()), "An open L2 phase produces 0 V in L1-L2")
	meter.set_desktop_probe_targets(voltage_source, phase_l3)
	check(is_equal_approx(meter.get_reading(), 380.0), "The unaffected L1-L3 pair remains at 380 V")
	electrical.clear_fault_scenario()
	electrical.reset_system()
	vfd.reset_vfd()
	vfd.set_frequency(30.0)
	check(electrical.can_start_vfd(), "VFD startup interlock is satisfied after all breakers are restored")
	var vfd_reset := electrical.get_parent().get_node("VFDPanel/Reset") as VRButton
	var contactor_label := electrical.get_parent().get_node("ContactorLabel") as Label3D
	await frames(30)
	(electrical.get_parent().get_node("VFDPanel/Run") as VRButton).use(player.right_hand.hold_point)
	check(vfd.running, "VFD run/stop button")
	check(contactor_label.text == "CONTACTOR · CERRADO", "VFD run closes the force contactor")
	(electrical.get_parent().get_node("VFDPanel/Stop") as VRButton).use(player.right_hand.hold_point)
	check(not vfd.running, "Separate VFD stop button")
	check(contactor_label.text == "CONTACTOR · ABIERTO", "VFD stop opens the force contactor")
	vfd_reset.use(player.right_hand.hold_point)
	check(is_zero_approx(vfd.frequency_hz) and not vfd.running, "VFD reset button")
	await frames(30)
	vfd.set_frequency(20.0)
	run_button.use(player.right_hand.hold_point)
	check(vfd.running, "VFD runs before emergency-stop test")
	await frames(30)
	var current_conductor := station.get_node("MotorPhaseL1Conductor") as Area3D
	check(clamp_meter.begin_grab(player.left_hand.hold_point), "Clamp meter can be picked up with a VR hand")
	clamp_meter.set_jaws_closed(true)
	clamp_meter.set_measurement_target(current_conductor)
	check(clamp_meter.get_reading() > 0.0, "Closed clamp meter reads modeled current on the energized L1 conductor")
	clamp_meter.end_grab(Vector3.ZERO)
	clamp_meter.set_jaws_closed(false)
	emergency_stop.use(player.right_hand.hold_point)
	check(
		electrical.emergency_stop_active
		and not vfd.running
		and is_zero_approx(float(control_24v.get_meta(&"active_voltage", 24.0))),
		"Emergency stop latches, cuts 24 V DC and stops the VFD"
	)
	check(not electrical.can_start_vfd(), "VFD start remains interlocked while emergency stop is latched")
	vfd_reset.use(player.right_hand.hold_point)
	check(electrical.last_hazard.contains("emergencia"), "VFD reset is rejected while emergency stop is latched")
	emergency_release.use(player.right_hand.hold_point)
	check(
		not electrical.emergency_stop_active
		and is_zero_approx(float(control_24v.get_meta(&"active_voltage", 24.0))),
		"Turning the release ring unlatches the emergency stop but leaves SR1 open"
	)
	(industrial_panel.get_node("Control_safety_reset") as VRButton).use(player.right_hand.hold_point)
	check(
		electrical.safety_relay_reset
		and is_equal_approx(float(control_24v.get_meta(&"active_voltage", 0.0)), 24.0),
		"Resetting SR1 after release restores the control supply"
	)
	vfd.reset_vfd()
	electrical.set_fault_scenario(&"red_lead_open")
	meter.reset_meter()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(meter_proof, meter_proof_return)
	check(
		meter.lcd_label.text.contains("PUNTA ROJA")
		and is_zero_approx(meter.get_reading()),
		"An open red lead is detected during the Live-Dead-Live proving check"
	)
	electrical.clear_fault_scenario()
	meter.reset_meter()
	await frames(30)
	electrical.reset_system()
	vfd.reset_vfd()
	electrical.activate_f002()
	check(q3.state == ElectricalBreaker.State.TRIP, "F002 trips Q3")
	vfd_reset.use(player.right_hand.hold_point)
	check(vfd.fault_active and electrical.last_hazard.contains("Rearme bloqueado"), "VFD reset is rejected before the safe F002 sequence")
	mccb.use(player.right_hand.hold_point)
	meter.reset_meter()
	meter.cycle_mode()
	meter.set_desktop_probe_targets(voltage_source, ground_point)
	meter.set_desktop_probe_targets(phase_l2, ground_point)
	meter.set_desktop_probe_targets(phase_l3, ground_point)
	check(electrical.f002_step == ElectricalSystemController.F002Step.APPLY_LOTO, "F002 requires zero-voltage verification")
	electrical._apply_loto()
	check(electrical.is_loto_locked and electrical.f002_step == ElectricalSystemController.F002Step.REARM_Q3, "F002 accepts LOTO only after isolation and zero volts")
	run_button.use(player.right_hand.hold_point)
	check(not vfd.running and electrical.last_hazard.contains("LOTO"), "VFD start is rejected while LOTO is installed")
	mccb.use(player.right_hand.hold_point)
	check(mccb.state == ElectricalBreaker.State.OFF and electrical.last_hazard.contains("bloqueo LOTO"), "Installed LOTO mechanically prevents MCCB energization")
	q3.use(player.right_hand.hold_point)
	check(q3.state == ElectricalBreaker.State.ON, "F002 rearms Q3 only while locked out")
	electrical._on_loto_body_exited(loto_lock)
	mccb.use(player.right_hand.hold_point)
	check(electrical.f002_step == ElectricalSystemController.F002Step.RESET_VFD, "F002 requires safe re-energization before VFD reset")
	await frames(30)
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
	check(desktop_player.get_node_or_null("Camera3D/ShapeCast3D") is ShapeCast3D, "Desktop aim includes a volumetric fallback cast")
	check(desktop_camera.current, "Desktop station selects its FPS camera without OpenXR")
	check(absf(desktop_camera.global_position.y - 1.65) < 0.05, "Desktop FPS camera starts at eye height")
	check(absf(desktop_player.global_position.z - 1.8) < 0.01, "Desktop FPS player spawns in front of the cabinet")
	desktop_station.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS: VR template integration checks")
	else:
		print("FAIL: ", failures)
	quit(0 if failures.is_empty() else 1)
