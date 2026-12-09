# Validación manual · Quest 3

La validación de escritorio y la exportación Android/OpenXR quedan pendientes de ejecutar con Godot 4.7.2 disponible. En esta revisión no se encontró el ejecutable configurado en `X:\godot` ni en `PATH`; no se deben dar por aprobadas la compilación, la exportación ni las pruebas en Quest hasta registrar sus resultados.

| Prueba | Resultado esperado |
| --- | --- |
| Inicio | Imagen estéreo correcta; altura y escala métricas; cada mando controla su mano |
| Movimiento físico | Caminar, inclinarse y agacharse actualiza cabeza y cápsula sin sobrescribir tracking |
| Giro | Stick derecho gira una vez por pulsación; requiere volver al centro; gira alrededor de la cabeza |
| Teletransporte | Mantener A dibuja arco; soltar confirma solo verde; paredes, mesas, bordes y espacios ocupados son rechazados |
| Tracking perdido | Perder un mando libera su objeto y no confirma un teletransporte pendiente |
| Movimiento continuo | Desactivado al iniciar; botón activa / desactiva stick izquierdo; respeta paredes y rampa |
| Confort | Viñeta aparece al caminar; breve fundido al viajar; entrar con cabeza en sólido oscurece hasta salir |
| Modo sentado | Botón añade offset configurable; teletransporte coloca la cabeza sobre el destino |
| Agarre cercano | Grip toma el objeto próximo; mantener no lo suelta; soltar recupera física |
| Agarre remoto | Rayo bloqueado por paredes; objeto se acerca físicamente a la mano |
| Dos manos | Cada mano toma un objeto distinto; no se puede robar el que ya está retenido |
| Lanzamiento | El objeto conserva velocidad al soltar; entra en el cesto y registra progreso |
| Objeto en viaje | El objeto retenido acompaña el teletransporte; no adquiere velocidad de lanzamiento artificial |
| Linterna | Grip toma; gatillo enciende / apaga; haz sigue al objeto |
| UI del mundo | Gatillo pulsa cada botón una vez; rayos, texto y color muestran el objetivo |
| Palanca | Grip y movimiento lateral cambian valor entre 0 y 1; indicador responde |
| Estación eléctrica | Probar MCCB/Q1–Q3, puerta, botones VFD y tablet mediante rayo y proximidad de mano |
| Práctica LOTO | Abrir puerta, probar multímetro en 24 V AC, MCCB OFF, medir L1/L2/L3 contra N/PE, aplicar LOTO y volver a probar el instrumento |
| Multímetro / circuitos | Comprobar 380 V fase-fase, 220 V fase-neutro, 24 V DC con Q1, continuidad de F1/bobina/devanados solo desenergizados |
| Prueba de diodos | Aislado y sin tensión: 0,68 V directo en el diodo de rueda libre y OL al invertir las puntas |
| Multímetro / seguridad | Confirmar COM y VΩmA, advertencia de tensión en continuidad, y que 10 A no se indique para medición en paralelo |
| Selector de fallas | Aplicar F002, F1 abierto, L2 abierta y punta roja abierta; comprobar valores, diagnósticos y recuperación |
| Parada de emergencia | Presionar la seta, confirmar caída de 24 V DC/parada del VFD; girar el aro para rearmar |
| Salida del VFD | Verificar aviso de salida PWM que no se presenta como tensión V~ convencional |
| Práctica VFD | Verificar Q1–Q3, ajustar frecuencia, arrancar y detener; comprobar rampa de rotor/audio |
| Diagnóstico F002 | Q3 cae a TRIP; RESET prematuro se rechaza; completar medida cero, bloqueo, rearme Q3, retiro y RESET |
| Maniobras inseguras | Verificar destello, chispas, descarga audible y diagnóstico/corrección en tablet |
| Encaje | Acepta llave verde al soltar; rechaza cubos; extracción restaura física y cierra puerta |
| Puerta | Llave o botón abre / cierra; collider acompaña la animación |
| Háptica | Pulso discreto al enfocar, tomar, soltar, usar y viajar |
| Menú del sistema | Simulación pausa y audio se silencia; cerrar menú reanuda sin agarre retenido |
| Retirar visor | Detiene interacción; recuperación de foco restaura estado previo |
| Recentrado | Cancela interacción y teletransporte pendientes; tracking sigue coherente |
| Límite físico | Si runtime expone polígono, aviso aparece junto al borde; comprobar también el límite del sistema |
| Reinicio | Jugador y objetos vuelven; encaje vacío, puerta cerrada, palanca centrada, movimiento optativo apagado |
| Sesión prolongada | Medir FPS y tiempo de CPU / GPU a 90 Hz durante al menos 10 minutos, incluyendo linterna y varios objetos |

Exportación: verificar plantillas 4.7.2, SDK/JDK, ARM64, OpenXR y un identificador Android propio. Guardar el resultado de instalación y lanzamiento del APK; las pruebas headless no certifican estos pasos.
