extends Node3D
# ============================================================
# Niveau3D — scène PARALLÈLE 2.5D : rendu 3D temps réel,
# gameplay / contrôles / physique strictement inchangés.
#
# Architecture (composition — règle absolue « aucun comportement
# ne change d'un pixel ») : un « cerveau » caché (instance de
# niveau.gd) fait tourner TOUTE la simulation (physique AABB à
# 120 Hz, caméra lissée + look-ahead, respawn, chrono, particules,
# sortie). Cette scène est un observateur pur : elle construit des
# meshes 3D depuis les MÊMES données (solides, piques, haricots,
# sortie) et miroite la caméra 2D à chaque frame. Zéro logique de
# jeu dupliquée.
#
# Mapping : 1 unité monde = 10 px de niveau (960×540 px → 96×54 u).
# Caméra ORTHOGONALE (size = 54) à Z = +10, vue de profil verrouillée.
# Les overlays CanvasLayer du cerveau (flash rouge, fondu, voile de
# transition) sont réutilisés tels quels par-dessus la vue 3D.
#
# Phase 1 (spike) : boîtes 3D pour les sols, placeholder capsule pour
# le joueur, ciel procédural + soleil. Les phases 2-4 remplaçent le
# placeholder (joueur_3d.gd), enrichissent matériaux/parallaxe/
# particules et branchent la bascule 2D/2.5D des paramètres.
# ============================================================

const NiveauScript := preload("res://scripts/niveau.gd")
const FondScript := preload("res://scripts/fond.gd")
const Tex3DScript := preload("res://scripts/textures_3d.gd")
# Rig Jacques 2.5D : planches de découpe peintes (joueur_3d.gd = rig
# voxel conservé intact en fallback, réversible par ce seul preload).
const Joueur3DScript := preload("res://scripts/joueur_cutout_3d.gd")

const PXU := 10.0        # pixels de niveau par unité monde
const Z_CAM := 10.0      # distance caméra (vue de profil, vers -Z)
const Z_JOUEUR := 0.6    # plan de jeu du joueur (devant les sols)

signal haricots_changes(pris: int, total: int)
signal chrono_change(temps: float)
signal niveau_fin(stats: Dictionary)
signal pause_demandee()
signal plan_eveille(plan: Node2D)

# ============================================================
# Interface transmise (identique à niveau.gd pour main.gd)
# ============================================================

var _cerveau: Node2D
var _demarrage_auto := true

var demarrage_auto: bool:
	get:
		return _demarrage_auto
	set(v):
		_demarrage_auto = v

# NB : `visible` est une propriété NATIVE de Node3D (Godot 4.7) —
# main.gd peut donc masquer/afficher le niveau exactement comme en 2D.

var donnees_niveau: Dictionary:
	get:
		return _cerveau.donnees_niveau if _cerveau != null else {}

var solides: Array:
	get:
		return _cerveau.solides if _cerveau != null else []

var joueur: Node2D:
	get:
		return _cerveau.joueur if _cerveau != null else null

var plans: Array:
	get:
		return _cerveau.plans if _cerveau != null else []

var haricots: Array:
	get:
		return _cerveau.haricots if _cerveau != null else []

var haricots_pris: int:
	get:
		return _cerveau.haricots_pris if _cerveau != null else 0

var etat: String:
	get:
		return _cerveau.etat if _cerveau != null else ""
	set(v):
		if _cerveau != null:
			_cerveau.etat = v

var voile: ColorRect:
	get:
		return _cerveau.voile if _cerveau != null else null

var cam: Camera2D:
	get:
		return _cerveau.cam if _cerveau != null else null

var cam_x: float:
	get:
		return _cerveau.cam_x if _cerveau != null else 0.0

var cam_y: float:
	get:
		return _cerveau.cam_y if _cerveau != null else 0.0

# ============================================================
# Nœuds 3D
# ============================================================

var _monde: Node3D            # conteneur reconstruit à chaque niveau
var _cam3d: Camera3D
var _joueur3d: Node           # joueur_3d.gd — rig Jacques bloqué-assemblé
var _haricots3d: Array = []   # [{node: Node3D, donnee: Dictionary, pris_t: float}]
var _piques3d: Array = []     # [{nodes: Array, coupe: String}]
var _noeuds3d: Array = []     # [{node: Node3D, donnee: Dictionary, halo: MeshInstance3D}] nœuds de vigne (IX)
var _parallaxe: Array = []    # [{node, facteur, ecran?, demi?, dy?, verrou?}]
var _vivant: Array = []       # [{node, base_y, ph, sp, amp}] créatures ombreuses
var _mm_spores: MultiMesh = null   # spores/lucioles ambiantes (MultiMesh)
var _spore_params: Array = []  # [{x, y, z, ph, sp, tw, sc, col}]
var _lum_rim: OmniLight3D = null   # rim chaud suivant le joueur
var _fond_hd := false         # true → fond peint HD (ciel Qwen) actif
var _tex_ciel_hd: Texture2D = null
var _mm_parts: MultiMesh      # particules du cerveau (miroir MultiMesh)
var _mm_motes: MultiMesh      # motes dorées de la porte
# LOT E — feedback de mort 2.5D : la mort du cerveau (flash rouge 2D,
# particules _draw) est masquée ou hors-champ lors d'une chute (caméra
# clampée en bas du niveau) → « on ne meurt pas ». Rendant un burst
# dédié, purement observationnel (lecture seule de joueur.mort/mort_t).
var _mm_mort: MultiMesh = null     # burst d'explosion additif (billboards)
var _mort_parts: Array = []        # [{pos, vel, vie, duree, r, col}]
var _mort_active := false
var _mort_lum: OmniLight3D = null  # pulsation rouge au point de mort
var _mort_lum_t := 0.0
var _rect_vignette: TextureRect = null  # vignette rouge plein écran
var _vignette_t := 99.0
var _nuages: Array = []       # [{node: Node3D, v: float, dy: float}]
var _mur_n: Node3D = null     # mur de falaise 3D (parallaxe 0,90, thème falaise)
var _forme_crete: float = 0.5 # 0 = dunes douces, 1 = sommets dentelés
# profil de crête lissé partagé (maillage roche + liseré peint)
var _prof_x0 := 0.0
var _prof_pas := 0.2
var _prof_h: Array = []        # y monde lissé par échantillon
var _prof_ok: Array = []       # échantillon sur un solide
var _mm_meteo: MultiMesh        # météo ambiante (neige/pluie/feuilles/poussière)
var _meteo_data: Array = []     # [{x, y, z, v, phase, sc}]
var _meteo_type := ""
var tps := 0.0

# Assombrissement vertical des reliefs peints (miroir spatial du
# SHADER_RELIEF canvas_item de fond.gd : lum 1.10 → 0.70 crête→base).
# La texture est passée en paramètre (material_override : la texture du
# Sprite3D ne suffit pas, comme albedo_texture dans _mat_unshade).
const SHADER_RELIEF_3D := "
shader_type spatial;
uniform sampler2D albedo_tex : source_color;
// LOT B — perspective atmosphérique : le relief lointain se mélange
// vers la couleur du ciel (selon sa distance) → les sommets du décor
// ne concurrencent plus les silhouettes de premier plan (piques,
// plateformes ; captures Dents III : décor et piques confondus).
uniform vec3 teinte_ciel = vec3(0.5);
uniform float melange_ciel = 0.0;
// REFONTE DA 2026-12-12 — fondu horizontal des bords du quad : les
// copies espacées d'une texture montraient une couture verticale dure
// (les « plaques » cubiques du Vent). Un fondu alpha de part et
// d'autre transforme la tuile répétée en masses de relief séparées.
uniform float fondu_bord = 0.0;
// REFONTE DA 2026-12-13 — fondu de l'arête HAUTE du quad : une ligne
// sombre d'1-2 px traversait l'écran à la limite supérieure des couches
// relief (captures Dents III, zoom). Le fondu alpha transforme le bord
// dur en fondu aérien ; le contenu peint commence ~19 % sous le bord
// supérieur, donc aucun detail n'est perdu.
uniform float fondu_haut = 0.0;
// REFONTE DA 2026-12-12 — flou aérien : les couches lointaines sont
// échantillonnées à un LOD supérieur → le FIN détail (stries de la
// falaise peinte du Vent) se résout en masse douce, comme la perspective
// atmosphérique réelle. Sans lui le détail minifié scintillait et
// lisait « artefact ».
uniform float detail_lod = 0.0;
void fragment() {
	// UV inset d'1 texel : le wrap d'échantillonnage en bord de quad
	// tirait la couleur de la LIGNE opposée → fil d'1 px sombre sur les
	// bords haut/gauche/droit des couches relief (vu sur vent, ascension
	// décembre 2026 ; lignes alpha=0 → le clamp suffit).
	vec2 uv = clamp(UV, vec2(0.001), vec2(0.999));
	vec4 c = textureLod(albedo_tex, uv, detail_lod);
	float lum = mix(0.70, 1.10, uv.y);
	vec3 rgb = c.rgb * lum;
	rgb = mix(rgb, teinte_ciel, melange_ciel);
	ALBEDO = rgb;
	ALPHA = c.a;
	if (fondu_bord > 0.0) {
		float fx = min(UV.x, 1.0 - UV.x) / fondu_bord;
		ALPHA *= clamp(fx, 0.0, 1.0);
	}
	if (fondu_haut > 0.0) {
		ALPHA *= clamp(UV.y / fondu_haut, 0.0, 1.0);
	}
}
"

# Vignette d'ambiance : assombrissement doux des coins, verrouillé
# écran devant le plan de jeu (z=+5, caméra à +10) — le « cadre
# cinéma » qui ancre la palette et sépare le premier plan du ciel
# (pratique des studios : vignettage + grading = signature DA).
const SHADER_VIGNETTE := "
shader_type spatial;
uniform float force = 0.30;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 1.35;
	float a = smoothstep(0.52, 1.05, r) * force;
	ALBEDO = vec3(0.015, 0.015, 0.045);
	ALPHA = a;
}
"

const CAP_PARTS := 400        # capacités MultiMesh (au-delà : troncature)
const CAP_MOTES := 96

func _ready() -> void:
	# ---- cerveau caché : toute la simulation 2D continue ----
	_cerveau = NiveauScript.new()
	_cerveau.name = "Cerveau2D"
	# visible=false masque le _draw et les enfants Node2D du cerveau
	# (Falaise, Joueur, plans) ; ses overlays CanvasLayer (flash, fondu,
	# voile) restent visibles par-dessus la vue 3D.
	_cerveau.visible = false
	# decor_2d=false : le Fond 2D (ciel + reliefs en CanvasLayers, qui
	# ignoreraient la visibilité du cerveau et recuvreraient la vue 3D)
	# n'est pas créé — la scène parallèle fournit ciel et parallaxe.
	_cerveau.decor_2d = false
	_cerveau.demarrage_auto = _demarrage_auto
	add_child(_cerveau)   # si demarrage_auto : le niveau I se charge ici
	_cerveau.haricots_changes.connect(
		func(p: int, t: int) -> void: haricots_changes.emit(p, t))
	_cerveau.chrono_change.connect(
		func(tm: float) -> void: chrono_change.emit(tm))
	_cerveau.niveau_fin.connect(
		func(s: Dictionary) -> void: niveau_fin.emit(s))
	_cerveau.pause_demandee.connect(
		func() -> void: pause_demandee.emit())
	_cerveau.plan_eveille.connect(
		func(pl: Node2D) -> void: plan_eveille.emit(pl))
	_creer_camera()
	if not _cerveau.donnees_niveau.is_empty():
		_construire_monde()

func charger_niveau(id: String) -> void:
	_cerveau.charger_niveau(id)
	_construire_monde()

func placer_joueur_debug(px: float, py: float) -> void:
	_cerveau.placer_joueur_debug(px, py)

# main.gd coupe la simulation au retour au menu (set_physics_process
# ne s'applique qu'au nœud appelant — on la transmet au cerveau).
func definir_simulation(actif: bool) -> void:
	if _cerveau != null:
		_cerveau.set_physics_process(actif)

# ============================================================
# Caméra orthographique — miroir EXACT de la caméra 2D
# ============================================================

func _creer_camera() -> void:
	_cam3d = Camera3D.new()
	_cam3d.name = "Caméra3D"
	_cam3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam3d.size = float(Donnees.vh) / PXU    # 54.0 → hauteur = 540 px
	_cam3d.near = 0.01
	_cam3d.far = 300.0
	_cam3d.current = true
	add_child(_cam3d)

func _pos3d(px: Vector2, z: float = 0.0) -> Vector3:
	# px (repère 2D : y vers le bas) → unités monde (y vers le haut)
	return Vector3(px.x / PXU, -px.y / PXU, z)

func _process(_delta: float) -> void:
	tps += _delta
	if _cerveau == null or _cerveau.cam == null:
		return
	# cam.position = centre de la vue en px (shake inclus, mis à jour
	# par la boucle physique 120 Hz du cerveau) → miroir exact.
	var c: Vector2 = _cerveau.cam.position
	_cam3d.position = Vector3(c.x / PXU, -c.y / PXU, Z_CAM)
	_maj_joueur(_delta)
	_maj_haricots(_delta)
	_maj_noeuds(_delta)
	_maj_piques()
	_maj_particules3d()
	_maj_mort(_delta)
	_maj_parallaxe()
	_maj_nuages(_delta)
	_maj_meteo(_delta)
	_maj_monde_vivant(_delta)

func _maj_parallaxe() -> void:
	var cx := _cam3d.position.x
	var cy := _cam3d.position.y
	for p in _parallaxe:
		var f: float = p["facteur"]
		var z: float = p["node"].position.z
		if bool(p.get("verrou", false)):
			# ciel peint HD : verrouillé écran (parallaxe nulle),
			# décalage vertical DA (framing « aube »)
			p["node"].position = Vector3(cx, cy + float(p.get("dy", 0.0)), z)
		elif bool(p.get("ecran", false)):
			# reliefs peints : verrouillés verticalement à l'écran
			# (dy), parallaxe horizontale seule — comme le Fond 2D.
			# FIX 2026-12-11 : l'ancien `-cx*f + demi` donnait un
			# décalage écran de cx×(1+f) (la couche glissait PLUS vite
			# que le monde, à l'inverse) — les reliefs quittaient
			# l'écran en cours de niveau (ciel nu à droite d'Éveil) et
			# le screen-shake de saut/dash était amplifié. Formule
			# correcte : monde = cx×(1−f) + demi → décalage écran
			# = cx×f, identique au Fond 2D (`b_img.x − origine.x×f`).
			p["node"].position = Vector3(cx * (1.0 - f) + float(p["demi"]),
				cy + float(p["dy"]), z)
		else:
			p["node"].position = Vector3(cx * f, cy * f + (1.0 - f) * -20.0, z)
	# mur de falaise : parallaxe 0,90 sur les DEUX axes (miroir de
	# falaise.gd « mur » : position du nœud = caméra × 0,1, enfants aux
	# coordonnées monde) — la paroi dérive lentement derrière les
	# plateformes, comme en 2D.
	if _mur_n != null:
		_mur_n.position = Vector3(cx * 0.1, cy * 0.1, 0.0)

# ============================================================
# Construction du monde 3D (à chaque charger_niveau)
# ============================================================

func _construire_monde() -> void:
	if _monde != null:
		_monde.free()
	_monde = Node3D.new()
	_monde.name = "Monde3D"
	_monde.visible = visible
	add_child(_monde)
	_haricots3d.clear()
	_piques3d.clear()
	_noeuds3d.clear()
	_parallaxe.clear()
	_vivant.clear()
	_spore_params.clear()
	_lum_rim = null
	_mm_spores = null
	_nuages.clear()
	_mur_n = null
	_mm_meteo = null
	_meteo_data.clear()
	_meteo_type = ""
	_mort_active = false
	_mort_parts.clear()
	_mort_lum = null
	_vignette_t = 99.0
	if _cerveau.donnees_niveau.is_empty():
		return
	var theme: Dictionary = _cerveau.theme
	# REFONTE DA : fond peint HD (ciel Qwen + reliefs peints LOT 2) —
	# résolu une fois ici, partagé par ambiance/parallaxe/collines
	_tex_ciel_hd = _charger_couche_da(String(theme.get("images", {}).get("ciel", "")))
	_fond_hd = _tex_ciel_hd != null
	_creer_ambiance(theme)
	_creer_parallaxe(theme)
	_creer_falaise_3d(theme)
	_creer_uperpositions(theme)
	if not _fond_hd:
		_creer_collines(theme)
	_creer_terrains(theme)
	_creer_piques()
	_creer_vegetation(theme)
	_creer_creatures(theme)
	_creer_spores_ambiantes()
	_creer_nuages(theme)
	_creer_rayons(theme)
	_creer_brume(theme)
	_creer_meteo(theme)
	_creer_vignette()
	_creer_haricots()
	_creer_noeuds()
	_creer_porte(theme)
	_creer_particules()
	_creer_feedback_mort()
	_creer_joueur()
	_creer_rim_joueur()

# ---- vignette d'ambiance (overlay écran) ----

func _creer_vignette() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(96.0, 54.0)
	var mi := MeshInstance3D.new()
	mi.name = "Vignette"
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADER_VIGNETTE
	m.set_shader_parameter("force", 0.30)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.z = 5.0
	_monde.add_child(mi)
	_parallaxe.append({"node": mi, "facteur": 0.0, "ecran": true,
		"demi": 0.0, "dy": 0.0, "verrou": true})

# ---- matériau standard cacheable ----

func _mat(couleur: Color, rough: float = 0.9, emis: float = 0.0,
		shaded: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = rough
	m.metallic = 0.0
	if not shaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = emis
	return m

func _mat_unshade(tex: Texture2D, couleur: Color, additif: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additif:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # gl_compat : alpha suffit
	m.albedo_texture = tex
	m.albedo_color = couleur
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	return m

# ---- ambiance : ciel procédural du thème + soleil ----

func _creer_ambiance(theme: Dictionary) -> void:
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var prof := Utl.hc(theme.get("prof", "#160a18"))
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	# REFONTE DA : avec le fond peint HD, la brume de profondeur lavait
	# les quads lointains (ciel/uniformisé) — coupée ; la perspective
	# atmosphérique est portée par les alphas des reliefs peints (comme
	# le Fond 2D). Sans fond HD, les thèmes gardent leur brume.
	env.fog_enabled = not _fond_hd
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Utl.hc(ciel[0])
	sky_mat.sky_horizon_color = Utl.hc(ciel[1])
	sky_mat.ground_horizon_color = Utl.hc(ciel[2])
	sky_mat.ground_bottom_color = Utl.assombrir(prof, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.95
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# LOT B — étalonnage : saturation/contraste légèrement relevés (le
	# filmic lavait les thèmes nocturnes vers le gris sale).
	env.adjustment_enabled = true
	# REFONTE DA 2026-12-12 — étalonnage piloté par le thème
	# (« saturation » / « contraste » de l'ambiance) : le ciel nuage
	# (quasi blanc) demandait un grading plus franc pour retrouver sa
	# gamme chromatique (capture IV « beaucoup trop clair »).
	env.adjustment_saturation = float(theme.get("saturation", 1.08))
	env.adjustment_contrast = float(theme.get("contraste", 1.05))
	# glow (halo des émissifs : pointes de piques, haricots, porte) —
	# gardé par reflet : les propriétés diffèrent selon les versions.
	if "glow_enabled" in env:
		env.glow_enabled = true
	if "glow_intensity" in env:
		env.glow_intensity = 0.5
	if "glow_strength" in env:
		env.glow_strength = 0.35
	if "glow_bloom" in env:
		env.glow_bloom = 0.15
	# brume de profondeur (mode profondeur) : le plan de jeu (≈10 u)
	# reste net, la parallaxe lointaine se noie dans la couleur du ciel.
	# FIX 2026-12-11 : le ré-activation inconditionnelle annulait la
	# décision DA (« brume coupée avec fond HD peint ») plus haut — le
	# ciel HD (à 68 u de la caméra, fog 22→85) était lavé à ~73 % vers
	# la couleur prof → ciel d'aube violet sombre. La brume ne vaut que
	# pour les thèmes procéduraux sans peinture.
	env.fog_enabled = not _fond_hd
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Utl.melanger(prof, Utl.hc(ciel[2]), 0.45)
	env.fog_depth_begin = 22.0
	env.fog_depth_end = 85.0
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.3
	var we := WorldEnvironment.new()
	we.name = "Ambiance"
	we.environment = env
	_monde.add_child(we)

	var soleil := DirectionalLight3D.new()
	soleil.name = "Soleil"
	# lumière rasante venant du haut-gauche-front (comme le soleil d'aube
	# des décors 2D) ; l'ombre donne l'ancrage au sol
	soleil.rotation_degrees = Vector3(-52.0, 38.0, -8.0)
	soleil.light_color = Utl.hc(theme.get("soleil", theme.get("lum", "#ffc08a")))
	soleil.light_energy = 1.15
	soleil.shadow_enabled = true
	_monde.add_child(soleil)

	var rim := DirectionalLight3D.new()
	rim.name = "RimFroid"
	# lumière froide secondaire haut-droite-derrière : accroche le flanc
	# droit des roches et détache les silhouettes du ciel ; sans ombres
	# (coût nul)
	rim.rotation_degrees = Vector3(-38.0, 142.0, 8.0)
	rim.light_color = Utl.melanger(Utl.hc(ciel[1]), Color("#9fc8ff"), 0.55)
	# LOT A — thèmes nocturnes (corps très sombre, Dents III) : rim renforcé
	# pour décoller les silhouettes du ciel foncé. Thèmes clairs : inchangé.
	rim.light_energy = 0.75 \
		if Utl.hc(theme.get("corps", "#2a1a33")).get_luminance() < 0.11 \
		else 0.4
	rim.shadow_enabled = false
	_monde.add_child(rim)
	# DÉCOR SKY PROCÉDURAL : halo d'astre + lueur d'horizon + étoiles
	# (themes sombres). Sans eux le ciel procédural n'était qu'un dégradé
	# plat lavé par la brume — aucun point focal, aucun « triple A ».
	if not _fond_hd:
		_creer_ciel_proc(theme)

# ---- ciel procédural : halo d'astre, lueur d'horizon, étoiles ----
# Trois éléments verrouillés écran (z ≤ -59, derrière TOUS les plans :
# quads Loin/Pres à -60/-30, collines -48/-25/-14) — coût nul, aucun
# impact sur le tri de profondeur du plan de jeu. Miroir DA du fond HD
# d'Aube : un astre avec son halo, un horizon qui respire, un ciel qui
# a des étoiles la nuit.

func _creer_ciel_proc(theme: Dictionary) -> void:
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var col_astre: Color = Utl.hc(theme.get("soleil",
		theme.get("lum", "#ffd9a0")))
	var tex_halo := Tex3DScript.halo(64, 0.95)
	# --- halo d'astre : palier supérieur droit, verrouillé écran ---
	var s := Sprite3D.new()
	s.name = "HaloAstre"
	s.texture = tex_halo
	s.pixel_size = 0.42  # ~25 u de diamètre : halo large et doux
	s.material_override = _mat_unshade(tex_halo,
		Color(col_astre.r, col_astre.g, col_astre.b, 0.40))
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position.z = -59.0
	_monde.add_child(s)
	_parallaxe.append({"node": s, "facteur": 0.0, "ecran": true,
		"demi": 15.0, "dy": 15.0, "verrou": false})
	# --- lueur d'horizon : halo étiré à la ligne des crêtes ---
	var s2 := Sprite3D.new()
	s2.name = "LueurHorizon"
	s2.texture = Tex3DScript.halo(64, 1.0)
	s2.pixel_size = 0.42
	s2.scale = Vector3(4.0, 0.7, 1.0)
	var col_lueur: Color = Utl.melanger(Utl.hc(ciel[2]), col_astre, 0.35)
	s2.material_override = _mat_unshade(s2.texture,
		Color(col_lueur.r, col_lueur.g, col_lueur.b, 0.22))
	s2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s2.position.z = -59.2
	_monde.add_child(s2)
	_parallaxe.append({"node": s2, "facteur": 0.0, "ecran": true,
		"demi": 0.0, "dy": -7.0, "verrou": false})
	# --- étoiles : thèmes « etoiles » ou ciel sombre ---
	var particules := String(theme.get("particules", ""))
	var c0: Color = Utl.hc(ciel[0])
	if particules != "etoiles" and c0.get_luminance() > 0.16:
		return
	var racine := Node3D.new()
	racine.name = "Etoiles"
	racine.position.z = -59.4
	_monde.add_child(racine)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mat := _mat_unshade(Tex3DScript.halo(32, 0.3),
		Color(0.91, 0.94, 1.0, 1.0))
	mat.vertex_color_use_as_albedo = true
	var nb := 90
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = nb
	var mi := MultiMeshInstance3D.new()
	mi.name = "EtoilesMM"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(mi)
	for i in nb:
		var g := float(i) * 7.31
		var x := -95.0 + Utl.hachoir(g) * 190.0
		var yy := 1.0 + Utl.hachoir(g + 1.1) * 34.0
		var sc := 0.16 + Utl.hachoir(g + 2.3) * 0.34
		var a := 0.20 + Utl.hachoir(g + 3.7) * 0.70
		mm.set_instance_transform(i,
			Transform3D(Basis(), Vector3(x, yy, 0.0))
			.scaled_local(Vector3(sc, sc, 1.0)))
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, a))
	# même parallaxe que la couche Loin (facteur 0,92) : les étoiles
	# restent collées au fond céleste
	_parallaxe.append({"node": racine, "facteur": 0.92, "ecran": false})

# ---- parallaxe : grands plans dégradés à Z négatif ----

func _creer_parallaxe(theme: Dictionary) -> void:
	# REFONTE DA : si le thème fournit un ciel peint HD, la parallaxe
	# devient la pile du Fond 2D « mode image » : ciel verrouillé écran +
	# reliefs peints LOT 2 (2400×540, verrouillés verticalement, parallaxe
	# horizontale 0.12 / 0.26 / 0.46). Projection orthographique : la
	# profondeur ne change pas la taille des quads.
	if _fond_hd:
		# REFONTE DA 2026-12-11 : parallaxe HD PILOTÉE PAR LE THÈME —
		# plus de chemin codé en dur « aube » (l'ancien bloc chargeait un
		# relief_loin.png figé et ignorait images.milieu/milieu2). Le
		# thème fournit images.ciel + jusqu'à trois silhouettes alpha
		# images.loin / milieu / milieu2 (reliefs détourés 1024²), posées
		# en quads pleine hauteur écran avec copies horizontales couvrant
		# toute la dérive de parallaxe du niveau. Projection ortho : la
		# profondeur ne change pas la taille des quads.
		# Sprite3D : UV=texture entière garantie (mêmes repères que le
		# Sprite2D du Fond 2D), pas de piège d'orientation QuadMesh.
		var img: Dictionary = theme.get("images", {})
		var W := float(_tex_ciel_hd.get_width())
		var H := float(_tex_ciel_hd.get_height())
		var k_ciel: float
		var dy_ciel := 0.0
		if String(img.get("cadrage", "couvert")) == "tableau":
			# Framing « aube » : zoom 1.55 avec la bande d'or à ~62 % de
			# l'écran (réplique exacte du cadrage du Fond 2D, validé par
			# les captures eveil/dents de décembre 2026).
			k_ciel = maxf(960.0 / W, 540.0 / H) * 1.55
			dy_ciel = 27.0 - (540.0 * 0.62 - H * k_ciel * 0.25) / 10.0
		else:
			# Ciel générique (Qwen thèmes II–IV) : cover exact centré
			# écran — 16:9 = aucun zoom, aucune bande manquante en bas.
			k_ciel = maxf(960.0 / W, 540.0 / H)
		# REFONTE DA 2026-12-12 — teinte du ciel peint par thème
		# (« ciel_teinte ») : le ciel nuage peint (RGB moyen ≈ 200,214,
		# 208, quasi blanc) lavait tout le niveau ; le multiplicateur
		# rétablit un ciel bleu matin sans retoucher l'asset peint.
		var teinte_ciel := Utl.hc(String(theme.get("ciel_teinte", "#ffffff")))
		var mat_ciel: Material = null
		if teinte_ciel != Color.WHITE:
			mat_ciel = _mat_unshade(_tex_ciel_hd, teinte_ciel)
		_ajoute_sprite_da("CielHD", _tex_ciel_hd, k_ciel / 10.0, -58.0,
			0.0, 0.0, true, dy_ciel, mat_ciel)
		# Couches de relief du thème, du plus lointain au plus proche
		# (parallaxe 0.12 / 0.26 / 0.46 comme le Fond 2D).
		# LOT B — teinte atmosphérique : chaque couche se mélange vers
		# le ciel (le plus lointain le plus fort) → séparation décor /
		# premier plan lisible (Dents III).
		var cx_min := 48.0
		var cx_max := maxf(float(_cerveau.largeur) / PXU - 48.0, 48.0)
		var ciel_arr: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
		# REFONTE DA 2026-12-12 — perspective atmosphérique : les couches
		# se mélangent vers le ton MOYEN du ciel (et non l'horizon chaud,
		# qui teintait les mesas lointaines en saumon crue face au zénith
		# violet — captures Éveil sans mur procédural).
		var teinte_atm := Utl.melanger(Utl.hc(ciel_arr[1]),
			Utl.hc(theme.get("prof", "#160a18")), 0.30)
		# REFONTE DA 2026-12-12 — teinte atmosphérique par thème
		# (« atm_teinte ») : les nuages peints doivent se fondre vers une
		# brume CLAIRE (soleil), pas vers le bleu moyen du ciel — sinon
		# les couches se laventaient en plaques bleues pâles (Ascension).
		var s_atm := String(theme.get("atm_teinte", ""))
		if not s_atm.is_empty():
			teinte_atm = Utl.hc(s_atm)
		# « atm_scale » : intensité de la perspective par thème (Vent :
		# silhouettes plus douces, sans détail qui scintille).
		var atm_scale := float(theme.get("atm_scale", 1.0))
		for c in [
				# [clé, parallaxe, z, hauteur quad / écran] — hauteurs
				# identiques au Fond 2D (_ajouter_relief vh×0.58/0.72/0.90)
				["loin", 0.12, -50.0, 0.58, 0.62, 2.0],
				["milieu", 0.26, -45.0, 0.72, 0.40, 1.0],
				["milieu2", 0.46, -40.0, 0.90, 0.26, 0.4]]:
			var tex_r := _charger_couche_da(
				String(img.get(String(c[0]), "")))
			if tex_r != null:
				_ajoute_couche_silhouette(String(c[0]), tex_r,
					float(c[1]), float(c[2]), float(c[3]), cx_min, cx_max,
					teinte_atm, minf(float(c[4]) * atm_scale, 0.85),
					float(c[5]))
		# La branche premier plan peinte du Fond 2D n'est PAS reprise en
		# 2.5D (jugée inesthétique en plein écran) ; le premier plan 2.5D
		# viendra d'éléments 3D discrets (feuillages), pas d'une image.
		return
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var loin := Utl.hc(theme.get("loin", "#161236"))
	var pres := Utl.hc(theme.get("pres", "#1f1a4a"))
	var lw := maxf(float(_cerveau.largeur) / PXU, 96.0) * 2.0 + 160.0
	var lh := 160.0
	# couche éloignée (ciel → loin)
	_couche_parallaxe("Loin", lw, lh, -60.0, 0.92,
		Tex3DScript.degrade_vertical(64, [Utl.hc(ciel[0]), Utl.hc(ciel[1]), Utl.hc(ciel[2]), loin]))
	# couche proche (loin → pres)
	_couche_parallaxe("Pres", lw, lh, -30.0, 0.82,
		Tex3DScript.degrade_vertical(64, [loin, Utl.melanger(loin, pres, 0.5), pres]))

func _couche_parallaxe(nom: String, lw: float, lh: float, z: float,
		facteur: float, tex: Texture2D, ecran: bool = false,
		demi: float = 0.0, dy: float = 0.0, verrou: bool = false) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nom
	mi.mesh = Tex3DScript.quad(lw, lh)
	mi.material_override = _mat_unshade(tex, Color(1, 1, 1, 1))
	mi.position = Vector3(0.0, -20.0, z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mi)
	_parallaxe.append({"node": mi, "facteur": facteur, "ecran": ecran,
		"demi": demi, "dy": dy, "verrou": verrou})

# Sprite3D d'arrière-plan DA : texture entière, unshaded, alpha ;
# verrou=true → suit la caméra exactement (ciel) ; sinon mode écran
# (x = -cx×facteur + demi, y = cy + dy) comme les reliefs du Fond 2D.
func _ajoute_sprite_da(nom: String, tex: Texture2D, ps: float, z: float,
		facteur: float, demi: float, verrou: bool, dy: float = 0.0,
		mat: Material = null) -> void:
	var s := Sprite3D.new()
	s.name = nom
	s.texture = tex
	s.pixel_size = ps
	# FIX 2026-12-11 (quater) : le paramètre z n'était JAMAIS appliqué au
	# nœud → ciel et reliefs restaient à z=0, mélangés au plan de jeu.
	# Tri de profondeur instable (égalités de z avec le terrain/les
	# nuages) → le relief peint disparaissait/revenait selon la position
	# caméra (« scintillement », crête qui saute au déplacement/saut).
	# z appliqué dès la création ; _maj_parallaxe le préserve ensuite.
	s.position.z = z
	# billboard désactivé (défaut Sprite3D) : plan fixe orienté vers la
	# caméra orthographique, comme les quads de parallaxe MeshInstance
	s.material_override = mat if mat != null else _mat_unshade(tex, Color(1, 1, 1, 1))
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(s)
	_parallaxe.append({"node": s, "facteur": facteur, "ecran": not verrou,
		"demi": demi, "dy": dy, "verrou": verrou})

# Couche « silhouette alpha » du thème (relief détouré 1024², fond
# transparent) : quad dont la hauteur fait h_frac de l'écran (54 u),
# BAS ancré 2 u sous le bas d'écran (le contenu des détourages est
# collé au bas de la toile), suivi vertical caméra (y = cy + dy, géré
# par _maj_parallaxe en mode écran). h_frac reprend les hauteurs du
# Fond 2D (_ajouter_relief : 0.58 / 0.72 / 0.90) — une silhouette
# étirée à 100 % de l'écran voyait ses sommets collés au bord haut
# (jugé « cassé » sur les captures eveil/ascension de décembre 2026).
# N copies espacées de la largeur texture couvrent l'écran pendant
# toute la dérive de parallaxe du niveau (cx de cx_min à cx_max),
# centrées sur le milieu de cette dérive.
# Shader d'atmosphère SHADER_RELIEF_3D : base assombrie (lum 0.70) →
# sommet éclairci (1.10), comme la brume du Fond 2D — sans lui les
# silhouettes peintes paraîtraient plates en 2.5D.
func _ajoute_couche_silhouette(nom: String, tex: Texture2D, f: float,
		z: float, h_frac: float, cx_min: float, cx_max: float,
		teinte: Color = Color.WHITE, melange: float = 0.0,
		lod: float = 0.0) -> void:
	var h_quad := 54.0 * h_frac
	var ps := h_quad / float(tex.get_height())
	var l_tex := float(tex.get_width()) * ps
	var derive := (cx_max - cx_min) * f
	var n := int(ceil((96.0 + derive) / l_tex)) + 1
	var demi0 := -(cx_max + cx_min) * 0.5 * f
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER_RELIEF_3D
	mat.set_shader_parameter("albedo_tex", tex)
	# LOT B — perspective atmosphérique par couche (loin → moins visible)
	mat.set_shader_parameter("teinte_ciel", teinte)
	mat.set_shader_parameter("melange_ciel", melange)
	mat.set_shader_parameter("fondu_bord", 0.07)
	mat.set_shader_parameter("fondu_haut", 0.06)
	mat.set_shader_parameter("detail_lod", lod)
	var dy := -29.0 + h_quad * 0.5   # bas de la texture 2 u sous l'écran
	for i in n:
		var demi := demi0 + (float(i) - float(n - 1) * 0.5) * l_tex
		_ajoute_sprite_da("Relief_%s_%d" % [nom, i], tex, ps, z,
			f, demi, false, dy, mat)

# ---- mur de falaise 3D (thèmes « falaise ») ----
# Miroir 2.5D du « mur » de falaise.gd _dessiner_mur : paroi rocheuse
# continue en parallaxe 0,90 DERRIÈRE les plateformes, crête facettée à
# 190 px au-dessus du sommet des grappes (comme _top_y 2D), liseré chaud
# sous la crête, crevasses sombres dans les vides. Sans elle, le bas du
# tableau lointain (opaque dès ~30 % de sa hauteur) restait exposé : une
# bande saumon crue couvrant ~65 % de l'écran en 2.5D alors qu'en 2D la
# paroi la recouvre. Dégradé par sommet (pas de texture) → zéro
# aliasing en minification.
func _creer_falaise_3d(theme: Dictionary) -> void:
	# REFONTE DA 2026-12-12 — le mur procédural est ABOLI dès qu'un fond
	# peint HD existe : sa crête facettée (marches rectangulaires tous les
	# 43 px) et sa tuile de strates (bandes verticales) recouvraient les
	# reliefs peints d'un « skyline » bloc et d'artefacts de rayures
	# (captures Éveil, « formes cubiques en arrière-plan »). Le fond peint
	# (CielHD + Reliefs_*) devient l'SEULE source du lointain ; la
	# perspective atmosphérique est portée par _creer_parallaxe (teinte
	# par couche vers le ciel) au lieu d'un mur qui occulte le décor.
	if not bool(theme.get("falaise", false)) or _fond_hd:
		return
	# grappes brutes (faille > 26 px = grappes séparées, falaise.gd)
	var rs: Array = []
	for m in _cerveau.massifs:
		rs.append(m["r"] as Rect2)
	if rs.is_empty():
		for s0 in _cerveau.solides:
			rs.append(s0["r"] as Rect2)
	if rs.is_empty():
		return
	rs.sort_custom(func(a, b): return a.position.x < b.position.x)
	var grappes: Array = []
	var cur = null
	for r in rs:
		if cur == null:
			cur = {"x0": float(r.position.x), "x1": float(r.end.x),
				"top": float(r.position.y)}
		elif float(r.position.x) <= float(cur["x1"]) + 26.0:
			cur["x1"] = maxf(float(cur["x1"]), float(r.end.x))
			cur["top"] = minf(float(cur["top"]), float(r.position.y))
		else:
			grappes.append(cur)
			cur = {"x0": float(r.position.x), "x1": float(r.end.x),
				"top": float(r.position.y)}
	if cur != null:
		grappes.append(cur)
	# couleurs exactes de _dessiner_mur (falaise.gd)
	var cciel: Array = theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])
	var cciel1 := Utl.hc(String(cciel[1]))
	var cciel2 := Utl.hc(String(cciel[2]))
	var corps := Utl.hc(String(theme.get("corps", "#2a1a33")))
	var prof := Utl.hc(String(theme.get("prof", "#160a18")))
	var mur_col := Utl.melanger(corps, cciel1, 0.24)
	var mur_haut := Utl.melanger(mur_col, cciel2, 0.30)
	var bord := Utl.hc(String(theme.get("bord", "#e8a05a")))
	var lum_mur := Utl.hc(String(theme.get("lum", "#ffc08a")))
	# repère monde : y = −px/10 (y croît vers le HAUT, comme _monde)
	var bas3 := -float(_cerveau.hauteur) / PXU - 32.0
	# référence verticale commune (dégradé continu d'une paroi à l'autre)
	var top_global := 1e9
	for g in grappes:
		top_global = minf(top_global, float(g["top"]))
	var y_ref := -top_global / PXU + 10.0
	var zc := -6.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in grappes:
		var x0 := float(g["x0"]) / PXU - 7.0
		var x1 := float(g["x1"]) / PXU + 7.0
		var x0_w := float(g["x0"]) / PXU
		var top_w := -float(g["top"]) / PXU
		# variation de ton à grande échelle par grappe (falaise.gd)
		var teinte := (Utl.hachoir(float(g["x0"]) * 0.77) - 0.5) * 0.24
		var pas := 4.3   # facettes 43 px comme la crête 2D
		var n := maxi(2, int((x1 - x0) / pas))
		for i in n:
			var xa := lerpf(x0, x1, float(i) / float(n))
			var xb := lerpf(x0, x1, float(i + 1.0) / float(n))
			var ya := _top_y_mur(xa, top_w, x0_w)
			var yb := _top_y_mur(xb, top_w, x0_w)
			# liseré chaud : fine ligne dorée sous la crête (comme le bord
			# 2D de falaise.gd), cuite dans les couleurs du sommet
			var la := _col_mur(ya, y_ref, bas3, mur_col, mur_haut, prof, teinte).lerp(mur_haut, 0.45)
			var lb := _col_mur(yb, y_ref, bas3, mur_col, mur_haut, prof, teinte).lerp(mur_haut, 0.45)
			var da := _col_mur(bas3, y_ref, bas3, mur_col, mur_haut, prof, teinte)
			var db := da
			# fine bande de crête (2 triangles) + corps dégradé (2 triangles)
			_tri_mur(st, zc, xa, ya, la, xb, yb, lb, xa, ya - 0.9, la)
			_tri_mur(st, zc, xb, yb, lb, xb, yb - 0.9, lb, xa, ya - 0.9, la)
			_tri_mur(st, zc, xa, ya - 0.9, la, xb, yb - 0.9, lb, xa, bas3, da)
			_tri_mur(st, zc, xb, yb - 0.9, lb, xb, bas3, db, xa, bas3, da)
	var mi := MeshInstance3D.new()
	mi.name = "Falaise3D"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mi)
	_mur_n = mi
	# ---- DA 2026-12 (miroir 2.5D du détail géologique de falaise.gd) :
	# tuile de strates PEINTES échantillonnée en espace monde, coulures
	# d'érosion, strates horizontales et pierres saillantes — la paroi 3D
	# était un aplat plat face à la 2D enrichie (noté RESTE au journal).
	_det_strates_tuile(grappes, zc, bas3, y_ref, theme)
	_det_mur(grappes, zc, prof, lum_mur)
	# crevasses : puits sombres DENTELÉS dans les vides entre grappes
	# (miroir falaise.gd v29/v32 : bords irréguliers évasés vers le bas,
	# alpha 0,30→0,82 vers le fond, liserés chauds rasants, halo brume)
	var stc := SurfaceTool.new()
	stc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zcr := zc - 0.2
	var ncrev := 0
	for i in range(grappes.size() - 1):
		var ga: Dictionary = grappes[i]
		var gb: Dictionary = grappes[i + 1]
		var cx0 := float(ga["x1"]) / PXU - 1.0
		var cx1 := float(gb["x0"]) / PXU + 1.0
		if cx1 <= cx0:
			continue
		var cy0 := minf(-float(ga["top"]) / PXU, -float(gb["top"]) / PXU) - 0.6
		var gr2 := float(ga["x0"]) * 1.37 + float(gb["x1"]) * 0.71
		var nb2 := 20
		var bg: Array = []
		var bd: Array = []
		for j in range(nb2 + 1):
			var f := float(j) / float(nb2)
			var yy := lerpf(cy0, bas3, f)
			var elarg := f
			var jl := (Utl.hachoir(gr2 + j * 7.7) - 0.5) * 2.6 * (0.35 + f * f * 1.8)
			var jr := (Utl.hachoir(gr2 + j * 5.3) - 0.5) * 2.6 * (0.35 + f * f * 1.8)
			bg.append(Vector2(cx0 - elarg + jl, yy))
			bd.append(Vector2(cx1 + elarg + jr, yy))
		for j in range(nb2):
			var f0 := float(j) / float(nb2)
			var f1 := float(j + 1.0) / float(nb2)
			var c0 := Color(prof.r, prof.g, prof.b,
				lerpf(0.30, 0.82, clampf(f0 * 1.6, 0.0, 1.0)))
			var c1 := Color(prof.r, prof.g, prof.b,
				lerpf(0.30, 0.82, clampf(f1 * 1.6, 0.0, 1.0)))
			_tri_c(stc, zcr, bg[j], bd[j], bd[j + 1], c0, c0, c1)
			_tri_c(stc, zcr, bg[j], bd[j + 1], bg[j + 1], c0, c1, c1)
			ncrev += 2
			# liserés chauds des bords de faille (lumière rasante 2D)
			_quad_seg(stc, zcr + 0.02, bg[j], bg[j + 1], 0.08,
				Color(bord.r, bord.g, bord.b, 0.20))
			_quad_seg(stc, zcr + 0.02, bd[j], bd[j + 1], 0.07,
				Color(bord.r, bord.g, bord.b, 0.12))
		# halo de brume lointaine (le fond « se recule ») : disque radial
		# lum α0,055 comme le disque_radial 2D, étiré 200 px de haut
		var halo := Sprite3D.new()
		halo.name = "BrumeCrevasse%d" % i
		halo.texture = Tex3DScript.halo(64, 0.9)
		halo.pixel_size = 0.1
		var mhh := StandardMaterial3D.new()
		mhh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mhh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mhh.albedo_texture = halo.texture
		mhh.albedo_color = Color(lum_mur.r, lum_mur.g, lum_mur.b, 1.0)
		mhh.cull_mode = BaseMaterial3D.CULL_DISABLED
		halo.material_override = mhh
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# centre 2D du rect (cx0−10, cy0+170, w+20, 200) → monde cy0−27
		halo.position = Vector3((cx0 + cx1) * 0.5, cy0 - 27.0, zcr + 0.1)
		halo.scale = Vector3((cx1 - cx0 + 2.0) / 6.4, 20.0 / 6.4, 1.0)
		_monde.add_child(halo)
	if ncrev > 0:
		var mic := MeshInstance3D.new()
		mic.name = "Crevasses3D"
		mic.mesh = stc.commit()
		var matc := StandardMaterial3D.new()
		matc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matc.vertex_color_use_as_albedo = true
		matc.cull_mode = BaseMaterial3D.CULL_DISABLED
		mic.material_override = matc
		mic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_monde.add_child(mic)

