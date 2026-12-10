extends Node3D
# ============================================================
# Joueur3D — Jacques en blocs 3D, miroir pur du corps 2D.
#
# Composition « cerveau + miroir » : aucune logique de jeu ici — le
# nœud lit chaque frame l'état du joueur 2D du cerveau (x, y, vx, vy,
# etat, au_sol, squash, face, mort, scarf…) et pose le rig procédural
# en conséquence. Les formules d'inclinaison sont CELLES DU 2D
# (joueur.gd _draw) avec le signe y inversé (2D : y vers le bas).
#
# Rig : jambes (pendule sin(tps*16) comme le run 2D), corps capsule +
# salopette, tête sphère + calotte cheveux + mèche, yeux (clignement
# lent identique), bras, écharpe ruban (traînée scarf[] monde px),
# chapeau si le skin en a un. Dash : étirement directionnel +
# afterimages. Mort : rotation + fondu. Atterrissage : squash repris
# tel quel (squash_x/y du cerveau).
# ============================================================

const PXU := 10.0   # pixels de niveau par unité monde (comme niveau_3d)
const Tex3DScript := preload("res://scripts/textures_3d.gd")

var _j: Node2D      # joueur 2D du cerveau (source de vérité)

# --- nœuds du rig ---
var _racine: Node3D           # translation + inclinaison + squash (ancrage pieds)
var _jambes: Array = []      # [{hanche: Node3D, genou: Node3D}] cuisse+tibia
var _bras: Array = []        # [{epaule: Node3D, coude: Node3D}] haut+avant-bras
var _cape: Node3D            # cape (pivot haut dos, flottaison par vitesse)
var _mat_cape: StandardMaterial3D
var _mat_peau: StandardMaterial3D
var _mat_bottes: StandardMaterial3D
var _mat_ceinture: StandardMaterial3D
var _phase := 0.0            # phase du cycle de course (synchronisée distance)
var _t_land := 0.0           # timer absorption d'atterrissage
var _ang := {}               # angles courants lissés (cle → float)
var _tete: Node3D
var _yeux: Array = []         # [{node: Node3D, base_h: float}]
var _mèche: Node3D
var _halo: MeshInstance3D
var _afterimages: Array = []  # 4 quads de traînée de dash
var _segment_echarpe: Array = []   # 8 boîtes (ruban scarf)
var _mat_corps: StandardMaterial3D
var _mat_salo: StandardMaterial3D
var _mat_cheveux: StandardMaterial3D
var _mat_echarpe: StandardMaterial3D
var _mat_yeux: StandardMaterial3D
var _mat_chapeau: StandardMaterial3D
var _tps := 0.0
var _yaw := PI * 0.5 - 0.42   # lacet racine : 3/4 vers le regard (réf. idle)

# --- mode « carte sprite » : sheets Jacques peints (joueur.gd §3 ter) ---
var _mode_carte := false
var _anim_cerveau: AnimatedSprite2D
var _pivot_carte: Node3D       # ancrage pieds (position + inclinaison)
var _quad_carte: MeshInstance3D
var _mat_carte: StandardMaterial3D

func construire(joueur_2d: Node2D) -> void:
	_j = joueur_2d
	var sk: Dictionary = Donnees.skin_actif()
	_mat_corps = _mat(_couleur_peau(sk, "corps", "#f4f6ff"), 0.65)
	_mat_salo = _mat(_couleur_peau(sk, "salopette", "#3d7bff"), 0.75)
	_mat_cheveux = _mat(_couleur_peau(sk, "cheveux", "#8a4a3a"), 0.8)
	_mat_echarpe = _mat(_couleur_peau(sk, "echarpe", "#ff5b6a"), 0.7)
	_mat_yeux = _mat(Color("#20243a"), 0.5)
	_mat_chapeau = _mat(_couleur_peau(sk, "chapeau", "#c8a24a"), 0.7)
	_mat_cape = _mat(_couleur_peau(sk, "cape", "#4f6b45"), 0.85)
	# REFONTE DA apparence (référence idle test) : peau (tête + avant-bras
	# nus), bottes cuir, ceinture + bobine de corde grimpeur.
	_mat_peau = _mat(_couleur_peau(sk, "peau", "#e8c8a8"), 0.6)
	_mat_bottes = _mat(_couleur_peau(sk, "bottes", "#8a6a42"), 0.85)
	_mat_ceinture = _mat(_couleur_peau(sk, "ceinture", "#a8703a"), 0.8)

	_racine = Node3D.new()
	_racine.name = "Racine"
	add_child(_racine)

	# --- jambes (ancrage hanche, pendule en rotation.x… vu de profil :
	# rotation.z latéral impossible → balancement en rotation.x qui
	# donne la profondeur de marche à la caméra de profil) ---
	var pw := float(Donnees.pw) / PXU        # 1.4
	var ph := float(Donnees.ph) / PXU        # 2.2
	for ox in [-pw * 0.26, pw * 0.26]:
		var j := _creer_jambe(_mat_salo, _mat_bottes, ox)
		_jambes.append(j)
		_racine.add_child(j["hanche"])

	# --- corps : capsule lisse + salopette (bas) ---
	# REFONTE DA proportions : torse fin (largueur ~0.5 × hauteur) au lieu
	# de la capsule « guimauve » (rayon = largeur corps entier) qui avalait
	# les jambes ; tête ≈ 1/4 de la silhouette (référence idle test).
	var corps := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = pw * 0.26
	cap.height = ph * 0.62
	corps.mesh = cap
	corps.position = Vector3(0.0, ph * 0.60, 0.0)
	corps.material_override = _mat_corps
	_racine.add_child(corps)
	var salo := MeshInstance3D.new()
	var sc := CapsuleMesh.new()
	sc.radius = pw * 0.28
	sc.height = ph * 0.42
	salo.mesh = sc
	salo.position = Vector3(0.0, ph * 0.48, 0.0)
	salo.material_override = _mat_salo
	_racine.add_child(salo)
	# ceinture cuir + bobine de corde sur la hanche (détail grimpeur,
	# référence idle test)
	var ceint := MeshInstance3D.new()
	var cbx := BoxMesh.new()
	cbx.size = Vector3(pw * 0.60, 0.10, pw * 0.56)
	ceint.mesh = cbx
	ceint.position = Vector3(0.0, 1.02, 0.0)
	ceint.material_override = _mat_ceinture
	_racine.add_child(ceint)
	var corde := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.16
	cc.bottom_radius = 0.16
	cc.height = 0.10
	cc.radial_segments = 10
	corde.mesh = cc
	corde.position = Vector3(pw * 0.30, 0.98, 0.16)
	corde.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	corde.material_override = _mat_ceinture
	_racine.add_child(corde)

	# --- bras (pendule opposé aux jambes) ---
	for ox in [-pw * 0.34, pw * 0.34]:
		var b := _creer_bras(_mat_corps, ox)
		_bras.append(b)
		_racine.add_child(b["epaule"])
	# cape : deux panneaux (haut + panache bas) sur pivot au haut du dos —
	# flottaison arrière pilotée par vitesse/air dans _maj_poses
	_cape = Node3D.new()
	_cape.position = Vector3(0.0, ph * 0.70, -pw * 0.22)
	var cape_m := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(pw * 0.68, ph * 0.42, 0.05)
	cape_m.mesh = cb
	cape_m.position = Vector3(0.0, -ph * 0.22, -0.02)
	cape_m.material_override = _mat_cape
	_cape.add_child(cape_m)
	var cape_col := MeshInstance3D.new()
	var cb2 := BoxMesh.new()
	cb2.size = Vector3(pw * 0.48, ph * 0.30, 0.05)
	cape_col.mesh = cb2
	cape_col.position = Vector3(0.0, -ph * 0.50, -0.03)
	cape_col.material_override = _mat_cape
	_cape.add_child(cape_col)
	# panache déchiqueté (référence idle : cape verte aux bords déchirés) —
	# 3 dents de longueurs variables sous le panneau bas
	for k in 3:
		var dent := MeshInstance3D.new()
		var db := BoxMesh.new()
		var dl := ph * (0.10 + 0.08 * float(k == 1))
		db.size = Vector3(pw * 0.15, dl, 0.05)
		dent.mesh = db
		dent.position = Vector3(-pw * 0.17 + pw * 0.17 * float(k),
			-ph * (0.64 + dl / (ph * 2.0)), -0.03)
		dent.material_override = _mat_cape
		_cape.add_child(dent)
	_racine.add_child(_cape)
	# capuchon replié dans le dos (référence idle : capuche verte) —
	# sphère écrasée plutôt que boîte : volume plus organique
	var capuchon := MeshInstance3D.new()
	var cps := SphereMesh.new()
	cps.radius = pw * 0.20
	cps.height = pw * 0.16
	cps.radial_segments = 12
	cps.rings = 8
	capuchon.mesh = cps
	capuchon.position = Vector3(0.0, ph * 0.80, -pw * 0.18)
	capuchon.material_override = _mat_cape
	_racine.add_child(capuchon)

	# --- tête + cheveux + yeux ---
	_tete = Node3D.new()
	_tete.position = Vector3(0.0, ph * 0.92, 0.0)
	_racine.add_child(_tete)
	var crane := MeshInstance3D.new()
	var sp := SphereMesh.new()
	# affine ressemblance idle test : crâne un peu plus petit (tête ≈ 1/5)
	sp.radius = pw * 0.18
	sp.height = pw * 0.36
	sp.radial_segments = 14
	sp.rings = 10
	crane.mesh = sp
	crane.material_override = _mat_peau   # tête = peau, pas le torse
	_tete.add_child(crane)
	var calotte := MeshInstance3D.new()
	var cal := SphereMesh.new()
	cal.radius = pw * 0.20
	cal.height = pw * 0.25
	cal.radial_segments = 14
	cal.rings = 6
	calotte.mesh = cal
	calotte.position = Vector3(0.0, pw * 0.09, 0.0)
	calotte.material_override = _mat_cheveux
	_tete.add_child(calotte)
	# mèche avant (côté regard)
	_mèche = MeshInstance3D.new()
	var meche := BoxMesh.new()
	meche.size = Vector3(0.10, 0.16, 0.10)
	_mèche.mesh = meche
	_mèche.position = Vector3(0.0, pw * 0.06, pw * 0.20)
	_mèche.material_override = _mat_cheveux
	_tete.add_child(_mèche)
	# mèches en bataille (référence idle : cheveux châtien désordonnés) —
	# 4 mèches sur la calotte + 1 nuque : pointe cassée, pas de casque
	for k in 4:
		var mt := MeshInstance3D.new()
		var mb := BoxMesh.new()
		mb.size = Vector3(0.09, 0.17, 0.09)
		mt.mesh = mb
		mt.position = Vector3(-0.14 + 0.095 * float(k),
			pw * (0.16 + 0.05 * float((k + 1) % 2)),
			-pw * (0.02 + 0.06 * float(k % 2)))
		mt.rotation = Vector3(0.0, 0.0, -0.7 + 0.5 * float(k))
		mt.material_override = _mat_cheveux
		_tete.add_child(mt)
	var nuque := MeshInstance3D.new()
	var nqb := BoxMesh.new()
	nqb.size = Vector3(0.10, 0.14, 0.08)
	nuque.mesh = nqb
	nuque.position = Vector3(0.0, pw * 0.02, -pw * 0.16)
	nuque.rotation = Vector3(0.0, 0.0, 0.4)
	nuque.material_override = _mat_cheveux
	_tete.add_child(nuque)
	# yeux (clignement lent : identique au 2D, sin(tps*1.1+2.0))
	for ox in [-0.08, 0.08]:
		var oeil := MeshInstance3D.new()
		var oe := BoxMesh.new()
		oe.size = Vector3(0.06, 0.11, 0.05)
		oeil.mesh = oe
		oeil.position = Vector3(ox, 0.0, pw * 0.19)
		oeil.material_override = _mat_yeux
		_tete.add_child(oeil)
		_yeux.append({"node": oeil, "base_h": 1.0})
	# nez : petit relief peau vers l'avant → silhouette de profil lisible
	# (référence idle : profil avec nez)
	var nez := MeshInstance3D.new()
	var nzb := BoxMesh.new()
	nzb.size = Vector3(0.05, 0.07, 0.06)
	nez.mesh = nzb
	nez.position = Vector3(0.0, -pw * 0.02, pw * 0.185)
	nez.material_override = _mat_peau
	_tete.add_child(nez)
	# noeud d'écharpe au cou (référence idle : foulard orange noué)
	var noeud := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(pw * 0.36, 0.14, pw * 0.34)
	noeud.mesh = nb
	noeud.position = Vector3(0.0, -0.10, 0.0)
	noeud.material_override = _mat_echarpe
	_tete.add_child(noeud)

	# --- chapeau (skin « Tenue de l'Ancien » ; null = pas de chapeau) ---
	var v_chapeau: Variant = sk.get("chapeau", null)
	if v_chapeau != null and String(v_chapeau) != "":
		var bord := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = pw * 0.50
		bm.bottom_radius = pw * 0.50
		bm.height = 0.05
		bm.radial_segments = 16
		bord.mesh = bm
		bord.position = Vector3(0.0, pw * 0.22, 0.0)
		bord.material_override = _mat_chapeau
		_tete.add_child(bord)
		var couronne := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = pw * 0.28
		cm.bottom_radius = pw * 0.32
		cm.height = 0.26
		cm.radial_segments = 16
		couronne.mesh = cm
		couronne.position = Vector3(0.0, pw * 0.38, 0.0)
		couronne.material_override = _mat_chapeau
		_tete.add_child(couronne)

	# --- halo de présence sous les pieds (comme le 2D) ---
	_halo = MeshInstance3D.new()
	_halo.mesh = Tex3DScript.quad(3.4, 3.4)
	_halo.material_override = _mat_add_unshade(Tex3DScript.halo(64, 0.9),
		Color(1.0, 0.95, 0.8, 0.10))
	_halo.position = Vector3(0.0, 0.05, -0.4)
	_racine.add_child(_halo)

	# --- afterimages de dash (4 traînées, comme le 2D) ---
	for k in range(4):
		var ai := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(pw * 1.1, ph * 0.72)
		ai.mesh = q
		ai.material_override = _mat_add_unshade(null, Color("#cfeeff", 0.0))
		ai.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		ai.visible = false
		add_child(ai)
		_afterimages.append(ai)

	# --- écharpe : ruban 8 segments (repère MONDE, pas racine) ---
	for i in range(8):
		var seg := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.3, 0.06, 0.06)
		seg.mesh = sb
		seg.material_override = _mat_echarpe
		seg.visible = false
		add_child(seg)
		_segment_echarpe.append(seg)

	_detecter_mode_carte()

