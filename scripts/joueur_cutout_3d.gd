extends Node3D
# ============================================================
# JoueurCutout3D — Jacques « planches de découpe » en 2.5D.
#
# Miroir pur du corps 2D du cerveau (comme joueur_3d.gd) : lit chaque
# frame l'état du joueur 2D (x, y, vx, vy, etat, au_sol, face, mort…)
# et pose un rig en papier-découpé : les pièces peintes de
# assets/jacques/cutout/ (issue des planches de découpe fournies par
# l'utilisateur) sont attachées à des « os » Node3D et animées
# procéduralement (idle respiration, course en ciseaux, saut/chute,
# dash, atterrissage).
#
# Convention : racine aux PIEDS, +y monde vers le haut, tous les
# offsets définis en espace « face à droite » ; le flip se fait par
# _racine.scale.x = face (snap, sans lissage). Y du cerveau vers le
# bas → y monde = −y cerveau (conversion à la construction).
#
# Rendu : Sprite3D unshaded, alpha, cull désactivé (impératif : le
# flip scale.x=-1 inverse les faces, sinon les pièces
# disparaîtraient). Cape et écharpe pilotées par le shader tissu
# (assets/shaders/tissu.gdshader, ripple UV selon la vitesse).
#
# Juice porté du rig voxel (joueur_3d.gd) : poussière (atterrissage,
# onde de sol, foulées, étincelles + bandes de vent de dash),
# afterimages fantômes de dash, ombre de contact au sol, fondu de
# mort. Hors périmètre : skins alternatifs (l'art peint est fixe).
# ============================================================

const PXU := 10.0   # pixels de niveau par unité monde (comme niveau_3d)
const CUT := "res://assets/jacques/cutout/"
const TEX3DScript := preload("res://scripts/textures_3d.gd")
const TISSU := preload("res://assets/shaders/tissu.gdshader")

# --- hauteurs cibles des pièces (unités monde, joueur = 2.2u) ---
const H_JAMBE := 0.92
const H_TORSE := 0.74
const H_TETE := 0.55
const H_BRAS := 0.58
const H_CAPE := 1.05
const H_ECHARPE := 0.30
const H_CORDE := 0.30

# --- hauteurs des pivots en espace « hanche » (hanche à Y_HANCHE monde) ---
const Y_HANCHE := 0.92    # hanche monde (haut des jambes)
const Y_EPAULE := 0.60    # épaules, local hanche (monde 1.52)
const Y_COU := 0.70       # cou, local hanche (monde 1.62)

var _j: Node2D                 # joueur 2D du cerveau (source de vérité)
var _racine: Node3D            # position monde + flip + inclinaison (pieds)
var _hanche: Node3D            # bob vertical + translation du haut du corps
var _torse_p: Node3D           # pivot torse (à la hanche)
var _tete_p: Node3D            # pivot cou
var _jambe_av: Node3D
var _jambe_ar: Node3D
var _bras_av: Node3D
var _bras_ar: Node3D
var _cape_p: Node3D
var _echarpe_p: Node3D
var _corde_n: Node3D

var _pieces: Array = []        # [{s: Sprite3D, col: Color}] — fondu de mort
var _mat_cape: ShaderMaterial  # shader tissu (ripple UV piloté vitesse)
var _mat_echarpe: ShaderMaterial

var _ombre: Sprite3D           # ombre de contact douce au sol
var _mm_pds: MultiMesh         # poussière (64 quads instanciés)
var _pds: Array = []           # particules de poussière actives
var _fantomes: Array = []      # [{n: Node3D, mats: [], vie}] afterimages
var _t_pas := 0.0              # accumulateur distance des foulées
var _t_fant := 0.0             # cadence des afterimages de dash
var _t_pds_dash := 0.0         # cadence des foulées de dash

var _phase := 0.0              # phase du cycle de course (distance)
var _planches: Dictionary = {} # nom → Sprite3D pleine silhouette (mode planches)
var _plan_active := ""         # planche affichée ("" = rig couches idle)
var _w_run := 0.0              # poids pose course (0 idle → 1 course)
var _w_air := 0.0              # poids pose aérienne
var _w_dash := 0.0             # poids pose dash
var _air_t := 0.0              # temps continu en l'air (hystérésis)
var _t_land := 0.0             # timer absorption d'atterrissage
var _etait_sol := true         # détection de franchissement du sol
var _etait_dash := false       # détection de début de dash
var _ang := {}                 # angles courants lissés (cle → float)
var _tps := 0.0                # horloge locale (motion secondaire)

func construire(joueur_2d: Node2D) -> void:
	_j = joueur_2d
	_racine = Node3D.new()
	_racine.name = "Cutout"
	add_child(_racine)
	_hanche = _os(_racine, Vector3(0.0, Y_HANCHE, 0.0), "Hanche")
	_torse_p = _os(_hanche, Vector3.ZERO, "TorseP")
	_construire_pieces()
	_construire_planches()
	_creer_ombre()
	_creer_poussiere()
	_maj_position()