# crête facettée d'une grappe (miroir _top_y de falaise.gd, en monde) :
# sem = sommet + 190 px AU-DESSUS (monde : y croît vers le haut),
# sinusoïde ±20 px + facettes ±17 px tous 43 px.
func _top_y_mur(x: float, top_w: float, x0_w: float) -> float:
	var sem := top_w + 19.0
	return sem + sin(x * 0.11 + x0_w * 0.01) * 2.0 \
			+ (Utl.hachoir(floor(x / 4.3) * 3.7 + x0_w) - 0.5) * 3.4

# couleur de la paroi à la hauteur y (miroir de l'ombrage vertical de
# _dessiner_mur : silhouette mur_col → prof en alpha 0,06→0,52 (t²),
# puis variation de ton par grappe mélangée à 0,55).
func _col_mur(y: float, y_ref: float, bas: float, mur_col: Color,
		mur_haut: Color, prof: Color, teinte: float) -> Color:
	var t := clampf((y_ref - y) / (y_ref - bas), 0.0, 1.0)
	var sil := mur_col.lerp(prof, lerpf(0.06, 0.52, t * t))
	var col_var: Color
	if teinte > 0.0:
		col_var = mur_col.lerp(mur_haut, teinte)
	else:
		col_var = mur_col.lerp(prof, -teinte)
	return sil.lerp(col_var, 0.55)

func _tri_mur(st: SurfaceTool, z: float, xa: float, ya: float, ca: Color,
		xb: float, yb: float, cb: Color, xc: float, yc: float, cc: Color) -> void:
	st.set_color(ca)
	st.set_color(cb)
	st.set_color(cc)
	st.add_vertex(Vector3(xa, ya, z))
	st.add_vertex(Vector3(xb, yb, z))
	st.add_vertex(Vector3(xc, yc, z))

# ---- Helpers géométrie alpha du détail de paroi ----

func _tri_c(st: SurfaceTool, z: float, a: Vector2, b: Vector2, c: Vector2,
		ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca)
	st.add_vertex(Vector3(a.x, a.y, z))
	st.set_color(cb)
	st.add_vertex(Vector3(b.x, b.y, z))
	st.set_color(cc)
	st.add_vertex(Vector3(c.x, c.y, z))

# Bande le long d'un segment (largeur horizontale 2w) — coulures,
# liserés de faille, arêtes de pierres.
func _quad_seg(st: SurfaceTool, z: float, a: Vector2, b: Vector2,
		w: float, c: Color) -> void:
	for v in [Vector3(a.x - w, a.y, z), Vector3(a.x + w, a.y, z),
			Vector3(b.x + w, b.y, z), Vector3(a.x - w, a.y, z),
			Vector3(b.x + w, b.y, z), Vector3(b.x - w, b.y, z)]:
		st.set_color(c)
		st.add_vertex(v)

# miroir périodique (falaise.gd _miroir_mod) — tuiles sans couture
func _miroir_mod3(v: float, p: float) -> float:
	var m := fmod(v, 2.0 * p)
	if m < 0.0:
		m += 2.0 * p
	if m > p:
		m = 2.0 * p - m
	return m

# ---- Tuile de strates PEINTES sur la paroi 3D ----
# Miroir spatial de falaise.gd _dessiner_strates : bandes verticales de
# 28 px suivant la crête, échantillonnage de la tuile Qwen 2048 en
# espace MONDE (strates stables, ancrées au sol), miroir périodique,
# teinte sombre modu (0,62 0,58 0,66) α 0,34 atténuée par l'ombrage
# vertical (règle DA : la tuile n'apporte que du DÉTAIL, jamais de
# clarté). Segments verticaux découpés aux bornes miroir pour que les
# UV restent linéaires dans chaque quad.
func _det_strates_tuile(grappes: Array, zc: float, bas3: float,
		y_ref: float, theme: Dictionary) -> void:
	var chemin := String(theme.get("mur_strates", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	var tex := load(chemin) as Texture2D
	if tex == null:
		return
	var period := float(tex.get_width())
	var pas := 2.8
	var zt := zc + 0.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in grappes:
		var x0 := float(g["x0"]) / PXU - 7.0
		var x1 := float(g["x1"]) / PXU + 7.0
		var x0_w := float(g["x0"]) / PXU
		var top_w := -float(g["top"]) / PXU
		var x := x0
		while x < x1 - 0.01:
			var yt := _top_y_mur(x + pas * 0.5, top_w, x0_w) - 0.6
			if yt > bas3:
				var u0 := _miroir_mod3(x * PXU + 311.0, period) / period
				var u1 := _miroir_mod3((x + pas) * PXU + 311.0, period) / period
				# bornes miroir entre bas3 et yt (y = (97 − k·period)/10)
				var kmin := int(floor((97.0 - yt * 10.0) / period)) - 1
				var kmax := int(ceil((97.0 - bas3 * 10.0) / period)) + 1
				var ys_seg: Array = [bas3, yt]
				for k in range(kmin, kmax + 1):
					var yy := (97.0 - float(k) * period) / 10.0
					if yy > bas3 and yy < yt:
						ys_seg.append(yy)
				ys_seg.sort()
				for i2 in range(ys_seg.size() - 1):
					var ya2: float = ys_seg[i2]
					var yb2: float = ys_seg[i2 + 1]
					var va := _miroir_mod3(-ya2 * 10.0 + 97.0, period) / period
					var vb := _miroir_mod3(-yb2 * 10.0 + 97.0, period) / period
					var ta := clampf((y_ref - ya2) / (y_ref - bas3), 0.0, 1.0)
					var tb := clampf((y_ref - yb2) / (y_ref - bas3), 0.0, 1.0)
					var fa := 1.0 - 0.5 * lerpf(0.06, 0.52, ta * ta)
					var fb := 1.0 - 0.5 * lerpf(0.06, 0.52, tb * tb)
					var ca := Color(0.62 * fa, 0.58 * fa, 0.66 * fa, 0.34)
					var cb := Color(0.62 * fb, 0.58 * fb, 0.66 * fb, 0.34)
					# quad UV : haut (va) bas (vb), teinte par sommet
					st.set_color(ca)
					st.set_uv(Vector2(u0, va))
					st.add_vertex(Vector3(x, ya2, zt))
					st.set_color(ca)
					st.set_uv(Vector2(u1, va))
					st.add_vertex(Vector3(x + pas, ya2, zt))
					st.set_color(cb)
					st.set_uv(Vector2(u1, vb))
					st.add_vertex(Vector3(x + pas, yb2, zt))
					st.set_color(ca)
					st.set_uv(Vector2(u0, va))
					st.add_vertex(Vector3(x, ya2, zt))
					st.set_color(cb)
					st.set_uv(Vector2(u1, vb))
					st.add_vertex(Vector3(x + pas, yb2, zt))
					st.set_color(ca)
					st.set_uv(Vector2(u0, vb))
					st.add_vertex(Vector3(x, yb2, zt))
			x += pas
	var mi := MeshInstance3D.new()
	mi.name = "Strates3D"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mi)

# ---- Coulures d'érosion + strates horizontales + pierres saillantes ----
# Miroir 2.5D des trois détails « paroi PEINTE » de falaise.gd
# _dessiner_mur : stries verticales sombres (prof α0,14), 6 lignes de
# strates (α0,04) et pierres anguleuses (prof α0,18 + arête chaude
# lum α0,14) — tout dans UN mesh alpha unique.
func _det_mur(grappes: Array, zc: float, prof: Color,
		lum: Color) -> void:
	var zt := zc + 0.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in grappes:
		var x0 := float(g["x0"]) / PXU - 7.0
		var x1 := float(g["x1"]) / PXU + 7.0
		var x0_w := float(g["x0"]) / PXU
		var top_w := -float(g["top"]) / PXU
		# --- coulures d'érosion (stries verticales sombres) ---
		var cs := Color(prof.r, prof.g, prof.b, 0.14)
		var nb_s := maxi(3, int((x1 - x0) / 13.0))
		for j in range(nb_s):
			var sx := x0 + 3.0 + Utl.hachoir(float(g["x0"]) * 1.9 + j * 11.3) * (x1 - x0 - 6.0)
			var sy0 := _top_y_mur(sx, top_w, x0_w) - 0.8
			var lg := 6.0 + Utl.hachoir(j * 7.7 + float(g["x0"])) * 16.0
			var wig := (Utl.hachoir(j * 3.1) - 0.5) * 1.2
			var ws := 0.15 + Utl.hachoir(j * 5.9) * 0.2
			var p1 := Vector2(sx + wig * 0.4, sy0 - lg * 0.5)
			var p2 := Vector2(sx + wig, sy0 - lg)
			_quad_seg(st, zt, Vector2(sx, sy0), p1, ws, cs)
			_quad_seg(st, zt, p1, p2, ws, cs)
		# --- strates horizontales (6 lignes, α0,04, légère pente) ---
		var ch := Color(prof.r, prof.g, prof.b, 0.04)
		for j in range(6):
			var ys := -((float(g["top"]) + 30.0 + float(j) * 52.0 \
				+ Utl.hachoir(float(g["x0"]) + j) * 14.0) / PXU)
			_quad_seg(st, zt, Vector2(x0 + 0.6, ys),
				Vector2(x1 - 0.6, ys - 0.4), 0.1, ch)
		# --- pierres saillantes (silhouettes anguleuses) ---
		var cf := Color(prof.r, prof.g, prof.b, 0.18)
		var cl := Color(lum.r, lum.g, lum.b, 0.14)
		var nb_p := maxi(2, int((x1 - x0) / 22.0))
		for j in range(nb_p):
			var px := x0 + 4.0 + Utl.hachoir(float(g["x0"]) * 1.3 + j * 7.7) * (x1 - x0 - 9.0)
			var py := float(g["top"]) + 20.0 + Utl.hachoir(j * 5.1 + float(g["x0"])) * 200.0
			var pw := 30.0 + Utl.hachoir(j * 9.3) * 45.0
			var ph := 16.0 + Utl.hachoir(j * 4.9 + 2.0) * 22.0
			# points 2D (y vers le BAS) → monde (y vers le HAUT)
			var pts: Array = []
			for p in [Vector2(px, py),
					Vector2(px + pw * 0.35, py - ph * 0.7),
					Vector2(px + pw * 0.8, py - ph * 0.35),
					Vector2(px + pw, py + ph * 0.3),
					Vector2(px + pw * 0.5, py + ph * 0.55)]:
				pts.append(Vector2(p.x / PXU, -p.y / PXU))
			_tri_c(st, zt, pts[0], pts[1], pts[2], cf, cf, cf)
			_tri_c(st, zt, pts[0], pts[2], pts[3], cf, cf, cf)
			_tri_c(st, zt, pts[0], pts[3], pts[4], cf, cf, cf)
			# arête chaude rasante sur les deux segments du haut
			_quad_seg(st, zt + 0.01, pts[0], pts[1], 0.075, cl)
			_quad_seg(st, zt + 0.01, pts[1], pts[2], 0.075, cl)
	var mi := MeshInstance3D.new()
	mi.name = "DetailMur3D"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mi)

# ---- gradation + vignette 2.5D ----
# Voiles de cohérence cinématographique du Fond 2D (gradation layer 4,
# vignette layer 6 de fond.gd) — absents en 2.5D (decor_2d=false), d'où
# un rendu cru/lavé comparé à la référence 2D. Recréés en CanvasLayer
# au-dessus de la vue 3D (sous les overlays du cerveau, layer 8).
func _creer_uperpositions(theme: Dictionary) -> void:
	if theme.is_empty():
		return
	var col := FondScript.gradation_couleur(theme)
	if col.a > 0.0:
		var cl_g := CanvasLayer.new()
		cl_g.layer = 4
		_monde.add_child(cl_g)
		var rg := ColorRect.new()
		rg.color = col
		rg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rg.set_anchors_preset(Control.PRESET_FULL_RECT)
		cl_g.add_child(rg)
	var cl_v := CanvasLayer.new()
	cl_v.layer = 6
	_monde.add_child(cl_v)
	var rv := ColorRect.new()
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.set_anchors_preset(Control.PRESET_FULL_RECT)
	var matv := ShaderMaterial.new()
	matv.shader = Shader.new()
	matv.shader.code = FondScript.SHADER_VIGNETTE
	rv.material = matv
	cl_v.add_child(rv)

# chargement d'une couche DA (res://) — null si absente (repli propre)
func _charger_couche_da(chemin: String) -> Texture2D:
	if String(chemin) == "" or not ResourceLoader.exists(chemin):
		return null
	return load(chemin) as Texture2D

# ---- collines de parallaxe : silhouettes déterministes (sommides
# superposées, zéro aléa → identique à chaque partie) ----

func _creer_collines(theme: Dictionary) -> void:
	var style := String(theme.get("style", "roche"))
	# forme des crêtes selon le thème : dentelées (roche/château) ou
	# douces en dunes (neige/branche)
	match style:
		"roche", "chateau":
			_forme_crete = 0.8
		"neige", "branche":
			_forme_crete = 0.15
		_:
			_forme_crete = 0.5
	var amp_mul := 0.85 if style in ["neige", "branche"] else 1.1
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var loin := Utl.hc(theme.get("loin", "#161236"))
	var pres := Utl.hc(theme.get("pres", "#1f1a4a"))
	var lw := maxf(float(_cerveau.largeur) / PXU, 96.0) * 2.0 + 160.0
	_colline("CollineLoin", lw, -12.0, 6.0 * amp_mul, 1.7,
		Utl.melanger(loin, Utl.hc(ciel[2]), 0.4), 0.88, -48.0)
	_colline("CollinePres", lw, -24.0, 4.5 * amp_mul, 9.3,
		Utl.assombrir(pres, 0.38), 0.78, -25.0)
	# PLAN INTERMÉDIAIRE « proche arrière-plan » : une troisième crête
	# plus sombre et plus proche (z=-14, devant CollinePres) — la
	# profondeur se lit en trois strates (loin/moyen/proche) au lieu de
	# deux bandes plates, et le plan intermédiaire reste net sous la
	# brume de profondeur (à -25/-48 les crêtes se lavaient au même ton).
	_colline("CollineMid", lw, -19.0, 5.0 * amp_mul, 5.7,
		Utl.assombrir(pres, 0.55), 0.66, -14.0)

func _vn1d(x: float, g: int) -> float:
	# bruit de valeur 1D lissé smoothstep
	var xi := floori(x)
	var f := x - float(xi)
	var su := f * f * (3.0 - 2.0 * f)
	return lerp(_h2(xi, g), _h2(xi + 1, g), su)

func _bruit_1d(x: float, g: float) -> float:
	# fbm 1D : 3 octaves pondérées, somme ≈ 0..1
	var gi := int(g)
	return _vn1d(x, gi) * 0.58 + _vn1d(x * 2.13 + 31.7, gi + 1) * 0.28 \
		+ _vn1d(x * 4.37 + 71.3, gi + 2) * 0.14

func _h_colline(x: float, amp: float, s: float) -> float:
	# crête fbm multi-octaves + ridged piloté par _forme_crete :
	# sommets organiques reproductibles, sans motif sinusoïdal
	var n := _bruit_1d(x * 0.035 + s * 7.0, s)
	var r: float = 1.0 - abs(n * 2.0 - 1.0)
	var m := lerpf(n, r, _forme_crete)
	return amp * (0.35 + m * 1.6)

