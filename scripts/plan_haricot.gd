extends Node2D
# Plan de haricot magique — checkpoint (remplace le drapeau).
# Activation : le joueur, LES PIEDS AU SOL et à proximité, appuie sur la
# touche « action » (E par défaut, réattribuable). Une fois éveillé :
# croissance de la tige en torsade, feuilles, gousses, vrilles, fleur rose,
# halo pulsé et étincelles — et il devient le point de respawn.
#
# Design d'après les planches de haricot fourni par l'utilisateur :
# tige épaisse tordue en spirale, feuilles polygonales pointues, gousses
# segmentées pendantes, vrilles en spirale fine, fleurs roses à 5 pétales,
# butte de terre. Palette réchauffée vers le thème aube du jeu.

const RAYON_ACTIVATION := 34.0
const HAUTEUR_EVEILLE := 58.0    # tige éveillée (px)
const HAUTEUR_DORMANT := 15.0    # pousse en sommeil (px)

# --- palette (accord thème aube : ciel #8a4a6a, bord #e8a05a) ---
const COL_TIGE_FONCE := Color("#3e7048")
const COL_TIGE_CLAIR := Color("#74b478")
const COL_FEUILLE := Color("#5fae66")
const COL_GOUSSE := Color("#9ed489")
const COL_FLEUR := Color("#f084ac")
const COL_FLEUR_CAEUR := Color("#ffd98a")
const COL_TERR := Color("#3a2a22")
const COL_LISERE := Color("#e8a05a")
const COL_VIE := Color("#7CFFB2")
const COL_ENDORMI := Color(0.36, 0.40, 0.37)   # vert désaturé du sommeil

var actif := false
var t := 0.0
var afficher_invite := false    # le Niveau le passe à vrai quand le joueur est proche
var position_plan: Vector2      # point d'ancrage (x = centre, y = sol)

var _tex_halo: ImageTexture
var _pulse := 0.0
var _croissance := 0.0          # 0→1, animation de croissance à l'éveil
var _flash := 0.0               # flash blanc-vert à l'activation
var _t_eveil := -1.0            # horloge de l'éveil (anneaux de sortie)


func _ready() -> void:
	_tex_halo = TexProc.halo(30, 0.8)


func _process(delta: float) -> void:
	t += delta
	_pulse = sin(t * 2.2) * 0.5 + 0.5
	if actif:
		_croissance = minf(_croissance + delta * 1.1, 1.0)
		_flash = maxf(_flash - delta * 2.0, 0.0)
		if _t_eveil >= 0.0:
			_t_eveil += delta
	queue_redraw()


func activer() -> void:
	actif = true
	_flash = 1.0
	_t_eveil = 0.0


func est_proche(centre_joueur: Vector2, au_sol: bool) -> bool:
	if not au_sol:
		return false
	return abs(centre_joueur.x - position_plan.x) < RAYON_ACTIVATION \
		and abs(centre_joueur.y - (position_plan.y - 11.0)) < 50.0


# ------------------------------------------------------------------ rendu --

