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
var _corde_fin: Node3D        # déroulé de corde à la hanche (motion secondaire)
var _torse: Node3D            # capsule corps (respiration thoracique idle)
var _capuchon: Node3D         # capuchon replié dans le dos (suit la cape)
var _dents_list: Array = []   # [{node, rot_z_base}] dents de l'ourlet (flutter)
var _pm_pas := -1.0           # phase mod π de la dernière poussière de foulée
var _t_gratte := 0.0          # cadence de la gratte au sol pendant le dash
var _dern_signe_vx := 0.0     # signe de vx (détection de renversement)
var _t_mote := 0.0            # cadence des motes de lumière (idle calme)
var _t_clin := 1.4            # minuteur du clignement (naturel)
var _t_prochain_clin := 2.8   # intervalle avant le prochain clignement
var _clin_double := false     # double clignement occasionnel
var _plisser := 1.0           # plissement des yeux lissé (vitesse/dash)
var _t_vitesse := 0.0         # cadence des lignes de vitesse (course/chute)
var _tete_y0 := 1.98          # hauteur de base de la tête (stabilisation regard)
var _jambes: Array = []      # [{hanche: Node3D, genou: Node3D}] cuisse+tibia
var _bras: Array = []        # [{epaule: Node3D, coude: Node3D}] haut+avant-bras
var _cape: Node3D            # cape (pivot haut dos, flottaison par vitesse)
var _mat_cape: StandardMaterial3D
var _mat_peau: StandardMaterial3D
var _mat_bottes: StandardMaterial3D
var _mat_ceinture: StandardMaterial3D
var _phase := 0.0            # phase du cycle de course (synchronisée distance)
var _t_land := 0.0           # timer absorption d'atterrissage
var _air_t := 0.0            # temps continu en l'air (s) — hystérésis visuelle
var _w_air := 0.0            # poids de la pose aérienne (0 sol → 1 air)
var _bump_y := 0.0           # micro-rebond organique sur les bosses
var _cape_imp := 0.0         # impulse de cape sur atterrissage franc
var _ang := {}               # angles courants lissés (cle → float)
var _tete: Node3D
var _yeux: Array = []         # [{node: Node3D, base_h: float}]
var _mèche: Node3D
var _mèches_list: Array = []  # [mesh, rot_z_base] mèches — motion secondaire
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
var _cape_yaw := 0.0          # lacet additionnel de la cape (lissé vers -0.5×face)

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
	# cuir usé plus sombre (référence idle : bottes presque noires) —
	# MÊME teinte du skin, ombrage dérivé seulement (palette inchangée)
	_mat_bottes.albedo_color = _mat_bottes.albedo_color.darkened(0.22)
	_mat_bottes.roughness = 0.9
	_mat_ceinture = _mat(_couleur_peau(sk, "ceinture", "#a8703a"), 0.8)

	_racine = Node3D.new()
	_racine.name = "Racine"
	add_child(_racine)

	# --- jambes (ancrage hanche, pendule en rotation.x… vu de profil :
	# rotation.z latéral impossible → balancement en rotation.x qui
	# donne la profondeur de marche à la caméra de profil) ---
	var pw := float(Donnees.pw) / PXU        # 1.4
	var ph := float(Donnees.ph) / PXU        # 2.2
	for ox in [-pw * 0.20, pw * 0.20]:
		var j := _creer_jambe(_mat_salo, _mat_bottes, ox)
		_jambes.append(j)
		_racine.add_child(j["hanche"])

	# --- corps : capsule lisse + salopette (bas) ---
	# REFONTE DA proportions : torse fin (largueur ~0.5 × hauteur) au lieu
	# de la capsule « guimauve » (rayon = largeur corps entier) qui avalait
	# les jambes ; tête ≈ 1/4 de la silhouette (référence idle test).
	var corps := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	# réélancement (référence idle : silhouette fine, épaules étroites)
	cap.radius = pw * 0.20
	cap.height = ph * 0.56
	corps.mesh = cap
	corps.position = Vector3(0.0, ph * 0.60, 0.0)
	corps.material_override = _mat_corps
	_racine.add_child(corps)
	var salo := MeshInstance3D.new()
	var sc := CapsuleMesh.new()
	sc.radius = pw * 0.21
	sc.height = ph * 0.26
	salo.mesh = sc
	salo.position = Vector3(0.0, ph * 0.44, 0.0)
	salo.material_override = _mat_salo
	_racine.add_child(salo)
	_torse = salo
	# ceinture cuir + bobine de corde sur la hanche (détail grimpeur,
	# référence idle test)
	var ceint := MeshInstance3D.new()
	var cbx := BoxMesh.new()
	cbx.size = Vector3(pw * 0.36, 0.06, pw * 0.34)
	ceint.mesh = cbx
	ceint.position = Vector3(0.0, 0.98, 0.0)
	ceint.material_override = _mat_ceinture
	_racine.add_child(ceint)
	# boucle de ceinture (référence idle : ceinture fermée, détail
	# grimpeur) — petit relief cuir sombre face avant
	var boucle := MeshInstance3D.new()
	var blb := BoxMesh.new()
	blb.size = Vector3(pw * 0.09, 0.075, 0.035)
	boucle.mesh = blb
	boucle.position = Vector3(0.0, 0.98, pw * 0.18)
	boucle.material_override = _mat_bottes
	_racine.add_child(boucle)
	# grosse bobine de corde qui pend à la hanche (référence idle : le
	# détail grimpeur le plus lisible) — disque face caméra + déroulé
	var corde := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.20
	cc.bottom_radius = 0.20
	cc.height = 0.09
	cc.radial_segments = 12
	corde.mesh = cc
	corde.position = Vector3(pw * 0.24, 0.84, pw * 0.18)
	corde.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	corde.material_override = _mat_ceinture
	_racine.add_child(corde)
	var corde2 := MeshInstance3D.new()
	var cc2 := CylinderMesh.new()
	cc2.top_radius = 0.10
	cc2.bottom_radius = 0.10
	cc2.height = 0.11
	cc2.radial_segments = 10
	corde2.mesh = cc2
	corde2.position = Vector3(pw * 0.24, 0.84, pw * 0.20)
	corde2.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	corde2.material_override = _mat_ceinture
	_racine.add_child(corde2)
	var deroule := MeshInstance3D.new()
	var drb := BoxMesh.new()
	drb.size = Vector3(0.045, 0.26, 0.045)
	deroule.mesh = drb
	deroule.position = Vector3(pw * 0.24, 0.56, pw * 0.18)
	deroule.rotation = Vector3(0.0, 0.0, 0.15)
	deroule.material_override = _mat_ceinture
	_racine.add_child(deroule)
	_corde_fin = deroule
	# Boucles de corde pendantes sous la bobine (référence idle : la
	# spire pend en anneaux) — enfants du déroulé : héritent de son
	# balancement (motion secondaire gratuite)
	for li in range(2):
		var bo_c := MeshInstance3D.new()
		var tor_b := TorusMesh.new()
		tor_b.inner_radius = 0.045 + 0.012 * float(li)
		tor_b.outer_radius = 0.075 + 0.012 * float(li)
		tor_b.rings = 8
		tor_b.ring_segments = 14
		bo_c.mesh = tor_b
		bo_c.position = Vector3(0.01 * float(li) - 0.005,
			-0.20 - 0.10 * float(li), 0.0)
		bo_c.rotation = Vector3(0.0, 0.0, 0.1 * float(li))
		bo_c.material_override = _mat_ceinture
		_corde_fin.add_child(bo_c)

	# --- bras (pendule opposé aux jambes) ---
	for ox in [-pw * 0.26, pw * 0.26]:
		var b := _creer_bras(_mat_corps, ox)
		_bras.append(b)
		_racine.add_child(b["epaule"])
	# cape : deux panneaux (haut + panache bas) sur pivot au haut du dos —
	# flottaison arrière pilotée par vitesse/air dans _maj_poses
	# cape LONGUE (sous les genoux, référence idle) : panneau haut +
	# panneau bas décalé vers l'arrière + panache de traîne + 5 dents
	# déchiquetées au bas — le flare (rotation.x) fait flotter l'ensemble
	_cape = Node3D.new()
	_cape.position = Vector3(0.0, 1.66, -pw * 0.24)
	var cape_m := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(pw * 0.55, 0.55, 0.045)
	cape_m.mesh = cb
	cape_m.position = Vector3(0.0, -0.30, -0.02)
	cape_m.material_override = _mat_cape
	_cape.add_child(cape_m)
	var cape_col := MeshInstance3D.new()
	var cb2 := BoxMesh.new()
	# cape ALLONGÉE (référence idle : le panache descend sous le mollet)
	cb2.size = Vector3(pw * 0.92, 0.66, 0.045)
	cape_col.mesh = cb2
	cape_col.position = Vector3(0.0, -0.80, -0.035)
	cape_col.material_override = _mat_cape
	_cape.add_child(cape_col)
	# panache de traîne : incliné arrière, ondule avec le flare
	var panache := MeshInstance3D.new()
	var pab := BoxMesh.new()
	pab.size = Vector3(pw * 0.62, 0.62, 0.04)
	panache.mesh = pab
	panache.position = Vector3(0.0, -0.88, -0.12)
	panache.rotation = Vector3(0.45, 0.0, 0.0)
	panache.material_override = _mat_cape
	_cape.add_child(panache)
	# 7 dents longues (référence idle : bandes déchiquetées descendant
	# vers la cheville, alternance court/long lisible)
	var dlentes := [0.16, 0.32, 0.20, 0.40, 0.22, 0.34, 0.18]
	for k in 7:
		var dent := MeshInstance3D.new()
		var db := BoxMesh.new()
		var dl := float(dlentes[k])
		db.size = Vector3(pw * 0.12, dl, 0.045)
		dent.mesh = db
		dent.position = Vector3(-pw * 0.42 + pw * 0.14 * float(k),
			-1.10 - dl * 0.5, -0.035)
		dent.rotation = Vector3(0.0, 0.0, -0.12 + 0.05 * float(k))
		dent.material_override = _mat_cape
		_cape.add_child(dent)
		_dents_list.append([dent, dent.rotation.z])
	_racine.add_child(_cape)
	# capuchon replié dans le dos (référence idle : capuche verte) —
	# sphère écrasée plutôt que boîte : volume plus organique
	var capuchon := MeshInstance3D.new()
	var cps := SphereMesh.new()
	cps.radius = pw * 0.17
	cps.height = pw * 0.13
	cps.radial_segments = 12
	cps.rings = 8
	capuchon.mesh = cps
	capuchon.position = Vector3(0.0, 1.62, -pw * 0.17)
	capuchon.material_override = _mat_cape
	_racine.add_child(capuchon)
	_capuchon = capuchon
	# boucles de capuchon (référence idle : tissu replié en boucles
	# pointues, pas une balle lisse) — deux pans coniques pendants
	for sx in [-1.0, 1.0]:
		var pli := MeshInstance3D.new()
		# cône = CylinderMesh à rayon supérieur nul (ConeMesh n'existe pas
		# dans Godot 4)
		var pcm := CylinderMesh.new()
		pcm.top_radius = 0.0
		pcm.bottom_radius = pw * 0.07
		pcm.height = 0.20
		pcm.radial_segments = 8
		pli.mesh = pcm
		pli.position = Vector3(sx * pw * 0.10, 1.50, -pw * 0.16)
		pli.rotation = Vector3(PI, 0.0, sx * 0.35)
		pli.material_override = _mat_cape
		_racine.add_child(pli)
	# empiècement d'épaules (référence idle : la cape pose sur les
	# épaules, l'écharpe par-dessus) — joug fin vert au-dessus du torse
	var yoke := MeshInstance3D.new()
	var ykb := BoxMesh.new()
	ykb.size = Vector3(pw * 0.62, 0.16, pw * 0.30)
	yoke.mesh = ykb
	yoke.position = Vector3(0.0, 1.64, -pw * 0.06)
	yoke.material_override = _mat_cape
	_racine.add_child(yoke)
	# pointe du capuchon replié (référence idle : le capuchon a une
	# pointe qui pend derrière) — cône incliné arrière/bas
	var pointe := MeshInstance3D.new()
	var ptc := CylinderMesh.new()
	ptc.top_radius = 0.0
	ptc.bottom_radius = pw * 0.06
	ptc.height = 0.16
	ptc.radial_segments = 8
	pointe.mesh = ptc
	pointe.position = Vector3(0.0, 1.70, -pw * 0.16)
	pointe.rotation = Vector3(-2.2, 0.0, 0.0)
	pointe.material_override = _mat_cape
	_racine.add_child(pointe)

	# --- tête + cheveux + yeux (réélancés : tête ≈ 1/6 de la hauteur,
	# référence idle élancée — compromis lisibilité ~90 px à l'écran) ---
	# cou peau entre le torse et le crâne (la tête ne flotte plus)
	var cou := MeshInstance3D.new()
	var cu := CylinderMesh.new()
	cu.top_radius = 0.075
	cu.bottom_radius = 0.085
	cu.height = 0.16
	cu.radial_segments = 8
	cou.mesh = cu
	cou.position = Vector3(0.0, 1.88, 0.0)
	cou.material_override = _mat_peau
	_racine.add_child(cou)
	_tete = Node3D.new()
	_tete.position = Vector3(0.0, 1.98, 0.0)
	_racine.add_child(_tete)
	var crane := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = pw * 0.13
	sp.height = pw * 0.26
	sp.radial_segments = 14
	sp.rings = 10
	crane.mesh = sp
	crane.material_override = _mat_peau   # tête = peau, pas le torse
	_tete.add_child(crane)
	# masse chevelue châtien (référence idle : volumineuse, désordonnée) —
	# calotte resserrée sur le crâne + mèches en bataille par-dessus
	var calotte := MeshInstance3D.new()
	var cal := SphereMesh.new()
	# calotte remontée au-dessus des yeux : sinon le bonnet inférieur du
	# crâne peau restait nu = « bande crème » au niveau du cou
	# volume « mèche en bataille » de la référence idle : masse capillaire
	# généreuse (~1.3× la largeur du crâne) — le bas reste au-dessus des yeux
	cal.radius = pw * 0.150
	cal.height = 0.22
	cal.radial_segments = 14
	cal.rings = 6
	calotte.mesh = cal
	calotte.position = Vector3(0.0, 0.15, -0.01)
	calotte.material_override = _mat_cheveux
	_tete.add_child(calotte)
	# mèche avant (côté regard) + oscillation ajoutée dans _maj_poses
	_mèche = MeshInstance3D.new()
	var meche := BoxMesh.new()
	meche.size = Vector3(0.09, 0.16, 0.09)
	_mèche.mesh = meche
	_mèche.position = Vector3(0.0, pw * 0.09, pw * 0.16)
	_mèche.material_override = _mat_cheveux
	_tete.add_child(_mèche)
	# mèches en bataille : 6 cubes penchés à angles variés sur la masse —
	# silhouette irrégulière, jamais de « casque » lisse
	var mèches_off := [
		Vector3(-0.13, 0.16, -0.06), Vector3(-0.05, 0.19, -0.12),
		Vector3(0.06, 0.18, -0.10), Vector3(0.13, 0.15, -0.02),
		Vector3(-0.10, 0.14, 0.06), Vector3(0.02, 0.20, 0.02)]
	for k in 6:
		var mt := MeshInstance3D.new()
		var mb := BoxMesh.new()
		mb.size = Vector3(0.105, 0.19 + 0.04 * float(k % 2), 0.105)
		mt.mesh = mb
		mt.position = mèches_off[k] + Vector3(0.0, 0.02, 0.0)
		mt.rotation = Vector3(0.35 * sin(float(k) * 1.7), 0.0,
			-0.7 + 0.3 * float(k))
		mt.material_override = _mat_cheveux
		_mèches_list.append([mt, mt.rotation.z])
		_tete.add_child(mt)
	# mèches latérales (barbes de côté) : cadrent le visage comme la
	# référence idle — sans elles le crâne peau nu lisait « bande crème »
	# horizontale sous la calotte
	for sx in [-1.0, 1.0]:
		var cot := MeshInstance3D.new()
		var cbt := BoxMesh.new()
		cbt.size = Vector3(0.06, 0.16, 0.10)
		cot.mesh = cbt
		# sur les CÔTÉS du crâne (pas devant) : sinon elles masquaient le
		# visage — yeux/nez doivent rester dégagés face caméra
		cot.position = Vector3(sx * pw * 0.115, -0.07, pw * 0.01)
		cot.rotation = Vector3(0.0, 0.0, sx * 0.15)
		cot.material_override = _mat_cheveux
		_tete.add_child(cot)
	# mop hérissé (référence idle : pointes au bas du crâne et dessus) :
	# 3 mèches supplémentaires arrière, animées avec la liste existante
	var mèches_arr := [
		Vector3(-0.08, 0.05, -0.16), Vector3(0.07, 0.07, -0.17),
		Vector3(0.0, 0.22, -0.10)]
	for k in 3:
		var ma := MeshInstance3D.new()
		var mab := BoxMesh.new()
		mab.size = Vector3(0.09, 0.16, 0.09)
		ma.mesh = mab
		ma.position = mèches_arr[k]
		ma.rotation = Vector3(-0.5 + 0.2 * float(k), 0.0,
			-0.5 + 0.5 * float(k))
		ma.material_override = _mat_cheveux
		_mèches_list.append([ma, ma.rotation.z])
		_tete.add_child(ma)
	# ahoge : la mèche qui pointe vers le haut au sommet du crâne
	# (référence idle : une mèche debout sur la masse) — cône fin
	# (top_radius 0), animé comme une mèche (motion secondaire)
	var ahoge := MeshInstance3D.new()
	var ahm := CylinderMesh.new()
	ahm.top_radius = 0.0
	ahm.bottom_radius = 0.028
	ahm.height = 0.17
	ahm.radial_segments = 6
	ahoge.mesh = ahm
	ahoge.position = Vector3(-0.02, 0.31, -0.06)
	ahoge.rotation = Vector3(-0.45, 0.0, 0.22)
	ahoge.material_override = _mat_cheveux
	_mèches_list.append([ahoge, ahoge.rotation.z])
	_tete.add_child(ahoge)
	var nuque := MeshInstance3D.new()
	var nqb := BoxMesh.new()
	nqb.size = Vector3(0.10, 0.14, 0.08)
	nuque.mesh = nqb
	nuque.position = Vector3(0.0, 0.0, -pw * 0.15)
	nuque.rotation = Vector3(0.0, 0.0, 0.4)
	nuque.material_override = _mat_cheveux
	_tete.add_child(nuque)
	# yeux (clignement lent : identique au 2D, sin(tps*1.1+2.0))
	for ox in [-0.06, 0.06]:
		var oeil := MeshInstance3D.new()
		var oe := BoxMesh.new()
		# yeux légèrement agrandis : à ~90 px de hauteur écran, un oeil
		# 0.05 u tombait sous le pixel — le regard doit rester lisible
		oe.size = Vector3(0.055, 0.10, 0.045)
		oeil.mesh = oe
		oeil.position = Vector3(ox, -0.01, pw * 0.15)
		oeil.material_override = _mat_yeux
		_tete.add_child(oeil)
		_yeux.append({"node": oeil, "base_h": 1.0})
	# nez : petit relief peau vers l'avant → silhouette de profil lisible
	var nez := MeshInstance3D.new()
	var nzb := BoxMesh.new()
	nzb.size = Vector3(0.04, 0.06, 0.05)
	nez.mesh = nzb
	nez.position = Vector3(0.0, -pw * 0.045, pw * 0.16)
	nez.material_override = _mat_peau
	_tete.add_child(nez)
	# noeud d'écharpe au cou (référence idle : foulard orange noué)
	var noeud := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(pw * 0.30, 0.09, pw * 0.26)
	noeud.mesh = nb
	noeud.position = Vector3(0.0, -0.15, 0.0)
	noeud.rotation = Vector3(0.0, 0.0, 0.12)
	noeud.material_override = _mat_echarpe
	_tete.add_child(noeud)
	# col du foulard (référence idle : bande orange épaisse enroulée au
	# cou, sous le menton) — sphère écrasée autour du cou
	var col_ech := MeshInstance3D.new()
	var ceb := SphereMesh.new()
	ceb.radius = pw * 0.16
	ceb.height = pw * 0.15
	col_ech.mesh = ceb
	col_ech.position = Vector3(0.0, -0.13, 0.0)
	# aplati en z : enroule le cou sans dépasser devant le menton/les
	# yeux (le visage doit rester dégagé)
	col_ech.scale = Vector3(1.0, 1.0, 0.75)
	col_ech.material_override = _mat_echarpe
	_tete.add_child(col_ech)
	# deux pans courts pendants du nœud (référence idle : foulard noué,
	# pas un simple collier)
	for sx in [-1.0, 1.0]:
		var bout := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.06, 0.22, 0.05)
		bout.mesh = bb
		bout.position = Vector3(sx * 0.10, -0.30, pw * 0.06)
		bout.rotation = Vector3(0.0, 0.0, sx * 0.25)
		bout.material_override = _mat_echarpe
		_tete.add_child(bout)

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

	# --- afterimages de dash : échos fantômes du rig (plus de quads
	# unis : le corps du fantôme se lit dans la traînée) ---
	_creer_fantomes()

	# --- écharpe : ruban 8 segments (repère MONDE, pas racine) ---
	for i in range(8):
		var seg := MeshInstance3D.new()
		var sb := BoxMesh.new()
		# ruban PLAT face caméra (référence idle : longue traîne de
		# ruban) — base 1.0 × 0.20, mise à l'échelle par segment
		sb.size = Vector3(1.0, 0.20, 0.05)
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
	cm.radius = 0.088
	cm.height = 0.56
	cm.radial_segments = 10
	cm.rings = 6
	cuisse.mesh = cm
	cuisse.position = Vector3(0.0, -0.22, 0.0)
	cuisse.material_override = salo
	hanche.add_child(cuisse)
	var genou := Node3D.new()
	genou.position = Vector3(0.0, -0.48, 0.0)
	hanche.add_child(genou)
	var tibia := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.075
	tm.height = 0.48
	tm.radial_segments = 10
	tm.rings = 6
	tibia.mesh = tm
	tibia.position = Vector3(0.0, -0.19, 0.0)
	tibia.material_override = salo
	genou.add_child(tibia)
	# cheville (pivot) : la botte compense hanche+genou → semelle à plat
	# dans les phases d'appui, pointe/talon légèrement tendus ailleurs
	# (foulée lisible de profil ; compensation partielle par clamp)
	var cheville := Node3D.new()
	cheville.position = Vector3(0.0, -0.40, 0.0)
	genou.add_child(cheville)
	var botte := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.20, 0.13, 0.30)
	botte.mesh = bm
	botte.position = Vector3(0.0, -0.05, 0.05)
	botte.material_override = bottes
	cheville.add_child(botte)
	# toe-cap sombre (référence idle : semelles/bouts usés foncés) —
	# teinte DÉRIVÉE du cuir du skin (×0.55, même teinte) → aucune couleur
	# de skin ajoutée, que de l'ombrage ; bas aligné sur la semelle (-0.115)
	var mat_toe := bottes.duplicate() as StandardMaterial3D
	mat_toe.albedo_color = mat_toe.albedo_color.darkened(0.30)
	mat_toe.roughness = 0.9
	var toe := MeshInstance3D.new()
	var tbm := BoxMesh.new()
	tbm.size = Vector3(0.21, 0.09, 0.10)
	toe.mesh = tbm
	toe.position = Vector3(0.0, -0.07, 0.14)
	toe.material_override = mat_toe
	cheville.add_child(toe)
	# semelle : barre sombre fine sur toute l'empreinte (référence idle :
	# bottes à semelle marquée) — ombrage DÉRIVÉ du cuir (×0.6)
	var mat_som := bottes.duplicate() as StandardMaterial3D
	mat_som.albedo_color = mat_som.albedo_color.darkened(0.40)
	mat_som.roughness = 0.95
	var som := MeshInstance3D.new()
	var smb := BoxMesh.new()
	smb.size = Vector3(0.215, 0.03, 0.31)
	som.mesh = smb
	som.position = Vector3(0.0, -0.10, 0.05)
	som.material_override = mat_som
	cheville.add_child(som)
	# lacets : deux barres fines traversant l'empeigne (référence idle :
	# bottes lacées) — ombrage dérivé, posées sur l'arête avant
	var mat_lac := bottes.duplicate() as StandardMaterial3D
	mat_lac.albedo_color = mat_lac.albedo_color.darkened(0.35)
	for lz in [0.08, 0.135]:
		var lac := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.17, 0.02, 0.04)
		lac.mesh = lb
		lac.position = Vector3(0.0, -0.025, lz)
		lac.rotation = Vector3(-0.2, 0.0, 0.0)
		lac.material_override = mat_lac
		cheville.add_child(lac)
	# revers : roulottis cuir au haut de la botte (référence idle : cuir
	# replié) — ombrage léger dérivé
	var mat_rev := bottes.duplicate() as StandardMaterial3D
	mat_rev.albedo_color = mat_rev.albedo_color.darkened(0.12)
	var rev := MeshInstance3D.new()
	var rvb := BoxMesh.new()
	rvb.size = Vector3(0.215, 0.04, 0.31)
	rev.mesh = rvb
	rev.position = Vector3(0.0, 0.012, 0.04)
	rev.material_override = mat_rev
	cheville.add_child(rev)
	return {"hanche": hanche, "genou": genou, "cheville": cheville}