func _colline(nom: String, lw: float, base_y: float, amp: float,
		s: float, col: Color, facteur: float, z: float) -> void:
	# DA 2026-12-13 — crête LISSEE : la bande de triangles échantillonnée
	# à 0,5 u remplace les piliers MultiMesh de 2 u qui produisaient le
	# banding vertical (escaliers rectangulaires de crête + teinte aléatoire
	# par pilier + stop de dégradé trop clair). Le dégradé suit la crête
	# locale de chaque colonne et la modulation de ton est un fbm lissé.
	var pas := 0.5
	var n := int(lw / pas)
	var bot := base_y - 80.0
	var profs: Array = [0.0, 4.0, 13.0, 90.0]  # profondeurs sous la crête
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var xa: float = -lw * 0.5 + float(i) * pas
		var xb: float = xa + pas
		var ta := base_y + _h_colline(xa, amp, s)
		var tb := base_y + _h_colline(xb, amp, s)
		# modulation de ton lisse (fbm basse fréquence, ±5 %) : casse la
		# régularité de la paroi sans créer de colonnes
		var va := 1.0 + (_bruit_1d(xa * 0.09 + s * 5.0, 7) - 0.5) * 0.10
		var vb := 1.0 + (_bruit_1d(xb * 0.09 + s * 5.0, 7) - 0.5) * 0.10
		for k in 3:
			var ya0 := maxf(ta - profs[k], bot)
			var ya1 := maxf(ta - profs[k + 1], bot)
			var yb0 := maxf(tb - profs[k], bot)
			var yb1 := maxf(tb - profs[k + 1], bot)
			var ca := _col_colline(col, k, va)
			var cb := _col_colline(col, k, vb)
			var ca1 := _col_colline(col, k + 1, va)
			var cb1 := _col_colline(col, k + 1, vb)
			_st_v3d(st, z, xa, ya0, ca)
			_st_v3d(st, z, xb, yb0, cb)
			_st_v3d(st, z, xa, ya1, ca1)
			_st_v3d(st, z, xb, yb0, cb)
			_st_v3d(st, z, xb, yb1, cb1)
			_st_v3d(st, z, xa, ya1, ca1)
	var mi := MeshInstance3D.new()
	mi.name = nom
	mi.mesh = st.commit()
	var mat_g := _mat_unshade(null, Color.WHITE)
	mat_g.vertex_color_use_as_albedo = true
	mat_g.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat_g
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 0.0, z)
	_monde.add_child(mi)
	_parallaxe.append({"node": mi, "facteur": facteur})

func _st_v3d(st: SurfaceTool, z: float, x: float, y: float,
		c: Color) -> void:
	st.set_color(c)
	st.add_vertex(Vector3(x, y, z))

func _col_colline(col: Color, k: int, v: float) -> Color:
	# Stops crête → profondeur : arête éclairée → corps → ombre de la
	# montagne. Concentrés près de la crête : la lumière rasante ne
	# frappe que les ~13 premières unités, le reste plonge dans l'ombre.
	var stops: Array = [
		Utl.clairer(col, 0.14),
		Utl.melanger(col, Utl.clairer(col, 0.14), 0.45),
		col,
		Utl.assombrir(col, 0.34)]
	return stops[k] * Color(v, v, v, 1.0)

# ---- terrains : chaque solide Rect2 → boîte 3D + liseré supérieur ----

func _creer_terrains(theme: Dictionary) -> void:
	var racine := Node3D.new()
	racine.name = "Terrains"
	_monde.add_child(racine)
	var style := String(theme.get("style", "roche"))
	var col_corps := Utl.hc(theme.get("corps", "#2a1a33"))
	var col_bord := Utl.hc(theme.get("bord", "#e8a05a"))
	var rough := 0.95
	match style:
		"nuage":
			# LOT A2/A3 — corps nuageux : assez clair pour lire « nuage »,
			# bleuite pour se détacher du ciel blanc (0,38 + 22 % puis
			# 0,45 + 15 % une fois les poufs en place : le volume vient
			# d'eux, la dalle peut remonter vers le blanc).
			col_corps = Utl.melanger(Utl.clairer(col_corps, 0.45),
				Utl.hc("#8fb0e0"), 0.15)
			rough = 1.0
		"neige":
			col_corps = Utl.melanger(col_corps, Color("#d8f0ff"), 0.4)
			rough = 0.6
		"branche":
			rough = 0.85
	match style:
		"chateau":
			rough = 0.88
	# LOT D — nuage organique : dégradé cuit dans les couleurs de sommets
	# du maillage (arête blanc solaire → ventre pervenche ombrée). Les
	# couleurs d'instance MultiMesh n'étant pas rendues en gl_compat, le
	# volume du nuage passe par ce dégradé + l'émission douce du matériau.
	# REFONTE DA 2026-12-12 — volume des nuages : le dégradé anterior était
	# presque blanc en tête (dalle lavée sur ciel blanc) ; la tête reste
	# éclairée au soleil mais tempérée, le ventre passe au pervenche pour
	# que le cumulus se lise contre le ciel.
	var col_n_haut := Utl.melanger(Utl.clairer(col_corps, 0.36),
		Utl.hc("#e8f0ff"), 0.14)
	var col_n_bas := Utl.melanger(Utl.hc("#5f74b8"),
		Utl.assombrir(col_corps, 0.45), 0.42)
	# texture procédurale roche (albedo bruit + normales Sobel) — le
	# soleil rasant révèle enfin le relief ; UV à densité constante
	# (1 tuile / 4 u monde) via uv1_scale par matériau
	var textured := style != "nuage"
	var tex_roche: Dictionary = {}
	# MATIÈRE PEINTE (albedo monde + normales Sobel) : le bruit procédural
	# lisait « slab uni » ; la tuile peinte donne le grain géologique.
	# Période = taille de la tuile en px monde → densité constante et
	# cohérente avec les strates de _det_terrain. Repli : bruit procédural.
	# LOT A (audit 2.5D, 2026-12-12) — lisibilité : un corps très sombre
	# sur fond sombre (Dents III) devient une silhouette illisible. On le
	# remonte vers la lumière du thème AVANT la passe texture (sinon le
	# clairer du corps passait le seuil et le remonte ne se déclenchait
	# plus). La plateforme doit toujours se détacher du fond sans toucher
	# à la palette des thèmes clairs (Vent/Aube au-dessus du seuil).
	if col_corps.get_luminance() < 0.11:
		col_corps = Utl.melanger(col_corps,
			Utl.clairer(Utl.hc(theme.get("lum", "#ffd9a0")), 0.30), 0.30)
	var albedo_sol: Texture2D = null
	var normale_sol: Texture2D = null
	var per_u := 40.0
	var per_v := 40.0
	if textured:
		var chemin_sol := String(theme.get("sol_texture", ""))
		# LOT C — la tuile peinte est étendue aux styles Froids (ile, neige,
		# givre) : le repli bruit procédural + clairer 0,15 rendait les
		# dalles du Vent quasi noires (« barres horizontales », capture II).
		# La matière géologique + le relevé de luminance les font lire
		# « îles rocheuses » au lieu de dalles d'encre.
		if chemin_sol.is_empty() and style in ["roche", "ile", "neige", "givre"]:
			# LOT A3 — l'ancienne tuile de tests était une photo d'ardoise
			# EN ASSISES : ses rangées horizontales cuites lisaient « barres
			# horizontales » empilées sur toute la roche (Éveil, capture).
			# Roche naturelle organique ; la teinte du thème (corps)
			# recolore la matière. Par ambiance : paroi froide pour les
			# masses froides (montagne, orage), roche moussue pour le
			# reste (aube, grotte, chateau).
			var theme_id := String(_cerveau.donnees_niveau.get("theme", ""))
			if theme_id in ["montagne", "orage", "vent", "givre"]:
				chemin_sol = "res://assets/textures/roche_paroi_1024.png"
			else:
				chemin_sol = "res://assets/textures/roche_detail_1024.png"
		if not chemin_sol.is_empty() and ResourceLoader.exists(chemin_sol):
			albedo_sol = load(chemin_sol) as Texture2D
			var chemin_nrm := chemin_sol.get_basename() + "_nrm.png"
			if ResourceLoader.exists(chemin_nrm):
				normale_sol = load(chemin_nrm) as Texture2D
		if albedo_sol != null:
			per_u = float(albedo_sol.get_width())
			per_v = float(albedo_sol.get_height())
			# la tuile peinte est neutre-chaude : on relève le corps pour
			# que la teinte du thème lise « roche éclairée » et non « boue ».
			# LOT A : 0,30 → 0,50 — la tuile (lum moyenne ≈ 0,26) multipliée
			# par un corps sombre rendait les piliers quasi noirs en capture
			# pleine (Éveil) : le grain géologique existedait mais n'était pas
			# LISIBLE. 0,50 = roche éclairée, sans blanchir la tuile.
			col_corps = Utl.clairer(col_corps, 0.50)
			# REFONTE DA 2026-12-12 — teinte de roche par thème
			# (« roche_teinte ») : la tuile (lum ≈ 0,26) multipliée par un
			# corps sombre laissait le premier plan en dalles quasi noires
			# (Éveil). Un corps chaud clair donne la roche éclairée par le
			# soleil rasant au lieu d'un bloc noir plat.
			var s_rt := String(theme.get("roche_teinte", ""))
			if not s_rt.is_empty():
				col_corps = Utl.melanger(col_corps, Utl.hc(s_rt), 0.55)
		else:
			tex_roche = Tex3DScript.roche()
			col_corps = Utl.clairer(col_corps, 0.15)   # compense la teinte du bruit
	var mat_corps := _mat(col_corps, rough)
	var mat_bord := _mat(col_bord, 0.7)
	# LOT A — liseré d'arête volumétrique : dégradé cuit dans les couleurs
	# de sommets (dessus au soleil, dessous à l'ombre, posé dans
	# _creer_lisere) + légère émission. La fine ligne unie lisait « marque
	# de debug » ; le ruban lit désormais mousse/roche éclairée rasante.
	# LOT B — émission adoucie (0,18 → 0,08) : le liseré émissif saturé
	# brillait comme un néon posé sur les dalles.
	mat_bord.vertex_color_use_as_albedo = true
	mat_bord.emission_enabled = true
	mat_bord.emission = col_bord
	mat_bord.emission_energy_multiplier = 0.08
	var mat_glace := _mat(Color("#9fd8f0"), 0.15, 0.08)
	# DA 2026-12-13 — dégradé cuit des blocs de glace (maillage roche) :
	# tête presque blanche solaire, ventre bleu profond pour que le volume
	# se lise contre le ciel (miroir du traitement nuage col_n_haut/bas).
	var col_g_haut := Utl.melanger(Utl.clairer(col_corps, 0.30),
		Color("#eaf6ff"), 0.35)
	var col_g_bas := Utl.melanger(Utl.hc("#2a5a80"),
		Utl.assombrir(col_corps, 0.45), 0.5)
	# matériau partagé des roches organiques (couleurs par sommet = AO,
	# UV monde → densité constante, un seul matériau par niveau)
	var mat_org: StandardMaterial3D = null
	# DA 2026-12-13 — matériau de glace TEXTURÉ : la glace passait par une
	# BoxMesh unie sans texture ; un mur de glace de 26×22 u dessinait un
	# « rectangle pâle aux bords nets » occupant la moitié de l'écran
	# (capture givre). Le bloc reprend la tuile roche + normales du
	# terrain, teinté glace, brillant et faiblement émissif.
	var mat_glace_org: StandardMaterial3D = null
	if textured:
		mat_org = mat_corps.duplicate() as StandardMaterial3D
		if albedo_sol != null:
			mat_org.albedo_texture = albedo_sol
			if normale_sol != null:
				# normal mapping activé : les tangentes sont générées sur
				# le maillage (sinon gl_compat rend noir)
				mat_org.normal_enabled = true
				mat_org.normal_texture = normale_sol
				mat_org.normal_scale = 1.4
		else:
			mat_org.albedo_texture = tex_roche["albedo"]
		mat_org.vertex_color_use_as_albedo = true
		mat_org.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat_glace_org = mat_org.duplicate() as StandardMaterial3D
		mat_glace_org.roughness = 0.30
		mat_glace_org.emission_enabled = true
		mat_glace_org.emission = Color("#9fd8f0")
		mat_glace_org.emission_energy_multiplier = 0.05
	# LOT D — matériau dédié aux nuages : albedo blanc piloté par les
	# couleurs de sommets (dégradé blanc → pervenche), pas de texture, et
	# légère émission pour que le maillage ne grise pas sous la lumière
	# rasante du niveau.
	var mat_nuage := _mat(Color.WHITE, 1.0)
	mat_nuage.vertex_color_use_as_albedo = true
	mat_nuage.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_nuage.emission_enabled = true
	mat_nuage.emission = Utl.hc("#dfe8ff")
	# DA 2026-12-13 : 0,04 → 0,015 — les cumulus du niveau IV lisaient
	# « légèrement trop lumineux » (retour utilisateur) ; le volume se lit
	# désormais par le dégradé cuit, plus par l'auto-illumination.
	mat_nuage.emission_energy_multiplier = 0.015
	# LOT A — ventre des piliers profonds : 0,55 → 0,72 (cas tuile peinte).
	# Les piliers descendent hors écran → leur moitié basse dominait le
	# cadre et virait au noir (« dalles noires » Éveil). Le gradient
	# reste (profondeur lisible) mais le bas garde sa matière.
	# LOT D — 0,72 → 0,60 : à 28 % de luminosité le ventre des massifs
	# passait SOUS la couleur du ciel nocturne (captures Dents III :
	# traînées sombres sous les plateformes). 0,60 = 40 % : la profondeur
	# se lit sans que la masse pende dans le noir.
	var col_org_bas := Utl.assombrir(col_corps, 0.42 if albedo_sol == null else 0.66)
	# passe 1 : segments d'arête (non glace) + profil lissé partagé
	# entre le maillage roche et la ligne d'arête peinte
	var liserets: Array = []
	for s in _cerveau.solides:
		var r0: Rect2 = s["r"]
		if not bool(s.get("glace", false)):
			liserets.append({"x0": float(r0.position.x) / PXU,
				"x1": float(r0.end.x) / PXU,
				"y": float(r0.position.y) / PXU})
	_creer_profil(liserets)
	# LOT B — les colonnes fines d'un même massif sont REMPLACÉES par un
	# seul maillage fusionné : à ±1 u d'ondulation latérale, l'éventail
	# d'une colonne de 1,6 u se recoque lui-même (lanières noires aux
	# coutures — captures Éveil) ; un polygone large ondule sans se
	# recoquer, et les coutures inter-colonnes disparaissent.
	var cles_massifs := {}
	for m in _cerveau.massifs:
		for col in m["colonnes"]:
			var rc: Rect2 = col["r"]
			cles_massifs["%d_%d_%d_%d" % [int(rc.position.x * 8.0),
				int(rc.position.y * 8.0), int(rc.size.x * 8.0),
				int(rc.size.y * 8.0)]] = true
	for s in _cerveau.solides:
		var r: Rect2 = s["r"]
		var glace := bool(s.get("glace", false))
		var org := bool(s.get("org", false))
		# REFONTE DA 2026-12-12 — silhouette d'île flottante pour les
		# dalles minces (voir _maillage_roche, paramètre ilo).
		var ilo := r.size.x <= 280.0 and r.size.y <= 100.0
		if org and cles_massifs.has("%d_%d_%d_%d" % [int(r.position.x * 8.0),
				int(r.position.y * 8.0), int(r.size.x * 8.0),
				int(r.size.y * 8.0)]):
			continue   # couvert par le maillage fusionné du massif
		var profondeur := 2.0
		var z := 0.0
		if org:
			# profondeur/z CONTINUS en x monde : le cerveau découpe le
			# sol en fines colonnes ; une valeur par colonne créerait
			# des marches visibles entre colonnes voisines
			var xc := (r.position.x + r.size.x * 0.5) / PXU
			profondeur = 2.2 + 0.6 * sin(xc * 0.21)
			z = 0.10 * sin(xc * 0.35 + 1.7)
		var mi := MeshInstance3D.new()
		var organique := textured
		# LOT D — nuage organique : chaque dalle devient un maillage volume
		# (arête quasi plate = surface de marche AABB, flancs en bulbe,
		# ventre ondulé vers le haut) au lieu de la boîte blanche qui
		# lisait « rectangle plat » sur le ciel blanc. Le maillage est
		# construit en coordonnées monde (position ZERO), face avant
		# affleurante à z=0.
		if style == "nuage" and not glace:
			mi.mesh = _maillage_nuage(r, profondeur, col_n_haut, col_n_bas)
			mi.position = Vector3.ZERO
			mi.material_override = mat_nuage
		elif glace and mat_glace_org != null:
			# DA 2026-12-13 — bloc de glace texturé (voir mat_glace_org) :
			# silhouette roche organique + tuile monde + normales, au lieu
			# du BoxMesh uni « rectangle pâle ». Le liseré de marche (plus
			# bas) marque toujours la surface glissante.
			mi.mesh = _maillage_roche(r, profondeur, col_g_haut, col_g_bas,
				per_u, per_v, ilo)
			mi.position = Vector3(0.0, 0.0, z)
			mi.material_override = mat_glace_org
		elif organique:
			# silhouette rocheuse déterministe (bords jitters vers
			# l'intérieur uniquement → la surface praticable du Rect2
			# reste lisible) ; cap avant + jupe latérale, UV monde
			mi.mesh = _maillage_roche(r, profondeur, col_corps, col_org_bas,
				per_u, per_v, ilo)
			mi.position = Vector3(0.0, 0.0, z)
			mi.material_override = mat_org
		else:
			var box := BoxMesh.new()
			box.size = Vector3(r.size.x / PXU, r.size.y / PXU, profondeur)
			mi.mesh = box
			# face avant affleurante à z=0 : le joueur (z=Z_JOUEUR)
			# marche DEVANT la roche, jamais occulté
			mi.position = Vector3((r.position.x + r.size.x * 0.5) / PXU,
				-(r.position.y + r.size.y * 0.5) / PXU, z - profondeur * 0.5)
			mi.material_override = mat_corps
		# pas d'ombres portées : le soleil rasant projetait les marches
		# du jitter organique en fentes noires sur le cap avant
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(mi)
		if glace:
			# blocs de glace : marches nettes assumées (DA glace)
			var trim := MeshInstance3D.new()
			var tb := BoxMesh.new()
			# hauteur 0.36 : couvre le jitter vertical du champ (≤ 0.30)
			tb.size = Vector3(r.size.x / PXU + 0.04, 0.36, profondeur + 0.08)
			trim.mesh = tb
			trim.position = Vector3((r.position.x + r.size.x * 0.5) / PXU,
				-r.position.y / PXU - 0.15, z)
			trim.material_override = mat_glace
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			racine.add_child(trim)
	# LOT B — un maillage fusionné par massif (toit = profil lissé des
	# colonnes, flancs ondulés, ventre irrégulier) — voir cles_massifs.
	for m in _cerveau.massifs:
		var rm: Rect2 = m["r"]
		var xcm := (rm.position.x + rm.size.x * 0.5) / PXU
		var prof_m := 2.2 + 0.6 * sin(xcm * 0.21)
		var zm := 0.10 * sin(xcm * 0.35 + 1.7)
		var mim := MeshInstance3D.new()
		mim.mesh = _maillage_roche(rm, prof_m, col_corps, col_org_bas,
			per_u, per_v)
		mim.position = Vector3(0.0, 0.0, zm)
		mim.material_override = mat_org
		mim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(mim)
	# ligne d'arête peinte : remplace les marches par Rect2 du 2D.
	# LOT C — pas de liseré sur les nuages : la fine ligne posée au-dessus
	# des dalles claires lisait « rail » (capture IV) ; l'arête organique
	# du nuage vient des micro-ondulations de l'arête de _maillage_nuage.
	if style != "nuage":
		_creer_lisere(racine, mat_bord, liserets)
	# LOT D — plus d'ombre douce ni de poufs MultiMesh : chaque dalle
	# nuage EST maintenant un maillage organique (voir _maillage_nuage) ;
	# le volume vient de sa jupe + du dégradé cuit dans ses sommets.
	_creer_props(racine, mat_org, mat_corps, liserets)
	# détail de surface des masses : strates, fissures, éclats — le
	# « plat » des gros blocs venait de leur couleur uniforme ; le détail
	# ancré au monde (comme la tuile de strates de la paroi Éveil) casse
	# la platitude sans toucher au maillage ni au gameplay.
	_det_terrain(racine, theme)

# ---- Détail alpha des masses rocheuses (strates + fissures + éclats) ----
# Miroir 2.5D du détail « paroi peinte » de falaise.gd appliqué aux
# plateformes : bandes de strates horizontales sombres (α 0,05-0,11),
# coulures de fissures verticales (α 0,10) et taches claires rasantes
# sous la crête (lum α 0,05). Un SEUL mesh alpha pour tout le niveau,
# à z=+0,04 (devant la roche z=0, derrière le liseré z=0,12 et le
# joueur z=0,6) — inset 0,35 u des bords pour ne jamais dépasser de la
# silhouette jittée.