# ============================================================
# Mode « carte sprite » : si le cerveau a ses sheets peints
# (AnimatedSprite2D « SpriteJacques »), la carte 3D miroite
# directement animation + frame + transform du 2D — zéro logique
# dupliquée, fidélité d'art pixel-perfect. Repli : rig blocs.
# ============================================================

func _detecter_mode_carte() -> void:
	# REFONTE DA (déc. 2026) : le rig procédural 3D est le rendu principal
	# du mode 2.5D (animation cohérente garantie par le moteur). La carte
	# sprite peinte (sheets générés, poses incohérentes) n'est plus un
	# repli automatique : elle exige l'option de sauvegarde « carte_jacques ».
	if not bool(Sauvegarde.options.get("carte_jacques", false)):
		return
	var a: Variant = _j.get("_anim")
	if not (a is AnimatedSprite2D):
		return
	var anim := a as AnimatedSprite2D
	if anim.sprite_frames == null:
		return
	_mode_carte = true
	_anim_cerveau = anim
	_racine.visible = false          # rig blocs masqué (écharpe/halo conservés)
	# halo : re-parenté au monde (il suit la carte, pas la racine cachée)
	_racine.remove_child(_halo)
	add_child(_halo)
	_pivot_carte = Node3D.new()
	_pivot_carte.name = "PivotCarte"
	add_child(_pivot_carte)
	_quad_carte = MeshInstance3D.new()
	_quad_carte.name = "Carte"
	var q := QuadMesh.new()
	q.size = Vector2(96.0, 96.0)     # cellule des sheets (px)
	_quad_carte.mesh = q
	_mat_carte = _mat_add_unshade(null, Color(1.0, 1.0, 1.0, 1.0))
	_mat_carte.cull_mode = BaseMaterial3D.CULL_DISABLED   # flip par échelle négative
	_quad_carte.material_override = _mat_carte
	_pivot_carte.add_child(_quad_carte)

