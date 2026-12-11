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
# flip scale.x=-1 inverse le sens des faces, sinon les pièces
# disparaîtraient).
#
# Hors périmètre v1 (le rig voxel les avait) : poussière/afterimages
# de dash et skins alternatifs (l'art peint est fixe pour l'instant).
# ============================================================

const PXU := 10.0   # pixels de niveau par unité monde (comme niveau_3d)
const CUT := "res://assets/jacques/cutout/"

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

var _phase := 0.0              # phase du cycle de course (distance)
var _w_run := 0.0              # poids pose course (0 idle → 1 course)
var _w_air := 0.0              # poids pose aérienne
var _w_dash := 0.0             # poids pose dash
var _air_t := 0.0              # temps continu en l'air (hystérésis)
var _t_land := 0.0             # timer absorption d'atterrissage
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
	_maj_position()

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

func _construire_pieces() -> void:
	# Jambes (pivot hanche, sprite pend en dessous) — jambe_b arrière
	# assombrie pour la profondeur, jambe_a avant.
	# Légères cassures idle : jambe arrière en retrait (−x), avant en
	# avant — évite le chevauchement des bottes au repos.
	_jambe_ar = _os(_hanche, Vector3(-0.05, 0.0, -0.07), "JambeAr")
	_piece(_jambe_ar, "jambe_b.png", H_JAMBE, Vector3(0.0, -H_JAMBE * 0.5, 0.0), 0.80)
	_jambe_av = _os(_hanche, Vector3(0.05, 0.0, 0.04), "JambeAv")
	_piece(_jambe_av, "jambe_a.png", H_JAMBE, Vector3(0.0, -H_JAMBE * 0.5, 0.0), 1.0)
	# Cape derrière tout (z négatif), ourlet traîne sous les genoux.
	_cape_p = _os(_torse_p, Vector3(-0.11, 0.66, -0.12), "CapeP")
	_piece(_cape_p, "cape.png", H_CAPE, Vector3(0.0, -H_CAPE * 0.5, 0.0), 0.94)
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
	# Écharpe au cou, dérive vers l'arrière (−x, l'art traîne à gauche).
	_echarpe_p = _os(_torse_p, Vector3(-0.04, Y_COU + 0.03, 0.12), "EcharpeP")
	_piece(_echarpe_p, "echarpe_a.png", H_ECHARPE, Vector3(-0.24, 0.02, 0.0), 1.0)

func _maj_position() -> void:
	if _j == null:
		return
	_racine.position = Vector3(
		(float(_j.x) + float(Donnees.pw) * 0.5) / PXU,
		-(float(_j.y) + float(Donnees.ph)) / PXU,
		0.6)

# ============================================================
# Miroir : appelé chaque frame par niveau_3d.gd
# ============================================================

func miroir(delta: float) -> void:
	if _j == null:
		return
	_tps += delta
	if _j.mort:
		_racine.visible = false
		return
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

	# Hystérésis aérienne (éviter le clignotement au sol organique).
	if en_air:
		_air_t += delta
	else:
		if _air_t > 0.12:
			_t_land = 0.18          # atterrissage franc → absorption
		_air_t = 0.0
	if _t_land > 0.0:
		_t_land = maxf(0.0, _t_land - delta)

	# Poids de poses lissés.
	_w_run = lerpf(_w_run, 1.0 if en_course else 0.0, 1.0 - exp(-10.0 * delta))
	_w_air = lerpf(_w_air, 1.0 if _air_t > 0.08 else 0.0, 1.0 - exp(-12.0 * delta))
	_w_dash = lerpf(_w_dash, 1.0 if dash else 0.0, 1.0 - exp(-20.0 * delta))

	# Phase de course synchronisée à la distance parcourue.
	if en_course:
		_phase += absf(vx) * delta * 0.045
	elif _air_t == 0.0:
		_phase = lerpf(_phase, roundf(_phase / PI) * PI, 1.0 - exp(-6.0 * delta))

	var cible := _poses(tps, vy)
	for cle in cible:
		var v: float = cible[cle]
		_ang[cle] = lerpf(float(_ang.get(cle, v)), v, 1.0 - exp(-14.0 * delta))

	_appliquer()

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
		a["jambe_av"] = lerpf(a["jambe_av"], s * 0.65, wr)
		a["jambe_ar"] = lerpf(a["jambe_ar"], -s * 0.65, wr)
		a["bras_av"] = lerpf(a["bras_av"], -s * 0.45, wr)
		a["bras_ar"] = lerpf(a["bras_ar"], s * 0.45, wr)
		a["cape"] = lerpf(a["cape"], -0.30 + 0.06 * sin(_phase * 2.0), wr)
		a["echarpe"] = lerpf(a["echarpe"], -0.15 + 0.10 * sin(tps * 8.0), wr)
		a["corde"] = lerpf(a["corde"], 0.10 * sin(_phase), wr)

	# --- air : montante jambes repliées, chute évasée bras levés ---
	if wa > 0.0:
		if vy < 0.0:   # y cerveau : négatif = montée
			a["jambe_av"] = lerpf(a["jambe_av"], 0.75, wa)
			a["jambe_ar"] = lerpf(a["jambe_ar"], -0.45, wa)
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

	# --- dash : horizontal, tout plaqué en arrière ---
	if wd > 0.0:
		a["root"] = lerpf(a["root"], -0.45, wd)
		a["jambe_av"] = lerpf(a["jambe_av"], 0.45, wd)
		a["jambe_ar"] = lerpf(a["jambe_ar"], -0.35, wd)
		a["bras_av"] = lerpf(a["bras_av"], -0.50, wd)
		a["bras_ar"] = lerpf(a["bras_ar"], -0.70, wd)
		a["cape"] = lerpf(a["cape"], -0.60, wd)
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