func _det_terrain(racine: Node3D, theme: Dictionary) -> void:
	# LOT A — pas de strates/fissures sur les nuages : superposées aux
	# dalles claires, elles dessinaient des « lignes de papier réglé »
	# (capture IV, L'Ascension). Le volume du nuage passe par
	# dégradé cuit de _maillage_nuage, pas par le détail géologique.
	if String(theme.get("style", "roche")) == "nuage":
		return
	var prof := Utl.hc(theme.get("prof", "#160a18"))
	var lum := Utl.hc(theme.get("lum", "#ffd9a0"))
	var zt := 0.04
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# mesh TEXTURÉ des strates (tuile monde, comme la paroi Éveil) +
	# mesh UNI des fissures/éclats — deux meshes, deux matériaux.
	var st_tex := SurfaceTool.new()
	st_tex.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tex_strate: Texture2D = null
	var chemin_tex := String(theme.get("sol_strates",
		"res://assets/textures/roche_paroi_2048.png"))
	if ResourceLoader.exists(chemin_tex):
		tex_strate = load(chemin_tex) as Texture2D
	var period := 2048.0
	if tex_strate != null:
		period = float(tex_strate.get_width())
	# teinte par thème : la tuile garde sa matière, le ton suit la palette
	var col_corps := Utl.hc(theme.get("corps", "#2a1a33"))
	# REFONTE DA 2026-12-12 — strates en sédiment OMBRÉ : l'ancienne teinte
	# était plus claire que la roche → lignes de balayage claires
	# horizontales sur les parois (« barres horizontales », capture Vent).
	var tint := Utl.melanger(Utl.assombrir(col_corps, 0.30),
		Utl.assombrir(prof, 0.20), 0.5)
	for s in _cerveau.solides:
		var r: Rect2 = s["r"]
		if bool(s.get("glace", false)):
			continue
		var x0 := r.position.x / PXU + 0.35
		var x1 := r.end.x / PXU - 0.35
		var yt := -r.position.y / PXU - 0.55
		var yb := -r.end.y / PXU
		if x1 - x0 < 1.0 or yt - yb < 0.8:
			continue
		var g0 := r.position.x * 0.37 + r.position.y * 0.113
		var off := Utl.hachoir(g0) * period
		# --- strates horizontales TEXTURÉES : espacement bruité ---
		var yy := yt - 0.5
		var j := 0
		while yy > yb + 0.3:
			# LOT A3 — alpha atténué (0,14-0,26 → 0,11-0,20) : les
			# anciennes bandes tendues à bords durs lisaient « barres
			# horizontales » posées sur la roche.
			var a1 := 0.08 + Utl.hachoir(g0 + j * 3.1) * 0.07
			var ya := yy + (Utl.hachoir(g0 + j * 5.9) - 0.5) * 0.3
			var ybb := ya - 0.35 - Utl.hachoir(j * 7.7 + g0) * 0.45
			_strate_douce(st, st_tex, x0, x1, ya, ybb, a1, tint, zt,
				off, period, g0, j)
			yy -= 1.0 + Utl.hachoir(g0 + j * 1.7) * 0.8
			j += 1
		# --- fissures verticales : coulures sombres courtes ---
		var ncr := maxi(1, int((x1 - x0) / 6.0))
		for k2 in ncr:
			var g := g0 * 1.9 + k2 * 5.7
			if Utl.hachoir(g + 0.9) < 0.45:
				continue
			var cx2 := lerpf(x0 + 0.5, x1 - 0.5, Utl.hachoir(g))
			var cy2 := yt - 0.6 - Utl.hachoir(g + 1.7) \
				* maxf(yt - yb - 1.5, 0.5)
			var lg2 := 0.8 + Utl.hachoir(g + 2.9) * 2.2
			var cc := Color(prof.r, prof.g, prof.b, 0.10)
			_quad_seg(st, zt,
				Vector2(cx2, cy2),
				Vector2(cx2 + (Utl.hachoir(g + 4.1) - 0.5) * 0.6,
					cy2 - lg2),
				0.05 + Utl.hachoir(g + 5.5) * 0.05, cc)
		# --- éclats clairs rasants sous la crête (lumière rasant) ---
		var nl := maxi(2, int((x1 - x0) / 4.0))
		var cl := Color(lum.r, lum.g, lum.b, 0.05)
		for k3 in nl:
			var g3 := g0 * 1.3 + k3 * 3.3
			if Utl.hachoir(g3 + 1.3) < 0.5:
				continue
			var lx := lerpf(x0, x1, Utl.hachoir(g3))
			var ly := yt - 0.7 - Utl.hachoir(g3 + 2.1) * 2.4
			_quad_seg(st, zt + 0.01,
				Vector2(lx - 0.6, ly), Vector2(lx + 0.6, ly - 0.14),
				0.05, cl)
	var mi := MeshInstance3D.new()
	mi.name = "DetailTerrain3D"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(mi)
	if tex_strate != null:
		var mit := MeshInstance3D.new()
		mit.name = "StratesTerrain3D"
		mit.mesh = st_tex.commit()
		var matt := StandardMaterial3D.new()
		matt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matt.vertex_color_use_as_albedo = true
		matt.albedo_texture = tex_strate
		matt.cull_mode = BaseMaterial3D.CULL_DISABLED
		mit.material_override = matt
		mit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(mit)


# ---- lot décor « récents » (refonte DA déc. 2026) ----
# Roches 3D déterministes posées sur les arêtes praticables : couche de
# détail mi-plan qui casse les longues silhouettes plates et donne une
# profondeur lisible (parallaxe naturelle avec la caméra ortho). Posées
# LÉGEREMENT DERRIÈRE le plan de jeu (z<0) pour ne jamais occulter le
# joueur ni les surfaces praticables.
func _creer_props(racine: Node3D, mat_org: StandardMaterial3D,
		mat_corps: StandardMaterial3D, runs: Array) -> void:
	if runs.is_empty():
		return
	var mat_roche: StandardMaterial3D = mat_org if mat_org != null else mat_corps
	var hach := 0
	for rr in runs:
		hach += 1
		var x0 := float(rr["x0"])
		var x1 := float(rr["x1"])
		var y := float(rr["y"])
		var lg := x1 - x0
		if lg < 8.0:
			continue
		var n := int(lg / 30.0)
		for i in range(n):
			var g := float(hach * 31 + i * 7)
			if Utl.hachoir(g + 0.7) < 0.35:
				continue   # espacement : arêtes pas partout
			var px := lerpf(x0 + 2.0, x1 - 2.0, Utl.hachoir(g))
			var pz := -0.6 - Utl.hachoir(g + 1.3) * 1.4
			var mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			var r0 := 0.30 + Utl.hachoir(g + 4.1) * 0.50
			sp.radius = r0
			sp.height = r0 * (0.9 + Utl.hachoir(g + 5.2) * 0.7)
			sp.radial_segments = 7
			sp.rings = 5
			mi.mesh = sp
			mi.position = Vector3(px, y + r0 * 0.20, pz)
			mi.rotation = Vector3(0.0, Utl.hachoir(g + 6.3) * 6.28, 0.0)
			mi.scale = Vector3(1.0 + Utl.hachoir(g + 7.4) * 0.5, 1.0, 0.8)
			mi.material_override = mat_roche
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			racine.add_child(mi)

func _creer_profil(runs: Array) -> void:
	# Profil de crête échantillonné (0.2 u) puis lissé par moyenne
	# glissante : remplace les marches dures des Rect2 par une ligne
	# d'horizon continue, partagée par la roche et le liseré.
	_prof_h.clear()
	_prof_ok.clear()
	if runs.is_empty():
		return
	var xa0 := 1e9
	var xb0 := -1e9
	for rr in runs:
		xa0 = minf(xa0, float(rr["x0"]))
		xb0 = maxf(xb0, float(rr["x1"]))
	_prof_x0 = xa0
	var n := int((xb0 - xa0) / _prof_pas) + 1
	var hs: Array = []
	var ok: Array = []
	for i in n:
		var x := xa0 + float(i) * _prof_pas
		var h := -1.0
		for rr in runs:
			if x >= float(rr["x0"]) and x < float(rr["x1"]):
				h = float(rr["y"])
				break
		ok.append(h > -0.5)
		hs.append(-h)
	for _p in 2:
		var hs2: Array = hs.duplicate()
		for i in n:
			if not bool(ok[i]):
				continue
			var s := 0.0
			var c := 0
			for j in [i - 2, i - 1, i, i + 1, i + 2]:
				if j >= 0 and j < n and bool(ok[j]):
					s += float(hs[j])
					c += 1
			if c > 0:
				hs2[i] = s / float(c)
		hs = hs2
	_prof_h = hs
	_prof_ok = ok


func _y_profil(x: float, fallback: float) -> float:
	# y monde lissé du profil au x donné (interpolé)
	var f := (x - _prof_x0) / _prof_pas
	var i := int(floor(f))
	if i < 0 or i >= _prof_h.size() - 1:
		return fallback
	if not bool(_prof_ok[i]) or not bool(_prof_ok[i + 1]):
		return fallback
	var base := lerpf(float(_prof_h[i]), float(_prof_h[i + 1]), f - float(i))
	# LOT F — onduulation longue de la crête : la ligne d'arête parfaitement
	# droite d'un Rect2 long lisait « barre horizontale » (captures LOT 5,
	# Éveil/Vent). Deux sinusoïdes lentes (λ ≈ 13 et 27 u, ±0,26 u au total,
	# soit ~5 px) cassent la règle sans déporter la marche AABB — la roche,
	# le liseré et les props partagent ce même champ, tout reste aligné.
	var ond := sin(x * 0.47 + 1.7) * 0.16 + sin(x * 0.23 - 0.6) * 0.10
	return base + ond


func _y_profil_solide(x: float, yt: float) -> float:
	# FIX niveau III (dents) : le profil global _prof_h ne porte QU'UNE
	# hauteur par x, or en niveau vertical plusieurs solides se
	# chevauchent en x (les plateformes sont posées sous la dalle de
	# spawn). Le profil renvoyait la crête d'un AUTRE solide → le
	# maillage roche s'étirait du sommet de la dalle jusqu'en bas de la
	# plateforme (« tours » sombres pleines hauteur, plateformes
	# illisibles). On ne retient le profil que s'il reste proche de
	# l'arête du solide courant (lissage des coins ≤ 2,5 u), sinon
	# l'arête du solide lui-même.
	var yp := _y_profil(x, yt)
	if absf(yp - yt) > 2.5:
		return yt
	return yp


func _creer_lisere(racine: Node3D, mat: StandardMaterial3D,
		runs: Array) -> void:
	# Ruban d'arête PAR SOLIDE (et non via le profil 1D global) : face
	# avant + lèvre supérieure, un seul mesh pour tout le niveau. En
	# niveau vertical les solides se chevauchent en x ; un profil 1D ne
	# portant qu'une crête par x faisait disparaître le liseré des
	# plateformes masquées en x par un autre solide (dalle de spawn).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# LOT A — couleurs de sommets du dégradé d'arête :dessus éclairé
	# rasant, dessous à l'ombre, dos de lèvre intermédiaire. Cuit une
	# fois par niveau (le matériau mat_bord consomme vertex_color).
	# LOT B — désaturation : la couleur de bord pure + émission lisait
	# « ligne de debug » posée sur la roche (bande orange Éveil).
	# On tire vers le gris de la propre luminance → liseré « mousse/
	# terre éclairée » au lieu de ruban fluo. LOT C : 0,35 → 0,55, la
	# bande orange de la capture I brillait encore « néon posé ».
	var cb: Color = mat.albedo_color
	var gl := cb.get_luminance()
	cb = Utl.melanger(cb, Color(gl, gl, gl), 0.70)
	var c_top := Utl.clairer(cb, 0.38)
	var c_mid := Utl.melanger(cb, c_top, 0.40)
	var c_bas := Utl.assombrir(cb, 0.45)
	for rr in runs:
		var x0 := float(rr["x0"])
		var x1 := float(rr["x1"])
		# y du run stocké en px vers le BAS (comme _creer_profil : hs = -h)
		# → on inverse pour le repère monde (y croît vers le haut).
		var ya := -float(rr["y"])
		var n := maxi(1, int((x1 - x0) / _prof_pas))
		for i in n:
			var xa := lerpf(x0, x1, float(i) / float(n))
			var xb := lerpf(x0, x1, float(i + 1) / float(n))
			# LOT B — le liseré suit LE MÊME profil lissé et LE MÊME
			# champ de déplacement que le maillage roche : avant, la ligne
			# restait plate par Rect2 → marches en escalier (« barres
			# horizontales »). L'épaisseur respire (bruit, 0,34-0,80) →
			# cap mousse irrégulier au lieu d'un ruban régulier.
			var da := _dep_roche(Vector2(xa, ya))
			var db := _dep_roche(Vector2(xb, ya))
			var yaa := _y_profil_solide(xa, ya) + da.y
			var ybb := _y_profil_solide(xb, ya) + db.y
			var xaa := xa + da.x
			var xbb := xb + db.x
			# LOT F — épaisseur très variable (0,24-1,10 u) : la bande
			# d'arête trop régulière lisait « barre horizontale » (Vent).
			var ea := 0.24 + _bruit_lisse(Vector2(xa, 0.0), 5.3) * 0.86
			var eb := 0.24 + _bruit_lisse(Vector2(xb, 0.0), 5.3) * 0.86
			# face avant (+Z) : winding inversé — gl_compat dérive la
			# normale du winding et [TL, BL, BR] donnait une normale -Z
			st.set_color(c_top)
			st.add_vertex(Vector3(xaa, yaa, 0.12))
			st.set_color(c_bas)
			st.add_vertex(Vector3(xbb, ybb - eb, 0.12))
			st.set_color(c_bas)
			st.add_vertex(Vector3(xaa, yaa - ea, 0.12))
			st.set_color(c_top)
			st.add_vertex(Vector3(xaa, yaa, 0.12))
			st.set_color(c_top)
			st.add_vertex(Vector3(xbb, ybb, 0.12))
			st.set_color(c_bas)
			st.add_vertex(Vector3(xbb, ybb - eb, 0.12))
			# lèvre supérieure horizontale (+Y)
			st.set_color(c_top)
			st.add_vertex(Vector3(xaa, yaa, 0.12))
			st.set_color(c_mid)
			st.add_vertex(Vector3(xbb, ybb, -0.33))
			st.set_color(c_mid)
			st.add_vertex(Vector3(xbb, ybb, 0.12))
			st.set_color(c_top)
			st.add_vertex(Vector3(xaa, yaa, 0.12))
			st.set_color(c_mid)
			st.add_vertex(Vector3(xaa, yaa, -0.33))
			st.set_color(c_mid)
			st.add_vertex(Vector3(xbb, ybb, -0.33))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(mi)

# ---- végétation : touffes d'herbe au sommet des plateformes ----
# Miroir 3D du Fond 2D (touffes le long de l'arête, 3-7 lames de
# 6-15 px) ; hash déterministe par colonne → même niveau à chaque
# partie. Cônes à 3 faces : coût négligeable, un seul draw call.

func _creer_vegetation(theme: Dictionary) -> void:
	var style := String(theme.get("style", "roche"))
	if style == "nuage" or style == "neige":
		return  # pas de végétation sur nuages et glace
	# REFONTE DA 2026-12-12 — teinte de végétation par thème
	# (« veg_teinte ») : les lames dérivées de prof étaient quasi noires
	# sur Éveil — des « brindilles » sombres piquaient les arêtes comme
	# des artefacts. Une teinte chaude les fond dans la palette aurore.
	var s_vt := String(theme.get("veg_teinte", ""))
	var base_veg := Utl.hc(theme.get("prof", "#160a18"))
	if not s_vt.is_empty():
		base_veg = Utl.hc(s_vt)
	var vert_prof := Utl.melanger(base_veg,
		Color(0.10, 0.22, 0.16), 0.55)
	var vert_lum := Utl.melanger(Utl.assombrir(vert_prof, 0.25),
		Utl.hc(theme.get("lum", "#ffd9a0")), 0.38)
	# passe 1 : comptage exact des lames (capacité MultiMesh)
	var besoin := 0
	for s in _cerveau.solides:
		var r: Rect2 = s["r"]
		if not _solide_vert(s, r):
			continue
		besoin += _nb_lames(r)
	if besoin == 0:
		return
	var brin := CylinderMesh.new()
	brin.top_radius = 0.0
	brin.bottom_radius = 0.05
	brin.height = 1.0
	brin.radial_segments = 3
	var mat := _mat(Color.WHITE, 0.9)
	mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = brin
	mm.instance_count = maxi(besoin, 64)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Vegetation"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mi)
	# passe 2 : placement déterministe (mêmes conditions que passe 1)
	var i := 0
	var tm_hors := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	for s in _cerveau.solides:
		var r: Rect2 = s["r"]
		if not _solide_vert(s, r):
			continue
		var g := r.position.x * 0.173 + r.position.y * 0.311
		var xc := (r.position.x + r.size.x * 0.5) / PXU
		var zc := 0.10 * sin(xc * 0.35 + 1.7) + 0.25
		var top := -r.position.y / PXU
		var lw := r.size.x / PXU
		var nb := _nb_lames(r)
		for b in nb:
			if i >= mm.instance_count:
				break
			var hb := 0.35 + Utl.hachoir(g * 5.1 + b * 1.7) * 0.55
			var lean := (Utl.hachoir(g * 7.9 + b * 2.3) - 0.5) * 0.5
			var bx := xc + (float(b) - float(nb) * 0.5) * 0.26 \
				+ (Utl.hachoir(g + b * 3.7) - 0.5) * 0.5
			var bs := Basis()
			bs = bs.rotated(Vector3(0.0, 0.0, 1.0), lean)
			mm.set_instance_transform(i, Transform3D(bs,
				Vector3(bx, top - 0.05 + hb * 0.5, zc))
				.scaled_local(Vector3(1.0, hb, 1.0)))
			# côté droit de la colonne : lame éclairée (miroir du Fond 2D)
			mm.set_instance_color(i,
				vert_lum if bx > xc + lw * 0.05 else vert_prof)
			i += 1
	for k in range(i, mm.instance_count):
		mm.set_instance_transform(k, tm_hors)

func _solide_vert(s: Dictionary, r: Rect2) -> bool:
	if not bool(s.get("org", false)) or bool(s.get("glace", false)):
		return false
	# espacements naturels entre les touffes (miroir du Fond 2D)
	return Utl.hachoir(r.position.x * 0.173 + r.position.y * 0.311
		* 1.31) >= 0.45

func _nb_lames(r: Rect2) -> int:
	var g := r.position.x * 0.173 + r.position.y * 0.311
	return 3 + int(Utl.hachoir(g * 2.7) * 4.0)

# ---- nuages procéduraux dérivants : quads mous à Z = -45 ----
# pas de texture importée : le halo radial procedural du moteur
# étiré en quad donne des banises douces ; dérive lente + suivi
# caméra (y relatif) pour rester dans le haut du champ.

func _creer_nuages(theme: Dictionary) -> void:
	var style := String(theme.get("style", "roche"))
	if style in ["nuage", "neige", "grotte", "chateau"]:
		return
	# Ciel peint HD : pas de banises procédurales — la référence 2D n'en
	# a pas (voiles de brume à la place) et les masses claires dérivantes
	# lisaient « l'arrière-plan change/bouge » pendant les déplacements.
	if _fond_hd:
		return
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var col := Utl.melanger(Utl.hc(ciel[2]), Color.WHITE, 0.55)
	var tex := Tex3DScript.halo(64, 0.5)
	var mat := _mat_unshade(tex,
		Color(col.r, col.g, col.b, 0.45))
	for k in 7:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		var lg := 18.0 + Utl.hachoir(k * 3.7) * 26.0
		q.size = Vector2(lg, lg * (0.28 + Utl.hachoir(k * 5.1) * 0.2))
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# z=-20 : devant CollinePres (z=-25) pour échapper au brouillard
		# de profondeur (à z=-45 la brume les noyait dans le ciel)
		# REFONTE DA : fond HD → banises dans le ciel peint, derrière
		# les reliefs (z=-55, entre ciel -58 et relief lointain -50)
		var z_n := -55.0 if _fond_hd else -20.0
		mi.position = Vector3(-70.0 + Utl.hachoir(k * 7.3) * 140.0,
			0.0, z_n)
		_monde.add_child(mi)
		# dy dans le tiers supérieur de l'écran (demi-hauteur ortho = 27)
		_nuages.append({"node": mi, "v": 0.25 + Utl.hachoir(k * 13.1) * 0.5,
			"dy": 7.0 + Utl.hachoir(k * 11.7) * 9.0})

func _creer_rayons(theme: Dictionary) -> void:
	# Rayons de soleil obliques (quads halo additifs très alpha) :
	# effet « volumétrique » façon Retold sans post-process.
	var style := String(theme.get("style", "roche"))
	if style in ["grotte", "chateau", "nuage"]:
		return
	var soleil: Color = Utl.hc(theme.get("soleil", "#ffd9a0"))
	var tex := Tex3DScript.halo(64, 0.9)
	for k in 4:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(3.0 + Utl.hachoir(k * 4.1) * 3.0, 60.0)
		mi.mesh = q
		mi.material_override = _mat_unshade(tex,
			Color(soleil.r, soleil.g, soleil.b, 0.09))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# REFONTE DA : soleil HD bas-droite → oblique miroir des rayons
		mi.rotation.z = -0.5 if _fond_hd else 0.5
		# z=0 → les quads alpha s'entremêlaient au tri de profondeur du
		# terrain (pop au déplacement). Derrière le mur de falaise (-6),
		# comme les rayons 2D (layer -8, sous la paroi -5).
		mi.position.z = -6.8 if _fond_hd else 0.0
		_monde.add_child(mi)
		_nuages.append({"node": mi, "v": 0.02,
			"dy": 12.0 + Utl.hachoir(k * 6.3) * 4.0})

