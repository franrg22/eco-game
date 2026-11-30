extends RefCounted
## Carga de arte y fuentes con caché. Si falta un archivo devuelve null y el juego usa un dibujo de respaldo.

const FONT_UI := "res://assets/fonts/chakra-petch-latin-500-normal.woff2"
const FONT_UI_BOLD := "res://assets/fonts/chakra-petch-latin-700-normal.woff2"
const FONT_STORY := "res://assets/fonts/cormorant-garamond-latin-500-italic.woff2"
const FONT_STORY_TITLE := "res://assets/fonts/cormorant-garamond-latin-600-normal.woff2"
const FONT_TERMINAL := "res://assets/fonts/vt323-latin-400-normal.woff2"

static var _cache := {}
static var _light_texture: GradientTexture2D = null


static func tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var result: Texture2D = null
	if ResourceLoader.exists(path):
		result = load(path) as Texture2D
	_cache[path] = result
	return result


static func font(path: String) -> Font:
	if _cache.has(path):
		return _cache[path]
	var result: Font = null
	if ResourceLoader.exists(path):
		result = load(path) as Font
	if result == null:
		result = ThemeDB.fallback_font
	_cache[path] = result
	return result


## Textura radial blanca para las luces 2D.
static func light_texture() -> GradientTexture2D:
	if _light_texture == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.4, Color(1, 1, 1, 0.45))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 256
		t.height = 256
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_light_texture = t
	return _light_texture


## Crea una luz 2D con sombras.
static func make_light(color: Color, radius_px: float, energy := 1.0, shadows := true) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = light_texture()
	light.texture_scale = radius_px / 128.0
	light.color = color
	light.energy = energy
	light.shadow_enabled = shadows
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	return light