func _creer_fantomes() -> void:
	# Corps fantôme simplifié des afterimages de dash : capsules/sphères
	# en unshaded additif, pose de dash figée (jambes et bras balayés
	# arrière) — 4 échos à alpha décroissant dans _maj_afterimages
	for k in range(4):
		var g := Node3D.new()
		var mat := _mat_add_unshade(null, Color(0.35, 0.75, 1.0, 0.0))
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var corps := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.20
		cm.height = 0.95
		corps.mesh = cm
		corps.position = Vector3(0.0, 1.25, 0.0)
		corps.material_override = mat
		corps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(corps)
		var tete := MeshInstance3D.new()
		var tm := SphereMesh.new()
		tm.radius = 0.17
		tm.height = 0.34
		tete.mesh = tm
		tete.position = Vector3(0.0, 1.95, 0.0)
		tete.material_override = mat
		tete.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(tete)
		for ox in [-0.16, 0.16]:
			var jambe := MeshInstance3D.new()
			var jm := CapsuleMesh.new()
			jm.radius = 0.08
			jm.height = 0.85
			jambe.mesh = jm
			jambe.position = Vector3(ox, 0.55, -0.10)
			jambe.rotation = Vector3(0.5, 0.0, 0.0)
			jambe.material_override = mat
			jambe.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(jambe)
		for ox in [-0.30, 0.30]:
			var bras := MeshInstance3D.new()
			var bm := CapsuleMesh.new()
			bm.radius = 0.055
			bm.height = 0.60
			bras.mesh = bm
			bras.position = Vector3(ox, 1.35, -0.15)
			bras.rotation = Vector3(0.9, 0.0, 0.0)
			bras.material_override = mat
			bras.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(bras)
		g.visible = false
		add_child(g)
		_afterimages.append({"node": g, "mat": mat})