func _creer_brume(theme: Dictionary) -> void:
	# Bandes de brume horizontales au pied des collines lointaines :
	# profondeur atmosphérique (les plans lointains respirent).
	var style := String(theme.get("style", "roche"))
	if style in ["grotte", "chateau"]:
		return
	var ciel: Array = theme.get("ciel", ["#0a0d26", "#1b1440", "#3a1d55"])
	var col := Utl.melanger(Utl.hc(ciel[1]), Utl.hc(ciel[2]), 0.5)
	var tex := Tex3DScript.halo(64, 0.9)
	for k in 3:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(90.0, 6.0 + float(k) * 2.0)
		mi.mesh = q
		mi.material_override = _mat_unshade(tex,
			Color(col.r, col.g, col.b, 0.12))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-40.0 + Utl.hachoir(k * 5.7) * 80.0,
			0.0, -30.0 - float(k) * 6.0)
		_monde.add_child(mi)
		_nuages.append({"node": mi, "v": 0.06 + float(k) * 0.02,
			"dy": -3.0 - float(k) * 2.5})

func _creer_meteo(theme: Dictionary) -> void:
	# météo ambiante 3D par thème (le 2D ne la dessine pas) : neige qui
	# tombe, pluie en gouttes, feuilles qui dérivent, poussière lente.
	# Un seul MultiMesh, instances repositionnées chaque frame autour
	# de la caméra (boîte 80x44 u) — coût nul sous gl_compatibility.
	_meteo_type = String(theme.get("particules", ""))
	if _meteo_type not in ["neige", "pluie", "feuilles", "poussiere"]:
		return
	var nb := 220
	# tailles en unités monde (1 u ≈ 20 px écran) : sous ~0.3 u les
	# halos trop petits disparaissent à l'oeil
	var sc := 0.55
	var v := -1.6
	var col := Color(0.95, 0.97, 1.0)
	var mol := 0.9
	match _meteo_type:
		"pluie":
			sc = 0.50
			v = -14.0
			col = Color(0.72, 0.80, 0.95)
			mol = 0.6
		"feuilles":
			sc = 0.55
			v = -0.9
			col = Color(0.82, 0.52, 0.22)
			mol = 0.8
		"poussiere":
			sc = 0.30
			v = -0.25
			col = Color(0.90, 0.85, 0.70)
			mol = 0.9
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := _mat_unshade(Tex3DScript.halo(32, mol),
		Color(col.r, col.g, col.b, 0.8))
	mat.vertex_color_use_as_albedo = true
	_mm_meteo = _creer_multimesh(quad, mat, "Meteo3D", nb)
	# DA 2026-12-13 — alpha de base stocké par flocon : le fondu de
	# proximité (caméra) est recalculé chaque frame dans _maj_meteo.
	for i in nb:
		var aa := 0.55 + Utl.hachoir(float(i) * 29.3) * 0.45
		_mm_meteo.set_instance_color(i,
			Color(col.r, col.g, col.b, aa))
	for i in nb:
		_meteo_data.append({
			"x": -40.0 + Utl.hachoir(float(i) * 3.3) * 80.0,
			"y": -22.0 + Utl.hachoir(float(i) * 5.9) * 44.0,
			# DA 2026-12-13 — boîte z étendue jusqu'à +6 : les flocons très
			# proches de la caméra (ancien max +3 → blob blanc de ~60 px)
			# se estompent au lieu d'éclater à l'écran (bokeh neige AAA).
			"z": -12.0 + Utl.hachoir(float(i) * 9.7) * 18.0,
			"aa": 0.55 + Utl.hachoir(float(i) * 29.3) * 0.45,
			"col": col,
			"v": v * (0.7 + Utl.hachoir(float(i) * 11.3) * 0.6),
			"phase": Utl.hachoir(float(i) * 17.1) * 6.28,
			"sc": sc * (0.6 + Utl.hachoir(float(i) * 23.7) * 0.8),
		})

func _maj_meteo(delta: float) -> void:
	if _mm_meteo == null or _meteo_data.is_empty():
		return
	var cx := _cam3d.position.x
	var cy := _cam3d.position.y
	var ond := 0.05 if _meteo_type == "pluie" else 0.55
	for i in _meteo_data.size():
		var d: Dictionary = _meteo_data[i]
		d["y"] = float(d["y"]) + float(d["v"]) * delta
		# wrap dans la boîte caméra (sinon les flocons s'épuisent)
		if float(d["x"]) > cx + 40.0:
			d["x"] = float(d["x"]) - 80.0
		elif float(d["x"]) < cx - 40.0:
			d["x"] = float(d["x"]) + 80.0
		if float(d["y"]) < cy - 22.0:
			d["y"] = float(d["y"]) + 44.0
		elif float(d["y"]) > cy + 22.0:
			d["y"] = float(d["y"]) - 44.0
		var sc := float(d["sc"])
		var sx := sc
		var sy := sc
		if _meteo_type == "pluie":
			sx = sc * 0.22
			sy = sc * 1.8
		var sway := sin(tps * 0.9 + float(d["phase"])) * ond
		var tr := Transform3D(Basis(),
			Vector3(float(d["x"]) + sway, float(d["y"]), float(d["z"])))
		_mm_meteo.set_instance_transform(i,
			tr.scaled_local(Vector3(sx, sy, 1.0)))
		# DA 2026-12-13 — fondu de proximité : un flocon à moins de 5 u de
		# la caméra s'efface (sinon sa tuile halo de 0,5 u≈80 px lisait
		# « rectangle blanc » au premier plan — capture givre).
		var dzc := _cam3d.position.z - float(d["z"])
		var fade := clampf((dzc - 5.0) / 5.0, 0.0, 1.0)
		var cc: Color = d["col"]
		cc.a = float(d["aa"]) * fade
		_mm_meteo.set_instance_color(i, cc)

func _maj_nuages(delta: float) -> void:
	if _nuages.is_empty():
		return
	var cx := _cam3d.position.x
	var cy := _cam3d.position.y
	for cl in _nuages:
		var n: Node3D = cl["node"]
		n.position.x += float(cl["v"]) * delta
		n.position.y = cy + float(cl["dy"])
		if n.position.x > cx + 70.0:
			n.position.x = cx - 70.0

# ---- roche organique : maillage déterministe d'un Rect2 ----
# Cap avant triangulé en éventail (normales +Z explicites) + jupe
# latérale vers -Z (normales outward) ; UV = monde/4 (densité
# constante) ; couleurs par sommet = dégradé AO vers le bas.
# IMPORTANT : le cerveau découpe le sol en fines colonnes (~17 px) ;
# un jitter PAR RECT ouvrirait des trous entre colonnes voisines.
# La silhouette utilise donc un champ de déplacement D(p) qui ne
# dépend QUE de la position monde : les bords partagés subissent le
# même déplacement → zéro trou ; bruit lissé (smoothstep) → pas de
# zigzag, l'éventail reste sain.

func _maillage_roche(r: Rect2, profondeur: float, col_haut: Color,
		col_bas: Color, per_u: float = 40.0, per_v: float = 40.0,
		ilo: bool = false) -> ArrayMesh:
	var x0 := r.position.x / PXU
	var x1 := r.end.x / PXU
	var yt := -r.position.y / PXU
	var yb := -r.end.y / PXU
	var lh := yt - yb
	var pas := 0.5
	var yt0 := _y_profil_solide(x0, yt)
	var yt1 := _y_profil_solide(x1, yt)
	var pts: Array = []
	# LOT B — le bord bas ondule vers le HAUT (ventre arrondi) avec un
	# fondu aux extrémités du Rect2 → les coins restent sans raccord.
	_bord(pts, Vector2(x0, yb), Vector2(x1, yb), pas, x0, x1, true)
	_bord(pts, Vector2(x1, yb), Vector2(x1, yt1), pas)
	# arête supérieure : suit le profil lissé (sinon les coins de
	# roche dépasseraient au-dessus de la ligne d'arête peinte).
	# LOT B — déplacement PLEIN (horizontal inclus) : les flancs ondulent
	# jusqu'au sommet, le liseré suit le même champ (aligné). Les ondes
	# sont lentes (λ ≥ 3 u, pas 0,5 u) → l'ordre des points d'arête ne
	# s'inverse jamais (pas de slivers).
	var ntop := maxi(2, int((x1 - x0) / pas))
	for i in ntop:
		var x := lerpf(x1, x0, float(i) / float(ntop))
		var pp := Vector2(x, _y_profil_solide(x, yt))
		pts.append(pp + _dep_roche(pp))
	_bord(pts, Vector2(x0, yt0), Vector2(x0, yb), pas)
	# LOT F — arrondi des coins : 2 passes Chaikin sur le polygone. Une
	# ligne droite reste droite (le profil de crête n'est pas touché) mais
	# les coins vifs pilier→crête et pilier→ventre s'arrondissent →
	# silhouette organique au lieu du gabarit rectangulaire.
	pts = _chaikin(pts, 2)
	var cen := Vector2((x0 + x1) * 0.5, (yt + yb) * 0.5)
	# REFONTE DA 2026-12-12 — îles flottantes : sur les dalles minces
	# (largeur ≤ 240 px, hauteur ≤ 90 px), le ventre est ramené vers le
	# centre et vers le haut : la dalle cesse d'être un « rectangle
	# déchiré » (captures Dents III, plateformes flottantes cubiques)
	# et devient un rocher flottant. L'arête praticable (points au-dessus
	# de mi-hauteur) n'est pas touchée.
	if ilo:
		var ym := (yt + yb) * 0.5
		for i in pts.size():
			var p0: Vector2 = pts[i]
			if p0.y < ym:
				var t0 := clampf((ym - p0.y) / maxf(ym - yb, 0.1), 0.0, 1.0)
				t0 = t0 * t0
				pts[i] = Vector2(lerp(p0.x, cen.x, t0 * 0.62),
					lerp(p0.y, yb + lh * 0.42, t0 * 0.55))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# cap avant — LOT C2 : triangulation oreille (earcut) intégrée.
	# L'ancien éventail depuis le centroïde se recoquait sur les zones
	# concaves (ventre ondulé de _dep_dalle_basse) → triangles à winding
	# incohérent → tangentes inversées → traînées sombres inclinées sous
	# la plateforme (captures Dents III, A/B : 10 677 → 24 px sombres
	# en retirant le maillage). L'earcut garantit zéro recouvrement.
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(p)
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		# repli dégradé : éventail centroïde (ancien comportement)
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			for p in [cen, b, a]:
				_st_vertex_roche(st, p, yt, lh, col_haut, col_bas,
					per_u, per_v)
	else:
		# ordre inversé par triangle, comme l'ancien éventail
		# (gl_compat dérive la normale du winding)
		for i in range(0, tris.size(), 3):
			var ia: int = tris[i]
			var ib: int = tris[i + 1]
			var ic: int = tris[i + 2]
			for p in [pts[ia], pts[ic], pts[ib]]:
				_st_vertex_roche(st, p, yt, lh, col_haut, col_bas,
					per_u, per_v)
	# jupe latérale (triangles indépendants, normales outward)
	var dz := Vector3(0.0, 0.0, -profondeur)
	var npts := pts.size()
	for i in npts:
		var pa: Vector2 = pts[i]
		var pb: Vector2 = pts[(i + 1) % npts]
		var a3 := Vector3(pa.x, pa.y, 0.0)
		var b3 := Vector3(pb.x, pb.y, 0.0)
		var nrm: Vector3 = dz.cross(b3 - a3)
		# LOT C2 — orienter la normale VERS L'EXTÉRIEUR : sur les
		# rentrures concaves le produit vectorique peut la retourner →
		# face éclairée à l'envers = bande sombre sur la jupe.
		var mid2 := ((pa + pb) * 0.5) - cen
		if Vector2(nrm.y, -nrm.x).dot(mid2) < 0.0:
			nrm = -nrm
		nrm = nrm.normalized()
		var tri: Array = [a3, a3 + dz, b3, b3, a3 + dz, b3 + dz]
		for tv in tri:
			var p3: Vector3 = tv
			st.set_normal(nrm)
			st.set_uv(Vector2(p3.x * PXU / per_u, p3.y * PXU / per_v))
			st.set_color(_col_roche(p3.y, yt, lh, col_haut, col_bas))
			st.add_vertex(p3)
	# tangentes : requises par le normal_mapping du matériau roche
	st.generate_tangents()
	return st.commit()

func _st_vertex_roche(st: SurfaceTool, p: Vector2, yt: float,
		lh: float, col_haut: Color, col_bas: Color,
		per_u: float, per_v: float) -> void:
	st.set_normal(Vector3(0.0, 0.0, 1.0))
	st.set_uv(Vector2(p.x * PXU / per_u, p.y * PXU / per_v))
	st.set_color(_col_roche(p.y, yt, lh, col_haut, col_bas))
	st.add_vertex(Vector3(p.x, p.y, 0.0))

func _bord(pts: Array, a: Vector2, b: Vector2, pas: float,
		x0: float = 0.0, x1: float = 0.0, basse: bool = false) -> void:
	var lg := a.distance_to(b)
	var n := maxi(2, int(lg / pas))
	for i in n:
		var t := float(i) / float(n)
		var p: Vector2 = a.lerp(b, t)
		var d := _dep_roche(p)
		if basse:
			d += _dep_dalle_basse(p, x0, x1)
		pts.append(p + d)

# Champ de déplacement CONTINU (position → déplacement) : deux ondes
# LENTES en hauteur (λ ≈ 4-15 u) font onduler les longs flancs verticaux
# comme une paroi naturelle ; le bruit fin ajoute le grain. Purement
# ancré au monde → les arêtes partagées entre colonnes voisines gardent
# le même déplacement (zéro trou). Horizontal ≤ ±1,0 u (les anciennes
# ±0,31 restaient invisibles : « cubique »).
func _dep_roche(p: Vector2) -> Vector2:
	var nx := (_bruit_lisse(p, 3.1) - 0.5) * 0.50
	nx += sin(p.y * 0.38 + 1.3) * 0.42
	nx += sin(p.y * 0.16 + p.x * 0.05 - 0.7) * 0.34
	# LOT F — flancs ondulés : les sinusoïdes existantes (λ ≈ 16-39 u)
	# variaient trop lentement sur la hauteur d'un pilier → flancs quasi
	# droits (« formes trop carrées », captures LOT 5). Deux termes plus
	# rapides (λ ≈ 6,6 et 3,7 u) donnent 2-3 renflements par pilier.
	# Champ toujours ancré au monde → continuité entre colonnes voisines.
	nx += sin(p.y * 0.95 + 2.1 + p.x * 0.07) * 0.24
	nx += sin(p.y * 1.70 - 0.9 - p.x * 0.11) * 0.12
	var ny := -_bruit_lisse(p, 7.7) * 0.30
	return Vector2(nx, ny)

# LOT B — ventre de dalle : le bord bas ondule vers le haut (la masse
# « pend » en poché organique au lieu d'une barre droite). Fondu
# smoothstep aux extrémités x du Rect2 → continuité aux bords partagés
# ET aux coins (jonction bord bas / flanc sans encoche).
func _dep_dalle_basse(p: Vector2, x0: float, x1: float) -> Vector2:
	var w := _fenetre_bord(p.x, x0, x1, 1.6)
	return Vector2(0.0, (_bruit_lisse(p, 13.7) - 0.30) * 0.85 * w)

# LOT F — lissage de Chaikin : remplace chaque segment par ses points
# aux 1/4 et 3/4. Les lignes droites sont invariantes (seuls les coins
# et les courbes vives s'arrondissent) — utilisée pour organiser les
# silhouettes rocheuses et nuageuses sans toucher à la crête praticable.
func _chaikin(pts: Array, iters: int = 1) -> Array:
	var out: Array = pts
	for _k in iters:
		var res: Array = []
		var n := out.size()
		for i in n:
			var a: Vector2 = out[i]
			var b: Vector2 = out[(i + 1) % n]
			res.append(a.lerp(b, 0.25))
			res.append(a.lerp(b, 0.75))
		out = res
	return out