# --- helpers de construction ---

func _creer_jambe(salo: StandardMaterial3D, bottes: StandardMaterial3D,
						ox: float) -> Dictionary:
	# hanche (pivot) → cuisse → genou (pivot) → tibia + botte. Longueur
	# totale 1.0 u (hanche à y=1.0 → pieds à 0). Balancement en rotation.z
	# = plan écran de la caméra de profil (rotation.x = profondeur = faux
	# pas pour une vue de côté — bug d'axe corrigé dans la refonte DA).
	var hanche := Node3D.new()
	hanche.position = Vector3(ox, 1.0, 0.0)
	# REFONTE DA rendu : capsules au lieu de boîtes — membres souples,
	# style plateforme moderne ; joints recouverts par les chevauchements
	# (pas de coutures visibles), palette inchangée.
	var cuisse := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.105
	cm.height = 0.60
	cm.radial_segments = 10
	cm.rings = 6
	cuisse.mesh = cm
	cuisse.position = Vector3(0.0, -0.24, 0.0)
	cuisse.material_override = salo
	hanche.add_child(cuisse)
	var genou := Node3D.new()
	genou.position = Vector3(0.0, -0.50, 0.0)
	hanche.add_child(genou)
	var tibia := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.088
	tm.height = 0.50
	tm.radial_segments = 10
	tm.rings = 6
	tibia.mesh = tm
	tibia.position = Vector3(0.0, -0.20, 0.0)
	tibia.material_override = salo
	genou.add_child(tibia)
	# cheville (pivot) : la botte compense hanche+genou → semelle à plat
	# dans les phases d'appui, pointe/talon légèrement tendus ailleurs
	# (foulée lisible de profil ; compensation partielle par clamp)
	var cheville := Node3D.new()
	cheville.position = Vector3(0.0, -0.42, 0.0)
	genou.add_child(cheville)
	var botte := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.16, 0.34)
	botte.mesh = bm
	botte.position = Vector3(0.0, -0.06, 0.06)
	botte.material_override = bottes
	cheville.add_child(botte)
	return {"hanche": hanche, "genou": genou, "cheville": cheville}

func _creer_bras(col: StandardMaterial3D, ox: float) -> Dictionary:
	# épaule (pivot) → haut-bras → coude (pivot) → avant-bras + main
	var epaule := Node3D.new()
	epaule.position = Vector3(ox, 1.50, 0.0)
	# REFONTE DA rendu : capsules (membres souples, style plateforme
	# moderne), palette inchangée
	var haut := MeshInstance3D.new()
	var hm := CapsuleMesh.new()
	hm.radius = 0.072
	hm.height = 0.46
	hm.radial_segments = 8
	hm.rings = 5
	haut.mesh = hm
	haut.position = Vector3(0.0, -0.19, 0.0)
	haut.material_override = col
	epaule.add_child(haut)
	var coude := Node3D.new()
	coude.position = Vector3(0.0, -0.40, 0.0)
	epaule.add_child(coude)
	var avant := MeshInstance3D.new()
	var am := CapsuleMesh.new()
	am.radius = 0.062
	am.height = 0.40
	am.radial_segments = 8
	am.rings = 5
	avant.mesh = am
	avant.position = Vector3(0.0, -0.16, 0.0)
	avant.material_override = _mat_peau   # avant-bras nus (référence idle)
	coude.add_child(avant)
	var main := MeshInstance3D.new()
	# main = sphère (mitaine) : silhouette arrondie plutôt que cube
	var mm := SphereMesh.new()
	mm.radius = 0.085
	mm.height = 0.17
	mm.radial_segments = 8
	mm.rings = 6
	main.mesh = mm
	main.position = Vector3(0.0, -0.36, 0.0)
	main.material_override = _mat_peau
	coude.add_child(main)
	return {"epaule": epaule, "coude": coude}