# ============================================================
# Mode « planches » : PNG pleine silhouette détourés (déc. 2026,
# assets/jacques/poses/) affichés un par un selon l'état, à la place
# du rig en couches (masqué via _hanche.visible). Ancres_x pré-calculées
# (centroïde de contact au sol pour les poses appuyées, centroïde global
# pour les aériennes) — le torse ne « saute » pas au changement de frame
# du cycle de course. Échelle : hauteur monde par planche, calibrée sur
# la stature debout (~2,45 u) quelle que soit la résolution source.
# ============================================================

const PLANCHE := "res://assets/jacques/poses/"
# [fichier, hauteur monde u, ancre x (fraction de la largeur), true = contact pieds]
const PLANCHES_DEF := [
	["run_a.png", 2.43, 0.8801, true],
	["run_b.png", 2.46, 0.1481, true],
	["run_c.png", 2.44, 0.3001, true],
	["run_d.png", 2.45, 0.8500, true],
	["dash.png",  2.41, 0.1182, true],
	["land.png",  2.27, 0.4924, true],
	["hurt.png",  2.47, 0.4976, true],
	["jump.png",  2.24, 0.5062, false],
	["fall.png",  2.07, 0.4171, false],
]

func _construire_planches() -> void:
	var noeud := Node3D.new()
	noeud.name = "Planches"
	_racine.add_child(noeud)
	for d in PLANCHES_DEF:
		var tex: Texture2D = load(PLANCHE + String(d[0]))
		var ps := float(d[1]) / float(tex.get_height())
		var s := Sprite3D.new()
		s.texture = tex
		s.pixel_size = ps
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		s.material_override = mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = Vector3(
			(0.5 - float(d[2])) * float(tex.get_width()) * ps,
			float(tex.get_height()) * ps * 0.5, 0.02)
		s.visible = false
		noeud.add_child(s)
		_planches[String(d[0]).trim_suffix(".png")] = s
		_pieces.append({"s": s, "col": Color(1.0, 1.0, 1.0)})

func _afficher_planche(nom: String) -> void:
	if nom == _plan_active:
		return
	_plan_active = nom
	_hanche.visible = nom == ""
	for cle in _planches:
		(_planches[cle] as Sprite3D).visible = (cle == nom)

func _os(parent: Node3D, pos: Vector3, nom: String) -> Node3D:
	var n := Node3D.new()
	n.name = nom
	n.position = pos
	parent.add_child(n)
	return n

func _piece(parent: Node3D, chemin: String, hauteur_u: float,
		offset: Vector3, teinte: float = 1.0) -> void:
	var tex: Texture2D = load(CUT + chemin)
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = hauteur_u / float(tex.get_height())
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Avec material_override, la texture du Sprite3D ne suffit PAS :
	# il faut la poser sur le matériau (albedo_texture) comme le fait
	# _mat_unshade de niveau_3d.gd — sinon albedo blanc uniforme.
	mat.albedo_texture = tex
	mat.albedo_color = Color(teinte, teinte, teinte)
	# Le flip scale.x = -1 inverse le sens des faces : sans cull
	# désactivé les pièces disparaîtraient vers la caméra.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	s.material_override = mat
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = offset
	parent.add_child(s)
	_pieces.append({"s": s, "col": mat.albedo_color})

func _piece_tissu(parent: Node3D, chemin: String, hauteur_u: float,
		offset: Vector3, teinte: float, sens: float) -> ShaderMaterial:
	var tex: Texture2D = load(CUT + chemin)
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = hauteur_u / float(tex.get_height())
	var mat := ShaderMaterial.new()
	mat.shader = TISSU
	mat.set_shader_parameter("tex_albedo", tex)
	mat.set_shader_parameter("teinte", Color(teinte, teinte, teinte))
	mat.set_shader_parameter("sens", sens)
	s.material_override = mat
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = offset
	parent.add_child(s)
	_pieces.append({"s": s, "col": Color(teinte, teinte, teinte, 1.0)})
	return mat

