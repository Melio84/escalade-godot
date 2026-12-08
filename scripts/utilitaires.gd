class_name Utl
extends RefCounted
# Utilitaires partagés — portage fidèle des helpers de js/core.js et
# js/render.js (hachoir, mélange de couleurs, formats).

# hash déterministe (identique à hachoir() de render.js)
static func hachoir(n: float) -> float:
	var s := sin(n * 127.1 + 311.7) * 43758.5453
	return s - floor(s)

# « #rrggbb » ou « #rgb » → Color
static func hc(h: String) -> Color:
	h = h.replace("#", "")
	if h.length() == 3:
		h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2]
	return Color("#" + h)

# assombrit (k = 0..1) — comme assombrir() de render.js
static func assombrir(c: Color, k: float) -> Color:
	return Color(c.r * (1.0 - k), c.g * (1.0 - k), c.b * (1.0 - k), c.a)

static func clairer(c: Color, k: float) -> Color:
	return Color(
		lerpf(c.r, 1.0, k), lerp(c.g, 1.0, k), lerp(c.b, 1.0, k), c.a)

# mélange linéaire — comme melangerCol() de render.js
static func melanger(a: Color, b: Color, t: float) -> Color:
	return Color(
		lerpf(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t),
		lerpf(a.a, b.a, t))

# formatage du chrono : 12.34 → "01:23.4" (identique à formatTemps)
static func format_temps(s: float) -> String:
	var m := int(floor(s / 60.0))
	var r := s - m * 60.0
	return "%02d:%05.1f" % [m, r]

static func clampf(v: float, a: float, b: float) -> float:
	return max(a, min(b, v))

static func dist2(a: Vector2, b: Vector2) -> float:
	return (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)