# ECO

> El tiempo no se recupera. Solo se usa.

Juego de puzles y sigilo en 2D top-down hecho con **Godot 4.7 + GDScript**.
Tienes **30 segundos** por bucle. Cuando el bucle termina, todo vuelve atrás… y lo que hiciste se queda
como un **eco** que repite exactamente tus pasos. Usa a tus versiones pasadas para pisar placas,
accionar palancas, distraer guardias y abrirte paso hasta el fondo de la torre de CRONOS.

Pero cuidado: **cada bucle cuesta**. El Eco saca el tiempo de algún sitio, y el final depende de cuánto gastes.

## Cómo abrirlo

1. Descarga el repo (o `git clone`).
2. Abre Godot 4.7 → **Importar** → selecciona `project.godot`.
3. Pulsa **F5**.

La primera vez Godot importará las imágenes y fuentes y creará `.godot/` y archivos `.uid`: es normal.

## Controles

| Tecla | Acción |
|---|---|
| WASD / flechas | Mover |
| E | Usar (terminales, palancas) |
| ESPACIO | Cerrar el bucle ya (tu recorrido se convierte en eco) |
| R | Reiniciar la planta (borra los ecos) |
| ESC | Pausa / saltar cinemática |
| ENTER | Avanzar textos |

## Reglas

- **Placas** (cuadrado de color): activas mientras alguien las pisa (tú o un eco).
- **Palancas**: se accionan con E. Si pulsaste E en una palanca, tu eco también lo hará en ese mismo instante.
- **Puertas**: se abren cuando **todas** las placas y palancas de su color están activas.
- **Paradoja**: si un eco choca con algo que no estaba cuando lo grabaste (una puerta cerrada, un enemigo), se rompe.
- **Reserva**: cada bucle de la historia gasta 3 meses de una reserva de 37 años. Las plantas rejugadas desde el menú no gastan.

## Enemigos

| | Ve a Vera | Ve a los ecos | Cómo usarlo |
|---|---|---|---|
| **Celador** (guardia con reloj por cabeza) | Sí: "?" = sospecha, "!" = te pilla | Sí, y los persigue hasta romperlos | Usa un eco como **cebo** |
| **Péndulo** (centinela de techo que barre) | Sí, muy rápido | No: los ecos le son invisibles | Un eco delante **te tapa** de su mirada |
| **Lapso** (agujero en el tiempo) | Si te toca | Se come el eco más cercano | Dale **otro eco** que perseguir |

## Estructura

```
core/        game.tscn (partida), autoloads (loop_manager, game_state), arte/fuentes, paleta, glow
gameplay/    player/ (Vera + bufanda), echo/ (+ shader holográfico), level/ (constructor de mapas, A*),
             interactables/ (placas, palancas, puertas, salida, terminal), enemies/ (celador, péndulo, lapso)
data/        levels.gd (8 plantas, textos, enemigos) · story.gd (cinemáticas y finales)
ui/          título, HUD, pausa, historia, terminal, cinemáticas
assets/      sprites, tiles, ilustraciones de cinemáticas, fuentes (OFL)
tools/art/   generate_art.py: genera todo el arte por código (python3 tools/art/generate_art.py)
docs/        LORE.md (biblia de la historia)
```

## Crear niveles

Los niveles son mapas de texto en `data/levels.gd`:

```
#  muro      .  suelo      P  inicio      X  salida      T  terminal
a-d  placa      1-4  palanca (canal a-d)      A-D  puerta
```

Los enemigos van en la lista `"enemies"` del nivel, con coordenadas en casillas (en la cabecera del archivo está el formato).

## Hoja de ruta

- [x] **Entrega 1**: núcleo de bucles y ecos, placas, puertas, terminales, 2 plantas
- [x] **Entrega 2**: 8 plantas, 3 enemigos, palancas, paradojas, la reserva y 2 finales, cinemáticas, arte nuevo, luces y sombras, fuentes, menú, pausa y guardado
- [ ] **Entrega 3**: sonido y música, ajuste fino de dificultad con tu feedback, más pulido visual
