# DOSSIER TÉCNICO DE IMPLEMENTACIÓN: SIMULADOR DE TABLERO ELÉCTRICO VR
**Motor Target:** Godot Engine 4.7 (OpenXR / componentes VR propios del proyecto)
**Dispositivo Target:** Meta Quest 3S (Standalone Android / Link)  
**Repositorio Base:** `https://github.com/soyelseba/proyecto-xr.git`  
**Contexto de Aplicación:** Simulación didáctica de procedimientos de seguridad eléctrica (LOTO) y maniobra en gabinete de distribución de baja tensión y VFD.

---

## 1. RESUMEN DEL PROYECTO Y REQUISITOS TÉCNICOS

El objetivo de este proyecto es implementar una experiencia interactiva en VR donde el estudiante pueda:
1. Realizar el procedimiento de **desenergización y corte de energía** mediante el interruptor principal (MCCB).
2. Verificar la **ausencia de tensión ($0.0\,\text{V}$)** usando un multímetro virtual (Tester con dos puntas de prueba).
3. Aplicar el procedimiento **LOTO (Lockout / Tagout)** colocando un candado de seguridad en el MCCB.
4. Manipular **disyuntores DIN (MCB)** y ajustar frecuencia en un **Variador de Frecuencia (VFD)** mediante una interfaz 2D incrustada en 3D (`SubViewport`).
5. Recibir evaluación en tiempo real (Checklist) y retroalimentación de riesgo (arco eléctrico simulado si se comete un error crítico).

### Estado de implementación en este repositorio

La escena ejecutable es `examples/interaction_lab/interaction_lab.tscn`, que instancia `features/vr/interaction/electrical/electrical_station.tscn`. El proyecto usa `VRGrabbable`, `VRLever` y `VRButton` propios; XRTools no es una dependencia instalada ni se debe añadir para completar esta estación.

La composición eléctrica actual es:

```text
ElectricalStation
├── Cabinet / rieles DIN / canaletas / buses N y PE
├── MCCB, Q1, Q2, Q3 (ElectricalBreaker sobre VRLever)
├── VoltageSource / GroundPoint
├── CabinetDoor (ElectricalCabinetDoor sobre AnimatableBody3D)
├── Multimeter (Multimeter sobre VRGrabbable, LCD SubViewport y puntas)
├── LOTOLock / LOTOReceiver
├── VFDPanel (pantalla SubViewport y botones +, -, RUN, STOP, RESET)
├── VFDController → Motor/RotatingAssembly
├── ElectricalController / EvaluationManager
├── WorkshopEnhancements → mesa y tablet 3D generadas
└── DesktopFPSPlayer (solo escritorio; se libera si OpenXR está activo)
```

En PC, WASD mueve, Shift corre, el ratón mira, clic izquierdo interactúa, E cambia modo/aplica LOTO y F o clic derecho conecta las puntas virtuales. La posición inicial está frente al gabinete, con cámara a 1,65 m del suelo. En OpenXR el controlador de escritorio se elimina y conserva el flujo del jugador VR. El circuito modela 220 V AC fase-neutro en los bornes de prueba; la etiqueta MCCB indica la clase nominal de 380 V.

La secuencia de seguridad F002 es MCCB OFF → lectura verificada de 0 V → LOTO aplicado → Q3 rearmado → LOTO retirado → MCCB ON → RESET del VFD. La salida del VFD exige MCCB y Q1–Q3 en ON; el arco eléctrico incluye luz, partículas y sonido sintetizado.

---

## 2. ARQUITECTURA DEL PROYECTO Y ÁRBOLES DE NODOS

### 2.1 Estructura Principal de la Escena (`res://scenes/main_simulation.tscn`)

