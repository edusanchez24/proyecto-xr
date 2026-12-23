# Sala de Aprendizaje Eléctrico y Control Industrial XR

Simulador en primera persona para practicar diagnóstico eléctrico, medición segura y bloqueo LOTO en baja tensión (220 V AC, 380 V AC y 24 V DC) sin exponerse a tensión real. Está pensado para estudiantes de Electricidad y de Automatización y Robótica de INACAP Sede Renca.

Hecho en Godot 4.7 (renderizador Mobile) sobre una plantilla VR con OpenXR para Meta Quest 3 / 3S. Funciona en PC con teclado y ratón.

> Es un modelo didáctico: las lecturas, corrientes y protecciones están simplificadas. No reemplaza la instrucción en taller ni los procedimientos de la institución.

## Cómo ejecutar

1. Abre `project.godot` con Godot 4.7.2.
2. Pulsa F5. La escena principal es `examples/electrical_training/electrical_training.tscn`.
3. Elige una modalidad en el menú de inicio.

Desde PowerShell, en la raíz:

```powershell
.\tools\vr.ps1 -Mode Desktop
# PC con soporte Vulkan limitado:
.\tools\vr.ps1 -Mode Desktop -Compatibility
# Visor mediante su runtime OpenXR (por ejemplo, Quest Link):
.\tools\vr.ps1 -Mode XR
```

El helper acepta `-GodotPath` o la variable `GODOT_PATH`. Argumentos opcionales del juego, después de `--`: `--seed=123456` inicia ese caso sin menú y `--no-menu` omite el menú.

## Modalidades

| Modalidad | Qué muestra | Cómo termina |
| --- | --- | --- |
| Práctica guiada | Nombre de la falla y pasos pendientes | Al pulsar ENTREGAR con todos los pasos cumplidos |
| Examen aleatorio | Falla oculta; panel e indicadores no la delatan | Igual, además de las condiciones de fallo |
| Laboratorio libre | Selectores de escenarios y fallas de la tablet | No se evalúa |

Cada partida usa una **SEED**. La misma SEED, en la misma modalidad, repite tensiones, estado de las tomas y falla.

### Flujo de una misión

1. Inspeccionar: abrir el tablero.
2. Medir con el multímetro.
3. Elegir el diagnóstico en la tablet y pulsar **CONFIRMAR**.
4. Si la falla está en el tablero: probar el instrumento, bajar el MCCB, medir 0 V en L1, L2 y L3, instalar el candado y volver a probar el instrumento.
5. Corregir con **REPARAR** o con la maniobra física que corresponda.
6. Restablecer la energía y verificar midiendo.
7. Pulsar **ENTREGAR**.

### Evaluación

