class_name Tex3D
extends RefCounted
# ============================================================
# Textures procédurales pour le rendu 2.5D — aucune dépendance
# externe, générées en code (comme TexProc pour la 2D).
# 1 unité monde = 10 px de niveau ; les tailles sont en pixels.
# ============================================================

# Halo radial doux (blanc → transparent) : lueur des haricots,
# portes de lumière, traînées, particules.
static func halo(taille: int, mollesse: float = 0.8) -> ImageTexture:
	var img := Image.create(taille, taille, false, Image.FORMAT_RGBA8)
	var c := (taille - 1) * 0.5
	var r := taille * 0.5
	var expo := lerpf(4.0, 1.2, clampf(mollesse, 0.0, 1.0))
	for yy in taille:
		for xx in taille:
			var d := Vector2(xx - c, yy - c).length() / r
			var a := 0.0
			if d < 1.0:
				a = pow(1.0 - d, expo)
			img.set_pixel(xx, yy, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

# Dégradé vertical (ciel, parallaxe, portes) : colors = stops de haut en bas.
static func degrade_vertical(h: int, colors: Array) -> ImageTexture:
	var img := Image.create(2, h, false, Image.FORMAT_RGBA8)
	var n := colors.size()
	for yy in h:
		var t := float(yy) / float(maxi(1, h - 1)) * float(n - 1)
		var i := int(floor(t))
		var f := t - float(i)
		var a: Color = colors[mini(i, n - 1)]
		var b: Color = colors[mini(i + 1, n - 1)]
		var c := a.lerp(b, f)
		img.set_pixel(0, yy, c)
		img.set_pixel(1, yy, c)
	return ImageTexture.create_from_image(img)

# Porte de lumière : pilier doré à cœur lumineux, bords fondus
# (falloff horizontal en cosinus + fondu vertical aux extrémités).
static func porte(largeur: int, hauteur: int) -> ImageTexture:
	var img := Image.create(largeur, hauteur, false, Image.FORMAT_RGBA8)
	var coeur := Color(1.0, 0.95, 0.78)
	var bord := Color(1.0, 0.72, 0.30)
	for yy in hauteur:
		var vy := float(yy) / float(hauteur - 1)
		# fondu vertical : opaque au centre, disparait en haut/bas
		var av := sin(vy * PI)
		av = pow(av, 0.55)
		for xx in largeur:
			var vx := float(xx) / float(largeur - 1)
			var dh := absf(vx * 2.0 - 1.0)
			var ah := pow(cos(dh * PI * 0.5), 1.6)
			var a := av * ah
			var c := coeur.lerp(bord, dh * 0.85 + vy * 0.15)
			img.set_pixel(xx, yy, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)

# Quad vertical (plan XY face caméra +Z) de dimensions données.
static func quad(largeur_unites: float, hauteur_unites: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(largeur_unites, hauteur_unites)
	return q

# ============================================================
# Bruit de valeur tuilable (roche) + carte de normales dérivée.
# Générés une fois par process (cache statique) — coût nul en jeu.
# ============================================================

static var _cache_roche: Dictionary = {}

static func roche() -> Dictionary:
	# {albedo: ImageTexture (gris 0.80..1.0), normales: ImageTexture}
	if not _cache_roche.is_empty():
		return _cache_roche
	var taille := 128
	var img := Image.create(taille, taille, false, Image.FORMAT_RGBA8)
	for yy in taille:
		for xx in taille:
			var v := 0.0
			var amp := 1.0
			var tot := 0.0
			var freq := 4
			for o in 3:
				v += amp * _grille(xx, yy, taille, freq, 7 + o * 101)
				tot += amp
				amp *= 0.5
				freq *= 2
			v /= tot
			# §6.2 : contraste relevé (0.70..1.0) — à ±10 % la tache
			# était invisible et la roche lisait « slab uni » ; la
			# mouture se lit maintenant sans normale (pas de tangentes)
			var g := 0.70 + v * 0.30
			img.set_pixel(xx, yy, Color(g, g, g * 0.96, 1.0))
	var albedo := ImageTexture.create_from_image(img)
	var normales := _normales(img, 2.2)
	_cache_roche = {"albedo": albedo, "normales": normales}
	return _cache_roche

# bruit de valeur tuilable : grille freq×freq, interpolation lissée
static func _grille(x: int, y: int, taille: int, freq: int, graine: int) -> float:
	var gx := float(freq) * float(x) / float(taille)
	var gy := float(freq) * float(y) / float(taille)
	var ix := int(floor(gx))
	var iy := int(floor(gy))
	var fx := gx - float(ix)
	var fy := gy - float(iy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(ix, freq)
	var y0 := posmod(iy, freq)
	var x1 := posmod(ix + 1, freq)
	var y1 := posmod(iy + 1, freq)
	var v00 := _h2(x0, y0, graine)
	var v10 := _h2(x1, y0, graine)
	var v01 := _h2(x0, y1, graine)
	var v11 := _h2(x1, y1, graine)
	return lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fy)

static func _h2(ix: int, iy: int, graine: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + graine * 974634) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

# carte de normales (Sobel tuilable) depuis une carte de hauteur
static func _normales(hauteur: Image, force: float) -> ImageTexture:
	var w := hauteur.get_width()
	var h := hauteur.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for yy in h:
		for xx in w:
			var xl: float = hauteur.get_pixel(posmod(xx - 1, w), yy).r
			var xr: float = hauteur.get_pixel(posmod(xx + 1, w), yy).r
			var yu: float = hauteur.get_pixel(xx, posmod(yy - 1, h)).r
			var yd: float = hauteur.get_pixel(xx, posmod(yy + 1, h)).r
			var nx := (xl - xr) * force
			var ny := (yu - yd) * force
			var l := Vector3(nx, ny, 1.0).length()
			out.set_pixel(xx, yy, Color(nx / l * 0.5 + 0.5,
				ny / l * 0.5 + 0.5, 1.0 / l * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(out)