# couleur de skin tolérante aux null (ex. «chapeau» : null = absent)
func _couleur_peau(sk: Dictionary, cle: String, defaut: String) -> Color:
	var v: Variant = sk.get(cle, null)
	if v == null or String(v) == "":
		return Utl.hc(defaut)
	return Utl.hc(str(v))

func _mat(couleur: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = rough
	m.metallic = 0.0
	return m

func _mat_add_unshade(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	return m

# ============================================================
# Miroir par frame (appelé par niveau_3d._process)
# ============================================================

func miroir(delta: float) -> void:
	if _j == null or _racine == null:
		return
	_tps += delta
	# ---- poussière façon Rayman : atterrissage, foulées, dash ----
	var cx0 := (float(_j.x) + float(Donnees.pw) * 0.5) / PXU
	var py0 := -(float(_j.y) + float(Donnees.ph)) / PXU
	if _j.au_sol and not _etait_sol:
		_pousser(cx0, py0, 6, 1.4)
		_t_land = 0.18   # absorption d'atterrissage (genoux qui amortissent)
	elif _j.au_sol and absf(_j.vx) > 60.0:
		_t_pas += delta
		if _t_pas >= 0.13:
			_t_pas = 0.0
			_pousser(cx0 - float(_j.face) * 0.25, py0, 1, 0.8)
	else:
		_t_pas = 0.0
	if _j.etat == "dash" and _prev_etat != "dash":
		_pousser(cx0, py0, 8, 1.6)
	_etait_sol = bool(_j.au_sol)
	_prev_etat = String(_j.etat)
	_maj_poussiere(delta)
	if _mode_carte:
		_miroir_carte(delta)
		_maj_echarpe()
		_maj_afterimages()
		return
	var pw := float(Donnees.pw) / PXU
	var ph := float(Donnees.ph) / PXU

	# ---- mort : fondu + rotation, puis masqué ----
	if _j.mort:
		# mort_t est incrémenté par le cerveau (niveau.gd) — lecture seule ici
		var t: float = clampf(float(_j.mort_t) / 0.7, 0.0, 1.0)
		_racine.rotation.z += delta * 6.0
		_racine.rotation.x += delta * 3.0
		_racine.position.y += delta * 1.5 * t
		_appliquer_alpha(1.0 - t)
		if t >= 1.0:
			_racine.visible = false
			_masquer_echarpe()
		for ai in _afterimages:
			ai.visible = false
		return

	_racine.visible = true
	_racine.rotation.z = 0.0
	_racine.rotation.x = 0.0
	# orientation 3/4 : le corps fait face au regard (profil ±90°) avec un
	# quart de tour vers la caméra pour garder le visage lisible (réf. idle
	# test = profil). Lissage rapide : le demi-tour reste nerveux.
	_yaw = lerp_angle(_yaw, float(_j.face) * (PI * 0.5 - 0.42),
		minf(1.0, delta * 14.0))
	_racine.rotation.y = _yaw
	_appliquer_alpha(1.0)

	# ---- ancrage pieds + inclinaison + squash (formules 2D, signe y -) ----
	var cx: float = (float(_j.x) + float(Donnees.pw) * 0.5) / PXU
	var pieds_y: float = -(float(_j.y) + float(Donnees.ph)) / PXU
	_racine.position = Vector3(cx, pieds_y, 0.6)
	var tilt := 0.0
	if _j.etat == "dash":
		tilt = _j.dash_dx * 0.14
	elif _j.au_sol:
		if abs(_j.vx) > 40.0:
			# inclinaison proportionnée à la vitesse (course nerveuse)
			tilt = float(_j.face) * (0.05 +
				clampf(abs(_j.vx) / 260.0, 0.0, 1.0) * 0.10)
	else:
		tilt = clampf(_j.vx * 0.00012, -0.1, 0.1)
	# inclinaison sur l'axe X local : une fois la racine en lacet 3/4, X
	# local ≈ axe écran → la pente penche vers l'avant du regard.
	_racine.rotation.x = tilt
	# léger roll latéral de foulée (2×/cycle, course nerveuse) — petit
	# roulis corporel, pas un axe de membre (cf. piège lacet racine)
	var roll := 0.0
	if bool(_j.au_sol) and absf(_j.vx) > 30.0:
		roll = sin(_phase) * 0.035 * \
			clampf(absf(_j.vx) / 240.0, 0.3, 1.0)
	_racine.rotation.z = roll
	_racine.scale = Vector3(_j.squash_x, _j.squash_y, 1.0)

	# ---- regard : léger lacet vers la caméra + mèche côté face ----
	_tete.rotation.y = -float(_j.face) * 0.35
	if _mèche != null:
		_mèche.position.x = float(_j.face) * pw * 0.1

	# ---- poses : cible par état + lissage exponentiel (zéro à-coups) ----
	_maj_poses(delta)
	if _j.etat == "dash":
		# étirement directionnel du dash
		_racine.scale.x *= 1.25
		_racine.scale.y *= 0.85
	elif not bool(_j.au_sol):
		# étirement aérien subtil : montée tendue, chute détendue
		if float(_j.vy) < 0.0:
			_racine.scale.y *= 1.05
			_racine.scale.x *= 0.97
		else:
			_racine.scale.y *= 1.03

	# ---- yeux : clignement lent (identique au 2D) ----
	var eh := 1.0 if sin(_tps * 1.1 + 2.0) > 0.982 else 0.05
	for e in _yeux:
		(e["node"] as Node3D).scale.y = eh

	# ---- écharpe : ruban monde depuis la traînée scarf[] ----
	_maj_echarpe()

	# ---- afterimages de dash ----
	_maj_afterimages()

# ---- poussière d'impact (pouffs MultiMesh, alpha (1-t)²) ----

var _mm_poussiere: MultiMesh
var _pds: Array = []          # [{x, y, vx, vy, vie, duree, sc}]
var _t_pas := 0.0
var _etait_sol := true
var _prev_etat := "normal"

func _creer_poussiere() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := _mat_add_unshade(Tex3DScript.halo(32, 0.8),
		Color(1.0, 1.0, 1.0, 0.5))
	mat.vertex_color_use_as_albedo = true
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
	_mm_poussiere = mm
	var nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	for i in 64:
		mm.set_instance_transform(i, nul)
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))