- Se parte con 100 puntos de seguridad. Una maniobra insegura descuenta 10, golpear un instrumento descuenta 5 y un diagnóstico errado descuenta 15.
- Fallo: tres diagnósticos errados, o puntaje en 0. En examen, también un cortocircuito (fallo inmediato) o entregar con menos de 60 puntos.
- El reporte (resultado, tiempo, pasos, infracciones y mediciones) se muestra en pantalla y se guarda como `reporte_<SEED>.txt` en la carpeta de usuario de Godot. En Windows: `%APPDATA%\Godot\app_userdata\Godot VR Template\`.

Estas reglas son criterios del proyecto; se deben ajustar a la pauta de evaluación que corresponda.

## Escenarios

| Escenario | Qué ocurre | Cómo se resuelve |
| --- | --- | --- |
| Sin falla | Instalación normal | Medir una toma, completar LOTO y arrancar el motor |
| F002 | Q3 disparado | MCCB OFF, 0 V, LOTO, rearmar Q3, restablecer y RESET en el variador |
| Punta dañada | El multímetro marca 0 V en puntos energizados | Reemplazar puntas y comprobar en una fuente viva |
| Fusible F1 abierto | Sin 24 V DC con la potencia viva | LOTO y reparación |
| Contactor KM1 soldado | La salida sigue viva tras detener | LOTO y reparación |
| Tierra PE desconectada | Fase a PE marca 0 V de forma engañosa | LOTO y reparación |
| Lazo 0-10 V abierto | Variador en marcha y motor detenido | LOTO y reparación |
| Pérdida de fase L2 | L2 sin tensión | LOTO y reparación |
| Falla en T-03 | Polaridad invertida, sin tierra, sin alimentación o sobretensión | Bajar Q4, verificar 0 V, reparar y subir Q4 |
| Sobrecarga de enchufes | Dos calefactores disparan Q4 | Desenchufar una carga y rearmar Q4 |

La modalidad avanzada (`Shift+N`) combina dos fallas.

Las tensiones varían por partida: normalmente entre 212 y 231 V fase-neutro, con perfiles de baja (182 a 198 V) y sobretensión (244 a 258 V). El mando va de 23,2 a 24,6 V DC.

## La sala

Sala de 6 × 5 × 3 m con zona de trabajo seguro a 1 m del tablero.

- **Tablero principal:** MCCB, Q1 a Q3, fusible F1, fuente 24 V DC, contactor, variador, bornes, barras N y PE. En la puerta: parada de emergencia, marcha y parada.
- **Compartimento de control:** diferencial, fusibles, relé de fases, relé térmico, PLC, selector Manual/0/Auto y relé de seguridad.
- **Muro de tomas:** T-01 (baja), T-02, T-03, T-04 con regleta, T-3F trifásica, Q4 de 10 A y una fuente de prueba viva de 220 V independiente del tablero.
- **Cargas:** una lámpara de 100 W y dos calefactores de 1600 W enchufables.
- **Instrumentos:** multímetro, pinza amperimétrica y candado LOTO, sobre la mesa junto a la tablet.
- **Otros:** motor trifásico con bornera, pizarra de referencia, interruptor de luces y zona de práctica de agarre.

## Controles

### PC

| Acción | Tecla |
| --- | --- |
| Moverse / correr | WASD / Shift |
| Agacharse | C o Ctrl |
| Usar o tomar | Clic izquierdo (Espacio también toma y suelta) |
| Soltar | G |
| Lanzar | Mantener y soltar Q (también Shift+G o clic medio) |
| Medir, enchufar o desenchufar | F o clic derecho |
| Dial, mordaza, candado, liberar seta | E |
| Borne VΩmA / 10 A | B (con multímetro en mano; también la rueda) |
| Referencia de la punta negra | T |
| Inspeccionar el instrumento | Mantener Z (Tab lo fija) |
| Reubicar frente al tablero | R |
| Partida nueva / avanzada | N / Shift+N |
| Escribir SEED | M |
| Menú / ayuda / cursor | P / H / Esc |

El borne de 10 A es para mediciones en serie. En paralelo sobre un punto energizado provoca cortocircuito.

### Visor (OpenXR)

| Acción | Control |
| --- | --- |
| Moverse | Stick izquierdo y teletransporte |
| Girar | Stick derecho, por pasos |
| Tomar, soltar y lanzar | Grip |
| Accionar o cambiar el dial | Gatillo |
| Enchufar una carga | Soltarla junto a la toma |
| Elegir modalidad, diagnosticar, reparar y entregar | Botones de la tablet |

En visor no hay menú plano ni HUD.

## Organización

```text
features/vr/
  player/       jugador, configuración, entrada, movimiento y confort
  hands/        manos, detección, agarre y feedback
  locomotion/   teletransporte y validación de destino
  interaction/  objetos, botones, linterna, palanca, encaje, puerta y estación eléctrica LOTO
  session/      ciclo de vida OpenXR y límite físico