func _construire_pieces() -> void:
	# Jambes — REANCORAGE : l'articulation de hanche n'est PAS au centre
	# de la bounding box. Jambes ENTIÈRES (cuisse+pantalon+botte, planche
	# de découpe déc. 2026) : mesures alpha du haut de cuisse à 29,5 %
	# de la largeur pour jambe_a (pliée, 234×626) et 41,5 % pour
	# jambe_b (tendue, 182×528). Offsets x = (0,5−hanche)·largeur monde :
	# +(0,5−0,295)·0,344 ≈ +0,07 et +(0,5−0,415)·0,317 ≈ +0,03.
	# jambe_b arrière assombrie, jambe_a avant. Cassures idle ±0,05 x.
	_jambe_ar = _os(_hanche, Vector3(-0.05, 0.0, -0.07), "JambeAr")
	_piece(_jambe_ar, "jambe_b.png", H_JAMBE, Vector3(0.03, -H_JAMBE * 0.5, 0.0), 0.88)
	_jambe_av = _os(_hanche, Vector3(0.05, 0.0, 0.04), "JambeAv")
	_piece(_jambe_av, "jambe_a.png", H_JAMBE, Vector3(0.07, -H_JAMBE * 0.5, 0.0), 1.0)
	# Cape derrière tout (z négatif), ourlet traîne sous les genoux —
	# shader tissu : ripple croissant vers l'ourlet.
	_cape_p = _os(_torse_p, Vector3(-0.11, 0.66, -0.12), "CapeP")
	_mat_cape = _piece_tissu(_cape_p, "cape.png", H_CAPE,
		Vector3(0.0, -H_CAPE * 0.5, 0.0), 0.94, 0.0)
	_mat_cape.set_shader_parameter("freq", 5.0)
	_mat_cape.set_shader_parameter("vitesse", 2.6)
	# Bras arrière (derrière le torse) puis bras avant.
	_bras_ar = _os(_torse_p, Vector3(-0.02, Y_EPAULE, -0.05), "BrasAr")
	_piece(_bras_ar, "bras_b.png", H_BRAS, Vector3(0.0, -H_BRAS * 0.5, 0.0), 0.84)
	_bras_av = _os(_torse_p, Vector3(0.02, Y_EPAULE, 0.07), "BrasAv")
	_piece(_bras_av, "bras_a.png", H_BRAS, Vector3(0.0, -H_BRAS * 0.5, 0.0), 1.0)
	# Torse par-dessus les bras arrière, sous la tête.
	_piece(_torse_p, "torse.png", H_TORSE, Vector3(0.0, H_TORSE * 0.46, 0.0), 1.0)
	# Corde enroulée à la ceinture (enfant du torse).
	_corde_n = _os(_torse_p, Vector3(0.14, -0.24, 0.02), "Corde")
	_piece(_corde_n, "corde.png", H_CORDE, Vector3.ZERO, 1.0)
	# Tête au-dessus du torse.
	_tete_p = _os(_torse_p, Vector3(0.03, Y_COU, 0.09), "TeteP")
	# Chevauchement profond sur le col : masque la couture cou/torse.
	_piece(_tete_p, "tete.png", H_TETE, Vector3(0.0, H_TETE * 0.38, 0.0), 1.0)
	# Écharpe au cou, dérive vers l'arrière (−x, l'art traîne à gauche)
	# — shader tissu : ripple de la queue vers le nœud.
	_echarpe_p = _os(_torse_p, Vector3(-0.04, Y_COU + 0.03, 0.12), "EcharpeP")
	_mat_echarpe = _piece_tissu(_echarpe_p, "echarpe_a.png", H_ECHARPE,
		Vector3(-0.24, 0.02, 0.0), 1.0, 1.0)
	_mat_echarpe.set_shader_parameter("freq", 7.0)
	_mat_echarpe.set_shader_parameter("vitesse", 4.0)

func _maj_position() -> void:
	if _j == null:
		return
	_racine.position = Vector3(
		(float(_j.x) + float(Donnees.pw) * 0.5) / PXU,
		-(float(_j.y) + float(Donnees.ph)) / PXU,
		0.6)

# ============================================================
# Ombre de contact : ellipse douce sous les pieds, cherche le
# solide le plus haut sous le joueur (comme une vraie lumière
# au-dessus) — ancre le personnage au sol en 2.5D.
# ============================================================

func _creer_ombre() -> void:
	_ombre = Sprite3D.new()
	_ombre.name = "Ombre"
	_ombre.texture = TEX3DScript.halo(48, 0.95)
	_ombre.pixel_size = 0.02
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _ombre.texture
	mat.albedo_color = Color(0.08, 0.05, 0.12, 0.30)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	_ombre.material_override = mat
	_ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ombre.scale = Vector3(1.5, 0.45, 1.0)
	_ombre.position = Vector3(0.0, -999.0, 0.5)
	add_child(_ombre)

