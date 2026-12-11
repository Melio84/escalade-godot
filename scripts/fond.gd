extends Node2D
# ============================================================
# Fond — portage fidèle de renduMondeLisse (js/rendu_peinture.js) :
#   ciel dégradé 3 stops (0 / 0.55 / 1) → étoiles scintillantes
#   déterministes (thèmes « etoiles ») → astre (soleil fixe écran
#   (VW-150, 92) : halos r150 α0.55 + r60 α0.8 + cœur r26 ; lune
#   sinon) → relief 1 (α0.5) → relief 2 (α0.75) → voiles de brume
#   (2 bandes horizontales ciel[1]/ciel[2] α0.12) → relief 3 (opaque)
#   → voile atmosphérique ciel[1] α0.10 (sépare fond et plan de jeu).
#   Au-dessus du jeu : lucioles dorées (layer 3), gradation de thème
#   (layer 4), vignette (layer 6).
# Tout est déterministe (hachoir identique au web) et verrouillé à
# l'écran ; seule la parallaxe horizontale dépend de la caméra.
# ============================================================

var theme: Dictionary = {}
var largeur_niveau := 2000.0
var cam_ref: Camera2D = null

var cl_ciel: CanvasLayer
var noeud_ciel: Node2D
var rect_ciel: ColorRect
var mat_ciel: ShaderMaterial

var couches: Array = []        # [{noeud: Node2D, facteur: float}] reliefs
var brumes: Array = []         # [{noeud: Sprite2D, b: int}] voiles de brume
var rect_voile: ColorRect      # voile atmosphérique (ciel[1] α0.10)
var mode_image := false        # true → couches ComfyUI actives
var couches_image: Array = []  # [{noeud: Sprite2D, facteur: float, base: Vector2}]

# --- textures procédurales du ciel (construites dans construire) ---
var _tex_etoile_halo: ImageTexture
var _tex_soleil_1: ImageTexture
var _tex_soleil_2: ImageTexture
var _tex_coeur_soleil: ImageTexture
var _tex_lune_halo: ImageTexture
var _tex_lune: ImageTexture
var _tex_bande: ImageTexture
var _tex_luciole: ImageTexture

# ciel : dégradé linéaire 3 stops exact du web (cielLisse : 0 / 0.55 / 1)
const SHADER_CIEL := "
shader_type canvas_item;
uniform vec3 haut : source_color = vec3(0.16, 0.12, 0.31);
uniform vec3 milieu : source_color = vec3(0.54, 0.29, 0.41);
uniform vec3 bas : source_color = vec3(0.94, 0.66, 0.38);
void fragment() {
	float t = UV.y;
	vec3 c = mix(haut, milieu, clamp(t / 0.55, 0.0, 1.0));
	c = mix(c, bas, clamp((t - 0.55) / 0.45, 0.0, 1.0));
	COLOR = vec4(c, 1.0);
}
"

# REFONTE DA : dégradé de valeur des reliefs peints (crête → base).
# UV.y = 0 en haut du sprite ; lum 1.10 → 0.70 en bas. Pas de bruit
# dur : seule la valeur varie (palette inchangée).
const SHADER_RELIEF := "
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = mix(1.10, 0.70, UV.y);
	c.rgb *= lum;
	COLOR = c;
}
"

# vignette : radial VH*0.42 → VH*0.95, rgba(2,3,10,0.34), linéaire
# (vignetteLisse du web ; p.x × 960/540 pour un radial circulaire)
const SHADER_VIGNETTE := "
shader_type canvas_item;
void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= 1.7778;
	float d = length(p);
	float a = clamp((d - 0.42) / 0.53, 0.0, 1.0) * 0.34;
	COLOR = vec4(0.008, 0.012, 0.04, a);
}
"

# gradation de couleur par thème (table GRADATION de render.js) :
# voile très pâle plein écran qui unifie l'image, avant la vignette.
static func gradation_couleur(amb: Dictionary) -> Color:
	match String(amb.get("nom", "")):
		"Nuit étoilée":     return Color(18.0/255.0, 24.0/255.0, 72.0/255.0, 0.05)
		"Aube dorée":       return Color(1.0, 170.0/255.0, 110.0/255.0, 0.045)
		"Ciel bleu":        return Color(190.0/255.0, 225.0/255.0, 1.0, 0.03)
		"Sous la tige":     return Color(140.0/255.0, 200.0/255.0, 90.0/255.0, 0.035)
		"Ciel venté":       return Color(160.0/255.0, 200.0/255.0, 1.0, 0.035)
		"Au-dessus nuages": return Color(200.0/255.0, 220.0/255.0, 1.0, 0.035)
		"Orage":            return Color(70.0/255.0, 85.0/255.0, 120.0/255.0, 0.07)
		"Givre":            return Color(140.0/255.0, 210.0/255.0, 1.0, 0.05)
		"Cœur de terre":    return Color(220.0/255.0, 160.0/255.0, 90.0/255.0, 0.05)
		"Crépuscule doré":  return Color(1.0, 200.0/255.0, 110.0/255.0, 0.05)
	return Color(0, 0, 0, 0)

# ------------------------------------------------------------
# nœuds de dessin espace-écran (scintillement / dérive temporelle)
# ------------------------------------------------------------

# étoiles + astre (etoilesLisse / astreLisse du web), espace écran
class NoeudCiel extends Node2D:
	var theme_ref: Dictionary = {}
	var tex_etoile_halo: ImageTexture
	var tex_soleil_1: ImageTexture
	var tex_soleil_2: ImageTexture
	var tex_coeur_soleil: ImageTexture
	var tex_lune_halo: ImageTexture
	var tex_lune: ImageTexture
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var vw := float(Donnees.vw)
		var vh := float(Donnees.vh)
		var tps := Time.get_ticks_msec() * 0.001
		var particules := String(theme_ref.get("particules", ""))
		# --- étoiles déterministes scintillantes (70, thèmes « etoiles ») ---
		if particules == "etoiles":
			var col_etoile := Color(232.0/255.0, 240.0/255.0, 1.0)   # #e8f0ff
			var col_halo := Color(188.0/255.0, 210.0/255.0, 1.0)     # #bcd2ff
			for i in range(70):
				var x := Utl.hachoir(float(i) * 12.9) * vw
				var y := Utl.hachoir(float(i) * 7.7 + 3.0) * vh * 0.62
				var r := 0.6 + Utl.hachoir(float(i) * 3.1) * 1.1
				# scintillement DOUX (§6.1) : sin complet lent, phases
				# éparses — l'ancien abs(sin) pulsait vite et franc
				var a := 0.32 + 0.20 * sin(tps * 0.35 + float(i) * 2.39)
				draw_circle(Vector2(x, y), r, Color(col_etoile.r, col_etoile.g, col_etoile.b, a))
				if r > 1.3:
					draw_texture(tex_etoile_halo, Vector2(x - 5.0, y - 5.0),
						Color(col_halo.r, col_halo.g, col_halo.b, a * 0.5))
		# --- astre : position fixe écran (VW-150, 92) ---
		var cx := vw - 150.0
		var cy := 92.0
		if theme_ref.has("soleil"):
			var soleil: Color = Utl.hc(theme_ref["soleil"])
			draw_texture(tex_soleil_1, Vector2(cx - 150.0, cy - 150.0),
				Color(soleil.r, soleil.g, soleil.b, 0.55))
			var clair := Utl.clairer(soleil, 0.3)
			draw_texture(tex_soleil_2, Vector2(cx - 60.0, cy - 60.0),
				Color(clair.r, clair.g, clair.b, 0.8))
			draw_texture(tex_coeur_soleil, Vector2(cx - 26.0, cy - 26.0))
		elif particules == "etoiles":
			# lune pâle (thèmes nocturnes sans soleil)
			var col_lune_halo := Color(174.0/255.0, 186.0/255.0, 221.0/255.0)  # #aebadd
			draw_texture(tex_lune_halo, Vector2(cx - 70.0, cy - 70.0),
				Color(col_lune_halo.r, col_lune_halo.g, col_lune_halo.b, 0.35))
			draw_texture(tex_lune, Vector2(cx - 17.0, cy - 17.0))
			var col_cratere := Color(160.0/255.0, 172.0/255.0, 205.0/255.0, 0.5)
			draw_circle(Vector2(cx + 4.0, cy + 3.0), 3.0, col_cratere)
			draw_circle(Vector2(cx - 5.0, cy + 6.0), 2.0, col_cratere)
			draw_circle(Vector2(cx + 6.0, cy - 6.0), 1.6, col_cratere)

# lucioles dorées de premier plan (particulesAvantLisse, cas etoiles/
# nuages du web) : 10 points qui dérivent et pulsent lentement
class NoeudLucioles extends Node2D:
	var particules := ""
	var tex_halo: ImageTexture
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if particules != "etoiles" and particules != "nuages":
			return
		var vw := float(Donnees.vw)
		var vh := float(Donnees.vh)
		var tps := Time.get_ticks_msec() * 0.001
		var col_halo := Color(1.0, 224.0/255.0, 144.0/255.0)          # #ffe090
		var col_coeur := Color(1.0, 235.0/255.0, 170.0/255.0)         # 255,235,170
		for i in range(10):
			var fi := float(i)
			var x := Utl.hachoir(fi * 13.7) * vw + sin(tps * 0.3 + fi * 2.4) * 34.0
			var y := vh * 0.25 + Utl.hachoir(fi * 6.1) * vh * 0.65 + sin(tps * 0.6 + fi) * 20.0
			var a := 0.16 + 0.16 * absf(sin(tps * 0.8 + fi * 1.7))
			draw_texture(tex_halo, Vector2(x - 7.0, y - 7.0),
				Color(col_halo.r, col_halo.g, col_halo.b, a))
			draw_circle(Vector2(x, y), 1.3,
				Color(col_coeur.r, col_coeur.g, col_coeur.b, a + 0.2))

# Rayons de soleil (« god rays ») + bloom pulsé autour du soleil peint
# (additif) : le renderer gl_compatibility n'a pas de bloom natif,
# on fabrique l'atmosphère volumétrique en additif doux.
class NoeudRayons extends Node2D:
	var tps := 0.0
	var origine := Vector2.ZERO
	var tex_rayon: ImageTexture
	var tex_bloom: ImageTexture
	func _process(d: float) -> void:
		tps += d
		queue_redraw()
	func _draw() -> void:
		# bloom : halo chaud qui respire autour du soleil
		var pulse := 0.5 + 0.5 * sin(tps * 0.7)
		draw_texture_rect(tex_bloom,
			Rect2(origine.x - 160.0, origine.y - 160.0, 320, 320), false,
			Color(1.0, 0.85, 0.58, 0.11 + pulse * 0.05))
		# rayons : 5 copeaux lumineux éventés vers le bas-gauche,
		# alpha et angle oscillent lentement (vie de l'atmosphère)
		var longueurs := [560.0, 720.0, 640.0, 820.0, 500.0]
		var largeurs := [70.0, 110.0, 55.0, 130.0, 80.0]
		var angles := [2.05, 2.25, 2.45, 2.62, 2.85]
		for k in 5:
			var a := 0.045 + 0.030 * sin(tps * 0.33 + k * 1.7)
			if a <= 0.004:
				continue
			var ang: float = angles[k] + 0.015 * sin(tps * 0.11 + k * 2.3)
			# repère : rotation autour du soleil, puis étirement le long du rayon
			var xf := Transform2D(ang - PI / 2.0, origine) \
				* Transform2D(Vector2(largeurs[k], 0), Vector2(0, longueurs[k]),
					Vector2(-largeurs[k] * 0.5, 0.0))
			draw_set_transform_matrix(xf)
			draw_texture(tex_rayon, Vector2.ZERO)
		draw_set_transform_matrix(Transform2D.IDENTITY)

# Bande de brume horizontale qui dérive lentement (entre couches de
# parallaxe) : adoucit les jonctions lointain→moyen, renforce la
# profondeur atmosphérique.
class NoeudBrume extends Node2D:
	var tps := 0.0
	var tex: ImageTexture
	var col := Color(1, 1, 1, 0.08)
	var y_base := 300.0
	var hauteur := 90.0
	var amp := 6.0
	var vitesse := 0.05
	func _process(d: float) -> void:
		tps += d
		queue_redraw()
	func _draw() -> void:
		var vw := float(Donnees.vw)
		var dx := sin(tps * vitesse) * 60.0
		var dy := sin(tps * vitesse * 0.7) * amp
		draw_set_transform_matrix(Transform2D(0.0, Vector2(dx, y_base + dy)))
		draw_texture_rect(tex, Rect2(-100.0, 0.0, vw + 200.0, hauteur),
			false, col)
		draw_set_transform_matrix(Transform2D.IDENTITY)

func construire(theme_: Dictionary, largeur: float, hauteur: float, cam: Camera2D) -> void:
	theme = theme_
	largeur_niveau = largeur
	cam_ref = cam
	var vw := float(Donnees.vw)
	var vh := float(Donnees.vh)
	var ciel: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])

	# textures partagées (faloffs exacts du web)
	_tex_etoile_halo = TexProc.halo_lisse(5)
	_tex_bande = TexProc.bande_soft()
	_tex_luciole = TexProc.halo_lisse(7)
	_tex_soleil_1 = TexProc.halo_lisse(150)
	_tex_soleil_2 = TexProc.halo_lisse(60)
	_tex_coeur_soleil = TexProc.disque_radial(26, Utl.hc("#fff8e8"),
		Utl.clairer(Utl.hc(theme.get("soleil", "#ffd9a0")), 0.25),
		Vector2(-6, -6), 2.0)
	_tex_lune_halo = TexProc.halo_lisse(70)
	_tex_lune = TexProc.disque_radial(17, Utl.hc("#f4f6ff"),
		Utl.hc("#c8d2ee"), Vector2(-5, -5), 2.0)

	# mode « image » : si le thème fournit des couches ComfyUI, on les
	# utilise à la place du ciel dégradé + reliefs procéduraux.
	var images: Dictionary = theme.get("images", {})
	if not images.is_empty() and _construire_images(images):
		_construire_voile_atmo()
		_construire_lucioles()
		_construire_gradation()
		_construire_vignette()
		return

	_construire_ciel()
	_construire_reliefs()
	_construire_brume()
	_construire_voile_atmo()
	_construire_lucioles()
	_construire_gradation()
	_construire_vignette()