func _draw() -> void:
	var p := position_plan
	var g := 1.0 - pow(1.0 - _croissance, 3.0)   # ease-out cubic
	var hauteur := lerpf(HAUTEUR_DORMANT, HAUTEUR_EVEILLE, g) if actif else HAUTEUR_DORMANT
	var sway := sin(t * 1.6) * 2.6 * g

	# couleurs : désaturées en sommeil, vives éveillées
	var c_fonce: Color = COL_ENDORMI if not actif else COL_TIGE_FONCE
	var c_clair: Color = Utl.melanger(COL_ENDORMI, Color(0.55, 0.60, 0.55), 0.5) \
		if not actif else COL_TIGE_CLAIR
	var c_feuille: Color = Utl.melanger(COL_ENDORMI, COL_FEUILLE, 0.35) \
		if not actif else COL_FEUILLE
	var a_vie := 1.0 if actif else 0.85

	# halo de vie (derrière) — pulsé éveillé, infime en sommeil
	if actif:
		var a := 0.16 + _pulse * 0.13
		draw_texture_rect(_tex_halo, Rect2(p.x - 30.0, p.y - 34.0, 60, 60),
			false, Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, a))
	else:
		draw_texture_rect(_tex_halo, Rect2(p.x - 30.0, p.y - 34.0, 60, 60),
			false, Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, 0.03 + _pulse * 0.02))

	_dessiner_butte(p)
	_dessiner_tige(p, hauteur, sway, c_fonce, c_clair, lerpf(3.2, 5.0, g), a_vie)

	if actif:
		var somment := Vector2(p.x + sway, p.y - 4.0 - hauteur)
		# vrilles au sommet (deux spirales fines)
		_vrille(somment, 1.0, 4.0, c_clair)
		_vrille(somment + Vector2(-2.0, 3.0), -1.0, 3.2, c_fonce)
		# feuilles composées : déploiement progressif avec rebond (pop)
		for i in range(4):
			var s := 0.30 + float(i) * 0.18
			var cote := 1.0 if i % 2 == 0 else -1.0
			var ancrage := _point_tige(p, hauteur, sway, s)
			var ang := -PI * 0.5 + cote * 1.15
			var pop := clampf(g * 1.55 - 0.22 - float(i) * 0.10, 0.0, 1.0)
			var rebond := 1.0 + sin(clampf(pop, 0.0, 1.0) * PI) * 0.30
			_feuille_composee(ancrage, ang,
				(lerpf(7.0, 10.0, g) - float(i) * 0.8) * pop * rebond,
				c_feuille, c_fonce)
		# gousses pendantes (deux, sur courtes tiges)
		_gousse(_point_tige(p, hauteur, sway, 0.42), g)
		_gousse(_point_tige(p, hauteur, sway, 0.62), g)
		# fleurs roses (s'ouvrent avec la croissance)
		var ouverture := clampf(_croissance * 1.6 - 0.45, 0.0, 1.0)
		if ouverture > 0.0:
			_fleur(_point_tige(p, hauteur, sway, 0.55) + Vector2(5.0, -2.0),
				ouverture * lerpf(0.8, 1.0, g), 0.0)
			_fleur(somment + Vector2(1.0, 2.0), ouverture, 1.3)
		_etincelles(p, g)
		_anneaux_eveil(p)
		_spores(p)
	else:
		# sommeil : deux petites feuilles pâles, immobiles
		_feuille_composee(_point_tige(p, HAUTEUR_DORMANT, 0.0, 0.55), -PI * 0.5 - 1.0, 5.0, c_feuille, c_fonce)
		_feuille_composee(_point_tige(p, HAUTEUR_DORMANT, 0.0, 0.75), -PI * 0.5 + 0.9, 4.2, c_feuille, c_fonce)

	# flash d'éveil
	if _flash > 0.0:
		var r := 12.0 + (1.0 - _flash) * 26.0
		draw_circle(Vector2(p.x, p.y - 18.0), r,
			Color(0.85, 1.0, 0.9, _flash * 0.35))
		draw_texture_rect(_tex_halo, Rect2(p.x - 30.0, p.y - 34.0, 60, 60),
			false, Color(1, 1, 1, _flash * 0.5))

	# invite d'activation (touche action)
	if afficher_invite and not actif:
		var police: Font = ThemeDB.fallback_font
		var touches: Array = Entrees.binds.get("action", [KEY_E])
		var txt := "[%s] Éveiller le haricot" % Entrees.libelle_touche(touches[0])
		var sz := 11
		var lg: Vector2 = police.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz)
		draw_string(police, Vector2(p.x - lg.x * 0.5, p.y - 42.0), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(1, 1, 1, 0.75))


# Butte de terre : dôme polygonal, clodres, liseré chaud de la lumière aube.
func _dessiner_butte(p: Vector2) -> void:
	var n := 10
	var pts := PackedVector2Array()
	pts.append(Vector2(p.x - 22.0, p.y + 2.0))
	for i in range(n + 1):
		var u := float(i) / float(n)
		var x := lerpf(-18.0, 18.0, u)
		var y := -sin(u * PI) * (7.0 + Utl.hachoir(i * 7.3) * 2.0)
		pts.append(Vector2(p.x + x, p.y + y))
	pts.append(Vector2(p.x + 22.0, p.y + 2.0))
	draw_colored_polygon(pts, COL_TERR)
	# cœur sombre + reflets chauds
	draw_circle(Vector2(p.x - 4.0, p.y - 1.0), 6.0, Utl.assombrir(COL_TERR, 0.25))
	draw_circle(Vector2(p.x + 7.0, p.y - 2.5), 3.0, Utl.clairer(COL_TERR, 0.2))
	# liseré de lumière sur la crête
	for i in range(1, n):
		var pt: Vector2 = pts[i]
		draw_circle(pt + Vector2(0.0, 0.6), 0.9,
			Color(COL_LISERE.r, COL_LISERE.g, COL_LISERE.b, 0.30 + Utl.hachoir(i * 3.1) * 0.15))
	# mottes de terre de part et d'autre
	draw_circle(Vector2(p.x - 24.0, p.y + 1.0), 2.2, Utl.assombrir(COL_TERR, 0.1))
	draw_circle(Vector2(p.x + 24.0, p.y + 1.0), 2.6, COL_TERR)