func _pousser(x: float, y: float, n: int, force: float) -> void:
	for i in n:
		if _pds.size() >= 64:
			_pds.remove_at(0)
		_pds.append({
			"x": x + randf_range(-0.2, 0.2),
			"y": y + randf_range(0.0, 0.15),
			"vx": randf_range(-0.6, 0.6) * force,
			"vy": randf_range(0.2, 0.8) * force,
			"vie": 0.0,
			"duree": 0.45 + randf() * 0.3,
			"sc": 0.25 + randf() * 0.2,
		})

func _maj_poussiere(delta: float) -> void:
	if _mm_poussiere == null:
		_creer_poussiere()
	var nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	var i := 0
	while i < 64:
		if i < _pds.size():
			var d: Dictionary = _pds[i]
			d["vie"] = float(d["vie"]) + delta
			var t: float = float(d["vie"]) / float(d["duree"])
			if t >= 1.0:
				_pds.remove_at(i)
				_mm_poussiere.set_instance_transform(i, nul)
				continue
			d["x"] = float(d["x"]) + float(d["vx"]) * delta
			d["y"] = float(d["y"]) + float(d["vy"]) * delta
			d["vx"] = float(d["vx"]) * (1.0 - 2.0 * delta)
			d["vy"] = float(d["vy"]) * (1.0 - 2.0 * delta)
			var sc := float(d["sc"]) * (0.6 + t * 1.6)
			var a := (1.0 - t) * (1.0 - t) * 0.5
			var tr := Transform3D(Basis(),
				Vector3(float(d["x"]), float(d["y"]), 0.3))
			_mm_poussiere.set_instance_transform(i,
				tr.scaled_local(Vector3(sc, sc, 1.0)))
			_mm_poussiere.set_instance_color(i, Color(1.0, 1.0, 1.0, a))
		else:
			_mm_poussiere.set_instance_transform(i, nul)
		i += 1

# ============================================================
# Système de poses (refonte DA déc. 2026)
# ============================================================
# Cibles de pose par état (angles en radians) puis lissage exponentiel
# vers les cibles → transitions sans à-coups entre idle/marche/course/
# air/dash/hurt. Le cycle de course avance avec la DISTANCE parcourue
# (pas une horloge fixe) → cadence synchronisée à la vitesse réelle.
# Balancement en rotation.x = plan sagittal : la racine est en lacet
# 3/4 (yaw ±), donc X local ≈ axe écran → foulée avant/arrière lisible
# de profil. Le miroir gauche/droite est porté par le lacet (pas de
# multiplication par face).
func _maj_poses(delta: float) -> void:
	var tp := {}
	var face := float(_j.face)
	var vx := absf(float(_j.vx))
	if String(_j.etat) == "hurt":
		tp = {"hg": -0.30, "kg": 0.50, "hd": -0.20, "kd": 0.60,
			"sg": -2.10, "eg": 1.10, "sd": -2.10, "ed": 1.10,
			"cape": 0.40, "nod": -0.25}
	elif String(_j.etat) == "dash":
		tp = {"hg": -0.30, "kg": 0.55, "hd": -0.12, "kd": 0.65,
			"sg": -1.90, "eg": 0.45, "sd": -1.70, "ed": 0.55,
			"cape": 1.50, "nod": 0.18}
	elif not bool(_j.au_sol):
		if float(_j.vy) < 0.0:   # montée : jambes repliées, bras en haut
			tp = {"hg": -0.85, "kg": 1.35, "hd": -0.50, "kd": 0.95,
				"sg": -2.20, "eg": 0.55, "sd": -1.90, "ed": 0.65,
				"cape": 1.25, "nod": 0.10}
		else:                     # chute : jambes écartées, bras ouverts
			tp = {"hg": 0.28, "kg": 0.55, "hd": -0.18, "kd": 0.75,
				"sg": -0.95, "eg": 0.75, "sd": -0.75, "ed": 0.80,
				"cape": 1.60 + sin(_tps * 6.0) * 0.15, "nod": -0.08}
	elif vx > 30.0:               # course : cycle sin/cos plein amplitude
		var s := sin(_phase)
		var c := cos(_phase)
		tp = {"hg": s * 0.66, "hd": -s * 0.66,
			"kg": 0.18 + 0.62 * maxf(0.0, -c), "kd": 0.18 + 0.62 * maxf(0.0, c),
			"sg": -s * 0.55 - 0.18, "sd": s * 0.55 - 0.18,
			# coudes fléchis quand le bras passe devant (phasiage vrai)
			"eg": 0.60 + 0.40 * maxf(0.0, s), "ed": 0.60 + 0.40 * maxf(0.0, -s),
			"cape": 1.00 + clampf(vx / 240.0, 0.0, 1.0) * 0.55 +
				sin(_tps * 3.1) * 0.10,
			"nod": 0.06}
	elif vx > 8.0:                # marche : même cycle, amplitude réduite
		var s := sin(_phase)
		tp = {"hg": s * 0.22, "hd": -s * 0.22,
			"kg": 0.10 + 0.22 * maxf(0.0, -cos(_phase)),
			"kd": 0.10 + 0.22 * maxf(0.0, cos(_phase)),
			"sg": -s * 0.18 - 0.06, "sd": s * 0.18 - 0.06,
			"eg": 0.45, "ed": 0.45, "cape": 0.60, "nod": 0.02}
	else:                         # idle : respiration + appui lent
		var b := sin(_tps * 1.9)
		tp = {"hg": 0.05 * b, "hd": -0.05 * b, "kg": 0.08, "kd": 0.08,
			"sg": 0.07 * sin(_tps * 1.9 + 1.0), "sd": -0.07 * sin(_tps * 1.9 + 1.0),
			"eg": 0.28, "ed": 0.28, "cape": 0.42 + 0.08 * sin(_tps * 2.3), "nod": 0.0}
	# absorption d'atterrissage : genoux qui amortissent pendant 0.18 s
	if _t_land > 0.0:
		_t_land = maxf(0.0, _t_land - delta)
		var w := _t_land / 0.18
		for k in ["hg", "hd"]:
			tp[k] = lerpf(float(tp[k]), -0.38, w)
		for k in ["kg", "kd"]:
			tp[k] = lerpf(float(tp[k]), 0.95, w)
		tp["nod"] = lerpf(float(tp["nod"]), 0.22, w)
	# avancement de la phase : distance parcourue (cadence = vitesse)
	if bool(_j.au_sol) and vx > 8.0:
		_phase += vx * 0.062 * delta * (1.0 if vx > 30.0 else 0.6)
	# lissage exponentiel vers les cibles (aucun à-coup entre états)
	var a := 1.0 - exp(-13.0 * delta)
	for k in tp.keys():
		var cur: float = float(_ang.get(k, tp[k]))
		_ang[k] = lerpf(cur, float(tp[k]), a)
	# application (axe X local = plan sagittal vu de profil ; le miroir
	# gauche/droite vient du lacet de la racine)
	var jg: Dictionary = _jambes[0]
	var jd: Dictionary = _jambes[1]
	var hg_a := float(_ang["hg"])
	var hd_a := float(_ang["hd"])
	jg["hanche"].rotation.x = hg_a
	jg["genou"].rotation.x = -float(_ang["kg"])
	jd["hanche"].rotation.x = hd_a
	jd["genou"].rotation.x = -float(_ang["kd"])
	# cheville : compense la pente tibia (hanche − genou) → semelle à plat
	# à l'appui ; clamp partiel → pointe/talon restent vivants au swing
	(jg["cheville"] as Node3D).rotation.x = \
		clampf(float(_ang["kg"]) - hg_a, -0.65, 0.45)
	(jd["cheville"] as Node3D).rotation.x = \
		clampf(float(_ang["kd"]) - hd_a, -0.65, 0.45)
	var bg: Dictionary = _bras[0]
	var bd: Dictionary = _bras[1]
	bg["epaule"].rotation.x = float(_ang["sg"])
	bg["coude"].rotation.x = -float(_ang["eg"])
	bd["epaule"].rotation.x = float(_ang["sd"])
	bd["coude"].rotation.x = -float(_ang["ed"])
	# bob vertical du torse : 2× par cycle en course, respiration en idle
	var bob := 0.0
	if bool(_j.au_sol):
		if vx > 30.0:
			bob = sin(_phase * 2.0) * 0.05 * clampf(vx / 240.0, 0.3, 1.0)
		else:
			bob = sin(_tps * 1.9) * 0.015
	_racine.position.y += bob
	# tête : contre-inclinaison douce du cycle + regard
	var ctr := 0.0
	if bool(_j.au_sol) and vx > 30.0:
		ctr = sin(_phase + PI) * 0.04
	_tete.rotation.x = float(_ang["nod"]) - ctr
	# cape : flottaison arrière (opposée au regard) + flare par vitesse —
	# axe X local = basculement vers l'arrière une fois la racine en lacet
	_cape.rotation.x = float(_ang["cape"])
	# flottement secondaire : léger lacet de la cape (plus ample quand
	# le flare est grand) → la cape vit même à l'arrêt
	_cape.rotation.y = sin(_tps * 2.7) * \
		(0.04 + float(_ang["cape"]) * 0.05)