# ---- mode image : couches générées (ComfyUI/Qwen) ----
# Thème « aube » : ciel peint plein cadre, reliefs lointains/moyens en
# parallaxe écran (facteurs 0.12 / 0.26, comme les reliefs procéduraux),
# branche en premier plan (layer 2, au-dessus du plan de jeu). La voile
# atmosphérique, les lucioles, la gradation et la vignette sont conservées.

func _charger_couche(chemin: String) -> Texture2D:
	if String(chemin) == "" or not ResourceLoader.exists(chemin):
		return null
	var res := load(chemin)
	return res as Texture2D

func _construire_images(images: Dictionary) -> bool:
	var tex_ciel := _charger_couche(String(images.get("ciel", "")))
	if tex_ciel == null:
		return false   # repli procédural si le ciel manque
	var vw := float(Donnees.vw)
	var vh := float(Donnees.vh)
	mode_image = true
	var ciel_bras: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])

	# --- ciel peint : plein cadre, verrouillé écran (layer -10) ---
	cl_ciel = CanvasLayer.new()
	cl_ciel.layer = -10
	add_child(cl_ciel)
	var s_ciel := Sprite2D.new()
	s_ciel.texture = tex_ciel
	s_ciel.centered = false
	# REFONTE DA : ciel légèrement agrandi et descendu pour laisser la
	# bande d'or + soleil bas du tableau respirer entre les crêtes
	# (framing « aube » : or à ~62 % de l'écran, comme les captures
	# de validation Nine Sols / Hollow Knight).
	# facteur 1.55 : le tableau agrandi couvre PLEIN cadre (bas du
	# tableau = collines sombres, sous le bas de l'écran) tout en
	# gardant la bande d'or à 62 % de l'écran
	var k := maxf(vw / tex_ciel.get_width(), vh / tex_ciel.get_height()) * 1.55
	s_ciel.scale = Vector2(k, k)
	s_ciel.position = Vector2((vw - tex_ciel.get_width() * k) * 0.5,
		vh * 0.62 - tex_ciel.get_height() * 0.75 * k)
	cl_ciel.add_child(s_ciel)

	# --- REFONTE DA « silhouette d'aube » : reliefs PEINTS procéduraux.
	# Les photos de reliefs (calcaire photographique) sont retirées : grain
	# dur, lumière incohérente, fond illisible. Trois crêtes vectorielles
	# en parallaxe (0.12 / 0.26 / 0.46) avec perspective atmosphérique
	# PEINTE : plus la crête est proche, plus elle est sombre et saturée ;
	# chaque crête se dissout dans la brume vers sa base, et des voiles
	# dérivants marquent les jonctions entre plans.
	var cl_arriere := CanvasLayer.new()
	cl_arriere.layer = -9   # sous le plan de jeu (0)
	add_child(cl_arriere)
	var c_ciel0 := Utl.hc(String(ciel_bras[0]))
	var c_ciel1 := Utl.hc(String(ciel_bras[1]))
	var c_ciel2 := Utl.hc(String(ciel_bras[2]))
	var c_loin := Utl.hc(String(theme.get("loin", "#4a2a4a")))
	var c_pres := Utl.hc(String(theme.get("pres", "#6a3a52")))
	var c_prof := Utl.hc(String(theme.get("prof", "#160a18")))

	# LOT 2 — reliefs PEINTS générés hors-ligne à partir de la tuile roche
	# (tuile_roche_falaise) : lumière unique haute-droite, séparation de
	# valeurs par profondeur, bords peints (pas de triangles procéduraux).
	# Repli transparent sur les crêtes procédurales si les fichiers manquent.
	var tex_r_loin := _charger_couche("res://assets/fonds/aube/relief_loin.png")
	var tex_r_mil := _charger_couche("res://assets/fonds/aube/relief_milieu.png")
	var tex_r_pro := _charger_couche("res://assets/fonds/aube/relief_proche.png")

	# crête lointaine — noyée dans la brume dorée de l'horizon
	# REFONTE DA (diag 2D, déc. 2026) : en mode 2D le cadrage du niveau
	# place le sommet de la falaise à ~43 % de l'écran — seule la fenêtre
	# ciel 0..~220 px est visible, le reste étant occlus par la géométrie
	# de jeu. dy = 117 place la crête peinte (~178 px, 33 %) dans cette
	# fenêtre : bande de relief saumon au-dessus de la falaise. (En 2.5D
	# le cadrage est plus large : niveau_3d.gd gère ses propres dy.)
	_ajouter_relief(cl_arriere, tex_r_loin, 0.12, vh * 0.58, 95.0, 3.1, 110.0,
		Utl.melanger(c_ciel1, c_loin, 0.45), Utl.melanger(c_ciel2, c_loin, 0.50), 0.55, 117.0)
	var br1 := NoeudBrume.new()
	br1.tex = _tex_bande
	br1.col = Color(Utl.melanger(c_ciel2, c_ciel1, 0.55), 0.16)
	# REFONTE DA : voiles repositionnés sur les jonctions des crêtes
	# rehaussées (loin ~55 %, milieu ~68 %, proche ~80 % de l'écran) —
	# adoucissent les arêtes peintes et marquent la profondeur
	br1.y_base = vh * 0.50
	br1.hauteur = vh * 0.13
	br1.vitesse = 0.045
	cl_arriere.add_child(br1)

	# crête moyenne — teinte prune, encore voilée
	_ajouter_relief(cl_arriere, tex_r_mil, 0.26, vh * 0.72, 68.0, 7.7, 84.0,
		Utl.melanger(c_loin, c_ciel1, 0.20), Utl.melanger(c_loin, c_ciel2, 0.30), 0.78, 700.0)  # dy 700 : hors cadre en 2D (occlusion falaise), la stratification est portée par le 2.5D
	var br2 := NoeudBrume.new()
	br2.tex = _tex_bande
	br2.col = Color(Utl.melanger(c_ciel2, c_ciel1, 0.35), 0.18)
	br2.y_base = vh * 0.63
	br2.hauteur = vh * 0.14
	br2.amp = 4.0
	br2.vitesse = 0.06
	cl_arriere.add_child(br2)

	# crête proche — silhouette sombre, ancrée sous le plan de jeu
	_ajouter_relief(cl_arriere, tex_r_pro, 0.46, vh * 0.90, 46.0, 11.3, 64.0,
		Utl.melanger(c_pres, c_prof, 0.45), Utl.melanger(c_prof, c_ciel0, 0.25), 0.92, 700.0)  # dy 700 : idem milieu — hors cadre en 2D
	var br3 := NoeudBrume.new()
	br3.tex = _tex_bande
	br3.col = Color(Utl.melanger(c_ciel2, c_ciel1, 0.25), 0.16)
	br3.y_base = vh * 0.75
	br3.hauteur = vh * 0.16
	br3.amp = 5.0
	br3.vitesse = 0.075
	cl_arriere.add_child(br3)

	# --- god rays + bloom solaire (layer -8 : devant les reliefs,
	# derrière le plan de jeu) ---
	var cl_rays := CanvasLayer.new()
	cl_rays.layer = -8
	add_child(cl_rays)
	var rayons := NoeudRayons.new()
	# NB : blend_mode n'existe plus sur CanvasItem dans ce build Godot
	# 4.7.2 → rayons en alpha chaud classique (cohérent avec les halos
	# du projet, tous en alpha normal)
	# REFONTE DA : origine alignée sur le soleil du ciel peint HD (Qwen,
	# décembre 2026) — soleil BAS à droite (~0.74 vw / ~0.78 vh), les
	# rayons volumétriques éventés vers le bas-gauche partent de lui
	rayons.origine = Vector2(vw * 0.74, vh * 0.62)
	rayons.tex_rayon = _tex_bande
	rayons.tex_bloom = TexProc.halo_lisse(160)
	cl_rays.add_child(rayons)

	# --- branche premier plan : layer 2 (au-dessus du monde, sous
	# les lucioles), défile plus vite que le plan de jeu (facteur 0.42
	# en écran : effet de proximité) ---
	var tex_branche := _charger_couche(String(images.get("premier_plan", "")))
	if tex_branche != null:
		var cl_avant := CanvasLayer.new()
		cl_avant.layer = 2
		add_child(cl_avant)
		var s := Sprite2D.new()
		s.texture = tex_branche
		s.centered = false
		var kk := (vw + 660.0) / tex_branche.get_width()
		s.scale = Vector2(kk, kk)
		# remontée : la diagonale encadre le haut de l'écran, le voile
		# atmosphérique et la gradation restent lisibles dessous
		var base := Vector2(-170.0, -250.0)
		s.position = base
		s.modulate = Color(1, 1, 1, 0.92)
		cl_avant.add_child(s)
		couches_image.append({"noeud": s, "facteur": 0.42, "base": base})

	# --- brume d'aube au premier plan (layer 1, au-dessus du monde) :
	# les masses rocheuses se dissolvent dans une brume dorée qui remonte
	# du bas de l'écran — premier plan et arrière-plan partagent la même
	# atmosphère (demande utilisateur : intégration fond ↔ plateformes) ---
	var cl_brume := CanvasLayer.new()
	cl_brume.layer = 1
	add_child(cl_brume)
	var s_brume := Sprite2D.new()
	var col_brume := Utl.melanger(Utl.hc(String(ciel_bras[2])),
		Utl.hc(String(ciel_bras[1])), 0.35)
	s_brume.texture = TexProc.bande_degrade(col_brume, 0.20)
	s_brume.centered = false
	# texture 1×64 dense en haut → retournée (scale.y négatif) pour être
	# dense en bas d'écran et s'estomper vers le haut
	var h_brume := vh * 0.36
	s_brume.scale = Vector2(vw + 80.0, -h_brume / 64.0)
	s_brume.position = Vector2(-40.0, vh + 8.0)
	cl_brume.add_child(s_brume)
	return true