func _maj_ombre() -> void:
	if _j == null or _j.mort:
		_ombre.visible = false
		return
	var cx: float = _racine.position.x
	var pied_y: float = _racine.position.y
	var sol_y := -999.0
	for s in _j.solides:
		var r: Rect2 = s["r"]
		var x0: float = float(r.position.x) / PXU
		var x1: float = float(r.position.x + r.size.x) / PXU
		if cx < x0 - 0.25 or cx > x1 + 0.25:
			continue
		var top: float = -float(r.position.y) / PXU   # y monde du cap
		if top <= pied_y + 0.06 and top > sol_y:
			sol_y = top
	if sol_y < -900.0:
		_ombre.visible = false
		return
	var h: float = clampf(pied_y - sol_y, 0.0, 3.0)
	var k: float = 1.0 - h / 3.0
	_ombre.visible = true
	_ombre.position = Vector3(cx, sol_y + 0.05, 0.5)
	var w: float = 1.5 - h * 0.25
	_ombre.scale = Vector3(w, w * 0.30, 1.0)
	(_ombre.material_override as StandardMaterial3D).albedo_color = \
		Color(0.08, 0.05, 0.12, 0.30 * k)

# ============================================================
# Poussière (portée du rig voxel) : MultiMesh 64 quads halo,
# modes atterrissage / onde / foulée / étincelles de dash.
# ============================================================

func _creer_poussiere() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = TEX3DScript.halo(32, 0.8)
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = 64
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Poussiere3D"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_mm_pds = mm
	var nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	for i in 64:
		mm.set_instance_transform(i, nul)
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))

func _pousser(x: float, y: float, n: int, force: float,
		mode: String = "generique") -> void:
	for i in n:
		if _pds.size() >= 64:
			_pds.remove_at(0)
		var d := {"x": x, "y": y, "vie": 0.0, "rot": 0.0, "elong": 1.0,
			"sc": 0.25, "col": Color("#d9b48c")}
		match mode:
			"atterrissage":
				d["x"] = float(d["x"]) + randf_range(-0.35, 0.35)
				d["vx"] = randf_range(-1.1, 1.1) * force
				d["vy"] = randf_range(0.25, 0.9) * force
				d["duree"] = 0.40 + randf() * 0.30
				d["sc"] = 0.20 + randf() * 0.30
				if i % 3 == 0:
					d["sc"] *= 0.5          # micro-fragment
				d["col"] = Color("#b98f66")
			"ondée":
				d["x"] = float(d["x"]) + randf_range(-0.2, 0.2)
				d["vx"] = (0.9 + randf() * 0.9) * force \
					* (1.0 if randf() > 0.5 else -1.0)
				d["vy"] = randf_range(0.08, 0.22) * force
				d["duree"] = 0.35 + randf() * 0.20
				d["sc"] = 0.16 + randf() * 0.12
				d["elong"] = randf_range(2.0, 3.2)
				d["rot"] = 0.0
				d["col"] = Color("#c9a077")
			"foulée":
				d["x"] = float(d["x"]) + randf_range(-0.1, 0.1)
				d["vx"] = -float(_j.face) * randf_range(0.35, 0.9) * force \
					+ randf_range(-0.15, 0.15)
				d["vy"] = randf_range(0.15, 0.5) * force
				d["duree"] = 0.35 + randf() * 0.25
				d["sc"] = 0.14 + randf() * 0.20
			_:
				d["x"] = float(d["x"]) + randf_range(-0.2, 0.2)
				d["vx"] = randf_range(-0.6, 0.6) * force
				d["vy"] = randf_range(0.2, 0.8) * force
				d["duree"] = 0.45 + randf() * 0.30
				d["sc"] = 0.25 + randf() * 0.20
		d["y"] = float(d["y"]) + randf_range(0.0, 0.15)
		var c: Color = d["col"]
		d["col"] = Color(c.r * randf_range(0.85, 1.10),
			c.g * randf_range(0.85, 1.05), c.b * randf_range(0.80, 1.00))
		_pds.append(d)

func _pousser_dash(x: float, y: float) -> void:
	# étincelles directionnelles selon le vecteur de dash
	for i in 12:
		if _pds.size() >= 64:
			_pds.remove_at(0)
		var sp := randf_range(1.6, 3.2)
		var vx := -float(_j.dash_dx) * sp + randf_range(-0.3, 0.3)
		var vy := -float(_j.dash_dy) * sp + randf_range(-0.2, 0.5)
		_pds.append({
			"x": x + randf_range(-0.15, 0.15),
			"y": y + randf_range(0.2, 1.4),
			"vx": vx, "vy": vy, "vie": 0.0,
			"duree": 0.30 + randf() * 0.25,
			"sc": 0.10 + randf() * 0.16,
			"col": Color("#cfe8ff"),
			"elong": 2.6,
			"rot": atan2(vy, vx),
		})
	# bandes de vent : filaments bleutés qui traînent derrière Jacques
	var dirx := -float(_j.dash_dx)
	var diry := -float(_j.dash_dy)
	for bi in 5:
		if _pds.size() >= 64:
			_pds.remove_at(0)
		var off := 0.25 + float(bi) * 0.22 + randf_range(0.0, 0.12)
		var svx := dirx * (0.5 + randf() * 0.3)
		var svy := diry * (0.5 + randf() * 0.3) + 0.06
		_pds.append({
			"x": x + dirx * off,
			"y": y + 0.5 + randf_range(-0.30, 0.55),
			"vx": svx, "vy": svy, "vie": 0.0,
			"duree": 0.22 + randf() * 0.18,
			"sc": 0.045 + randf() * 0.035,
			"col": Color(0.85, 0.95, 1.0), "a0": 0.30,
			"elong": 4.0 + randf() * 3.0,
			"rot": atan2(svy, svx),
		})

