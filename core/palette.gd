extends RefCounted
## Colores del juego. Los valores > 1.0 brillan gracias al glow HDR (core/glow_environment.tres).

const PLAYER := Color(1.9, 0.6, 0.3)
const ECHO := Color(0.35, 1.4, 1.9)
const EXIT := Color(0.6, 1.9, 0.9)
const TERMINAL := Color(0.5, 1.8, 0.7)
const WALL_EDGE := Color(0.35, 0.45, 1.3)
const FLOOR := Color(0.06, 0.06, 0.1)
const FLOOR_LINE := Color(0.11, 0.11, 0.18)
const WALL := Color(0.015, 0.015, 0.03)

## Cada canal (letra) une placas y puertas: la placa "a" abre la puerta "A".
const CHANNEL_COLORS := {
	"a": Color(1.9, 0.35, 1.3),
	"b": Color(1.8, 1.4, 0.25),
	"c": Color(0.45, 1.8, 0.5),
	"d": Color(1.1, 0.55, 1.9),
}


static func channel_color(channel: String) -> Color:
	return CHANNEL_COLORS.get(channel, Color.WHITE)
