class_name ScenarioGenerator
extends RefCounted
## Variables de una partida. Todo sale de una SEED: la misma semilla reproduce el mismo caso.
## No toca nodos, así que se puede probar sin escena.

const SCENARIO_IDS: Array[StringName] = [
	&"nominal",
	&"f002_trip",
	&"false_zero_probe",
	&"f1_blown_live_power",
	&"km1_welded",
	&"floating_pe",
	&"analog_ref_open",
	&"phase_loss_l2",
	&"socket_fault",
	&"overload_socket"
]
const SOCKET_IDS: Array[StringName] = [&"T-01", &"T-02", &"T-03", &"T-04", &"T-3F"]
const T03_CONDITIONS: Array[StringName] = [
	&"reversed_polarity", &"no_ground", &"dead_breaker", &"high_voltage"
]
const LOAD_WATTS: Dictionary[StringName, float] = {
	&"none": 0.0,
	&"lamp": 100.0,
	&"heater": 1600.0
}
const Q4_RATING_A: float = 10.0

## Voltaje entre dos fases separadas 120°. Con 220 V F-N da 381 V.
static func line_voltage(first: float, second: float) -> float:
	if first <= 0.1 or second <= 0.1:
		# Simplificación: una fase abierta queda sin referencia y el par no marca.
		return 0.0
	return sqrt(first * first + second * second + first * second)

static func random_seed_value() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(100000, 999999)

## Devuelve las variables de la partida. Con scenario_id vacío, el escenario también sale de la semilla.
static func generate(seed_value: int, scenario_id: StringName = &"", advanced: bool = false) -> Dictionary[StringName, Variant]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	# Se consumen siempre en el mismo orden para que forzar un escenario no cambie las tensiones.
	var scenario_roll := rng.randi_range(0, SCENARIO_IDS.size() - 1)
	var extra_roll := rng.randi()
	var profile_roll := rng.randf()
	var under_voltage := rng.randf_range(182.0, 198.0)
	var over_voltage := rng.randf_range(244.0, 258.0)
	var base_voltage := rng.randf_range(214.0, 229.0)
	var imbalance: Array[float] = [
		rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0)
	]
	var control_voltage := snappedf(rng.randf_range(23.2, 24.6), 0.1)
	var frequency := snappedf(rng.randf_range(49.8, 50.2), 0.01)
	var reference_voltage := snappedf(rng.randf_range(216.0, 228.0), 0.1)
	var motor_tolerance := rng.randf_range(0.9, 1.1)
	var lamp_tolerance := rng.randf_range(0.9, 1.1)
	var heater_tolerance := rng.randf_range(0.9, 1.1)
	var t03_roll := rng.randi_range(0, T03_CONDITIONS.size() - 1)
	var t03_healthy_roll := rng.randf()

	var scenario: StringName = scenario_id if not scenario_id.is_empty() else SCENARIO_IDS[scenario_roll]
	var scenarios: Array[StringName] = [scenario]
	if advanced:
		var candidates: Array[StringName] = []
		for candidate: StringName in SCENARIO_IDS:
			if candidate != &"nominal" and candidate != scenario:
				candidates.append(candidate)
		scenarios.append(candidates[extra_roll % candidates.size()])

	# Con pérdida de L2 las otras dos fases quedan en rango normal para aislar la falla.
	var losing_phase := scenarios.has(&"phase_loss_l2")
	var profile: StringName = &"normal"
	if not losing_phase and profile_roll < 0.12:
		profile = &"undervoltage"
		base_voltage = under_voltage
	elif not losing_phase and profile_roll > 0.88:
		profile = &"overvoltage"
		base_voltage = over_voltage

	var voltages: Array[float] = []
	for index: int in range(3):
		var value := base_voltage + imbalance[index]
		match profile:
			&"undervoltage":
				value = clampf(value, 182.0, 198.0)
			&"overvoltage":
				value = clampf(value, 244.0, 258.0)
			_:
				value = clampf(value, 212.0, 231.0)
		voltages.append(snappedf(value, 0.1))

	var sockets: Dictionary[StringName, StringName] = {}
	for socket_id: StringName in SOCKET_IDS:
		sockets[socket_id] = &"normal"
	# T-03 puede salir con falla en cualquier partida; socket_fault la garantiza.
	if scenarios.has(&"socket_fault") or (scenario != &"nominal" and t03_healthy_roll > 0.7):
		sockets[&"T-03"] = T03_CONDITIONS[t03_roll]

	var loads: Dictionary[StringName, StringName] = {}
	for socket_id: StringName in SOCKET_IDS:
		loads[socket_id] = &"none"
	if scenarios.has(&"overload_socket"):
		loads[&"T-02"] = &"heater"
		loads[&"T-04"] = &"heater"

	if losing_phase:
		profile = &"phase_loss_l2"
		voltages[1] = 0.0

	return {
		&"seed": seed_value,
		&"scenarios": scenarios,
		&"grid_profile": profile,
		&"v_l1": voltages[0],
		&"v_l2": voltages[1],
		&"v_l3": voltages[2],
		&"v_control_dc": control_voltage,
		&"grid_frequency_hz": frequency,
		&"v_reference": reference_voltage,
		&"motor_tolerance": motor_tolerance,
		&"load_tolerance": {&"none": 1.0, &"lamp": lamp_tolerance, &"heater": heater_tolerance},
		&"sockets": sockets,
		&"loads": loads
	}

## Valores exactos de catálogo, usados cuando no hay partida sembrada.
static func nominal_values() -> Dictionary[StringName, Variant]:
	var sockets: Dictionary[StringName, StringName] = {}
	var loads: Dictionary[StringName, StringName] = {}
	for socket_id: StringName in SOCKET_IDS:
		sockets[socket_id] = &"normal"
		loads[socket_id] = &"none"
	return {
		&"grid_profile": &"normal",
		&"v_control_dc": 24.0,
		&"grid_frequency_hz": 50.0,
		&"v_reference": 220.0,
		&"motor_tolerance": 1.0,
		&"load_tolerance": {&"none": 1.0, &"lamp": 1.0, &"heater": 1.0},
		&"sockets": sockets,
		&"loads": loads
	}
