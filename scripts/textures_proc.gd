class_name TexProc
extends RefCounted
# Textures procédurales générées au démarrage (Image API) :
# halos radiaux (lueur = gameplay), capsules dégradées (corps du joueur),
# bandes de dégradé vertical étirables (corps des plateformes).
# Aucun asset externe : tout est dessiné en code, lissé, sans pixel art dur.

# halo radial additif (blanc, à teinter via modulate) — comme spriteHalo()
static func halo(rayon: int = 64, durete: float = 0.8) -> ImageTexture:
	var r := maxi(2, rayon)
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	for y in r * 2:
		for x in r * 2:
			var d := Vector2(x - r, y - r).length() / float(r)
			var a := 0.0
			if d < 0.35:
				a = durete
			elif d < 1.0:
				a = lerpf(durete, 0.0, (d - 0.35) / 0.65)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var t := ImageTexture.create_from_image(img)
	return t

# capsule (rect arrondi) avec dégradé vertical — corps du joueur, etc.
static func capsule(largeur: int, hauteur: int, rayon: float,
		c0: Color, c1: Color) -> ImageTexture:
	var img := Image.create(largeur, hauteur, false, Image.FORMAT_RGBA8)
	var r: float = minf(rayon, float(mini(largeur, hauteur)) / 2.0)
	for y in hauteur:
		for x in largeur:
			# distance au rect arrondi (SDF 2D simple)
			var p := Vector2(x + 0.5, y + 0.5)
			var centre := Vector2(
				clampf(p.x, r, largeur - r), clampf(p.y, r, hauteur - r))
			var d := (p - centre).length() - r
			var a := clampf(0.5 - d, 0.0, 1.0)   # lissage d'1 px
			if a <= 0.0:
				continue
			var t := float(y) / float(hauteur - 1)
			img.set_pixel(x, y, Color(
				lerpf(c0.r, c1.r, t), lerp(c0.g, c1.g, t),
				lerpf(c0.b, c1.b, t), a * c0.a))
	return ImageTexture.create_from_image(img)

# bande verticale 1×64 : couleur c0 (haut, alpha a0) → transparente.
# Étirable sur n'importe quelle plateforme pour un dégradé doux.
static func bande_degrade(c0: Color, a0: float) -> ImageTexture:
	var img := Image.create(1, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var t := float(y) / 63.0
		img.set_pixel(0, y, Color(c0.r, c0.g, c0.b, a0 * (1.0 - t)))
	return ImageTexture.create_from_image(img)

# dégradé vertical 3 couleurs lissé (1×128, étirable) : corps de
# plateforme corpsHaut → corps → profondeur, sans bandes dures.
static func degrade_3_couleurs(c0: Color, c1: Color, c2: Color,
		stop1: float = 0.45) -> ImageTexture:
	var img := Image.create(1, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		var t := float(y) / 127.0
		var c: Color
		if t <= stop1:
			c = Color(lerpf(c0.r, c1.r, t / stop1), lerpf(c0.g, c1.g, t / stop1),
				lerpf(c0.b, c1.b, t / stop1), 1.0)
		else:
			var u := (t - stop1) / (1.0 - stop1)
			c = Color(lerpf(c1.r, c2.r, u), lerpf(c1.g, c2.g, u),
				lerpf(c1.b, c2.b, u), 1.0)
		img.set_pixel(0, y, c)
	return ImageTexture.create_from_image(img)

# dégradé horizontal 64×1 (étirable) : alpha lissé 0 (gauche) → a0
# (droite) par smoothstep — halo solaire des plateformes sans seams
# (les bandes draw_rect empilées créaient un quadrillage visible).
static func degrade_horizontal(a0: float) -> ImageTexture:
	var img := Image.create(64, 1, false, Image.FORMAT_RGBA8)
	for x in 64:
		var t := float(x) / 63.0
		var s := t * t * (3.0 - 2.0 * t)   # smoothstep : tombée douce
		img.set_pixel(x, 0, Color(1, 1, 1, a0 * s))
	return ImageTexture.create_from_image(img)

# hachoir déterministe 2D (hash sin classique, [0,1[)
static func _hachoir2(ix: int, iy: int, oct: int) -> float:
	var s := sin(float(ix) * 12.9898 + float(iy) * 78.233 \
		+ float(oct) * 37.719) * 43758.5453
	return fposmod(s, 1.0)

# matière rocheuse : bruit de valeur multi-octaves (grilles 4/8/16,
# interpolation bilinéaire lissée) — tavelures sombres et claires
# chaudes qui cassent le dégradé plat du corps des plateformes.
static func bruit_roche(taille: int = 256, contraste: float = 0.13) -> ImageTexture:
	var img := Image.create(taille, taille, false, Image.FORMAT_RGBA8)
	# poids par octave : la première (macro-tavelures) domine
	var poids := [1.0, 0.5, 0.3]
	for y in taille:
		for x in taille:
			var n := 0.0
			var tot := 0.0
			for oct in 3:
				var amp: float = poids[oct]
				var g := 4 << oct
				var gx := float(x) / float(taille) * g
				var gy := float(y) / float(taille) * g
				var ix := int(floor(gx))
				var iy := int(floor(gy))
				var fx := gx - float(ix)
				var fy := gy - float(iy)
				fx = fx * fx * (3.0 - 2.0 * fx)
				fy = fy * fy * (3.0 - 2.0 * fy)
				var v00 := _hachoir2(ix, iy, oct)
				var v10 := _hachoir2(ix + 1, iy, oct)
				var v01 := _hachoir2(ix, iy + 1, oct)
				var v11 := _hachoir2(ix + 1, iy + 1, oct)
				n += amp * lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fy)
				tot += amp
			n /= tot
			var d := n - 0.5
			var col := Color(0, 0, 0, 0.0)
			if d < 0.0:
				col = Color(0.02, 0.01, 0.05, -d * 2.0 * contraste)
			else:
				col = Color(1.0, 0.82, 0.60, d * 2.0 * contraste)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

# demi-cercle plein (calotte de cheveux, dôme)
static func demi_cercle(largeur: int, hauteur: int, col: Color) -> ImageTexture:
	var img := Image.create(largeur, hauteur, false, Image.FORMAT_RGBA8)
	var cx := largeur / 2.0
	var cy := float(hauteur)
	for y in hauteur:
		for x in largeur:
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			var a := clampf(1.0 - (d - (hauteur - 1.0)), 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, a * col.a))
	return ImageTexture.create_from_image(img)