```text
MainSimulation (Node3D)  [Script: ElectricalSystemController.gd]
 │
 ├── XROrigin3D
 │    ├── XRCamera3D
 │    ├── LeftHand (XRController3D)
 │    │    └── FunctionPickup (XRToolsFunctionPickup)
 │    └── RightHand (XRController3D)
 │         └── FunctionPickup (XRToolsFunctionPickup)
 │
 ├── Environment
 │    ├── WorldEnvironment
 │    └── DirectionalLight3D
 │
 ├── GabineteElectrico (Node3D)
 │    ├── MeshArmario (MeshInstance3D)
 │    ├── PuertaGabinete (XRToolsInteractableHinge)
 │    ├── MCCB_MainSwitch (XRToolsInteractableHinge)
 │    │    └── SnapZoneLOTO (XRToolsSnapZone)
 │    ├── RielDIN (Node3D)
 │    │    ├── MCB_01 (XRToolsInteractableHinge)
 │    │    ├── MCB_02 (XRToolsInteractableHinge)
 │    │    └── ... (MCB_N)
 │    ├── VFDPanel (MeshInstance3D)
 │    │    └── SubViewport (SubViewport)
 │    │         └── VFD_UI (Control)
 │    └── PuntosDePrueba (Node3D)
 │         ├── Terminal_L1 (Area3D) [Group: "voltage_source", voltage=220.0]
 │         ├── Terminal_L2 (Area3D) [Group: "voltage_source", voltage=220.0]
 │         └── Terminal_Neutral (Area3D) [Group: "ground_point", voltage=0.0]
 │
 ├── MesaHerramientas (StaticBody3D)
 │    ├── Multimetro (XRToolsPickable) [Script: Multimeter.gd]
 │    │    ├── BodyMesh (MeshInstance3D)
 │    │    ├── DisplayLabel (Label3D)
 │    │    ├── CablePositivo (Path3D / Area3D) [Group: "probe_red"]
 │    │    └── CableNegativo (Path3D / Area3D) [Group: "probe_black"]
 │    └── CandadoLOTO (XRToolsPickable) [Group: "loto_lock"]
 │
 └── EvaluadorSimulacion (Node) [Script: EvaluationManager.gd]
      └── HUD_Tablet (MeshInstance3D + SubViewport / Label3D)
```

---

## 3. SCRIPTS PRINCIPALES EN GDSCRIPT (GODOT 4.7)

> Los bloques de código de esta sección documentan el diseño inicial; no son los scripts vigentes. La implementación verificable está en `features/vr/interaction/electrical/` y los componentes base en `features/vr/interaction/`.

### 3.1 Controlador del Sistema Eléctrico (`ElectricalSystemController.gd`)

```gdscript
class_name ElectricalSystemController
extends Node3D

signal power_state_changed(is_powered: bool)
signal loto_applied(success: bool)
signal arc_flash_triggered(reason: String)

@export_category("Componentes")
@export var mccb_hinge: XRToolsInteractableHinge
@export var snap_zone_loto: XRToolsSnapZone
@export var vfd_display_mesh: MeshInstance3D

var is_main_power_on: bool = true
var is_loto_locked: bool = false

func _ready() -> void:
	if mccb_hinge:
		mccb_hinge.hinge_moved.connect(_on_mccb_moved)
	if snap_zone_loto:
		snap_zone_loto.has_snapped.connect(_on_loto_snapped)
		snap_zone_loto.has_unsnapped.connect(_on_loto_unsnapped)

func _on_mccb_moved(angle: float) -> void:
	# Asumiendo que 0 grados = OFF y 45+ grados = ON
	var new_power_state: bool = angle > 20.0
	
	if is_loto_locked and new_power_state:
		# Intento inválido de encendido con candado puesto
		mccb_hinge.transform = mccb_hinge.transform # Mantener cerrado
		return

	if is_main_power_on != new_power_state:
		is_main_power_on = new_power_state
		power_state_changed.emit(is_main_power_on)
		_update_voltage_points()

func _on_loto_snapped(what: Node3D) -> void:
	if not is_main_power_on:
		is_loto_locked = true
		loto_applied.emit(true)
	else:
		# Error crítico: Intentar poner candado con el circuito con tensión
		arc_flash_triggered.emit("Intento de bloqueo LOTO con línea energizada")

func _on_loto_unsnapped(_what: Node3D) -> void:
	is_loto_locked = false

func _update_voltage_points() -> void:
	var sources = get_tree().get_nodes_in_group("voltage_source")
	for node in sources:
		if node is Area3D:
			node.set_meta("active_voltage", 220.0 if is_main_power_on else 0.0)

func trigger_hazard(reason: String) -> void:
	arc_flash_triggered.emit(reason)
```

### 3.2 Lógica del Multímetro Virtual (`Multimeter.gd`)