func _maj_poussiere(delta: float) -> void:
	var nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	var i := 0
	while i < 64:
		if i < _pds.size():
			var d: Dictionary = _pds[i]
			d["vie"] = float(d["vie"]) + delta
			var t: float = float(d["vie"]) / float(d["duree"])
			if t >= 1.0:
				_pds.remove_at(i)
				_mm_pds.set_instance_transform(i, nul)
				continue
			d["x"] = float(d["x"]) + float(d["vx"]) * delta
			d["y"] = float(d["y"]) + float(d["vy"]) * delta
			d["vx"] = float(d["vx"]) * (1.0 - 2.0 * delta)
			d["vy"] = float(d["vy"]) * (1.0 - 2.0 * delta)
			var sc := float(d["sc"]) * (0.6 + t * 1.6)
			var a := (1.0 - t) * (1.0 - t) * float(d.get("a0", 0.55))
			var bas := Basis(Vector3(0.0, 0.0, 1.0), float(d["rot"]))
			var tr := Transform3D(bas, Vector3(float(d["x"]), float(d["y"]), 0.3))
			_mm_pds.set_instance_transform(i,
				tr.scaled_local(Vector3(sc * float(d["elong"]), sc, 1.0)))
			var c: Color = d["col"]
			c.a = a
			_mm_pds.set_instance_color(i, c)
		else:
			_mm_pds.set_instance_transform(i, nul)
		i += 1

# ============================================================
# Afterimages de dash : copies fantômes du rig (duplicate de la
# sous-arborescence, matériaux unshaded bleutés) qui se figent et
# se dissolvent — traînée de vitesse lisible.
# ============================================================

# NOTE : Node.duplicate() de Godot 4 est PROFOND (copie les enfants) —
# un seul duplicate suffit. En revanche find_children() renvoyait 0 sur
# l'arbre dupliqué (bug constaté dash déc. 2026 : fantômes rendus en
# couleurs normales au lieu du fantôme bleu) → collecte MANUELLE
# récursive des Sprite3D pour teinter la copie.
func _sprites_de(n: Node, out: Array) -> void:
	if n is Sprite3D:
		out.append(n)
	for c in n.get_children():
		_sprites_de(c, out)

func _pose_fantome() -> void:
	if _fantomes.size() > 5:
		var vieux: Dictionary = _fantomes[0]
		(vieux["n"] as Node3D).queue_free()
		_fantomes.remove_at(0)
	var g := _racine.duplicate()
	g.name = "Fantome"
	add_child(g)
	var sprs: Array = []
	_sprites_de(g, sprs)
	var mats: Array = []
	for s in sprs:
		var sp := s as Sprite3D
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Additif (comme les fantômes capsules du rig voxel) : la texture
		# est sombre — en alpha normal la teinte bleue se multipliait par
		# le sombre et donnait une « ombre » boueuse au lieu d'une traînée
		# lumineuse. Additif = les zones claires (écharpe, peau, cheveux)
		# brillent en bleu, la silhouette se lit sans assombrir le fond.
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = sp.texture
		m.albedo_color = Color(0.45, 0.70, 1.0, 0.55)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		sp.material_override = m
		mats.append(m)
	_fantomes.append({"n": g, "mats": mats, "vie": 0.0})

func _maj_fantomes(delta: float) -> void:
	var i := _fantomes.size() - 1
	while i >= 0:
		var f: Dictionary = _fantomes[i]
		f["vie"] = float(f["vie"]) + delta
		var t: float = float(f["vie"]) / 0.30
		if t >= 1.0:
			(f["n"] as Node3D).queue_free()
			_fantomes.remove_at(i)
		else:
			var a: float = 0.55 * (1.0 - t)
			for m in f["mats"]:
				(m as StandardMaterial3D).albedo_color.a = a
		i -= 1

func _effacer_fantomes() -> void:
	for f in _fantomes:
		(f["n"] as Node3D).queue_free()
	_fantomes.clear()

# ============================================================
# Fondu de mort (alpha sur toutes les pièces, shader compris).
# ============================================================