# halo radial « lisse » du web (spriteHalo de rendu_peinture.js) :
# alpha 0.80 à d=0, 0.30 à d=0.35, 0 à d=1, linéaire entre les stops.
# Blanc — à teiner via modulate (draw_texture / Sprite2D).
static func halo_lisse(rayon: int = 64) -> ImageTexture:
	var r := maxi(2, rayon)
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	for y in r * 2:
		for x in r * 2:
			var d := Vector2(x - r, y - r).length() / float(r)
			var a: float
			if d <= 0.35:
				a = lerpf(0.80, 0.30, d / 0.35)
			elif d < 1.0:
				a = lerpf(0.30, 0.0, (d - 0.35) / 0.65)
			else:
				a = 0.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

# bande verticale 1×64, alpha triangulaire (0 → 1 au centre → 0) :
# voile de brume horizontal du web (voilesBrumeLisse), étirable.
static func bande_soft() -> ImageTexture:
	var img := Image.create(1, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var t := float(y) / 63.0
		img.set_pixel(0, y, Color(1, 1, 1, 1.0 - absf(2.0 * t - 1.0)))
	return ImageTexture.create_from_image(img)

# disque à dégradé radial décentré (cœur du soleil / de la lune du web :
# createRadialGradient(x-6, y-6, 2, x, y, r)). col0 au centre clair,
# col1 vers le bord ; lissage d'1 px sur le contour.
static func disque_radial(rayon: int, col0: Color, col1: Color,
		decal: Vector2 = Vector2(-6, -6), rayon_interieur: float = 2.0) -> ImageTexture:
	var r := maxi(2, rayon)
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	var centre := Vector2(r, r)
	var centre_clair := centre + decal
	var denom := r + decal.length() - rayon_interieur
	for y in r * 2:
		for x in r * 2:
			var p := Vector2(x + 0.5, y + 0.5)
			var d_bord := (p - centre).length()
			var a := clampf(r - d_bord + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var d := (p - centre_clair).length()
			var t := clampf((d - rayon_interieur) / denom, 0.0, 1.0)
			img.set_pixel(x, y, Color(
				lerpf(col0.r, col1.r, t), lerpf(col0.g, col1.g, t),
				lerpf(col0.b, col1.b, t), a * col0.a))
	return ImageTexture.create_from_image(img)