func _creer_bras(col: StandardMaterial3D, ox: float) -> Dictionary:
	# épaule (pivot) → haut-bras → coude (pivot) → avant-bras + main
	var epaule := Node3D.new()
	epaule.position = Vector3(ox, 1.62, 0.0)
	# REFONTE DA rendu : capsules (membres souples, style plateforme
	# moderne), palette inchangée
	var haut := MeshInstance3D.new()
	var hm := CapsuleMesh.new()
	hm.radius = 0.062
	hm.height = 0.42
	hm.radial_segments = 8
	hm.rings = 5
	haut.mesh = hm
	haut.position = Vector3(0.0, -0.17, 0.0)
	haut.material_override = col
	epaule.add_child(haut)
	# ourlet de manche évasé (référence idle : manche ample finissant
	# au coude) — petit cône de manche au bas du haut-bras
	var manche := MeshInstance3D.new()
	var mn := CylinderMesh.new()
	mn.top_radius = 0.070
	mn.bottom_radius = 0.095
	mn.height = 0.10
	mn.radial_segments = 8
	manche.mesh = mn
	manche.position = Vector3(0.0, -0.34, 0.0)
	manche.material_override = col
	epaule.add_child(manche)
	var coude := Node3D.new()
	coude.position = Vector3(0.0, -0.36, 0.0)
	epaule.add_child(coude)
	var avant := MeshInstance3D.new()
	var am := CapsuleMesh.new()
	am.radius = 0.054
	am.height = 0.38
	am.radial_segments = 8
	am.rings = 5
	avant.mesh = am
	avant.position = Vector3(0.0, -0.15, 0.0)
	avant.material_override = _mat_peau   # avant-bras nus (référence idle)
	coude.add_child(avant)
	var main := MeshInstance3D.new()
	# main = sphère (mitaine) : silhouette arrondie plutôt que cube
	var mm := SphereMesh.new()
	mm.radius = 0.075
	mm.height = 0.15
	mm.radial_segments = 8
	mm.rings = 6
	main.mesh = mm
	main.position = Vector3(0.0, -0.32, 0.0)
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
	# rugosité plancher élevée : sans ça, la lumière chaude ponctuelle
	# (rim du joueur) crame les petites boîtes en spéculaire crème
	# (nœud d'écharpe, ceinture) — rendu « vernis » qui tuait la matière
	m.roughness = maxf(rough, 0.93)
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
		# Hystérésis visuelle : sur toit organique / colonnes de roche
		# bosselées, au_sol vacille image après image ; un « atterrissage »
		# complet (éventail + genoux qui amortissent) à chaque bosse rendait
		# la course saccadée et bizarre. Seules les vraies chutes (> 0.12 s
		# en l'air) frappent ; les micro-vols déclenchent un puff de foulée.
		if _air_t > 0.12:
			_pousser(cx0, py0, 12, 2.1, "atterrissage")
			_pousser(cx0, py0, 4, 1.6, "ondée")
			_t_land = 0.18   # absorption d'atterrissage (genoux qui amortissent)
			_cape_imp = 0.6  # la cape suit le corps à l'impact (follow-through)
		else:
			_pousser(cx0 - float(_j.face) * 0.25, py0, 3, 1.0, "foulée")
	elif not bool(_j.au_sol) and _etait_sol and float(_j.vy) < -40.0:
		# poussière de DÉCOLLAGE : la semelle repousse le toit en bondissant
		# (petit puff sous les pieds) — gated vy<0 (montée réelle) pour ne
		# pas cracher sur le vacillement du toit organique
		_pousser(cx0 - float(_j.face) * 0.15, py0, 3, 1.1, "foulée")
		_pm_pas = -1.0
	elif (bool(_j.au_sol) or _air_t < 0.12) and absf(_j.vx) > 60.0:
		# puff de foulée SYNCHRONÉ à la phase de la foulée : deux puffs
		# par cycle (poussée de chaque jambe arrière) au lieu d'une horloge
		# détachée — la poussière naît du pas, pas du chronomètre ; à
		# vitesse variable le rythme suit la foulée au lieu de dériver
		var pm := fmod(_phase, PI)
		if _pm_pas >= 0.0 and pm < _pm_pas:
			_pousser(cx0 - float(_j.face) * 0.25, py0, 2, 0.9, "foulée")
		_pm_pas = pm
	else:
		_pm_pas = -1.0
	if _j.etat == "dash" and _prev_etat != "dash":
		_pousser_dash(cx0, py0)
	# gratte au sol pendant le dash : micro-poussières traînées sous les
	# pieds (le dash frotte le toit) — cadence serrée, force modérée
	if _j.etat == "dash" and bool(_j.au_sol):
		_t_gratte += delta
		if _t_gratte >= 0.05:
			_t_gratte = 0.0
			_pousser(cx0 - float(_j.dash_dx) * 0.4, py0, 1, 1.2, "foulée")
	else:
		_t_gratte = 0.0
	# poussière de renversement : demi-tour à vitesse → les semelles
	# crissent le toit (puff franc) et la cape traîne le corps
	var sg := signf(float(_j.vx))
	if sg != 0.0 and _dern_signe_vx != 0.0 and sg != _dern_signe_vx \
			and bool(_j.au_sol) and absf(float(_j.vx)) > 140.0:
		_pousser(cx0, py0, 5, 1.6, "foulée")
		_cape_imp = maxf(_cape_imp, 0.35)
	_dern_signe_vx = sg
	# motes de lumière : poussière ambiante qui flotte au calme (idle /
	# marche lente) — le personnage vit dans la lumière, jamais en action
	if String(_j.etat) == "normal" and absf(float(_j.vx)) < 30.0:
		_t_mote += delta
		if _t_mote >= 0.5:
			_t_mote = 0.0
			if _pds.size() < 64:
				_pds.append({
					"x": cx0 + randf_range(-0.7, 0.7),
					"y": py0 + randf_range(0.2, 1.9),
					"vx": randf_range(-0.05, 0.05),
					"vy": randf_range(0.02, 0.10),
					"vie": 0.0, "duree": 1.8 + randf(),
					"sc": 0.04 + randf() * 0.03, "elong": 1.0,
					"rot": 0.0, "col": Color(1.0, 0.9, 0.75), "a0": 0.18,
				})
	# lignes de vitesse : à pleine course et en chute rapide, de fins
	# filaments bleutés marquent la vitesse sans attendre le dash
	var vx_abs := absf(float(_j.vx))
	_t_vitesse += delta
	if bool(_j.au_sol) and vx_abs > 200.0 and _t_vitesse >= 0.18:
		_t_vitesse = 0.0
		if _pds.size() < 64:
			var svx2 := -signf(float(_j.vx)) * randf_range(0.6, 1.0)
			_pds.append({
				"x": cx0 - float(_j.face) * 0.5,
				"y": py0 + randf_range(0.7, 1.7),
				"vx": svx2, "vy": 0.0, "vie": 0.0,
				"duree": 0.22 + randf() * 0.12,
				"sc": 0.03 + randf() * 0.02,
				"col": Color(0.85, 0.95, 1.0), "a0": 0.16,
				"elong": 3.0 + randf() * 2.0,
				"rot": atan2(0.0, svx2),
			})
	elif not bool(_j.au_sol) and float(_j.vy) > 180.0 \
			and _t_vitesse >= 0.12:
		# chute rapide : traînée ascendante (le vent file vers le haut)
		_t_vitesse = 0.0
		if _pds.size() < 64:
			_pds.append({
				"x": cx0 + randf_range(-0.3, 0.3),
				"y": py0 + 1.6 + randf(),
				"vx": 0.0, "vy": 0.8, "vie": 0.0,
				"duree": 0.2 + randf() * 0.1,
				"sc": 0.03 + randf() * 0.02,
				"col": Color(0.85, 0.95, 1.0), "a0": 0.16,
				"elong": 3.0 + randf() * 2.0,
				"rot": PI * 0.5,
			})
	# hystérésis aérienne (consommée par _maj_poses et l'étirement) : le
	# temps en l'air se réinitialise seulement au retour au sol ; _w_air
	# monte en 0.15 s → la pose aérienne ne s'installe pas sur un vacillement
	if bool(_j.au_sol):
		_air_t = 0.0
	else:
		_air_t += delta
	_w_air = clampf(_air_t / 0.15, 0.0, 1.0)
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
		for rec in _afterimages:
			(rec["node"] as Node3D).visible = false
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
	# charme organique : micro-rebond quand le sol vacille sous les pieds
	# (bosse traversée) — la POSE reste au sol (hystérésis _w_air), seul
	# le corps respire du terrain
	var tbump := 0.0
	if not bool(_j.au_sol) and _air_t < 0.12:
		tbump = -0.035
	_bump_y = lerpf(_bump_y, tbump, 1.0 - exp(-10.0 * delta))
	_racine.position.y += _bump_y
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
	elif bool(_j.au_sol):
		# appui lent : micro-débalance de poids (contrapposto vivant)
		roll = sin(_tps * 0.9) * 0.015
	_racine.rotation.z = roll
	_racine.scale = Vector3(_j.squash_x, _j.squash_y, 1.0)

	# ---- regard : léger lacet vers la caméra + mèche côté face ----
	# regard qui oscille + mèche qui vit (idle : le rig respire).
	# Dash : le regard se fixe vers l'avant (pas de flottement idle qui
	# ferait « hésiter » le personnage) et les cheveux filent en arrière.
	var osc_reg := 0.05
	var amp_mèche := 0.08
	var vit_mèche := 1.7
	var amp_liste := 0.05
	if String(_j.etat) == "dash":
		osc_reg = 0.008
		amp_mèche = 0.16
		vit_mèche = 7.0
		amp_liste = 0.10
	# cheveux qui portent au saut : en montée, la masse capillaire soulève
	# (motion secondaire synchronisée à la vélocité verticale — le cheveu
	# traîne la tête qui monte)
	var air_lift := 0.0
	if not bool(_j.au_sol) and float(_j.vy) > 0.0:
		air_lift = _w_air * 0.16
	# regard oisif : de temps en temps (fenêtre lissée 1.2 s toutes les
	# 7 s) le regard dérive — un personnage qui attend le joueur vivant
	var cyc := fmod(_tps, 7.0)
	var oisif := 0.0
	if cyc < 1.2 and bool(_j.au_sol) and absf(float(_j.vx)) <= 8.0:
		oisif = sin(cyc / 1.2 * PI) * 0.12
	_tete.rotation.y = -float(_j.face) * 0.35 + sin(_tps * 0.6) * osc_reg \
		+ oisif * float(_j.face)
	if _mèche != null:
		_mèche.position.x = float(_j.face) * pw * 0.1
		_mèche.rotation.z = sin(_tps * vit_mèche) * amp_mèche - air_lift
	# motion secondaire des mèches : la masse capillaire vit (sin
	# déphasé par mèche) — jamais un casque figé
	for i in _mèches_list.size():
		var rec: Array = _mèches_list[i]
		(rec[0] as Node3D).rotation.z = float(rec[1]) + \
			sin(_tps * 1.3 + float(i) * 1.1) * amp_liste - air_lift * 0.6

	# ---- poses : cible par état + lissage exponentiel (zéro à-coups) ----
	_maj_poses(delta)
	if _j.etat == "dash":
		# étirement directionnel du dash
		_racine.scale.x *= 1.25
		_racine.scale.y *= 0.85
	elif _air_t > 0.10:
		# étirement aérien subtil (hystérésis : pas de pulse sur les bosses —
		# vacillement de au_sol filtré par _air_t/_w_air)
		if float(_j.vy) < 0.0:
			_racine.scale.y *= 1.0 + 0.05 * _w_air
			_racine.scale.x *= 1.0 - 0.03 * _w_air
		else:
			_racine.scale.y *= 1.0 + 0.03 * _w_air

	# ---- yeux : clignement NATUREL — intervalles aléatoires (2–4.5 s),
	# fermeture/ouverture lisse en sin (plus de battement mécanique à
	# période fixe) + double clignement occasionnel (18 %) : le regard vit ----
	_t_clin += delta
	if _t_clin >= _t_prochain_clin:
		_t_clin = 0.0
		_t_prochain_clin = randf_range(2.0, 4.5)
		_clin_double = randf() < 0.18
	var eh := 1.0
	if _t_clin < 0.16:
		eh = 1.0 - 0.95 * sin(_t_clin / 0.16 * PI)
	elif _clin_double and _t_clin < 0.34:
		eh = 1.0 - 0.95 * sin((_t_clin - 0.18) / 0.16 * PI)
	if String(_j.etat) == "dash":
		eh = 1.0   # regard verrouillé : pas de clignement en dash
	# plissement du regard : l'effort se lit aux yeux — demi-clos en
	# dash, mi-clos à pleine vitesse, lissé (aucun à-coup au changement)
	var plissement := 1.0
	if String(_j.etat) == "dash":
		plissement = 0.75
	elif absf(float(_j.vx)) > 160.0:
		plissement = 0.85
	_plisser = lerpf(_plisser, plissement, minf(1.0, delta * 8.0))
	for e in _yeux:
		(e["node"] as Node3D).scale.y = eh * _plisser

	# ---- écharpe : ruban monde depuis la traînée scarf[] ----
	_maj_echarpe()
	# flutter de l'ourlet : chaque dent de la cape vit (sin déphasé),
	# amplitude portée par la vitesse → l'ourlet claquette en course
	var dent_amp := 0.05 * \
		(0.35 + clampf(absf(float(_j.vx)) / 240.0, 0.0, 1.0))
	for i in _dents_list.size():
		var rec2: Array = _dents_list[i]
		(rec2[0] as Node3D).rotation.z = float(rec2[1]) + \
			sin(_tps * 4.5 + float(i) * 1.3) * dent_amp + _cape_imp * 0.06

	# halo de présence : pulsation d'impact à l'atterrissage franc —
	# l'onde de choc se lit sous les pieds puis retombe au calme
	var hs := 1.0 + _cape_imp * 0.22
	_halo.scale = Vector3(hs, 1.0, hs)
	# ---- afterimages de dash ----
	_maj_afterimages()