func _appliquer_alpha(a: float) -> void:
	_alpha_vu = a
	for p in _pieces:
		var s: Sprite3D = p["s"]
		var mat = s.material_override
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("fondu", a)
		else:
			var c: Color = p["col"]
			# LOT A — la teinte ambiante de la zone se superpose à la teinte
			# de pièce (bras arrière assombrit, etc.) sans y toucher.
			c.r *= _teinte_amb.r
			c.g *= _teinte_amb.g
			c.b *= _teinte_amb.b
			c.a = a
			(mat as StandardMaterial3D).albedo_color = c

# Teinte ambiante de la scène (LOT A, audit 2.5D) : Jacques est unshaded,
# sans multiplicateur il « flottait » hors du lighting du décor. Appelé
# une fois par niveau depuis niveau_3d.gd avec la lumière du thème ;
# réappliqué au fondu de mort via _appliquer_alpha.
var _teinte_amb := Color(1.0, 1.0, 1.0)
var _alpha_vu := 1.0

func teinter(amb: Color) -> void:
	_teinte_amb = amb
	for p in _pieces:
		var s: Sprite3D = p["s"]
		var mat = s.material_override
		if mat is ShaderMaterial:
			# tissu (cape/écharpe) : la teinte de pièce est un paramètre
			# shader — on la multiplie par l'ambiante ici, une seule fois.
			var c0: Color = p["col"]
			(mat as ShaderMaterial).set_shader_parameter("teinte",
				Color(c0.r * amb.r, c0.g * amb.g, c0.b * amb.b))
	_appliquer_alpha(_alpha_vu)

# ============================================================
# Miroir : appelé chaque frame par niveau_3d.gd
# ============================================================

func miroir(delta: float) -> void:
	if _j == null:
		return
	_tps += delta

	# ---- mort : rotation + flottement + fondu, puis masqué ----
	if _j.mort:
		# pose « heurt » (planche) + rotation/fondu existants
		_afficher_planche("hurt")
		var t: float = clampf(float(_j.mort_t) / 0.7, 0.0, 1.0)
		_racine.visible = false if t >= 1.0 else true
		_racine.rotation.z += delta * 6.0
		_racine.position.y += delta * 1.5 * t
		_appliquer_alpha(1.0 - t)
		_ombre.visible = false
		_effacer_fantomes()
		_maj_poussiere(delta)
		return
	_appliquer_alpha(1.0)
	_racine.rotation.z = 0.0

	_racine.visible = true
	_maj_position()

	var vx: float = float(_j.vx)
	var vy: float = float(_j.vy)
	var tps: float = float(_j.tps)
	var en_course: bool = bool(_j.au_sol) and absf(vx) > 20.0
	var en_air: bool = not bool(_j.au_sol)
	var dash: bool = String(_j.etat) == "dash"

	# Flip : snap immédiat comme le 2D (pas de demi-tour glissé).
	var sq_x: float = clampf(float(_j.squash_x), 0.6, 1.4)  # garde-fou squash
	var sq_y: float = clampf(float(_j.squash_y), 0.6, 1.4)
	_racine.scale = Vector3(float(_j.face) * sq_x, sq_y, 1.0)

	# ---- déclencheurs de poussière / afterimages ----
	var cx: float = _racine.position.x
	var pied: float = _racine.position.y
	var franchit_sol: bool = bool(_j.au_sol) and not _etait_sol
	if franchit_sol and _air_t > 0.05:
		# atterrissage franc : nuage + onde de sol
		_pousser(cx, pied, 12, 2.1, "atterrissage")
		_pousser(cx, pied, 4, 1.6, "ondée")
	elif franchit_sol and vy < 0.0:
		_pousser(cx, pied, 3, 1.1, "generique")   # décollage
	_etait_sol = bool(_j.au_sol)
	if en_course:
		_t_pas += absf(vx) * delta
		if _t_pas > 55.0:
			_t_pas = 0.0
			_pousser(cx - float(_j.face) * 0.2, pied, 3, 1.0, "foulée")
	else:
		_t_pas = 0.0
	if dash and not _etait_dash:
		_pousser_dash(cx, pied)
		_t_fant = 0.0
	_etait_dash = dash
	if dash:
		# cadence des afterimages : plus loin (après _afficher_planche) —
		# un fantôme créé ici clonerait la planche de l'état PRÉCÉDENT.
		_t_pds_dash -= delta
		if _t_pds_dash <= 0.0:
			_t_pds_dash = 0.06
			_pousser(cx - float(_j.dash_dx) * 0.4, pied, 1, 1.2, "foulée")
	_maj_fantomes(delta)

	# ---- tissu : amplitude du ripple proportionnelle à la vitesse ----
	var vrel: float = clampf(absf(vx) / 265.0, 0.0, 1.0)
	_mat_cape.set_shader_parameter("amp", 0.02 + vrel * 0.05
		+ (0.06 if not en_air else 0.0))
	_mat_echarpe.set_shader_parameter("amp", 0.025 + vrel * 0.085
		+ (0.08 if dash else 0.0))

	# ---- hystérésis aérienne (éviter le clignotement au sol organique) ----
	if en_air:
		_air_t += delta
	else:
		if _air_t > 0.12:
			_t_land = 0.18          # atterrissage franc → absorption
		_air_t = 0.0
	if _t_land > 0.0:
		_t_land = maxf(0.0, _t_land - delta)

	# ---- poids de poses lissés ----
	_w_run = lerpf(_w_run, 1.0 if en_course else 0.0, 1.0 - exp(-10.0 * delta))
	_w_air = lerpf(_w_air, 1.0 if _air_t > 0.08 else 0.0, 1.0 - exp(-12.0 * delta))
	# Dash : montage TRÈS rapide (40/s) — la durée du dash (~0,2 s) est
	# plus courte que le lissage normal, la pose n'atteignait que ~60 %
	# de sa cible pendant le dash (lecture « course figée »).
	_w_dash = lerpf(_w_dash, 1.0 if dash else 0.0, 1.0 - exp(-40.0 * delta))

	# Phase de course synchronisée à la distance parcourue.
	if en_course:
		_phase += absf(vx) * delta * 0.045
	elif _air_t == 0.0:
		_phase = lerpf(_phase, roundf(_phase / PI) * PI, 1.0 - exp(-6.0 * delta))

	# ---- planche pleine silhouette active (remplace le rig en couches) ----
	# ordre du cycle de run : contact → absorption → passage → poussée
	var plan := ""
	if dash:
		plan = "dash"
	elif _t_land > 0.0:
		plan = "land"
	elif _air_t > 0.08:
		plan = "jump" if vy < 0.0 else "fall"
	elif en_course:
		var ordre := ["run_a", "run_c", "run_b", "run_d"]
		var fi := int(fmod(_phase, TAU) / (TAU / 4.0))
		plan = ordre[fi % 4]
	_afficher_planche(plan)

	# afterimages de dash APRÈS le choix de la planche : le fantôme clone
	# la pose déjà affichée (dash), pas celle de la frame précédente.
	if dash:
		_t_fant -= delta
		if _t_fant <= 0.0:
			_t_fant = 0.07
			_pose_fantome()

	var cible := _poses(tps, vy)
	# Lissage rapide pendant le dash (pose qui doit « claquer » en
	# <0,1 s), normal sinon pour la fluidité course/idle.
	var k_liss: float = 30.0 if _w_dash > 0.35 else 14.0
	for cle in cible:
		var v: float = cible[cle]
		_ang[cle] = lerpf(float(_ang.get(cle, v)), v, 1.0 - exp(-k_liss * delta))

	_appliquer()
	_maj_poussiere(delta)
	_maj_ombre()

func _poses(tps: float, vy: float) -> Dictionary:
	var a: Dictionary = {}
	var wr: float = _w_run
	var wa: float = _w_air
	var wd: float = _w_dash

	# --- idle : respiration + micro-balancements ---
	a["torse"] = 0.015 * sin(tps * 1.7)
	a["hanche_y"] = 0.012 * sin(tps * 1.7 + 0.6)
	a["root"] = 0.0
	a["tete"] = 0.035 * sin(tps * 0.8)
	a["jambe_av"] = 0.02 * sin(tps * 0.9)
	a["jambe_ar"] = -0.02 * sin(tps * 0.9)
	a["bras_av"] = 0.05 * sin(tps * 1.7 + PI)
	a["bras_ar"] = 0.05 * sin(tps * 1.7)
	a["cape"] = 0.04 * sin(tps * 1.1)
	a["echarpe"] = 0.06 * sin(tps * 1.4)
	a["corde"] = 0.03 * sin(tps * 1.2)

	# --- course : ciseaux jambes, bras contre-phase, torse penché ---
	if wr > 0.0:
		var s: float = sin(_phase)
		a["torse"] = lerpf(a["torse"], -0.14, wr)
		a["root"] = lerpf(a["root"], -0.06, wr)
		a["hanche_y"] = lerpf(a["hanche_y"], absf(s) * 0.03, wr)
		# Amplitudes légèrement réduites : les bottes (bout à ~0,7 u de
		# la hanche) balaient large — 0,65 plantait le bout du pied
		# arrière dans le sol.
		a["jambe_av"] = lerpf(a["jambe_av"], s * 0.55, wr)
		a["jambe_ar"] = lerpf(a["jambe_ar"], -s * 0.55, wr)
		a["bras_av"] = lerpf(a["bras_av"], -s * 0.45, wr)
		a["bras_ar"] = lerpf(a["bras_ar"], s * 0.45, wr)
		a["cape"] = lerpf(a["cape"], -0.30 + 0.06 * sin(_phase * 2.0), wr)
		a["echarpe"] = lerpf(a["echarpe"], -0.15 + 0.10 * sin(tps * 8.0), wr)
		a["corde"] = lerpf(a["corde"], 0.10 * sin(_phase), wr)

	# --- air : montante jambes repliées, chute évasée bras levés ---
	if wa > 0.0:
		if vy < 0.0:   # y cerveau : négatif = montée
			a["jambe_av"] = lerpf(a["jambe_av"], 0.60, wa)
			a["jambe_ar"] = lerpf(a["jambe_ar"], -0.55, wa)
			a["bras_av"] = lerpf(a["bras_av"], -0.35, wa)
			a["bras_ar"] = lerpf(a["bras_ar"], -0.50, wa)
			a["cape"] = lerpf(a["cape"], -0.60, wa)
			a["echarpe"] = lerpf(a["echarpe"], -0.50, wa)
		else:          # chute : évasé, cape et écharpe qui montent
			a["jambe_av"] = lerpf(a["jambe_av"], 0.35, wa)
			a["jambe_ar"] = lerpf(a["jambe_ar"], -0.35, wa)
			a["bras_av"] = lerpf(a["bras_av"], -0.70, wa)
			a["bras_ar"] = lerpf(a["bras_ar"], -0.85, wa)
			a["cape"] = lerpf(a["cape"], -0.75, wa)
			a["echarpe"] = lerpf(a["echarpe"], -0.85, wa)
		a["torse"] = lerpf(a["torse"], -0.05, wa)

	# --- dash : jeté de sprinter, PIVOT HANCHE corrigé ---
	# jambe arrière tendue EN ARRrière (poussée), jambe avant tendue
	# en avant (frappée) — ciseaux serrés et bas, pas la ciseaux de
	# course. Inclinaison pilotée par le vecteur réel du dash (le
	# dash vertical/diagonal existait côté cerveau).
	if wd > 0.0:
		var dd: float = float(_j.dash_dx) * float(_j.face)  # +x local
		var dy: float = float(_j.dash_dy)                   # −y = haut
		var incline: float = -0.30 + dy * 0.28 - clampf(absf(dd) / 600.0, 0.0, 1.0) * 0.10
		a["root"] = lerpf(a["root"], incline, wd)
		a["hanche_y"] = lerpf(a["hanche_y"], -0.04, wd)     # centre de gravité bas
		# DA 2026-12 : pose calée sur « run jacques 5.png » (mesures
		# pixels : cuisse avant ~23° AVANT genou PLAGÉ pied relevé, jambe
		# arrière TENDUE ~40° derrière poussée, tronc penché léger, bras
		# avant poing levé devant la poitrine, bras arrière PENDANT —
		# l'ancien ciseaux tendu+bras levés des deux côtés ne collait pas).
		a["jambe_av"] = lerpf(a["jambe_av"], 0.45, wd)
		a["jambe_ar"] = lerpf(a["jambe_ar"], -0.70, wd)
		a["torse"] = lerpf(a["torse"], -0.10, wd)
		a["bras_av"] = lerpf(a["bras_av"], -0.75, wd)
		a["bras_ar"] = lerpf(a["bras_ar"], 0.25, wd)
		a["cape"] = lerpf(a["cape"], -0.70, wd)
		a["echarpe"] = lerpf(a["echarpe"], -1.35, wd)

	# --- atterrissage : accroupi amorti ---
	if _t_land > 0.0:
		var k: float = _t_land / 0.18
		a["hanche_y"] = lerpf(a["hanche_y"], -0.10 * k, k)
		a["jambe_av"] = lerpf(a["jambe_av"], 0.45 * k, k)
		a["jambe_ar"] = lerpf(a["jambe_ar"], -0.45 * k, k)
		a["torse"] = lerpf(a["torse"], 0.10 * k, k)

	return a

func _appliquer() -> void:
	_hanche.position.y = Y_HANCHE + _ang.get("hanche_y", 0.0)
	_racine.rotation.z = _ang.get("root", 0.0)
	_torse_p.rotation.z = _ang.get("torse", 0.0)
	_tete_p.rotation.z = _ang.get("tete", 0.0)
	_jambe_av.rotation.z = _ang.get("jambe_av", 0.0)
	_jambe_ar.rotation.z = _ang.get("jambe_ar", 0.0)
	_bras_av.rotation.z = _ang.get("bras_av", 0.0)
	_bras_ar.rotation.z = _ang.get("bras_ar", 0.0)
	_cape_p.rotation.z = _ang.get("cape", 0.0)
	_echarpe_p.rotation.z = _ang.get("echarpe", 0.0)
	_corde_n.rotation.z = _ang.get("corde", 0.0)