# Tige en torsade : deux bandes sinusoïdales entrelacées, épaisseur décroissante,
# ombrage selon la profondeur de la torsade + liseré chaud sur les arêtes face à la lumière.
func _dessiner_tige(p: Vector2, hauteur: float, sway: float,
		c_fonce: Color, c_clair: Color, largeur_base: float, alpha: float) -> void:
	var segments := 22
	var tournees := 3.1
	var base := Vector2(p.x, p.y - 4.0)
	var prec_a := Vector2.INF
	var prec_b := Vector2.INF
	for i in range(segments + 1):
		var s := float(i) / float(segments)
		var centre := _point_tige(p, hauteur, sway, s)
		var torsion := s * tournees * TAU + 0.6
		var ep := lerpf(largeur_base, largeur_base * 0.34, s)
		var pa := centre + Vector2(cos(torsion) * ep, 0.0)
		var pb := centre + Vector2(cos(torsion + PI) * ep, 0.0)
		if not is_equal_approx(prec_a.x, INF):
			_bande(pa, prec_a, torsion, c_fonce, c_clair, alpha, ep * 2.0 + 0.6)
			_bande(pb, prec_b, torsion + PI, c_fonce, c_clair, alpha, ep * 2.0 + 0.6)
		prec_a = pa
		prec_b = pb


# Position le long de la tige (s : 0 base → 1 sommet), avec courbure et balancement.
func _point_tige(p: Vector2, hauteur: float, sway: float, s: float) -> Vector2:
	var cx := p.x + sin(s * 4.2 + 0.4) * 2.2 * s + sway * s * s
	return Vector2(cx, p.y - 4.0 - s * hauteur)


# Segment de bande de torsade : couleur/épaisseur selon si elle passe devant (clair)
# ou derrière (foncé), avec arête chaude sur la face éclairée.
func _bande(a: Vector2, b: Vector2, torsion: float,
		c_fonce: Color, c_clair: Color, alpha: float, epais: float) -> void:
	if is_equal_approx(a.x, INF) or is_equal_approx(b.x, INF):
		return
	var devant := cos(torsion) * 0.5 + 0.5   # 1 = face avant, 0 = face arrière
	var col := Utl.melanger(Utl.assombrir(c_fonce, 0.18), c_clair, devant)
	col.a = alpha
	draw_line(a, b, col, epais, true)
	if devant > 0.72:
		draw_line(a + Vector2(0.0, -epais * 0.30), b + Vector2(0.0, -epais * 0.30),
			Color(COL_LISERE.r, COL_LISERE.g, COL_LISERE.b, alpha * 0.28), 1.0, true)


# Feuille polygonale pointue (profil sinusoïdal effilé).
func _feuille(base: Vector2, angle: float, longueur: float,
		largeur: float, col: Color, col_nervure: Color) -> void:
	var dir := Vector2.RIGHT.rotated(angle)
	var perp := Vector2(-dir.y, dir.x)
	var n := 7
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var u := float(i) / float(n)
		pts.append(base + dir * longueur * u + perp * sin(u * PI) * largeur * (1.0 - u * 0.3))
	for i in range(n + 1):
		var u := 1.0 - float(i) / float(n)
		pts.append(base + dir * longueur * u - perp * sin(u * PI) * largeur * (1.0 - u * 0.3))
	col.a = col.a * 0.95
	draw_colored_polygon(pts, col)
	draw_line(base, base + dir * longueur * 0.85,
		Color(col_nervure.r, col_nervure.g, col_nervure.b, col.a * 0.7), 1.0, true)


# Feuille composée : un foliole central + deux folioles latéraux.
func _feuille_composee(base: Vector2, angle: float, longueur: float,
		col: Color, col_nervure: Color) -> void:
	_feuille(base, angle, longueur, longueur * 0.34, col, col_nervure)
	_feuille(base, angle - 0.65, longueur * 0.62, longueur * 0.20,
		Utl.clairer(col, 0.08), col_nervure)
	_feuille(base, angle + 0.65, longueur * 0.62, longueur * 0.20,
		Utl.assombrir(col, 0.08), col_nervure)


# Gousse segmentée pendante (3 bosses décroissants, tige de suspension).
func _gousse(base: Vector2, g: float) -> void:
	var longueur := lerpf(4.0, 9.0, g)
	var rayons := [2.1, 1.9, 1.4]
	var cur := base + Vector2(1.5, 1.5)
	draw_line(base, cur, Color(COL_TIGE_FONCE.r, COL_TIGE_FONCE.g, COL_TIGE_FONCE.b, 0.9), 1.0, true)
	var silhouette: Color = Utl.assombrir(COL_GOUSSE, 0.35)
	silhouette.a = 0.9
	for i in range(rayons.size()):
		var c := cur + Vector2(sin(t * 1.2 + base.y * 0.1 + i) * 0.4, rayons[i] * 1.55)
		draw_circle(c, rayons[i] + 0.6, silhouette)
		draw_circle(c, rayons[i], COL_GOUSSE)
		draw_circle(c + Vector2(-rayons[i] * 0.3, -rayons[i] * 0.3), rayons[i] * 0.45,
			Utl.clairer(COL_GOUSSE, 0.25))
		cur = c


