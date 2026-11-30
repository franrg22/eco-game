# ECO

> El tiempo no se recupera. Solo se usa.

Juego de puzles y sigilo en 2D top-down hecho con **Godot 4.7 + GDScript**.
Tienes **30 segundos** por bucle. Cuando el bucle termina, todo vuelve atrás… y lo que hiciste se queda
como un **eco** que repite exactamente tus pasos. Usa a tus versiones pasadas para pisar placas,
abrir puertas y (pronto) distraer guardias.

## Cómo abrirlo

1. Descarga el repo (o `git clone`).
2. Abre Godot 4.7 → **Importar** → selecciona `project.godot`.
3. Pulsa **F5**.

La primera vez Godot creará la carpeta `.godot/` y archivos `.uid`: es normal.

## Controles

| Tecla | Acción |
|---|---|
| WASD / flechas | Mover |
| E | Leer terminal |
| ESPACIO | Cerrar el bucle ya (tu recorrido se convierte en eco) |
| R | Reiniciar la planta (borra los ecos) |
| ESC | Volver al menú |
| ENTER | Avanzar textos |

## Estructura

```
core/        game.tscn (partida), loop_manager.gd y game_state.gd (autoloads), paleta, glow
gameplay/    player/, echo/, level/ (constructor de mapas), interactables/ (placas, puertas, salida, terminal)
data/        levels.gd → todas las plantas, textos e historia
ui/          título, HUD, pantallas de historia, terminal
docs/        LORE.md (biblia de la historia)
```

## Crear niveles

Los niveles son mapas de texto en `data/levels.gd`:

```
#  muro      .  suelo      P  inicio      X  salida      T  terminal
a-d  placa de presión        A-D  puerta (se abre con TODAS las placas de su letra pulsadas)
```

Copia un bloque, dibuja el mapa (todas las filas con el mismo ancho) y listo.

## Hoja de ruta

- [x] **Entrega 1**: núcleo de bucles y ecos, placas, puertas, terminales, plantas -1 y -2, historia
- [ ] **Entrega 2**: guardias con cono de visión (que también persiguen a tus ecos), cámaras, botín, plantas -3 a -5, guardado
- [ ] **Entrega 3**: arte final, sonidos, música, efectos y final de la historia