# ---- poussière d'impact (pouffs MultiMesh, alpha (1-t)²) ----

var _mm_poussiere: MultiMesh
var _pds: Array = []          # [{x, y, vx, vy, vie, duree, sc}]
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

func _pousser(x: float, y: float, n: int, force: float,
		mode: String = "generique") -> void:
	# poussière façon Rayman retravaillée : teinte roche chaude variée
	# par particule, trajectoires en éventail selon le mode, micro
	# fragments (plus petits) au lieu d'halos blancs uniformes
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
				# onde de sol à l'atterrissage : puffs allongés horizontaux
				# qui s'écartent dans les deux sens (choc lisible au sol)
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
	# étincelles directionnelles orientées selon le vecteur de dash
	for i in range(12):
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
	# bandes de vent : longs filaments bleutés qui trainent derrière Jacques
	var dirx := -float(_j.dash_dx)
	var diry := -float(_j.dash_dy)
	for bi in range(5):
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
			# a0 optionnel par particule (motes ambiantes plus discrètes)
			var a := (1.0 - t) * (1.0 - t) * float(d.get("a0", 0.55))
			# rotation écran (Z) : les streaks de dash s'orientent selon
			# leur vecteur ; les halos ronds sont insensibles à la rotation
			var bas := Basis(Vector3(0.0, 0.0, 1.0), float(d["rot"]))
			var tr := Transform3D(bas,
				Vector3(float(d["x"]), float(d["y"]), 0.3))
			_mm_poussiere.set_instance_transform(i,
				tr.scaled_local(Vector3(sc * float(d["elong"]), sc, 1.0)))
			var c: Color = d["col"]
			c.a = a
			_mm_poussiere.set_instance_color(i, c)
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
	else:
		if vx > 30.0:             # course : cycle sin/cos plein amplitude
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
		elif vx > 8.0:            # marche : même cycle, amplitude réduite
			var s := sin(_phase)
			tp = {"hg": s * 0.22, "hd": -s * 0.22,
				"kg": 0.10 + 0.22 * maxf(0.0, -cos(_phase)),
				"kd": 0.10 + 0.22 * maxf(0.0, cos(_phase)),
				"sg": -s * 0.18 - 0.06, "sd": s * 0.18 - 0.06,
				"eg": 0.45, "ed": 0.45, "cape": 0.60, "nod": 0.02}
		else:                     # idle : respiration + appui lent
			var b := sin(_tps * 1.9)
			tp = {"hg": 0.05 * b, "hd": -0.05 * b, "kg": 0.08, "kd": 0.08,
				"sg": 0.07 * sin(_tps * 1.9 + 1.0), "sd": -0.07 * sin(_tps * 1.9 + 1.0),
				"eg": 0.28, "ed": 0.28, "cape": 0.42 + 0.08 * sin(_tps * 2.3), "nod": 0.0}
		if not bool(_j.au_sol) and _w_air > 0.0:
			# Hystérésis visuelle : la pose aérienne (montée/chute) ne
			# s'installe qu'après ~0.15 s en l'air (_w_air). Sur toit
			# organique / colonnes de roche bosselées, le vacillement de
			# au_sol ne déclenchait plus la « pose chute » en pleine
			# course — blend progressif depuis la pose au sol.
			var ta := {}
			if float(_j.vy) < 0.0:   # montée : jambes repliées, bras en haut
				ta = {"hg": -0.85, "kg": 1.35, "hd": -0.50, "kd": 0.95,
					"sg": -2.20, "eg": 0.55, "sd": -1.90, "ed": 0.65,
					"cape": 1.25, "nod": 0.10}
			else:                     # chute : jambes écartées, bras ouverts
				ta = {"hg": 0.28, "kg": 0.55, "hd": -0.18, "kd": 0.75,
					"sg": -0.95, "eg": 0.75, "sd": -0.75, "ed": 0.80,
					"cape": 1.60 + sin(_tps * 6.0) * 0.15, "nod": -0.08}
			for k in ta.keys():
				tp[k] = lerpf(float(tp.get(k, ta[k])),
					float(ta[k]), _w_air)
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
	# poussée de fin de foulée : en course, la jambe arrière tend la
	# cheville (rotation.x + = orteil vers le bas) → la foulée pousse le
	# sol au lieu de traîner ; amplitude bornée (pas de pointes figées)
	if vx > 30.0:
		(jg["cheville"] as Node3D).rotation.x += \
			clampf(-hg_a, 0.0, 0.66) * 0.35
		(jd["cheville"] as Node3D).rotation.x += \
			clampf(-hd_a, 0.0, 0.66) * 0.35
	# motion secondaire : le déroulé de corde pend à la hanche se balance
	# avec la foulée (l'équipement du grimpeur vit) + tressaut à
	# l'atterrissage via _cape_imp (follow-through synchronisé)
	if _corde_fin != null:
		var sway := 0.15 + sin(_tps * 1.4) * 0.03
		if bool(_j.au_sol) and vx > 8.0:
			sway = 0.15 + sin(_phase + 0.7) * \
				0.22 * clampf(vx / 240.0, 0.0, 1.0)
		_corde_fin.rotation.z = sway + _cape_imp * 0.08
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
	# stabilisation du regard en course : la tête annule 40 % du bob
	# vertical du corps (un coureur n'a pas de caméra dans la tête)
	_tete.position.y = _tete_y0 - bob * 0.4
	# respiration thoracique : à l'arrêt la cage se gonfle/dégonfle
	# (respiration lisible même sans bob) ; reprise franche en course
	var resp := 1.0
	if bool(_j.au_sol) and vx <= 8.0:
		resp = 1.0 + sin(_tps * 1.9) * 0.02
	_torse.scale.x = lerpf(_torse.scale.x, resp, minf(1.0, delta * 6.0))
	_torse.scale.z = _torse.scale.x
	# capuchon : suit la moitié du flare de la cape + vit à l'arrêt
	_capuchon.rotation.x = float(_ang["cape"]) * 0.12 + \
		sin(_tps * 2.1) * 0.03
	# tête : contre-inclinaison douce du cycle + regard
	var ctr := 0.0
	if bool(_j.au_sol) and vx > 30.0:
		ctr = sin(_phase + PI) * 0.04
	_tete.rotation.x = float(_ang["nod"]) - ctr
	# cape : flottaison arrière (opposée au regard) + flare par vitesse —
	# axe X local = basculement vers l'arrière une fois la racine en lacet
	# + impulse d'atterrissage : la cape traîne le corps puis revient
	_cape_imp = maxf(0.0, _cape_imp - delta * 2.2)
	_cape.rotation.x = float(_ang["cape"]) + _cape_imp * 0.25
	# flottement latéral de la cape : lacet sin double fréquence (temps +
	# cycle de foulée) — l'ourlet vit sans être piloté par les bras
	_cape.rotation.z = sin(_tps * 3.3) * 0.03 + \
		sin(_phase) * 0.02 * clampf(vx / 240.0, 0.0, 1.0)
	# flottement secondaire : léger lacet de la cape (plus ample quand
	# le flare est grand) → la cape vit même à l'arrêt. Lacet additionnel
	# lissé vers -0.5×face : sous le lacet 3/4 de la racine, la largeur
	# de la cape était compressée à ~40 % à l'écran (panneau de bord) —
	# ce quart de tour vers la caméra la fait lire comme une cape.
	# lacet lissé plus lent (6/s) : inertie du tissu au demi-tour —
	# la cape traîne le corps au lieu de suivre raide
	_cape_yaw = lerp_angle(_cape_yaw, -0.5 * face, minf(1.0, delta * 6.0))
	_cape.rotation.y = _cape_yaw + sin(_tps * 2.7) * \
		(0.04 + float(_ang["cape"]) * 0.05)
	# Flottaison d'apex : en l'air, quand la vélocité verticale s'annule
	# (sommet du saut), la cape soulève un instant — la chute semble
	# suspendre (motion secondaire lisible)
	if not bool(_j.au_sol):
		_cape.rotation.x += _w_air * \
			clampf(1.0 - absf(float(_j.vy)) / 160.0, 0.0, 1.0) * 0.18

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
		for rec in _afterimages:
			(rec["node"] as Node3D).visible = false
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
	# Ruban 3D : la traînée scarf[] du cerveau (repère monde px) quand le
	# corps bouge ; traîne SYNTHÉTISÉE ondulante à l'arrêt (le scarf[]
	# du cerveau s'effondre sans déplacement — la référence idle fait
	# flotter l'écharpe même à l'immobilité).
	var pts: Array = []
	var scarf: Array = _j.scarf
	var a_larret := bool(_j.au_sol) and absf(float(_j.vx)) < 8.0
	if not a_larret and scarf.size() >= 2:
		for i in scarf.size():
			var p: Vector2 = scarf[i]
			# ondulation procédurale par-dessus la traînée du cerveau :
			# le ruban flotte au lieu d'être une règle rectiligne
			var f := float(i) / float(scarf.size() - 1)
			var ond := sin(_tps * 4.0 + float(i) * 0.9) * 0.07 * f \
				* (1.0 + clampf(absf(float(_j.vx)) / 240.0, 0.0, 1.0) * 0.8)
			pts.append(Vector3(p.x / PXU + ond * 0.35,
				-p.y / PXU + ond, 0.5))
	else:
		var cx := (float(_j.x) + float(Donnees.pw) * 0.5) / PXU
		var py := -(float(_j.y) + float(Donnees.ph)) / PXU
		var ancr := Vector3(cx - float(_j.face) * 0.10, py + 1.86, 0.5)
		for i in range(9):
			var f := float(i) / 8.0
			# panaches LONGS (référence idle : les deux pans de foulard
			# filent loin derrière) — espacement allongé, retombée douce
			pts.append(Vector3(
				ancr.x - float(_j.face) * (0.08 + 0.95 * f)
					+ sin(_tps * 2.6 + float(i) * 0.7) * 0.05 * f,
				ancr.y - 0.14 * f - 0.12 * f * f
					+ sin(_tps * 3.1 + float(i) * 0.9) * 0.05 * f,
				0.5))
	var n := pts.size()
	if n < 2:
		_masquer_echarpe()
		return
	for i in range(_segment_echarpe.size()):
		var seg := _segment_echarpe[i] as MeshInstance3D
		if i >= n - 1:
			seg.visible = false
			continue
		var pa: Vector3 = pts[i]
		var pb: Vector3 = pts[i + 1]
		var dir: Vector3 = pb - pa
		var lg := Vector2(dir.x, dir.y).length()
		if lg < 0.001:
			seg.visible = false
			continue
		seg.visible = true
		seg.position = (pa + pb) * 0.5
		seg.position.z = 0.5 + sin(_tps * 2.2 + float(i) * 0.8) * 0.02
		seg.rotation.z = atan2(dir.y, dir.x)
		# ruban effilé, légèrement plus large : la traîne de foulard est
		# une signature lisible de la référence idle
		var larg := lerpf(0.22, 0.07, float(i) / float(n - 1))
		seg.scale = Vector3(lg, larg / 0.20, 1.0)

