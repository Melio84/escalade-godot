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
var _jambe_g: Node3D
var _jambe_d: Node3D
var _bras_g: Node3D
var _bras_d: Node3D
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

	_racine = Node3D.new()
	_racine.name = "Racine"
	add_child(_racine)

	# --- jambes (ancrage hanche, pendule en rotation.x… vu de profil :
	# rotation.z latéral impossible → balancement en rotation.x qui
	# donne la profondeur de marche à la caméra de profil) ---
	var pw := float(Donnees.pw) / PXU        # 1.4
	var ph := float(Donnees.ph) / PXU        # 2.2
	_jambe_g = _creer_jambe(_mat_corps, -pw * 0.28)
	_jambe_d = _creer_jambe(_mat_corps, pw * 0.28)
	_racine.add_child(_jambe_g)
	_racine.add_child(_jambe_d)

	# --- corps : capsule lisse + salopette (bas) ---
	var corps := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = pw * 0.5
	cap.height = ph * 0.72
	corps.mesh = cap
	corps.position = Vector3(0.0, ph * 0.62, 0.0)
	corps.material_override = _mat_corps
	_racine.add_child(corps)
	var salo := MeshInstance3D.new()
	var sc := CapsuleMesh.new()
	sc.radius = pw * 0.52
	sc.height = ph * 0.5
	salo.mesh = sc
	salo.position = Vector3(0.0, ph * 0.42, 0.0)
	salo.material_override = _mat_salo
	_racine.add_child(salo)

	# --- bras (pendule opposé aux jambes) ---
	_bras_g = _creer_bras(_mat_corps, -pw * 0.55)
	_bras_d = _creer_bras(_mat_corps, pw * 0.55)
	_racine.add_child(_bras_g)
	_racine.add_child(_bras_d)

	# --- tête + cheveux + yeux ---
	_tete = Node3D.new()
	_tete.position = Vector3(0.0, ph * 0.98, 0.0)
	_racine.add_child(_tete)
	var crane := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = pw * 0.42
	sp.height = pw * 0.84
	sp.radial_segments = 14
	sp.rings = 10
	crane.mesh = sp
	crane.material_override = _mat_corps
	_tete.add_child(crane)
	var calotte := MeshInstance3D.new()
	var cal := SphereMesh.new()
	cal.radius = pw * 0.45
	cal.height = pw * 0.55
	cal.radial_segments = 14
	cal.rings = 6
	calotte.mesh = cal
	calotte.position = Vector3(0.0, pw * 0.18, 0.0)
	calotte.material_override = _mat_cheveux
	_tete.add_child(calotte)
	# mèche avant (côté regard)
	_mèche = MeshInstance3D.new()
	var meche := BoxMesh.new()
	meche.size = Vector3(0.14, 0.22, 0.14)
	_mèche.mesh = meche
	_mèche.position = Vector3(0.0, pw * 0.1, pw * 0.42)
	_mèche.material_override = _mat_cheveux
	_tete.add_child(_mèche)
	# yeux (clignement lent : identique au 2D, sin(tps*1.1+2.0))
	for ox in [-0.14, 0.14]:
		var oeil := MeshInstance3D.new()
		var oe := BoxMesh.new()
		oe.size = Vector3(0.1, 0.18, 0.06)
		oeil.mesh = oe
		oeil.position = Vector3(ox, 0.02, pw * 0.4)
		oeil.material_override = _mat_yeux
		_tete.add_child(oeil)
		_yeux.append({"node": oeil, "base_h": 1.0})

	# --- chapeau (skin « Tenue de l'Ancien » ; null = pas de chapeau) ---
	var v_chapeau: Variant = sk.get("chapeau", null)
	if v_chapeau != null and String(v_chapeau) != "":
		var bord := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = pw * 0.75
		bm.bottom_radius = pw * 0.75
		bm.height = 0.06
		bm.radial_segments = 16
		bord.mesh = bm
		bord.position = Vector3(0.0, pw * 0.42, 0.0)
		bord.material_override = _mat_chapeau
		_tete.add_child(bord)
		var couronne := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = pw * 0.42
		cm.bottom_radius = pw * 0.46
		cm.height = 0.34
		cm.radial_segments = 16
		couronne.mesh = cm
		couronne.position = Vector3(0.0, pw * 0.6, 0.0)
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

func _creer_jambe(col: StandardMaterial3D, ox: float) -> Node3D:
	# nœud pivot à la hanche ; la boîte descend en -y local
	var pivot := Node3D.new()
	pivot.position = Vector3(ox, 0.5, 0.0)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.55, 0.22)
	m.mesh = bm
	m.position = Vector3(0.0, -0.27, 0.0)
	m.material_override = col
	pivot.add_child(m)
	return pivot

func _creer_bras(col: StandardMaterial3D, ox: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(ox, 1.35, 0.0)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.5, 0.16)
	m.mesh = bm
	m.position = Vector3(0.0, -0.24, 0.0)
	m.material_override = col
	pivot.add_child(m)
	return pivot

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
			tilt = float(_j.face) * 0.08
	else:
		tilt = clampf(_j.vx * 0.00012, -0.1, 0.1)
	_racine.rotation.z = -tilt
	_racine.scale = Vector3(_j.squash_x, _j.squash_y, 1.0)

	# ---- regard : léger lacet vers la caméra + mèche côté face ----
	_tete.rotation.y = -float(_j.face) * 0.35
	if _mèche != null:
		_mèche.position.x = float(_j.face) * pw * 0.1

	# ---- jambes : pendule de course sin(tps*16) (comme le 2D) ----
	var amp_jambes := 0.0
	var amp_bras := 0.0
	if _j.au_sol and abs(_j.vx) > 30.0:
		amp_jambes = sin(_tps * 16.0) * 0.62
		amp_bras = -amp_jambes
	elif not _j.au_sol:
		# pose air : jambes repliées, bras levés
		amp_jambes = 0.3 if _j.vy < 0.0 else -0.25
		amp_bras = -0.5
	_jambe_g.rotation.x = amp_jambes
	_jambe_d.rotation.x = -amp_jambes
	_bras_g.rotation.x = amp_bras
	_bras_d.rotation.x = -amp_bras
	if _j.etat == "dash":
		# étirement directionnel du dash
		_racine.scale.x *= 1.25
		_racine.scale.y *= 0.85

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
		_mat_yeux, _mat_chapeau]
	for m in mats:
		if a >= 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		else:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = a