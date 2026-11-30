extends RefCounted
## Colores del juego. Los valores > 1.0 brillan gracias al glow HDR (core/glow_environment.tres).

const PLAYER := Color(1.9, 0.6, 0.3)
const SCARF := Color(1.7, 0.42, 0.22)
const ECHO := Color(0.35, 1.4, 1.9)
const AMBER := Color(1.9, 1.15, 0.4)
const EXIT := Color(0.6, 1.9, 0.9)
const TERMINAL := Color(0.5, 1.8, 0.7)
const DANGER := Color(2.0, 0.3, 0.25)
const LAPSO := Color(0.9, 0.35, 1.8)

const UI_AMBER := Color(1.0, 0.72, 0.36)
const UI_TEXT := Color(0.88, 0.86, 0.82)
const UI_DIM := Color(0.5, 0.5, 0.6)
const UI_ECHO := Color(0.45, 0.92, 1.0)

## Cada canal (letra) une placas, palancas y puertas.
const CHANNEL_COLORS := {
	"a": Color(1.9, 0.35, 1.3),
	"b": Color(1.8, 1.4, 0.25),
	"c": Color(0.45, 1.8, 0.5),
	"d": Color(1.1, 0.55, 1.9),
}

## Estilo de cada zona de la torre.
const THEMES := {
	"lobby": {"ambient": Color(0.46, 0.44, 0.52), "edge": Color(1.2, 0.9, 0.45), "fallback": Color(0.07, 0.07, 0.09)},
	"archive": {"ambient": Color(0.42, 0.38, 0.36), "edge": Color(1.1, 0.7, 0.35), "fallback": Color(0.08, 0.06, 0.05)},
	"ward": {"ambient": Color(0.36, 0.44, 0.40), "edge": Color(0.6, 0.95, 0.7), "fallback": Color(0.06, 0.08, 0.07)},
	"core": {"ambient": Color(0.38, 0.33, 0.30), "edge": Color(1.6, 0.9, 0.3), "fallback": Color(0.06, 0.05, 0.04)},
}


static func channel_color(channel: String) -> Color:
	return CHANNEL_COLORS.get(channel, Color.WHITE)


static func theme(theme_name: String) -> Dictionary:
	return THEMES.get(theme_name, THEMES["lobby"])