```gdscript
class_name Multimeter
extends XRToolsPickable

@export var display_label: Label3D
@export var red_probe_area: Area3D
@export var black_probe_area: Area3D

var positive_voltage: float = 0.0
var negative_voltage: float = 0.0
var is_black_grounded: bool = false

func _ready() -> void:
	super._ready()
	if red_probe_area:
		red_probe_area.area_entered.connect(_on_red_probe_entered)
		red_probe_area.area_exited.connect(_on_red_probe_exited)
	if black_probe_area:
		black_probe_area.area_entered.connect(_on_black_probe_entered)
		black_probe_area.area_exited.connect(_on_black_probe_exited)

func _process(_delta: float) -> void:
	_update_reading()

func _on_red_probe_entered(area: Area3D) -> void:
	if area.is_in_group("voltage_source"):
		positive_voltage = area.get_meta("active_voltage", 0.0)

func _on_red_probe_exited(area: Area3D) -> void:
	if area.is_in_group("voltage_source"):
		positive_voltage = 0.0

func _on_black_probe_entered(area: Area3D) -> void:
	if area.is_in_group("ground_point"):
		is_black_grounded = true

func _on_black_probe_exited(area: Area3D) -> void:
	if area.is_in_group("ground_point"):
		is_black_grounded = false

func _update_reading() -> void:
	if not display_label:
		return
		
	if is_black_grounded:
		var delta_v = positive_voltage - negative_voltage
		display_label.text = "%.1f V AC" % delta_v
	else:
		display_label.text = "--- V"
```

### 3.3 Evaluador del Procedimiento y Checklist (`EvaluationManager.gd`)

```gdscript
class_name EvaluationManager
extends Node

@export var system_controller: ElectricalSystemController
@export var multimeter: Multimeter
@export var status_tablet_label: Label3D

enum Step { STEP_POWER_OFF, STEP_MEASURE_ZERO, STEP_APPLY_LOTO, COMPLETED }
var current_step: Step = Step.STEP_POWER_OFF

func _ready() -> void:
	if system_controller:
		system_controller.power_state_changed.connect(_on_power_changed)
		system_controller.loto_applied.connect(_on_loto_applied)
		system_controller.arc_flash_triggered.connect(_on_hazard)
	_update_ui()

func _on_power_changed(is_powered: bool) -> void:
	if current_step == Step.STEP_POWER_OFF and not is_powered:
		current_step = Step.STEP_MEASURE_ZERO
		_update_ui()

func _process(_delta: float) -> void:
	if current_step == Step.STEP_MEASURE_ZERO:
		if multimeter and multimeter.display_label.text == "0.0 V AC":
			current_step = Step.STEP_APPLY_LOTO
			_update_ui()

func _on_loto_applied(success: bool) -> void:
	if current_step == Step.STEP_APPLY_LOTO and success:
		current_step = Step.COMPLETED
		_update_ui()

func _on_hazard(reason: String) -> void:
	status_tablet_label.text = "ERROR CRÍTICO: " + reason + "\nReiniciando evaluación..."

func _update_ui() -> void:
	match current_step:
		Step.STEP_POWER_OFF:
			status_tablet_label.text = "Paso 1: Abra el gabinete y baje el interruptor principal (MCCB)."
		Step.STEP_MEASURE_ZERO:
			status_tablet_label.text = "Paso 2: Con el multímetro, verifique tensión cero entre Fase y Tierra."
		Step.STEP_APPLY_LOTO:
			status_tablet_label.text = "Paso 3: Instale el candado LOTO en el interruptor principal."
		Step.COMPLETED:
			status_tablet_label.text = "¡PROCEDIMIENTO DE SEGURIDAD COMPLETADO CON ÉXITO!"
```

---

## 4. PASOS DE IMPLEMENTACIÓN PARA EL AGENTE / DESARROLLADOR

1. **Clonar e Inicializar Repositorio:**
   ```bash
   git clone https://github.com/soyelseba/proyecto-xr.git
   cd proyecto-xr
   ```
2. **Verificar OpenXR sin sustituir la arquitectura del proyecto:**
   - Mantener `project.godot`, `export_presets.cfg` y `openxr_action_map.tres`; la estación usa los componentes VR propios ya incluidos.
3. **Creación de SubViewport para VFD:**
   - Crear una escena `VFD_UI.tscn` (Control) con pantalla digital de Hz y botones de arranque.
   - Asignar `VFD_UI.tscn` dentro del `SubViewport` proyectado en el `MeshInstance3D` del panel del VFD.
4. **Asignación de Grupos y Colisiones:**
   - Conservar los bits de capa del proyecto: 1 mundo, 2 objetos agarrables, 4 jugador, 8 interactuables, 16 sockets y 32 sensores del multímetro. Los bornes se identifican con los grupos `voltage_source` y `ground_point`.
5. **Verificación en Meta Quest 3S:**
   - Exportar como APK utilizando la plantilla de Android con la extensión OpenXR activada en las preferencias del proyecto.