examples/electrical_training/  escena principal y sala
examples/interaction_lab/  laboratorio de la plantilla
tools/                    ejecución, generación y verificación
scenes/                   entradas de compatibilidad del proyecto original
```

Cada función guarda escenas, scripts y recursos juntos. Archivos: snake_case; nodos y clases: PascalCase; señales y propiedades: snake_case. Referencias internas con nombres únicos de escena y dependencias inyectadas mediante configure(). La demo conecta señales y llama métodos públicos; las piezas VR no dependen del laboratorio ni de un autoload.

```text
VRPlayer (CharacterBody3D)
  BodyShape
  XROrigin (XROrigin3D)
    Head (XRCamera3D) → ComfortMask / BoundaryWarning
    LeftHand / RightHand (VRHand)
      Grip (XRController3D) → HandVisual / HoldPoint / GrabArea
      Aim (XRController3D) → InteractionRay / Beam / Hint
  InputAdapter / Locomotion / Teleport
  XRSession / Boundary / HeadCollision
```

Los trackers de Godot son **left_hand / right_hand**, con poses **grip / aim**. El mapa OpenXR mantiene rutas /user/hand/left y /user/hand/right y acciones grip_pose / aim_pose; el runtime las traduce a nombres de pose de Godot. Acciones utilizadas: primary (sticks), grip, trigger, ax_button y haptic. Se eliminan grab, move y turn antiguos porque no tenían bindings.

| Capa física | Bit | Uso |
| --- | --- | --- |
| World | 1 | Suelo, paredes, puertas y plataformas |
| Grabbable | 2 | Objetos físicos |
| Player | 4 | Cápsula del jugador |
| Interactable | 8 | Botones y palancas |
| Socket | 16 | Receptores |

Rayos: máscara 11 (World + Grabbable + Interactable); una pared bloquea el alcance. Jugador: máscara 9 (World + Interactable). Objetos: no colisionan con la cápsula del jugador para evitar que un objeto retenido lo empuje.

## Reutilizar en otro proyecto

1. Copia el proyecto sin .godot/, .git/ ni el build Android generado. Cambia nombre, icono e identificador Android antes de distribuir.
2. Conserva features/vr/, openxr_action_map.tres y la configuración OpenXR de project.godot.
3. Crea un mundo e instancia **features/vr/player/vr_player.tscn** a nivel del suelo. Añade suelo con colisión. No escales la raíz del jugador ni sus formas de colisión.
4. Marca cuerpos transitables con el grupo **vr_teleportable**. Paredes y mesas quedan fuera. El destino necesita espacio para la cápsula y soporte bajo toda su huella.
5. Instancia escenas de interaction/ y ajusta sus exports. Para otros modelos, adapta mesh y shape y conserva los nombres únicos utilizados por su script.
6. Cambia **player/default_vr_settings.tres** o asigna otro VRSettings a VRPlayer.defaults. Cada jugador duplica su configuración; los cambios de confort son locales.
7. Conecta VRButton.activated, VRLever.value_changed, VRSocket.inserted o VRGrabbable.used con tu lógica. La linterna muestra cómo extender un objeto usable.
8. Selecciona tu escena principal y elimina el laboratorio cuando ya no lo necesites.

Contrato de interacción: begin_grab(anchor) -> bool, end_grab(velocity), use(anchor) y get_prompt() -> String. Implementa los métodos necesarios en el cuerpo detectado. Objetos movibles: seguimiento físico en _integrate_forces(), sin cambiar de padre. Los controles fijos liberan el agarre al teletransportar; los objetos movibles retenidos acompañan al jugador.

scenes/xr_main.tscn y scenes/grabbable_cube.tscn conservan sus UID y delegan en escenas nuevas. Los scripts originales de agarre y arranque se sustituyen por componentes estandarizados.

## Confort y rendimiento

- Teletransporte y giro por pasos siempre disponibles. Movimiento continuo optativo con viñeta configurable; no se incluye giro continuo.
- Giro alrededor de la cabeza y compensación de desplazamiento físico al teletransportar. Agacharse adapta la cápsula; el tracking permanece bajo control del runtime.
- Si la cabeza entra en un sólido virtual, la vista se oscurece hasta que salga. El aviso de proximidad utiliza XRInterface.get_play_area() cuando está disponible. El límite físico no restringe los destinos del mundo virtual.
- Pérdida de foco / sesión pausa simulación, silencia audio y libera agarres; al volver se restaura el estado previo. Perder tracking invalida entradas y no confirma teletransporte pendiente.
- Mobile/Vulkan, luces sin sombras y geometría sencilla (la sala usa una luz direccional y luces puntuales de bajo alcance). Se solicita 90 Hz cuando el runtime lo admite y los ticks de física se ajustan a la frecuencia informada. Los 90 FPS deben medirse en Quest 3.

El límite del runtime sigue siendo la referencia física; algunos runtimes no exponen su polígono y el aviso adicional no se muestra.

## Exportar a Quest 3

Preset **Meta Quest**: Android, Gradle, ARM64 y OpenXR. Identificador de ejemplo: org.godotengine.vrtemplate; cámbialo por el de tu producto.

Instala plantillas de exportación de la misma versión, JDK 17 y Android SDK; configura las rutas en Godot y regenera el build Android al cambiar de motor. android/ es generado e ignorado por Git. El plugin OpenXR Vendors añade opciones del fabricante; desde Godot 4.6 es opcional para muchos dispositivos, pero debe revisarse para publicación en tiendas.

Referencias oficiales: [configuración XR](https://docs.godotengine.org/en/stable/tutorials/xr/setting_up_xr.html), [sesión y foco](https://docs.godotengine.org/en/stable/tutorials/xr/a_better_xr_start_script.html), [deploy Android](https://docs.godotengine.org/en/stable/tutorials/xr/deploying_to_android.html) y [trackers y poses OpenXR](https://github.com/godotengine/godot/blob/master/modules/openxr/openxr_interface.cpp).

## Exportar a Windows

Preset **Windows Desktop** (x86_64, con los recursos incrustados). En Godot: **Proyecto → Exportar → Windows Desktop**; la salida es `build/windows/SalaElectricaXR.exe`. Requiere las plantillas de exportación de la misma versión del motor (**Editor → Administrar plantillas de exportación**). La carpeta `build/` no se versiona.

## Verificación

`tools/vr.ps1 -Mode Verify` ejecuta la verificación de la plantilla (`tools/verify_template.gd`). Las verificaciones del simulador se ejecutan aparte, después de importar el proyecto:

```powershell
$godot = 'X:\godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --xr-mode off --path . --script res://tools/verify_phase2.gd -- --desktop
```

| Script | Comprueba |
| --- | --- |
| `verify_template.gd` | Plantilla VR, tablero, LOTO, variador y F002 |
| `verify_phase2.gd` | SEED, tomas, cargas, borne 10 A y escenarios |
| `verify_phase3.gd` | Que nada atraviese la puerta, que los controles se puedan apuntar y que el jugador no salga de la sala |
| `verify_phase4.gd` | Teclado y ratón simulados, tarjeta contextual, clavijas y lanzamiento |
| `verify_phase5.gd` | Menú, los diez escenarios de principio a fin, condiciones de fallo y reporte |

## Estado de las pruebas y límites

**Comprobado de forma automática** con Godot 4.7.1 sin visor, en Linux: las cinco verificaciones anteriores y la generación del `.exe`, cuyo contenido arrancó con el motor de Linux.

**Pendiente de documentar o probar:**

- Registro de las pruebas manuales en PC con Godot 4.7.2.
- Ejecución del `.exe` en Windows.
- Meta Quest 3S: interacción, confort, háptica y rendimiento. Completar [docs/quest_validation.md](docs/quest_validation.md).
- Exportación Android (APK).
- Prueba con usuarios externos.

**Limitaciones conocidas:**

- En visor, las puntas van fijas al multímetro y no se mueven por separado, por lo que medir no está adaptado; tampoco hay controles para cambiar de borne o de referencia.
- Una fase abierta medida contra otra fase marca 0 V (simplificación).
- El compartimento de control usa pulsadores en lugar de palancas y el fusible F1 no se extrae físicamente.
- Si sobrescribes las escenas con `tools/vr.ps1 -Mode Rebuild` se pierden cambios de diseño; no lo uses sobre este proyecto sin respaldo.
