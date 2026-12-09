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