func _fenetre_bord(x: float, xa: float, xb: float, lg: float) -> float:
	var d := minf(x - xa, xb - x)
	var t := clampf(d / lg, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _bruit_lisse(p: Vector2, g: float) -> float:
	# bruit de valeur : lissage smoothstep, 2 octaves → ondulations
	# organiques sans zigzag (l'éventail du cap ne se recoque pas).
	# LOT A3 — longueurs d'onde allongées (0,55→0,34 et 1,3→0,80) :
	# les vagues de 1,8 u lisaient « dentelle » ; les vagues de ~3 u
	# lisent la silhouette en courbes continues.
	var v := _bruit_cellule(p * 0.34 + Vector2(g * 17.0, g * 29.0)) * 0.65
	v += _bruit_cellule(p * 0.80 + Vector2(g * 17.0 + 43.0,
			g * 29.0 + 11.0)) * 0.29
	return v / 0.94

func _bruit_cellule(q: Vector2) -> float:
	var ci := Vector2i(floori(q.x), floori(q.y))
	var f := q - Vector2(ci)
	var su := f.x * f.x * (3.0 - 2.0 * f.x)
	var sv := f.y * f.y * (3.0 - 2.0 * f.y)
	var a := _h2(ci.x, ci.y)
	var b := _h2(ci.x + 1, ci.y)
	var c := _h2(ci.x, ci.y + 1)
	var dd := _h2(ci.x + 1, ci.y + 1)
	return lerp(lerp(a, b, su), lerp(c, dd, su), sv)

func _h2(ix: int, iy: int) -> float:
	var n: int = ix * 374761393 + iy * 668265263
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0

func _col_roche(y: float, yt: float, lh: float, ch: Color, cb: Color) -> Color:
	# §6.2 : dégradé ancré sur la PROFONDEUR sous l'arête (fade
	# exponentiel, saturation douce) au lieu de la hauteur relative du
	# pilier — avant, un pilier haut virait au noir alors qu'un pilier
	# court restait clair (« plateformes au mauvais rendu » : la
	# lumière semblait différente d'un pilier à l'autre). Désormais deux
	# piliers à la même profondeur du monde se lisent identiques.
	# LOT D — fondu adouci (0,30 → 0,24 ; plafond 0,62 → 0,50) : le bas
	# des massifs garde sa matière au lieu de s'effondrer au noir
	# (« traits sombres » sous les plateformes, captures Dents III).
	var prof := maxf(yt - y, 0.0)
	var t: float = 1.0 - exp(-prof * 0.24)
	var c := ch.lerp(cb, t * 0.50)
	# rattrapage de lumière sous la ligne d'arête : le soleil rasant
	# frappe la roche juste sous le liseré (dégradé chaud inversé)
	if prof < 1.4:
		c = Utl.clairer(c, 0.15 * (1.0 - prof / 1.4))
	return c

# ---- nuage organique : maillage déterministe d'une dalle nuage ----
# LOT D — remplace la boîte blanche + les poufs MultiMesh : les couleurs
# d'instance MultiMesh ne sont pas rendues dans la config gl_compat et la
# boîte blanche sur ciel blanc lisait « rectangle plat ». Maillage construit
# en COORDONNÉES MONDE (position ZERO de l'instance) : cap avant à z=0
# affleurant, jupe vers -Z. Surface supérieure quasi plate (micro-ondulation
# ±0,08 u — la marche AABB du cerveau 2D fait foi), flancs en léger bulbe,
# ventre ondulé vers le haut avec fondu aux extrémités (coins arrondis).
# Triangulé earcut comme _maillage_roche ; couleurs par sommet = dégradé
# blanc solaire → pervenche ombrée (le volume du nuage).

func _maillage_nuage(r: Rect2, profondeur: float, col_haut: Color,
		col_bas: Color) -> ArrayMesh:
	var x0 := r.position.x / PXU
	var x1 := r.end.x / PXU
	var yt := -r.position.y / PXU
	var yb := -r.end.y / PXU
	var lh := yt - yb
	var pas := 0.4
	var pts: Array = []
	# LOT E — graine déterministe par dalle (position monde) : chaque
	# dalle nuage a sa propre silhouette au lieu d'un gabarit répété
	var graine := fmod(r.position.x * 0.137 + r.position.y * 0.079, 11.0)
	# LOT F — nuages bouffants : le ventre pend maintenant SOUS le Rect2
	# (ext, borné par l'épaisseur de la dalle) au lieu de ne remonter
	# qu'au-dessus de yb — sur une dalle mince, ventre + arête se
	# recroquevillaient en « tube dentifrice » (capture LOT 5 IV).
	# Lobes plus profonds (n1*0,85 + n2*0,45) → gros bouliers de
	# cumulus sous la surface de marche, fondu smoothstep aux extrémités.
	var ext := clampf(0.55 + lh * 0.35, 0.55, 1.60)
	var nbot := maxi(8, int((x1 - x0) / (pas * 0.7)))
	for i in nbot:
		var x := lerpf(x0, x1, float(i) / float(nbot))
		var w := _fenetre_bord(x, x0, x1, 1.3)
		var n1 := _bruit_lisse(Vector2(x, yb) + Vector2(graine * 17.0, 0.0), 23.7)
		var n2 := _bruit_lisse(Vector2(x * 1.9, yb * 1.9)
				+ Vector2(graine * 29.0, 7.0), 47.3)
		# LOT F — 3e octave : bouliers moyens entre le gros volume et le
		# grain — le ventre lit « cumulus » au lieu de « coulure ».
		var n3 := _bruit_lisse(Vector2(x * 3.4, yb * 3.4)
				+ Vector2(graine * 13.0, 19.0), 67.7)
		var y := yb - ext * w + w * (n1 * 1.15 + n2 * 0.55 + n3 * 0.40)
		pts.append(Vector2(x, y))
	# flanc droit : bulbe vers l'extérieur, module par le bruit (LOT E —
	# renflement asymétrique au lieu d'un arc de cercle régulier)
	var nside := maxi(4, int((lh + ext) / (pas * 0.7)))
	for i in nside:
		var t := float(i) / float(nside)
		# LOT F — extrémités arrondies : bulbe plus ample (0,26 + 0,20)
		# pour que les bouts du nuage s'émussent en capot au lieu d'être
		# coupés à la verticale.
		var bulge := sin(t * PI) * (0.30 + 0.24 * _bruit_lisse(
				Vector2(x1 * 0.8 + graine * 5.0, lerpf(yb, yt, t)), 53.1))
		pts.append(Vector2(x1 + bulge, lerpf(yb - ext * 0.6, yt, t)))
	# LOT F — arête bouffante : boules de duvet vers le HAUT uniquement
	# (jamais sous yt) — la surface de marche AABB reste la plus haute
	# possible et le joueur « s'enfonce » dans le duvet, ce qui casse
	# l'arête droite « barre » sans déporter la marche.
	var ntop := maxi(6, int((x1 - x0) / (pas * 0.7)))
	for i in ntop:
		var x := lerpf(x1, x0, float(i) / float(ntop))
		var boules := maxf(0.0, _bruit_lisse(Vector2(x * 1.7, yt * 1.7)
				+ Vector2(graine * 7.0, 3.0), 41.1) - 0.22) * 0.95
		var micro := (_bruit_lisse(Vector2(x, yt), 31.9) - 0.5) * 0.10
		var y := yt + boules + micro
		pts.append(Vector2(x, y))
	# flanc gauche (redescend vers le ventre) — bruit décalé : les deux
	# flancs ne sont plus des copies miroir (LOT E)
	for i in nside:
		var t := float(i) / float(nside)
		var bulge := sin(t * PI) * (0.30 + 0.24 * _bruit_lisse(
				Vector2(x0 * 0.8 - graine * 9.0, lerpf(yb, yt, t)), 61.7))
		pts.append(Vector2(x0 - bulge, lerpf(yt, yb - ext * 0.6, t)))
	# LOT F — une passe Chaikin adoucit les jonctions ventre/flancs.
	pts = _chaikin(pts, 1)
	var cen := Vector2((x0 + x1) * 0.5, (yt + yb) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(p)
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		# repli dégradé : éventail centroïde (même motif que _maillage_roche)
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			for p in [cen, b, a]:
				_st_vertex_nuage(st, p, yt, lh, col_haut, col_bas)
	else:
		# ordre inversé par triangle (comme l'éventail d'origine ;
		# gl_compat dérive la normale du winding)
		for i in range(0, tris.size(), 3):
			var ia: int = tris[i]
			var ib: int = tris[i + 1]
			var ic: int = tris[i + 2]
			for p in [pts[ia], pts[ic], pts[ib]]:
				_st_vertex_nuage(st, p, yt, lh, col_haut, col_bas)
	# jupe vers -Z, normales réorientées vers l'extérieur (même test
	# centroïde que _maillage_roche)
	var dz := Vector3(0.0, 0.0, -profondeur)
	var npts := pts.size()
	for i in npts:
		var pa: Vector2 = pts[i]
		var pb: Vector2 = pts[(i + 1) % npts]
		var a3 := Vector3(pa.x, pa.y, 0.0)
		var b3 := Vector3(pb.x, pb.y, 0.0)
		var nrm: Vector3 = dz.cross(b3 - a3)
		var mid2 := ((pa + pb) * 0.5) - cen
		if Vector2(nrm.y, -nrm.x).dot(mid2) < 0.0:
			nrm = -nrm
		nrm = nrm.normalized()
		var tri: Array = [a3, a3 + dz, b3, b3, a3 + dz, b3 + dz]
		for tv in tri:
			var p3: Vector3 = tv
			st.set_normal(nrm)
			st.set_color(_col_nuage(p3.y, yt, lh, col_haut, col_bas))
			st.add_vertex(p3)
	return st.commit()

func _st_vertex_nuage(st: SurfaceTool, p: Vector2, yt: float,
		lh: float, col_haut: Color, col_bas: Color) -> void:
	st.set_normal(Vector3(0.0, 0.0, 1.0))
	st.set_color(_col_nuage(p.y, yt, lh, col_haut, col_bas))
	st.add_vertex(Vector3(p.x, p.y, 0.0))

func _col_nuage(y: float, yt: float, lh: float, ch: Color,
		cb: Color) -> Color:
	# dégradé lissé du blanc solaire (arête) vers la pervenche ombrée
	# (ventre) : c'est ce dégradé cuit, pas une texture, qui donne son
	# volume au nuage.
	var t := clampf((yt - y) / maxf(lh, 0.5), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var c := ch.lerp(cb, t)
	# LOT E — lueur solaire rasante sous l'arête (teinte chaude sur
	# 0,45 u) : le blanc du nuage « accroche » la lumière sans virer
	# au jaune sur toute la masse
	var sous := yt - y
	if sous < 0.45:
		c = c.lerp(Utl.hc("#ffe9c9"), 0.24 * (1.0 - sous / 0.45))
	# LOT F — ombre de ventre renforcée : sur le ciel clair d'Aube (captures
	# LOT 5-6, IV) le dégradé existant restait pales → la dalle lisait
	# « barre ». Le ventre tire vers un pervenche profond pour que le
	# volume du cumulus se lise contre le ciel.
	c = c.lerp(Utl.hc("#8098cc"), t * t * 0.55)
	return c

# ---- piques : rangées de cônes sombres (danger lisible) ----

func _creer_piques() -> void:
	var racine := Node3D.new()
	racine.name = "Piques"
	_monde.add_child(racine)
	# LOT B — lisibilité « danger » : la couleur codée en dur #3a1d2e
	# confondait les piques avec les silhouettes de décor du thème
	# (captures Dents III : décor et piques illisibles). Couleurs DU
	# THÈME : base quasi noire → pointe claire éclairée + légère
	# émission → les piques accrochent l'œil au premier regard.
	var theme: Dictionary = _cerveau.theme
	var prof := Utl.hc(theme.get("prof", "#04060f"))
	var lum := Utl.hc(theme.get("lum", "#8fb0f0"))
	# LOT C — base mi-teinte au lieu de quasi noire : dans la capture
	# Dents, des piques presque noires lisaient « tiges du décor ».
	var col_base := Utl.assombrir(Utl.melanger(prof, lum, 0.35), 0.20)
	var col_pointe := Utl.clairer(lum, 0.30)
	var mat := _mat(Color.WHITE, 0.5)
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = col_pointe
	mat.emission_energy_multiplier = 0.22
	# LOT C — point d'alerte à la pointe (miroir du cercle #e06a7a du
	# rendu 2D, niveau.gd) : le danger se lit d'un coup d'œil et les
	# piques ne se confondent plus avec le décor sombre du thème.
	var col_alerte := Utl.hc("#f2414f")
	var mat_alerte := _mat(col_alerte, 0.6)
	mat_alerte.emission_enabled = true
	mat_alerte.emission = col_alerte
	mat_alerte.emission_energy_multiplier = 0.55
	# LOT F — contours rouges des piques (demande DA) : technique
	# « inverted hull » — duplicata du cône agrandi, faces AVANT effacées
	# (cull_mode CULL_FRONT), rouge uni non éclairé + légère émission :
	# seul liseré rouge du contour reste visible autour de chaque pic,
	# lisible d'un coup d'œil sur tous les thèmes (dont Dents, trop
	# sombre pour les piques quasi noires).
	var mat_contour := StandardMaterial3D.new()
	mat_contour.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_contour.albedo_color = Utl.hc("#e8323f")
	mat_contour.cull_mode = BaseMaterial3D.CULL_FRONT
	mat_contour.emission_enabled = true
	mat_contour.emission = Utl.hc("#e8323f")
	mat_contour.emission_energy_multiplier = 0.25
	var sph_alerte := SphereMesh.new()
	sph_alerte.radius = 0.5
	sph_alerte.height = 1.0
	sph_alerte.radial_segments = 8
	sph_alerte.rings = 5
	# gabarit partagé : cône 4 faces, base en y=0, pointe en y=1,
	# dégradé de couleurs par sommet (mesh unique → 1 matériau)
	var gab := _maille_pique(col_base, col_pointe)
	for p in _cerveau.piques:
		var r: Rect2 = p["r"]
		var nb := maxi(1, int(r.size.x / 10.0))
		var pas := r.size.x / nb
		var g0 := r.position.x * 0.113 + r.position.y * 0.37
		var nodes: Array = []
		for k in nb:
			var c := MeshInstance3D.new()
			c.mesh = gab
			var hk := Utl.hachoir(g0 + k * 7.31)
			var hg := Utl.hachoir(g0 + k * 3.17)
			# hauteur/épaisseur variaient jadis pas du tout → rangée
			# « régale » ; désormais ±20 % (grappe naturelle). LOT C :
			# largeur portée à 74-92 % du pas (le 2D dessine des triangles
			# continus) — à 50 % la rangée égrenait en « tiges » espacées.
			var hh := r.size.y / PXU * (0.82 + hk * 0.40)
			var rr := pas / PXU * (0.74 + hg * 0.18)
			c.scale = Vector3(rr, hh, rr)
			c.position = Vector3((r.position.x + k * pas + pas * 0.5) / PXU,
				-float(r.end.y) / PXU - 0.05, Z_JOUEUR * 0.5)
			c.rotation_degrees = Vector3(0.0, 45.0 + hk * 30.0,
				(hg - 0.5) * 7.0)
			c.material_override = mat
			racine.add_child(c)
			nodes.append(c)
			# LOT F — coque rouge inversée : même gabarit, agrandi ~38 % en
			# plan / 16 % en hauteur depuis la base, faces avant effacées →
			# liseré rouge autour du cône (même groupe « nodes » : il suit
			# la coupe de la ronce).
			var co := MeshInstance3D.new()
			co.mesh = gab
			co.scale = Vector3(rr * 1.38, hh * 1.16, rr * 1.38)
			co.position = c.position
			co.rotation_degrees = c.rotation_degrees
			co.material_override = mat_contour
			co.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			racine.add_child(co)
			nodes.append(co)
			# point d'alerte émissif à la pointe (même groupe « nodes » :
			# il se cache avec la rangée quand la ronce est coupée)
			var dot := MeshInstance3D.new()
			dot.mesh = sph_alerte
			dot.scale = Vector3.ONE * 0.34
			dot.position = Vector3(c.position.x,
				c.position.y + hh * 1.16 + 0.10, c.position.z)
			dot.material_override = mat_alerte
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			racine.add_child(dot)
			nodes.append(dot)
		_piques3d.append({"nodes": nodes, "coupe": String(p.get("coupe", ""))})

func _maille_pique(col_base: Color, col_pointe: Color) -> ArrayMesh:
	# cône 4 faces (pyramide) : base carrée y=0, pointe y=1 ; couleurs
	# par sommet → dégradé sombre→clair cuit une fois pour tout le niveau
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rad := 0.5
	var base_pts: Array = [
		Vector3(rad, 0.0, 0.0), Vector3(0.0, 0.0, rad),
		Vector3(-rad, 0.0, 0.0), Vector3(0.0, 0.0, -rad)]
	var apex := Vector3(0.0, 1.0, 0.0)
	for i in 4:
		var a: Vector3 = base_pts[i]
		var b: Vector3 = base_pts[(i + 1) % 4]
		# flanc (pointe) : normale outward
		var nrm := a.cross(b - a).normalized()
		st.set_normal(nrm)
		st.set_color(col_base)
		st.add_vertex(a)
		st.set_color(col_base)
		st.add_vertex(b)
		st.set_color(col_pointe)
		st.add_vertex(apex)
		# socle (y=0, vers le bas) — vue de dessous seulement
		st.set_normal(Vector3(0.0, -1.0, 0.0))
		st.set_color(col_base)
		st.add_vertex(a)
		st.set_color(col_base)
		st.add_vertex(Vector3(0.0, 0.0, 0.0))
		st.set_color(col_base)
		st.add_vertex(b)
	return st.commit()

# ---- haricots dorés : fève émissive + halo, flottement phase 3 ----

func _creer_haricots() -> void:
	var racine := Node3D.new()
	racine.name = "Haricots"
	_monde.add_child(racine)
	var mat_or := _mat(Color("#ffd75e"), 0.3, 0.6)
	var tex_halo := Tex3DScript.halo(64, 0.9)
	var mat_halo := _mat_unshade(tex_halo, Color(1.0, 0.84, 0.37, 0.3))
	for h in _cerveau.haricots:
		var noeud := Node3D.new()
		racine.add_child(noeud)
		var feve := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.5
		sph.height = 1.0
		sph.radial_segments = 12
		sph.rings = 8
		feve.mesh = sph
		feve.scale = Vector3(1.9, 1.2, 1.2)
		feve.material_override = mat_or
		# Les fèves flottantes ne projettent pas d'ombre : leur ombre sur les dalles
		# derrière créait des ovales bleu acier (bug niveau IV, voir FEUILLE-DE-ROUTE Lot A2).
		feve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(feve)
		var halo := MeshInstance3D.new()
		halo.mesh = Tex3DScript.quad(5.2, 5.2)
		halo.material_override = mat_halo
		halo.position = Vector3(0.0, 0.0, -0.3)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(halo)
		_haricots3d.append({"node": noeud, "donnee": h, "pris_t": -1.0,
			"halo": halo})

func _maj_haricots(delta: float) -> void:
	for h in _haricots3d:
		var noeud: Node3D = h["node"]
		var d: Dictionary = h["donnee"]
		if d["pris"]:
			# phase 3 : pop de ramassage ; phase 1 : disparition nette
			if noeud.visible:
				if h["pris_t"] < 0.0:
					h["pris_t"] = 0.0
				h["pris_t"] += delta
				var t := clampf(h["pris_t"] / 0.18, 0.0, 1.0)
				noeud.scale = Vector3.ONE * (1.0 + t * 0.8)
				if t >= 1.0:
					noeud.visible = false
			continue
		var pos: Vector2 = d["pos"]
		var flot := sin(tps * 2.0 + float(d["phase"])) * 3.0
		noeud.position = _pos3d(Vector2(pos.x, pos.y + flot), Z_JOUEUR)
		noeud.rotation.z = -0.35 + sin(tps * 1.1 + float(d["phase"])) * 0.22
		# pulsation du halo (respiration douce, déphasée par haricot)
		var pul := 1.0 + sin(tps * 3.0 + float(d["phase"])) * 0.14
		var halo: MeshInstance3D = h["halo"]
		halo.scale = Vector3(pul, pul, 1.0)

# ---- nœuds de vigne dorés (interrupteurs, mécanique IX) : orbe émissif
# + halo, pulsation rapide ; disparition au contact (actif). ----

func _creer_noeuds() -> void:
	if _cerveau.interrupteurs.is_empty():
		return
	var racine := Node3D.new()
	racine.name = "NoeudsVigne"
	_monde.add_child(racine)
	var mat_or := _mat(Color("#ffd75e"), 0.55, 0.9)
	var mat_vigne := _mat(Color("#6fba58"), 0.35, 0.25)
	var tex_halo := Tex3DScript.halo(64, 0.9)
	var mat_halo := _mat_unshade(tex_halo, Color(1.0, 0.84, 0.37, 0.35))
	for it in _cerveau.interrupteurs:
		var noeud := Node3D.new()
		racine.add_child(noeud)
		var orbe := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.22
		sph.height = 0.44
		sph.radial_segments = 14
		sph.rings = 10
		orbe.mesh = sph
		orbe.material_override = mat_or
		orbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(orbe)
		# vrille de vigne : deux billes vertes qui enlacent l'orbe
		for k in 2:
			var b := MeshInstance3D.new()
			var sb := SphereMesh.new()
			sb.radius = 0.07
			sb.height = 0.14
			sb.radial_segments = 8
			sb.rings = 6
			b.mesh = sb
			b.material_override = mat_vigne
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.name = "Vrille" + str(k)
			noeud.add_child(b)
		var halo := MeshInstance3D.new()
		halo.mesh = Tex3DScript.quad(2.6, 2.6)
		halo.material_override = mat_halo
		halo.position = Vector3(0.0, 0.0, -0.3)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.add_child(halo)
		_noeuds3d.append({"node": noeud, "donnee": it, "halo": halo,
			"disparait_t": -1.0})

func _maj_noeuds(delta: float) -> void:
	for n in _noeuds3d:
		var noeud: Node3D = n["node"]
		var d: Dictionary = n["donnee"]
		if d["actif"]:
			# pop de disparition (miroir du ramassage des haricots)
			if noeud.visible:
				if n["disparait_t"] < 0.0:
					n["disparait_t"] = 0.0
				n["disparait_t"] += delta
				var t := clampf(n["disparait_t"] / 0.22, 0.0, 1.0)
				noeud.scale = Vector3.ONE * (1.0 + t * 1.2)
				if t >= 1.0:
					noeud.visible = false
			continue
		var pos: Vector2 = d["pos"]
		noeud.position = _pos3d(pos, Z_JOUEUR)
		# pulsation rapide (lisible « interactif ») + respiration du halo
		var pul := 1.0 + sin(tps * 5.0) * 0.16
		noeud.scale = Vector3(pul, pul, pul)
		var halo: MeshInstance3D = n["halo"]
		var pulh := 1.0 + sin(tps * 4.0) * 0.22
		halo.scale = Vector3(pulh, pulh, 1.0)
		# vrilles en orbite lente autour de l'orbe
		var vrilles := [noeud.get_node_or_null("Vrille0"),
			noeud.get_node_or_null("Vrille1")]
		for k in 2:
			var v: Node3D = vrilles[k]
			if v == null:
				continue
			var a := tps * 2.4 + float(k) * PI
			v.position = Vector3(cos(a) * 0.34, sin(a) * 0.34, 0.0)

# ---- porte de lumière (sortie) ----

func _creer_porte(theme: Dictionary) -> void:
	var r: Rect2 = _cerveau.sortie_rect
	if r.size == Vector2.ZERO:
		return
	var racine := Node3D.new()
	racine.name = "Porte"
	_monde.add_child(racine)
	var tex := Tex3DScript.porte(48, 96)
	var mat := _mat_unshade(tex, Color(1.0, 0.9, 0.6, 0.95))
	var pilier := MeshInstance3D.new()
	pilier.mesh = Tex3DScript.quad(r.size.x * 3.0 / PXU, r.size.y / PXU)
	pilier.material_override = mat
	pilier.position = _pos3d(r.get_center(), Z_JOUEUR * 0.5)
	racine.add_child(pilier)
	var coeur := MeshInstance3D.new()
	coeur.mesh = Tex3DScript.quad(r.size.x * 1.2 / PXU, r.size.y * 0.96 / PXU)
	coeur.material_override = _mat_unshade(tex, Color(1.0, 0.98, 0.9, 1.0))
	coeur.position = pilier.position + Vector3(0.0, 0.0, 0.05)
	racine.add_child(coeur)
	var lum := OmniLight3D.new()
	lum.light_color = Color("#ffd75e")
	lum.light_energy = 1.6
	lum.omni_range = 9.0
	lum.position = pilier.position + Vector3(0.0, 0.0, 2.0)
	racine.add_child(lum)

# ---- joueur : rig Jacques 3D (joueur_3d.gd) ----

# ---- piques : synchronisation « ronce coupée » (mécanique IX) ----

func _maj_piques() -> void:
	if _cerveau.joueur == null:
		return
	for p in _piques3d:
		var cid: String = p["coupe"]
		if cid == "":
			continue
		var cachee: bool = bool(_cerveau.joueur.coupe.get(cid, false))
		for n in p["nodes"]:
			(n as MeshInstance3D).visible = not cachee

# ---- particules : miroir MultiMesh des parts[] / mote_porte[] ----

func _creer_particules() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := _mat_unshade(Tex3DScript.halo(64, 0.7), Color(1.0, 1.0, 1.0, 1.0))
	mat.vertex_color_use_as_albedo = true
	_mm_parts = _creer_multimesh(quad, mat, "Particules3D", CAP_PARTS)
	_mm_motes = _creer_multimesh(quad, mat, "Motes3D", CAP_MOTES)

func _creer_multimesh(quad: QuadMesh, mat: StandardMaterial3D,
		nom: String, capacite: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	# capacité pré-allouée : instance_count ne devient le nombre
	# d'instances VISIBLES qu'à chaque frame dans _maj_particules3d
	mm.instance_count = capacite
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nom
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_monde.add_child(mmi)
	return mm

func _maj_particules3d() -> void:
	if _mm_parts == null:
		return
	# poussière / étincelles : même formule d'alpha que le 2D ((1-t)²)
	var parts: Array = _cerveau.parts
	var n := mini(parts.size(), CAP_PARTS)
	var tr_nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	for i in n:
		var p: Dictionary = parts[i]
		var t: float = clampf(float(p["vie"]) / float(p["duree"]), 0.0, 1.0)
		var a: float = (1.0 - t) * (1.0 - t)
		var pos: Vector2 = p["pos"]
		var rr: float = float(p["r"]) * (1.0 + t * 0.9) * 4.4 / PXU
		var tr := Transform3D(Basis(),
			Vector3(pos.x / PXU, -pos.y / PXU, Z_JOUEUR * 0.7))
		_mm_parts.set_instance_transform(i,
			tr.scaled_local(Vector3(rr, rr, 1.0)))
		var c: Color = p["col"]
		_mm_parts.set_instance_color(i, Color(c.r, c.g, c.b, a * 0.85))
	# les slots inutilisés sont masqués hors-champ (l'instance_count
	# reste pleine : set_instance_* exige un index < instance_count)
	for i in range(n, CAP_PARTS):
		_mm_parts.set_instance_transform(i, tr_nul)
	# motes dorées de la porte de lumière
	var motes: Array = _cerveau.mote_porte
	var nm := mini(motes.size(), CAP_MOTES)
	var tm_nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
	for i in nm:
		var m: Dictionary = motes[i]
		var t2: float = clampf(float(m["vie"]) / float(m["duree"]), 0.0, 1.0)
		var pos2: Vector2 = m["pos"]
		var sc: float = 0.34 * (1.0 - t2 * 0.4)
		_mm_motes.set_instance_transform(i, Transform3D(Basis(),
			Vector3(pos2.x / PXU, -pos2.y / PXU, Z_JOUEUR * 0.5))
			.scaled_local(Vector3(sc, sc, 1.0)))
		_mm_motes.set_instance_color(i,
			Color(1.0, 0.88, 0.56, (1.0 - t2) * 0.8))
	for i in range(nm, CAP_MOTES):
		_mm_motes.set_instance_transform(i, tm_nul)

# ============================================================
# LOT E — feedback de mort 2.5D.
# En 2D le cerveau émet flash rouge + explosion _draw + fondu de
# respawn, mais en 2.5D : le _draw est masqué et, lors d'une CHUTE,
# l'explosion se déclenche sous la caméra clampée → plus rien de
# lisible (« on ne meurt pas quand on chute »). Ce système rend un
# feedback dédié, purement observationnel (aucune logique de jeu :
# il lit seulement joueur.mort / joueur.mort_t) :
#   • burst additif 3D au point de mort (devant le plan de jeu),
#   • pulsation de lumière rouge au point de mort,
#   • vignette rouge plein écran (visible même hors-champ, donc pour
#     les chutes) — jamais bloquante, fondu sinusoïdal 0,9 s.
# ============================================================

const CAP_MORT := 96

func _creer_feedback_mort() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := _mat_unshade(Tex3DScript.halo(64, 0.7), Color(1.0, 1.0, 1.0, 1.0))
	mat.vertex_color_use_as_albedo = true
	_mm_mort = _creer_multimesh(quad, mat, "ExplosionMort", CAP_MORT)
	# vignette plein écran : CanvasLayer propre (persiste entre les
	# niveaux, contrairement à _monde qui est reconstruit)
	if _rect_vignette == null:
		var cl := CanvasLayer.new()
		cl.name = "VignetteMort"
		cl.layer = 8
		add_child(cl)
		_rect_vignette = TextureRect.new()
		_rect_vignette.texture = _tex_vignette_mort()
		_rect_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_rect_vignette.stretch_mode = TextureRect.STRETCH_SCALE
		_rect_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rect_vignette.modulate.a = 0.0
		cl.add_child(_rect_vignette)

func _tex_vignette_mort() -> ImageTexture:
	# dégradé radial : centre transparent → bord rouge sombre (le cœur
	# de l'image reste lisible, seul le pourtour vire au rouge)
	var lg := 96
	var ht := 54
	var img := Image.create(lg, ht, false, Image.FORMAT_RGBA8)
	var cen := Vector2(lg * 0.5, ht * 0.5)
	var ray := cen.length()
	for y in ht:
		for x in lg:
			var d := (Vector2(float(x), float(y)) - cen).length() / ray
			var t := clampf((d - 0.42) / 0.58, 0.0, 1.0)
			t = t * t
			img.set_pixel(x, y, Color(0.50, 0.05, 0.09, t))
	return ImageTexture.create_from_image(img)

func _maj_mort(delta: float) -> void:
	var j: Node2D = _cerveau.joueur if _cerveau != null else null
	# déclenchement : passage en état « mort » (front montant)
	if j != null and j.mort and not _mort_active:
		_lancer_explosion_mort(j)
	# réinitialisation : respawn (joueur.mort repasse à faux)
	if (j == null or not j.mort) and _mort_active:
		_reinitialiser_mort()
	# physique du burst (unités monde, y vers le haut, gravité douce)
	if _mm_mort != null:
		var tr_nul := Transform3D(Basis(), Vector3(0.0, -9999.0, 0.0))
		for i in range(_mort_parts.size() - 1, -1, -1):
			var p: Dictionary = _mort_parts[i]
			p["vie"] = float(p["vie"]) + delta
			if float(p["vie"]) >= float(p["duree"]):
				_mort_parts.remove_at(i)
				continue
			var v: Vector3 = p["vel"]
			v.y -= 7.0 * delta
			v *= 1.0 - 1.8 * delta
			p["vel"] = v
			p["pos"] = (p["pos"] as Vector3) + v * delta
			_mort_parts[i] = p
		var n := mini(_mort_parts.size(), CAP_MORT)
		for i in n:
			var p2: Dictionary = _mort_parts[i]
			var t := clampf(float(p2["vie"]) / float(p2["duree"]), 0.0, 1.0)
			var rr := float(p2["r"]) * (1.0 + t * 1.5)
			_mm_mort.set_instance_transform(i,
				Transform3D(Basis(), p2["pos"])
				.scaled_local(Vector3(rr, rr, 1.0)))
			var c: Color = p2["col"]
			var a := 1.0 - t
			_mm_mort.set_instance_color(i,
				Color(c.r, c.g, c.b, a * a * 0.95))
		for i in range(n, CAP_MORT):
			_mm_mort.set_instance_transform(i, tr_nul)
	# pulsation lumineuse rouge (0,45 s, décroissance quadratique)
	if _mort_lum != null:
		_mort_lum_t += delta
		var t2 := clampf(_mort_lum_t / 0.45, 0.0, 1.0)
		_mort_lum.light_energy = 5.0 * (1.0 - t2) * (1.0 - t2)
		if t2 >= 1.0:
			_mort_lum.visible = false
	# vignette : attaque instantanée, fondu sinusoïdal sur 0,9 s
	if _rect_vignette != null and _vignette_t < 0.9:
		_vignette_t += delta
		var tv := clampf(_vignette_t / 0.9, 0.0, 1.0)
		_rect_vignette.modulate.a = sin(tv * PI) * 0.85
		if tv >= 1.0:
			_rect_vignette.modulate.a = 0.0

func _lancer_explosion_mort(j: Node2D) -> void:
	_mort_active = true
	_mort_parts.clear()
	var centre_px := Vector2(j.x + Donnees.pw * 0.5, j.y + Donnees.ph * 0.5)
	# devant le plan de jeu (z=Z_JOUEUR) : le burst ne passe jamais
	# DERRIÈRE les masses (roche z=0, dalles nuage z=0)
	var centre := _pos3d(centre_px, Z_JOUEUR + 0.25)
	# palette du cerveau 2D (#ff5b6a + blanc) + braises chaudes
	var cols: Array = [Color("#ff5b6a"), Color("#ff5b6a"), Color("#ff5b6a"),
			Color.WHITE, Color("#ffb36b")]
	for i in 46:
		var a := randf() * TAU
		var v := 2.2 + randf() * 6.2     # unités monde / s
		_mort_parts.append({
			"pos": centre,
			"vel": Vector3(cos(a) * v, sin(a) * v + 1.6, 0.0),
			"vie": 0.0, "duree": 0.55 + randf() * 0.5,
			"r": 0.22 + randf() * 0.42,
			"col": cols[i % cols.size()],
		})
	# pulsation rouge au point de mort (les masses environnantes la
	# reçoivent ; invisible sur une chute hors-champ, la vignette prend
	# alors le relais)
	if _mort_lum == null:
		_mort_lum = OmniLight3D.new()
		_mort_lum.name = "LumièreMort"
		_monde.add_child(_mort_lum)
	_mort_lum.light_color = Color("#ff4d5a")
	_mort_lum.omni_range = 7.0
	_mort_lum.position = centre + Vector3(0.0, 0.0, 1.2)
	_mort_lum.visible = true
	_mort_lum_t = 0.0
	_vignette_t = 0.0
	if _rect_vignette != null:
		_rect_vignette.modulate.a = 0.85

func _reinitialiser_mort() -> void:
	_mort_active = false
	_mort_parts.clear()
	if _mort_lum != null:
		_mort_lum.visible = false
	if _rect_vignette != null:
		_rect_vignette.modulate.a = 0.0

# ============================================================
# Monde vivant (refonte DA déc. 2026, méthode Retold sans copier) :
# créatures ombreuses peintes posées sur les sols (silhouettes
# lissées au sol, bob lent), spores/lucioles dorées-cyan dérivantes
# (MultiMesh additif), rim chaud suivant le joueur (lisibilité).
# Déterministe : pas d'aléa, même monde à chaque partie.
# ============================================================

func _creer_creatures(theme: Dictionary) -> void:
	var texs: Array = []
	for ch in ["res://assets/creatures/creature_ombre_1.png",
			"res://assets/creatures/creature_ombre_2.png",
			"res://assets/creatures/creature_ombre_3.png"]:
		var t := _charger_couche_da(ch)
		if t != null:
			texs.append(t)
	if texs.is_empty():
		return
	# supports : plateformes assez larges. Attention : en style « roche »
	# les plateformes sont scindées en colonnes de 16 px (niveau.gd), donc
	# on lit les rects D'ORIGINE des massifs + les solides non scindés
	# (glace, petits rebords). Les colonnes seules ne dépassent jamais 70 px.
	var supports: Array = []
	for m in _cerveau.massifs:
		var rm: Rect2 = m["r"]
		if rm.size.x > 70.0:
			supports.append(rm)
	for s in _cerveau.solides:
		var r: Rect2 = s["r"]
		if r.size.x > 70.0:
			supports.append(r)
	if supports.is_empty():
		return
	supports.sort_custom(func(a, b): return a.position.x < b.position.x)
	var k := 0
	for si in range(supports.size()):
		if k >= 6:
			break
		if si % 2 != 0:
			continue
		var r: Rect2 = supports[si]
		var g := r.position.x * 0.173 + r.position.y * 0.311
		var tex: Texture2D = texs[k % texs.size()]
		var s3 := Sprite3D.new()
		s3.name = "Creature%d" % k
		s3.texture = tex
		var tsz: Vector2 = tex.get_size()
		var hh := 1.15 + Utl.hachoir(g * 3.7) * 0.75
		s3.pixel_size = hh / tsz.y
		s3.material_override = _mat_unshade(tex, Color(1.0, 1.0, 1.0, 1.0))
		s3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xx := (r.position.x + r.size.x *
			(0.15 + 0.7 * Utl.hachoir(g * 5.3))) / PXU
		var yy := -r.position.y / PXU + hh * 0.42
		var zz := -7.0 - Utl.hachoir(g * 2.9) * 4.0
		s3.position = Vector3(xx, yy, zz)
		if Utl.hachoir(g * 9.1) > 0.5:
			s3.scale.x = -1.0
		_monde.add_child(s3)
		_vivant.append({"node": s3, "base_y": yy,
			"ph": Utl.hachoir(g * 11.3) * TAU,
			"sp": 0.9 + Utl.hachoir(g * 13.7) * 0.8,
			"amp": 0.06 + Utl.hachoir(g * 17.1) * 0.08,
			"sx": s3.scale.x})
		k += 1

func _creer_spores_ambiantes() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := _mat_unshade(Tex3DScript.halo(64, 0.7),
		Color(1.0, 1.0, 1.0, 1.0), true)
	_mm_spores = _creer_multimesh(quad, mat, "SporesAmbiantes", 56)
	_spore_params.clear()
	var lw := maxf(float(_cerveau.largeur) / PXU, 96.0)
	var or_col := Utl.hc("#ffd9a0")
	var cy_col := Utl.hc("#7fe8e0")
	for i in 56:
		var g := float(i) * 1.618
		var xx := Utl.hachoir(g * 3.1) * lw
		# _y_profil : x monde → y monde (négatif vers le bas) ; repli sous
		# le plan de jeu si le x tombe dans un vide non profilé
		var yy := _y_profil(xx, -60.0) + 0.8 \
			+ Utl.hachoir(g * 7.7) * 4.5
		var zz := -1.5 - Utl.hachoir(g * 5.9) * 4.5
		_spore_params.append({"x": xx, "y": yy, "z": zz,
			"ph": Utl.hachoir(g * 2.3) * TAU,
			"sp": 0.5 + Utl.hachoir(g * 4.1) * 0.7,
			"tw": 0.8 + Utl.hachoir(g * 6.3) * 1.2,
			# lisibilité : halo trop petit/discret noyait dans la roche
			"sc": 0.38 + Utl.hachoir(g * 8.9) * 0.42,
			"col": or_col if Utl.hachoir(g * 10.1) > 0.35 else cy_col})

# LOT A3 — strate douce : bande ondulée (sinus le long de x) à bords
# verticaux en dégradé d'alpha (0 → a1 → 0), en 6 segments. Remplace
# les quads tendus à bords durs qui lisaient « barres horizontales ».
# Si st_tex != null, la bande va dans le mesh texturé (sinon mesh uni).
func _strate_douce(st: SurfaceTool, st_tex: SurfaceTool, x0: float,
		x1: float, ya: float, ybb: float, a1: float, tint: Color,
		zt: float, off: float, period: float, g0: float, j: int) -> void:
	var c0 := Color(tint.r, tint.g, tint.b, 0.0)
	var cm := Color(tint.r, tint.g, tint.b, a1)
	var nseg := 6
	for sg in nseg:
		var xa := lerpf(x0, x1, float(sg) / float(nseg))
		var xb := lerpf(x0, x1, float(sg + 1) / float(nseg))
		var wa := sin(xa * 0.45 + g0 + float(j) * 1.31) * 0.12
		var wb := sin(xb * 0.45 + g0 + float(j) * 1.31) * 0.12
		var ya0 := ya + wa
		var yb0 := ybb + wb
		# 4 rangées : bord haut fondu → crête → bord bas fondu
		var rows: Array = [[ya0 + 0.16, c0], [ya0, cm],
			[yb0, cm], [yb0 - 0.16, c0]]
		for q in 2:
			var r0v: Array = rows[q * 2]
			var r1v: Array = rows[q * 2 + 1]
			var tri: Array = [
				[xa, r0v[0], r0v[1]], [xa, r1v[0], r1v[1]],
				[xb, r1v[0], r1v[1]],
				[xa, r0v[0], r0v[1]], [xb, r1v[0], r1v[1]],
				[xb, r0v[0], r0v[1]]]
			for tv in tri:
				var p3 := Vector3(float(tv[0]), float(tv[1]), zt)
				var cc: Color = tv[2]
				if st_tex != null:
					st_tex.set_color(cc)
					st_tex.set_uv(Vector2((p3.x * PXU + off) / period,
						(-p3.y * PXU + off * 0.7) / period))
					st_tex.add_vertex(p3)
				else:
					st.set_color(cc)
					st.add_vertex(p3)

func _creer_rim_joueur() -> void:
	_lum_rim = OmniLight3D.new()
	_lum_rim.name = "RimChaud"
	_lum_rim.light_color = Utl.hc("#ffd9a0")
	_lum_rim.light_energy = 0.55
	_lum_rim.omni_range = 6.0
	_lum_rim.shadow_enabled = false
	_monde.add_child(_lum_rim)

func _maj_monde_vivant(_delta: float) -> void:
	# §6.3 : les créatures ne sont plus des décors immobiles — elles
	# perçoivent Jacques : orientation vers lui, alerte (bob plus vif),
	# recroqueviment en approchant. Phase ACCUMULÉE (pas de saut de
	# phase quand la fréquence d'alerte varie image après image).
	var px_j := -9999.0
	if _cerveau.joueur != null:
		px_j = (float(_cerveau.joueur.x) \
			+ float(Donnees.pw) * 0.5) / PXU
	for v in _vivant:
		var n: Node3D = v["node"]
		var cxn := float(n.position.x)
		var alerte := clampf(1.0 - absf(px_j - cxn) / 9.0, 0.0, 1.0)
		# s'oriente vers le joueur (flip lissé ; l'amplitude ne traverse
		# jamais zéro complètement — le quad ne disparaît pas)
		var vers := 1.0 if px_j > cxn else -1.0
		var sx := lerpf(float(v["sx"]), vers, minf(1.0, _delta * 5.0))
		if absf(sx) < 0.12:
			sx = vers * 0.12
		v["sx"] = sx
		n.scale.x = sx
		v["ph"] = float(v["ph"]) + float(v["sp"]) \
			* (1.0 + alerte * 1.2) * _delta
		n.position.y = float(v["base_y"]) + \
			sin(float(v["ph"])) * float(v["amp"]) \
			* (1.0 + alerte * 0.8) - alerte * 0.22
		n.rotation.z = sin(float(v["ph"]) * 0.7) * 0.05
	if _mm_spores != null:
		for i in _spore_params.size():
			var s: Dictionary = _spore_params[i]
			var yy := float(s["y"]) + \
				sin(tps * float(s["sp"]) + float(s["ph"])) * 0.35
			var xx := float(s["x"]) + sin(tps * 0.31 + float(s["ph"])) * 0.5
			# scintillement DOUX (§6.1) : sin COMPLET décalé, l'alpha ne
			# descend jamais à 0 — l'ancien max(0,sin) faisait disparaître
			# puis réapparaître les spores (« le fond scintille par moment »)
			var tw := 0.62 + 0.38 * sin(tps * float(s["tw"]) * 0.5 \
				+ float(s["ph"]) * 1.7)
			var sc := float(s["sc"]) * (0.9 + 0.1 * tw)
			_mm_spores.set_instance_transform(i, Transform3D(Basis(),
				Vector3(xx, yy, float(s["z"]))).scaled_local(
				Vector3(sc, sc, 1.0)))
			var c: Color = s["col"]
			_mm_spores.set_instance_color(i, Color(c.r, c.g, c.b, tw * 0.55))
	if _lum_rim != null and _cerveau.joueur != null:
		var j: Node2D = _cerveau.joueur
		# RimChaud DERRIÈRE le joueur (z -1.7 au lieu de +2.2) : placé
		# devant (côté caméra) il sur-exposait la peau crème de Jacques
		# jusqu'au blanc (visage sans yeux lisibles). Derrière, il fait un
		# vrai rim chaud sur les épaules/cheveux sans toucher le visage.
		# Helper 3D modifié pour le rendu Jacques — consigné au journal.
		_lum_rim.position = Vector3(
			(float(j.x) + float(Donnees.pw) * 0.5) / PXU + 1.6,
			-(float(j.y) + float(Donnees.ph) * 0.5) / PXU + 0.9, -1.7)

func _creer_joueur() -> void:
	_joueur3d = Joueur3DScript.new()
	_joueur3d.name = "Joueur3D"
	_monde.add_child(_joueur3d)
	_joueur3d.construire(_cerveau.joueur)
	# LOT A — intégrer Jacques à l'éclairage de la scène : teinte ambiante
	# de la zone sur ses planches (chaude à l'aube, froide la nuit). Le
	# joueur est unshaded ; sans ce multipliateur il « flottait » hors du
	# lighting du décor (audit 2.5D).
	var th: Dictionary = _cerveau.theme
	var amb := Utl.melanger(Color(1.0, 1.0, 1.0),
		Utl.hc(th.get("lum", "#ffffff")), 0.22)
	_joueur3d.teinter(amb)

func _maj_joueur(delta: float) -> void:
	if _joueur3d != null:
		_joueur3d.miroir(delta)