func _masquer_echarpe() -> void:
	for seg in _segment_echarpe:
		(seg as MeshInstance3D).visible = false

const Z_CARTE := 0.6    # plan de la carte sprite (devant les sols)

func _maj_afterimages() -> void:
	# Échos de dash : fantômes du rig (corps simplifié additif) alignés
	# sur le vecteur de dash — le corps se lit dans la traînée au lieu
	# d'un quad uni sans texture ni pose
	var actif: bool = _j.etat == "dash"
	var base: Vector3 = _pivot_carte.position if _mode_carte else _racine.position
	for k in range(_afterimages.size()):
		var rec: Dictionary = _afterimages[k]
		var g := rec["node"] as Node3D
		if not actif:
			g.visible = false
			continue
		g.visible = true
		var off := (5.0 + float(k + 1) * 7.0) / PXU
		g.position = Vector3(base.x - float(_j.dash_dx) * off,
			base.y, 0.45 - float(k) * 0.02)
		g.rotation.y = _yaw
		g.rotation.x = float(_j.dash_dx) * 0.14
		# étirement selon le dash : sous lacet 3/4, Z local ≈ X écran
		g.scale = Vector3(0.85, 1.0 + 0.5 * absf(float(_j.dash_dy)),
			1.0 + 0.7 * absf(float(_j.dash_dx)))
		# cyan saturé + alpha modéré : en ADD, une teinte pâle cumulée
		# saturait au blanc et noyait la silhouette des échos
		var al := 0.28 - float(k) * 0.055
		(rec["mat"] as StandardMaterial3D).albedo_color = \
			Color(0.35, 0.75, 1.0, al)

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