# ---- ciel + étoiles + astre (espace écran, layer -10) ----

func _construire_ciel() -> void:
	cl_ciel = CanvasLayer.new()
	cl_ciel.layer = -10
	add_child(cl_ciel)
	rect_ciel = ColorRect.new()
	rect_ciel.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect_ciel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat_ciel = ShaderMaterial.new()
	mat_ciel.shader = Shader.new()
	mat_ciel.shader.code = SHADER_CIEL
	rect_ciel.material = mat_ciel
	var ciel: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])
	mat_ciel.set_shader_parameter("haut", Utl.hc(ciel[0]))
	mat_ciel.set_shader_parameter("milieu", Utl.hc(ciel[1]))
	mat_ciel.set_shader_parameter("bas", Utl.hc(ciel[2]))
	cl_ciel.add_child(rect_ciel)
	# étoiles + astre par-dessus le ciel, sous les reliefs
	noeud_ciel = NoeudCiel.new()
	noeud_ciel.theme_ref = theme
	noeud_ciel.tex_etoile_halo = _tex_etoile_halo
	noeud_ciel.tex_soleil_1 = _tex_soleil_1
	noeud_ciel.tex_soleil_2 = _tex_soleil_2
	noeud_ciel.tex_coeur_soleil = _tex_coeur_soleil
	noeud_ciel.tex_lune_halo = _tex_lune_halo
	noeud_ciel.tex_lune = _tex_lune
	cl_ciel.add_child(noeud_ciel)

# ---- reliefs déterministes (creteLisse + tracerLisse du web) ----

# crête lissée : points bruités (hachoir identique) tracés en courbes
# quadratiques (tracerLisse), échantillonnées en polygone ; dégradé
# vertical col_haut → col_bas de (y_base - amp) à VH (gradV du web).
func _crete(facteur: float, y_base: float, amp: float, graine: float,
		pas_x: float, col_haut: Color, col_bas: Color) -> Node2D:
	var vh := float(Donnees.vh)
	var vw := float(Donnees.vw)
	var noeud := Node2D.new()
	var poly := Polygon2D.new()
	# points bruts en espace « écran au repos » (x local = x écran)
	var bruts := PackedVector2Array()
	var x_max: float = vw + facteur * maxf(0.0, largeur_niveau - vw) + 200.0
	var x := -80.0
	while x <= x_max + 0.001:
		var i: float = round(x / pas_x)
		# REFONTE DA : 3 octaves (macro-relief + octave moyenne + détail)
		# → silhouettes de montagne organiques au lieu de dents de scie
		var h1 := Utl.hachoir(graine + i * 3.7)
		var h2 := Utl.hachoir(graine * 1.7 + i * 1.3)
		var h3 := Utl.hachoir(graine * 2.9 + i * 9.1)
		bruts.append(Vector2(x,
			y_base - (h1 * 0.58 + h2 * 0.30 + h3 * 0.12) * amp))
		x += pas_x
	# lissage quadratique (tracerLisse) échantillonné tous les ~1/6 de segment
	var lisses := PackedVector2Array()
	lisses.append(bruts[0])
	for j in range(1, bruts.size() - 1):
		var p1: Vector2 = bruts[j]
		var p2: Vector2 = (bruts[j] + bruts[j + 1]) * 0.5
		var p0: Vector2 = lisses[lisses.size() - 1]
		for s in range(1, 7):
			var t := float(s) / 6.0
			var q := p0 * (1.0 - t) * (1.0 - t) + p1 * (2.0 * (1.0 - t) * t) + p2 * (t * t)
			lisses.append(q)
	lisses.append(bruts[bruts.size() - 1])
	# polygone fermé jusqu'en bas + dégradé vertical par sommet
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	pts.append(Vector2(-80.0, vh + 80.0))
	cols.append(col_bas)
	var y_grad_haut := y_base - amp
	var denom := maxf(1.0, vh - y_grad_haut)
	for p in lisses:
		pts.append(p)
		var t := clampf((p.y - y_grad_haut) / denom, 0.0, 1.0)
		cols.append(Utl.melanger(col_haut, col_bas, t))
	pts.append(Vector2(lisses[lisses.size() - 1].x, vh + 80.0))
	cols.append(col_bas)
	poly.polygon = pts
	poly.vertex_colors = cols
	noeud.add_child(poly)
	return noeud

# Ajoute une couche de relief en parallaxe écran : texture peinte si
# disponible (2400×540 = largeur max de parallaxe pour w=4000), sinon
# repli sur la crête procédurale _crete() (anciens thèmes sans peinture).
func _ajouter_relief(cl: CanvasLayer, tex: Texture2D, facteur: float,
		y_base: float, amp: float, graine: float, pas_x: float,
		col_h: Color, col_b: Color, alpha: float, dy_px: float = 0.0) -> void:
	if tex != null:
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = false
		# REFONTE DA : dégradé vertical peint (crête lumineuse → base
		# sombre) — casse la platitude des bandes sans toucher à la
		# palette (mêmes teintes, seule la valeur varie en profondeur)
		var mat_r := ShaderMaterial.new()
		mat_r.shader = Shader.new()
		mat_r.shader.code = SHADER_RELIEF
		s.material = mat_r
		cl.add_child(s)
		# REFONTE DA : dy_px = descente écran de la crête peinte (le
		# tableau d'or + soleil bas du ciel HD doit rester visible)
		couches_image.append({"noeud": s, "facteur": facteur,
			"base": Vector2.ZERO, "y_fixe": true, "dy": dy_px})
		return
	var cr := _crete(facteur, y_base, amp, graine, pas_x, col_h, col_b)
	cr.modulate = Color(1, 1, 1, alpha)
	cl.add_child(cr)
	couches_image.append({"noeud": cr, "facteur": facteur,
		"base": Vector2.ZERO, "y_fixe": true})

func _construire_reliefs() -> void:
	var loin := Utl.hc(theme.get("loin", "#4a2a4a"))
	var pres := Utl.hc(theme.get("pres", "#6a3a52"))
	var prof := Utl.hc(theme.get("prof", "#160a18"))
	var vh := float(Donnees.vh)

	# relief 1 — coucheRelief(..., 0.12, VH*0.58, 95, 3.1, loin, melange, 95)
	# sous globalAlpha 0.5 (perspective atmosphérique en alphas, pas en RGB)
	var c1 := _crete(0.12, vh * 0.58, 95.0, 3.1, 95.0,
		loin, Utl.melanger(loin, prof, 0.3))
	c1.modulate = Color(1, 1, 1, 0.5)
	add_child(c1)
	couches.append({"noeud": c1, "facteur": 0.12})

	# relief 2 — 0.26, VH*0.72, 62, 7.7, melange(loin,prof,0.12→0.5), 72, α0.75
	var c2 := _crete(0.26, vh * 0.72, 62.0, 7.7, 72.0,
		Utl.melanger(loin, prof, 0.12), Utl.melanger(loin, prof, 0.5))
	c2.modulate = Color(1, 1, 1, 0.75)
	add_child(c2)
	couches.append({"noeud": c2, "facteur": 0.26})

func _construire_brume() -> void:
	# voiles de brume : 2 bandes horizontales plein écran entre les
	# reliefs 2 et 3 (voilesBrumeLisse du web), couleurs ciel[1]/ciel[2]
	var ciel: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])
	for b in range(2):
		var col := Utl.hc(ciel[1] if b == 0 else ciel[2])
		var s := Sprite2D.new()
		s.texture = _tex_bande
		s.modulate = Color(col.r, col.g, col.b, 0.12)
		s.scale = Vector2(float(Donnees.vw) + 40.0, 92.0 / 64.0)
		add_child(s)
		brumes.append({"noeud": s, "b": b})
	# relief 3 — ajouté APRÈS les brumes (ordre de renduMondeLisse)
	var pres := Utl.hc(theme.get("pres", "#6a3a52"))
	var prof := Utl.hc(theme.get("prof", "#160a18"))
	var vh := float(Donnees.vh)
	var c3 := _crete(0.46, vh * 0.88, 42.0, 11.3, 60.0,
		Utl.melanger(pres, prof, 0.42), Utl.melanger(pres, prof, 0.72))
	add_child(c3)
	couches.append({"noeud": c3, "facteur": 0.46})

# ---- voile atmosphérique : ciel[1] α0.10 plein écran, au-dessus des
# reliefs et sous le plan de jeu (renduMondeLisse l.1487) ----

func _construire_voile_atmo() -> void:
	var ciel: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])
	var col := Utl.hc(ciel[1])
	rect_voile = ColorRect.new()
	rect_voile.color = Color(col.r, col.g, col.b, 0.10)
	rect_voile.size = Vector2(float(Donnees.vw) + 40.0, float(Donnees.vh) + 40.0)
	rect_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# voile gradué : pic atmosphérique au niveau de l'horizon (écran) —
	# adoucit les blocs durs des couches ComfyUI sans laver le premier plan
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
uniform vec3 teinte : source_color = vec3(0.54, 0.29, 0.42);
uniform float pic_y = 0.55;
uniform float force = 0.13;
uniform float base_a = 0.03;
void fragment() {
	float d = UV.y - pic_y;
	float a = base_a + force * exp(-d * d * 22.0);
	COLOR = vec4(teinte, a);
}
"""
	mat.set_shader_parameter("teinte", col)
	rect_voile.material = mat
	rect_voile.z_index = 4     # relatif au parent (fond z=-10) → sous la falaise (-5)
	add_child(rect_voile)

# ---- lucioles de premier plan (layer 3 : au-dessus du monde, sous HUD) ----

func _construire_lucioles() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 3
	add_child(cl)
	var noeud := NoeudLucioles.new()
	noeud.particules = String(theme.get("particules", ""))
	noeud.tex_halo = _tex_luciole
	cl.add_child(noeud)

# ---- gradation de thème (layer 4 : voile de cohérence cinématographique) ----

func _construire_gradation() -> void:
	var col := gradation_couleur(theme)
	if col.a <= 0.0:
		return
	var cl := CanvasLayer.new()
	cl.layer = 4
	add_child(cl)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = col
	cl.add_child(r)

# ---- vignette : encadrement de premier plan (layer 6, au-dessus du jeu) ----

func _construire_vignette() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 6
	add_child(cl)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER_VIGNETTE
	r.material = mat
	cl.add_child(r)

# ---- boucle : parallaxe + brume + voile (tout est verrouillé à l'écran) ----

func _process(_delta: float) -> void:
	if cam_ref == null:
		return
	# origine coin haut-gauche de la vue (repère écran du web)
	var origine := cam_ref.get_screen_center_position() \
		- Vector2(Donnees.vw * 0.5, Donnees.vh * 0.5)
	var tps := Time.get_ticks_msec() * 0.001
	# reliefs : défilement horizontal par facteur, y verrouillé à l'écran
	for c in couches:
		(c["noeud"] as Node2D).position = Vector2(
			origine.x * (1.0 - float(c["facteur"])), origine.y)
	# couches image (mode ComfyUI) : espace CanvasLayer → position écran
	# = base - facteur × origine. v32 : la composante verticale est
	# atténuée (×0.4) — la dérive verticale max faisait remonter le
	# bord bas opaque des reliefs dans l'écran (ligne dure horizontale)
	for c in couches_image:
		var f_img := float(c["facteur"])
		var b_img: Vector2 = c["base"]
		# REFONTE DA : les crêtes peintes (y_fixe) restent verrouillées
		# verticalement à l'écran — seule la parallaxe horizontale joue
		var y_img: float = float(c.get("dy", 0.0)) if bool(c.get("y_fixe", false)) \
			else b_img.y - origine.y * f_img * 0.4
		(c["noeud"] as Node2D).position = Vector2(
			b_img.x - origine.x * f_img, y_img)
	# voiles de brume : oscillation lente (voilesBrumeLisse)
	for b in brumes:
		var bi := float(b["b"])
		var y := float(Donnees.vh) * (0.52 + bi * 0.24) + sin(tps * 0.22 + bi * 2.0) * 8.0
		(b["noeud"] as Sprite2D).position = origine + Vector2(
			float(Donnees.vw) * 0.5, y)
	# voile atmosphérique : plein écran suivant l'origine (-20 de marge)
	rect_voile.position = origine + Vector2(-20.0, -20.0)