# Vrille : spirale fine qui s'enroule en montant.
func _vrille(base: Vector2, sens: float, rayon: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 14
	for i in range(n + 1):
		var f := float(i) / float(n)
		var ang := f * 4.6 + 2.0
		var r := rayon * (1.0 - f * 0.78)
		pts.append(base + Vector2(cos(ang) * r * sens, -f * 7.0 + sin(ang) * r * 0.45))
	draw_polyline(pts, Color(col.r, col.g, col.b, 0.65), 1.0, true)


# Fleur rose à 5 pétales + cœur doré ; « ouverture » : 0 bouton, 1 pleine floraison.
func _fleur(base: Vector2, ouverture: float, decal: float) -> void:
	var r_petale := lerpf(1.0, 2.4, ouverture)
	var dispersion := lerpf(0.8, 2.2, ouverture)
	for i in range(5):
		var a := TAU * float(i) / 5.0 + decal + sin(t * 1.4 + decal) * 0.05
		var pos := base + Vector2(cos(a), sin(a)) * dispersion
		draw_circle(pos, r_petale, COL_FLEUR)
		draw_circle(pos, r_petale * 0.55, Utl.clairer(COL_FLEUR, 0.2))
	draw_circle(base, r_petale * 0.6, COL_FLEUR_CAEUR)


# Étincelles magiques montant le long de la tige (déterministes, scintillantes).
func _etincelles(p: Vector2, g: float) -> void:
	for i in range(7):
		var h1 := Utl.hachoir(i * 3.7 + 1.0)
		var h2 := Utl.hachoir(i * 9.1 + 5.0)
		var cycl := fposmod(t * (7.0 + h1 * 7.0) + i * 19.0, 52.0)
		var pos := Vector2(p.x + (h1 - 0.5) * 34.0 + sin(t * 0.9 + i * 2.3) * 3.0,
			p.y - 6.0 - cycl * maxf(g, 0.3))
		var scint := sin(t * 3.0 + i * 1.7) * 0.5 + 0.5
		var a := scint * 0.65 * (1.0 - cycl / 52.0)
		if a < 0.05:
			continue
		var c := Color(1.0, 0.95, 0.75, a) if i % 2 == 0 else Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, a)
		var r := 1.2 + h2 * 0.8
		draw_circle(pos, r, c)
		draw_line(pos + Vector2(-r * 2.0, 0.0), pos + Vector2(r * 2.0, 0.0), c, 0.7)
		draw_line(pos + Vector2(0.0, -r * 2.0), pos + Vector2(0.0, r * 2.0), c, 0.7)
# --- v29 : anneaux d'éveil — ondes de lumière qui rayonnent du plan
# au moment de l'activation (deux anneaux décalés, expansion ease-out)
func _anneaux_eveil(p: Vector2) -> void:
	if _t_eveil < 0.0 or _t_eveil > 1.1:
		return
	for k in 2:
		var te := _t_eveil - float(k) * 0.18
		if te < 0.0:
			continue
		var pr := clampf(te / 0.85, 0.0, 1.0)
		var ease := 1.0 - pow(1.0 - pr, 3.0)
		var rayon := lerpf(6.0, 44.0, ease)
		var al := (1.0 - pr) * (0.55 - float(k) * 0.15)
		if al <= 0.0:
			continue
		var col := Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, al)
		var pts := PackedVector2Array()
		for i in range(25):
			var a := TAU * float(i) / 24.0
			pts.append(p + Vector2(cos(a), sin(a) * 0.45) * rayon
				+ Vector2(0.0, -10.0))
		draw_polyline(pts, col, lerpf(2.6, 0.8, ease), true)

# --- v29 : spores magiques — petites lucioles vertes qui montent en
# hélice autour de la plante éveillée (deterministe, pas d'état) ---
func _spores(p: Vector2) -> void:
	for i in 10:
		var phase := float(i) * 0.618 * TAU + 1.7
		var cycle := fposmod(t * 0.30 + float(i) * 0.37, 1.0)
		var montee := cycle * 52.0
		var amp := 5.0 + float(i % 3) * 3.0
		var sx := p.x + sin(t * 1.4 + phase) * amp + cos(phase) * 4.0
		var sy := p.y - 6.0 - montee
		var al := (1.0 - cycle) * sin(cycle * PI) * 0.55
		if al <= 0.01:
			continue
		var c := Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, al)
		var r := 1.1 + float(i % 3) * 0.5
		draw_texture_rect(_tex_halo,
			Rect2(sx - 4.0, sy - 4.0, 8.0, 8.0), false,
			Color(COL_VIE.r, COL_VIE.g, COL_VIE.b, al * 0.8))
		draw_circle(Vector2(sx, sy), r, c)