# ---- miroir du mode carte : lit transform/animation/frame du 2D ----

func _miroir_carte(delta: float) -> void:
	var a := _anim_cerveau
	if a == null or a.sprite_frames == null:
		return
	# frame courante (l'AnimatedSprite2D du cerveau avance tout seul)
	var tex: Texture2D = a.sprite_frames.get_frame_texture(a.animation, a.frame)
	if tex != null and _mat_carte.albedo_texture != tex:
		_mat_carte.albedo_texture = tex
	# mort : rotation + montée + fondu (mêmes effets que le rig blocs)
	if _j.mort:
		var t: float = clampf(float(_j.mort_t) / 0.7, 0.0, 1.0)
		_quad_carte.rotation.z += delta * 6.0
		_pivot_carte.position.y += delta * 1.5 * t
		_mat_carte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_carte.albedo_color.a = 1.0 - t
		for ai in _afterimages:
			ai.visible = false
		return
	_mat_carte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_carte.albedo_color.a = 1.0
	_quad_carte.rotation.z = 0.0
	# transform 2D déjà combiné (ancre pieds + tilt + squash) du cerveau
	var t2: Transform2D = a.transform
	var sc: Vector2 = t2.get_scale()
	var origin: Vector2 = t2.origin
	_pivot_carte.position = Vector3(origin.x / PXU, -origin.y / PXU, Z_CARTE)
	_pivot_carte.rotation.z = -t2.get_rotation()
	var fx := -1.0 if a.flip_h else 1.0
	_quad_carte.scale = Vector3(fx * sc.x / PXU, sc.y / PXU, 1.0)
	# centre de la cellule 96 px : baseline pieds à y=90 → +42 px au-dessus
	_quad_carte.position = Vector3(0.0, 42.0 * sc.y / PXU, 0.0)
	# halo au sol, sous la carte
	var cx: float = (float(_j.x) + float(Donnees.pw) * 0.5) / PXU
	var pieds_y: float = -(float(_j.y) + float(Donnees.ph)) / PXU
	_halo.position = Vector3(cx, pieds_y + 0.05, 0.2)

func _maj_echarpe() -> void:
	var scarf: Array = _j.scarf
	if scarf.size() < 2:
		_masquer_echarpe()
		return
	var n := scarf.size()
	for i in range(_segment_echarpe.size()):
		var seg := _segment_echarpe[i] as MeshInstance3D
		if i >= n - 1:
			seg.visible = false
			continue
		var a: Vector2 = scarf[i]
		var b: Vector2 = scarf[i + 1]
		var pa := Vector3(a.x / PXU, -a.y / PXU, 0.5)
		var pb := Vector3(b.x / PXU, -b.y / PXU, 0.5)
		var milieu: Vector3 = (pa + pb) * 0.5
		var dir: Vector3 = pb - pa
		var lg := dir.length()
		if lg < 0.001:
			seg.visible = false
			continue
		seg.visible = true
		seg.position = milieu
		seg.scale = Vector3(lg / 0.3, 1.0, 1.0)
		if abs(dir.x) > 0.001:
			seg.rotation.z = atan2(-dir.y, dir.x)
		else:
			seg.rotation.z = PI * 0.5
		# épaisseur décroissante (comme le 2D : 5.0 → 1.8 px)
		var ep := 5.0 - (float(i) / float(n)) * 3.2
		seg.scale.y = ep / 5.0
		seg.scale.z = ep / 5.0

func _masquer_echarpe() -> void:
	for seg in _segment_echarpe:
		(seg as MeshInstance3D).visible = false

const Z_CARTE := 0.6    # plan de la carte sprite (devant les sols)

func _maj_afterimages() -> void:
	var actif: bool = _j.etat == "dash"
	var base: Vector3 = _pivot_carte.position if _mode_carte else _racine.position
	var tex: Texture2D = _mat_carte.albedo_texture if _mode_carte else null
	for k in range(_afterimages.size()):
		var ai := _afterimages[k] as MeshInstance3D
		if not actif:
			ai.visible = false
			continue
		ai.visible = true
		var off := (7.0 + float(k + 1) * 9.0) / PXU
		ai.position = Vector3(base.x - float(_j.dash_dx) * off,
			base.y + 0.8 + float(_j.dash_dy) * off * 0.3,
			0.45 - float(k) * 0.02)
		var al := 0.30 - float(k) * 0.06
		var m := ai.material_override as StandardMaterial3D
		m.albedo_color = Color(0.81, 0.93, 1.0, al)
		if tex != null:
			m.albedo_texture = tex    # fantômes = frame courante du sprite

func _appliquer_alpha(a: float) -> void:
	var mats: Array = [_mat_corps, _mat_salo, _mat_cheveux, _mat_echarpe,
		_mat_yeux, _mat_chapeau, _mat_cape, _mat_peau, _mat_bottes,
		_mat_ceinture]
	for m in mats:
		if a >= 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		else:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = a