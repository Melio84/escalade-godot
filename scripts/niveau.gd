extends Node2D
# ============================================================
# Niveau — construit la scène de jeu depuis data/niveaux.json
# (données exportées du projet web : aucune duplication).
#
# Portage fidèle de la boucle de js/game.js : pas de simulation à
# 120 Hz, freeze du dash, caméra lissée avec look-ahead et clamp,
# screen shake, mort/respawn, chrono, haricots.
#
# Note « salles » : la sortie du niveau est une PORTE DE LUMIÈRE
# (ex-drapeau) ; au contact, un voile coulissant traverse l'écran et
# la salle suivante (ou le bilan) apparaît — continuité demanded par
# l'utilisateur. En phase 1 le niveau I est une salle unique : la
# transition mène au bilan, l'architecture est prête pour du
# multi-salles en phase 2.
# ============================================================

signal haricots_changes(pris: int, total: int)
signal chrono_change(temps: float)
signal niveau_fin(stats: Dictionary)
signal pause_demandee()
signal plan_eveille(plan: Node2D)

const JoueurScript := preload("res://scripts/joueur.gd")
const FondScript := preload("res://scripts/fond.gd")
const FalaiseScript := preload("res://scripts/falaise.gd")
const PlanHaricotScript := preload("res://scripts/plan_haricot.gd")

var donnees_niveau: Dictionary = {}
var theme: Dictionary = {}
var largeur := 2000.0
var hauteur := 1000.0

var solides: Array = []       # [{r: Rect2, glace: bool, org: bool}]
var massifs: Array = []       # [{r, toits, colonnes, graine}] terrain organique
var piques: Array = []        # [{r: Rect2, coupe: String}]
var haricots: Array = []      # [{pos: Vector2, pris: bool, phase: float}]
var interrupteurs: Array = [] # [{pos: Vector2, id: String, actif: bool}] nœuds de vigne (mécanique IX)
var plans: Array = []         # [PlanHaricot]
var point_respawn: Vector2 = Vector2.ZERO
var sortie_rect := Rect2()

var joueur: Node2D
var cam: Camera2D
var cam_x := 0.0
var cam_y := 0.0
var shake := 0.0
var freeze := 0.0
var flash_rouge := 0.0
var temps_niveau := 0.0
var morts := 0
var haricots_pris := 0
var etat := "jeu"             # jeu | pause | transition | fini
var demarrage_auto := true    # false quand le menu principal gère le lancement
var decor_2d := true          # false en mode 2.5D : le Fond 2D (CanvasLayers)
                              # est omis — la scène parallèle fournit son propre
                              # ciel/parallaxe. Aucun impact sur la simulation.
var tps := 0.0

# --- overlays (CanvasLayers créés en code) ---
var cl_overlays: CanvasLayer
var rect_flash: ColorRect
var rect_fondu: ColorRect
var voile: ColorRect          # voile coulissant de transition

# --- particules manuelles (comme le web : parts[]) ---
var parts: Array = []

# --- porte de lumière ---
var t_porte := 0.0
var mote_porte: Array = []

func _ready() -> void:
	# chargement automatique (jeu direct) ; si le menu principal est actif
	# (main.gd), il lance lui-même le niveau via charger_niveau().
	if demarrage_auto:
		charger_niveau("eveil")

func charger_niveau(id: String) -> void:
	donnees_niveau = Donnees.niveau_par_id(id)
	if donnees_niveau.is_empty():
		push_error("Niveau inconnu : " + id)
		return
	theme = Donnees.ambiance_du_theme(donnees_niveau.get("theme", "montagne"))
	Donnees.theme_courant = theme
	largeur = float(donnees_niveau.get("w", 2000))
	hauteur = float(donnees_niveau.get("h", 1000))

	# ---- solides ----
	solides.clear()
	for s in donnees_niveau.get("solides", []):
		solides.append({
			"r": Rect2(float(s["x"]), float(s["y"]), float(s["w"]), float(s["h"])),
			"glace": bool(s.get("glace", false)),
		})

	# ---- terrain organique (style « roche ») : chaque plateforme est
	# scindée en colonnes de 16 px dont le toit suit une courbe ondulée —
	# la hitbox épouse la silhouette visible (demande utilisateur :
	# rochers naturels, plateformes non horizontales). Les thèmes
	# « châteaux » (autres styles) restent plats. ----
	massifs.clear()
	if String(theme.get("style", "")) == "roche":
		var solides_org: Array = []
		for s in solides:
			var r_org: Rect2 = s["r"]
			var eligible := (not bool(s.get("glace", false))) \
				and r_org.size.x >= 110.0 and r_org.size.y >= 60.0
			if not eligible:
				solides_org.append(s)
				continue
			var m := _scinder_massif(r_org)
			for col in m["colonnes"]:
				col["org"] = true
				solides_org.append(col)
			massifs.append(m)
		solides = solides_org

	# ---- piques ----
	piques.clear()
	for p in donnees_niveau.get("piques", []):
		piques.append({
			"r": Rect2(float(p["x"]), float(p["y"]), float(p["w"]), float(p["h"])),
			"coupe": p.get("coupe", ""),
		})

	# ---- nœuds de vigne dorés (interrupteurs, mécanique IX) ----
	# État des coupes REMIS À ZÉRO au chargement du niveau (conservé au
	# respawn, comme niveauEtat.coupes du web) — d'où le clear sur joueur.
	interrupteurs.clear()
	for it in donnees_niveau.get("interrupteurs", []):
		interrupteurs.append({"pos": Vector2(float(it["x"]), float(it["y"])),
			"id": String(it["id"]), "actif": false})
	if joueur:
		joueur.coupe.clear()

	# ---- vents (mécanique VIII, absente en phase 1 mais portée) ----
	var vents: Array = []
	for v in donnees_niveau.get("vents", []):
		vents.append({
			"r": Rect2(float(v["x"]), float(v["y"]), float(v["w"]), float(v["h"])),
			"pus": float(v["pus"]),
			"rafale": v.get("rafale", {}),
		})

	# ---- haricots (état frais, comme etatNiveauFrais) ----
	haricots.clear()
	var i := 0
	for e in donnees_niveau.get("etoiles", []):
		haricots.append({"pos": Vector2(float(e["x"]), float(e["y"])),
			"pris": false, "phase": float(i) * 0.7})
		i += 1
	haricots_pris = 0
	haricots_changes.emit(0, haricots.size())

	# ---- plans de haricots magiques (checkpoints) ----
	for c in plans:
		c.queue_free()
	plans.clear()
	for c in donnees_niveau.get("checkpoints", []):
		var plan: Node2D = PlanHaricotScript.new()
		add_child(plan)
		plan.position_plan = Vector2(float(c["x"]), float(c["y"]))
		plans.append(plan)

	# ---- sortie : la zone du drapeau devient une porte de lumière ----
	var d: Dictionary = donnees_niveau.get("drapeau", {})
	if d.is_empty():
		sortie_rect = Rect2()
	else:
		sortie_rect = Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"]))

	# ---- joueur ----
	if joueur == null:
		joueur = JoueurScript.new()
		joueur.name = "Joueur"
		add_child(joueur)
		joueur.dash_lance.connect(_sur_dash_lance)
		joueur.haricot_pris.connect(_sur_haricot_pris)
		joueur.joueur_mort.connect(_sur_mort)
		joueur.niveau_termine.connect(_sur_sortie)
		joueur.atterrissage_effectue.connect(_sur_atterrissage)
		joueur.noeud_coupe.connect(_sur_noeud_coupe)
	joueur.set_meta("haricots", haricots)
	joueur.configurer(solides, piques, hauteur, sortie_rect)
	joueur.vents = vents
	joueur.interrupteurs = interrupteurs
	joueur.temps_niveau = 0.0

	# ---- caméra ----
	if cam == null:
		cam = Camera2D.new()
		cam.name = "Caméra"
		add_child(cam)
	var sp: Dictionary = donnees_niveau.get("spawn", {"x": 60.0, "y": 738.0})
	point_respawn = Vector2(float(sp["x"]), float(sp["y"]))
	joueur.reinitialiser(point_respawn.x, point_respawn.y)
	cam_x = Utl.clampf(joueur.x + Donnees.pw * 0.5 - Donnees.vw * 0.5,
		0.0, max(0.0, largeur - Donnees.vw))
	cam_y = Utl.clampf(joueur.y + Donnees.ph * 0.5 - Donnees.vh * 0.5 - 40.0,
		-100.0, max(-100.0, hauteur - Donnees.vh + 60.0))
	# cam_x/cam_y = coin haut-gauche de la vue (comme le web) ;
	# cam.position = CENTRE de la vue → offset demi-viewport
	cam.position = Vector2(cam_x, cam_y) + Vector2(Donnees.vw * 0.5, Donnees.vh * 0.5)

	# ---- décor parallaxe ----
	# Mode 2.5D (decor_2d=false) : le Fond 2D n'est pas créé — ses
	# CanvasLayers ignoreraient la visibilité du cerveau et recuvriraient
	# la vue 3D. La simulation est inchangée (le Fond est purement
	# décoratif et verrouillé à l'écran).
	var ancien_fond = get_node_or_null("Fond")
	if ancien_fond:
		ancien_fond.queue_free()
	var fond: Node2D = null
	if decor_2d:
		fond = FondScript.new()
		fond.name = "Fond"
		add_child(fond)
		fond.construire(theme, largeur, hauteur, cam)
		fond.z_index = -10

	# ---- falaise : paroi proche (parallaxe 0,90) + crevasses dans les vides
	# + feuillages de premier plan (le joueur passe derrière). Thèmes avec
	# « falaise »: true. ----
	for nom_old in ["Falaise", "FalaiseAvant"]:
		var ancien: Node = get_node_or_null(nom_old)
		if ancien:
			ancien.queue_free()
	if bool(theme.get("falaise", false)):
		var rects_bruts: Array = []
		for s in donnees_niveau.get("solides", []):
			rects_bruts.append(Rect2(float(s["x"]), float(s["y"]),
				float(s["w"]), float(s["h"])))
		var mur: Node2D = FalaiseScript.new()
		mur.name = "Falaise"
		add_child(mur)
		mur.construire(rects_bruts, largeur, hauteur, theme, cam, "mur")
		var avant: Node2D = FalaiseScript.new()
		avant.name = "FalaiseAvant"
		add_child(avant)
		avant.construire(rects_bruts, largeur, hauteur, theme, cam, "avant")

	# ---- overlays ----
	if cl_overlays == null:
		_creer_overlays()
	# FIX bug « écran vide » : à la fin d'un niveau, le voile coulissant de
	# transition (_sur_sortie) reste à position.x = 0 — il RECUBRE tout
	# l'écran. Sans remise à zéro, le niveau suivant (ou « Rejouer ») s'affiche
	# derrière un voile opaque → écran vide signalé par l'utilisateur.
	voile.color = Utl.hc(theme.get("prof", "#160a18"))
	voile.position = Vector2(Donnees.vw, 0.0)   # hors écran à droite
	temps_niveau = 0.0
	morts = 0
	shake = 0.0
	freeze = 0.0
	etat = "jeu"
	# fondu d'entrée : le niveau se révèle (comme lancerFondu du web)
	rect_fondu.color = Color(0.02, 0.02, 0.05, 1.0)
	var tw := create_tween()
	tw.tween_property(rect_fondu, "color:a", 0.0, 0.55)

# positionne le joueur et claque la caméra (captures ciblées, debug)
func placer_joueur_debug(px: float, py: float) -> void:
	joueur.reinitialiser(px, py)
	cam_x = Utl.clampf(px + Donnees.pw * 0.5 - Donnees.vw * 0.5,
		0.0, max(0.0, largeur - Donnees.vw))
	cam_y = Utl.clampf(py + Donnees.ph * 0.5 - Donnees.vh * 0.5 - 40.0,
		-100.0, max(-100.0, hauteur - Donnees.vh + 60.0))
	cam.position = Vector2(cam_x, cam_y) + Vector2(Donnees.vw * 0.5, Donnees.vh * 0.5)

func _creer_overlays() -> void:
	cl_overlays = CanvasLayer.new()
	cl_overlays.layer = 8
	add_child(cl_overlays)
	# flash rouge à la mort
	rect_flash = ColorRect.new()
	rect_flash.color = Color(1.0, 0.2, 0.25, 0.0)
	rect_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl_overlays.add_child(rect_flash)
	# fondu noir (entrée / respawn)
	rect_fondu = ColorRect.new()
	rect_fondu.color = Color(0.02, 0.02, 0.05, 1.0)
	rect_fondu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect_fondu.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl_overlays.add_child(rect_fondu)
	# voile coulissant de transition (écran qui glisse d'une salle à l'autre)
	voile = ColorRect.new()
	voile.color = Utl.hc(theme.get("prof", "#160a18"))
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile.size = Vector2(Donnees.vw, Donnees.vh)
	voile.position = Vector2(Donnees.vw, 0.0)   # hors écran à droite
	cl_overlays.add_child(voile)

# ============================================================
# Boucle : pas fixe 120 Hz (physics_ticks_per_second = 120)
# ============================================================

func _physics_process(delta: float) -> void:
	# menu principal : aucun niveau chargé, rien ne tourne
	if donnees_niveau.is_empty():
		return
	# pause : tout se fige, le chrono s'arrête
	if Entrees.consommer_appui("pause"):
		if etat == "jeu" or etat == "pause":
			etat = "pause" if etat == "jeu" else "jeu"
			pause_demandee.emit()
			get_tree().paused = false
	if etat != "jeu":
		return

	# hitstop du dash : la simulation se met en pause une fraction de seconde
	if freeze > 0.0:
		freeze -= delta
		return

	tps += delta
	temps_niveau += delta
	joueur.temps_niveau = temps_niveau

	if joueur.mort:
		joueur.mort_t += delta
		if joueur.mort_t > 0.9:
			_respawn(true)
	else:
		joueur.pas_simulation(delta)

	# invites d'activation des plans (proimité + pieds au sol)
	var centre_j := Vector2(joueur.x + Donnees.pw * 0.5, joueur.y + Donnees.ph * 0.5)
	for plan in plans:
		plan.afficher_invite = (not plan.actif) and plan.est_proche(centre_j, joueur.au_sol)

	# activation des plans de haricots magiques : touche ACTION,
	# pieds au sol, à proximité (option « checkpoints » des paramètres)
	if bool(Sauvegarde.options.get("checkpoints", true)) \
			and Entrees.appui_en_attente("action"):
		var centre := centre_j
		for plan in plans:
			if not plan.actif and plan.est_proche(centre, joueur.au_sol):
				Entrees.consommer_appui("action")
				plan.activer()
				point_respawn = Vector2(plan.position_plan.x,
					plan.position_plan.y - Donnees.ph)
				_explosion(Vector2(plan.position_plan.x, plan.position_plan.y - 16.0),
					Color("#7CFFB2"), 20)
				shake = max(shake, 0.25)
				plan_eveille.emit(plan)
				break

	# particules
	_maj_particules(delta)
	t_porte += delta
	_maj_motes_porte(delta)

	# caméra (lissée, look-ahead, clamp — portage de updateJeu)
	var tx := Utl.clampf(joueur.x + Donnees.pw * 0.5 + float(joueur.face) * 26.0
		- Donnees.vw * 0.5, 0.0, max(0.0, largeur - Donnees.vw))
	var ty := Utl.clampf(joueur.y + Donnees.ph * 0.5 - Donnees.vh * 0.5 - 40.0,
		-100.0, max(-100.0, hauteur - Donnees.vh + 60.0))
	cam_x = lerp(cam_x, tx, min(1.0, delta * 6.0))
	cam_y = lerp(cam_y, ty, min(1.0, delta * 6.0))
	shake = max(0.0, shake - delta * 2.2)
	var sx := (randf() - 0.5) * shake * 14.0
	var sy := (randf() - 0.5) * shake * 14.0
	# cam_x/cam_y = coin haut-gauche ; cam.position = centre → + demi-viewport
	cam.position = Vector2(cam_x + sx, cam_y + sy) + Vector2(Donnees.vw * 0.5, Donnees.vh * 0.5)
	cam.reset_physics_interpolation()

	# flash rouge décroissant
	flash_rouge = max(0.0, flash_rouge - delta * 2.5)
	rect_flash.color = Color(1.0, 0.2, 0.25, flash_rouge * 0.5)

	chrono_change.emit(temps_niveau)
	queue_redraw()

# ---- signaux du joueur ----

func _sur_dash_lance(pos: Vector2) -> void:
	freeze = float(Donnees.phys["dashStop"])
	shake = max(shake, 0.35)
	_explosion(pos, Color("#8be0ff"), 10)
	_etincelles_dash(pos)

# Étincelles directionnelles du dash : gerbe douce projetée dans l'axe
# opposé au déplacement, durée courte, halos qui grossissent en fondu.
func _etincelles_dash(pos: Vector2) -> void:
	var j := joueur
	var dx: float = j.dash_dx
	var dy: float = j.dash_dy
	for i in 12:
		var a := randf() * TAU
		var v := 90.0 + randf() * 200.0
		# biais dans l'axe opposé au dash + dérive tangentielle
		var vel := Vector2(-dx, -dy) * v \
			+ Vector2(cos(a), sin(a)).rotated(atan2(-dy, -dx)) * v * 0.35
		parts.append({
			"pos": pos + Vector2(randf() - 0.5, randf() - 0.5) * 6.0,
			"vel": vel,
			"vie": 0.0, "duree": 0.28 + randf() * 0.30,
			"r": 1.8 + randf() * 3.2,
			"col": Color("#dff2ff" if i % 3 != 0 else "#ffd9a0"),
		})

func _sur_atterrissage(pos: Vector2, vy: float, vx: float) -> void:
	var force := clampf(vy / 700.0, 0.0, 1.6)
	_poussiere(pos, clampi(int(7.0 + force * 10.0), 7, 20), sign(vx))
	if vy > 350.0:
		_pouff_aterrissage(pos, force)
	if vy > 500.0:
		shake = max(shake, 0.25)

# Pouff large et rasant à l'atterrissage : nuage bas qui s'étale
# horizontalement avant de se dissoudre (poussière chaude).
func _pouff_aterrissage(pos: Vector2, force: float) -> void:
	for i in 9:
		var cote := 1.0 if i % 2 == 0 else -1.0
		parts.append({
			"pos": pos + Vector2((randf() - 0.5) * 10.0, -2.0),
			"vel": Vector2(cote * (30.0 + randf() * 55.0) * (0.6 + force),
				-8.0 - randf() * 18.0),
			"vie": 0.0, "duree": 0.7 + randf() * 0.5,
			"r": 4.0 + randf() * 4.5 + force * 2.0,
			"col": Color("#e9cba6"),
		})

func _sur_haricot_pris(pos: Vector2) -> void:
	haricots_pris += 1
	_explosion(pos, Color("#ffd75e"), 14)
	haricots_changes.emit(haricots_pris, haricots.size())

# Nœud de vigne touché (mécanique IX) : double explosion verte/or +
# shake — identique au feedback du web (explosion #7CFFB2 ×18, #ffd75e ×10).
func _sur_noeud_coupe(pos: Vector2) -> void:
	_explosion(pos, Color("#7CFFB2"), 18)
	_explosion(pos, Color("#ffd75e"), 10)
	shake = max(shake, 0.25)
	queue_redraw()

func _sur_mort(_causes: String) -> void:
	if joueur.mort or joueur.gagne:
		return
	joueur.mort = true
	joueur.mort_t = 0.0
	flash_rouge = 0.5
	var centre := Vector2(joueur.x + Donnees.pw * 0.5, joueur.y + Donnees.ph * 0.5)
	_explosion(centre, Color("#ff5b6a"), 26)
	_explosion(centre, Color.WHITE, 8)
	shake = 0.7
	joueur.queue_redraw()

func _sur_sortie() -> void:
	# la porte de lumière : explosion dorée, puis voile coulissant → bilan
	_explosion(Vector2(sortie_rect.get_center().x, sortie_rect.get_center().y),
		Color("#ffd75e"), 40)
	shake = 0.6
	Sauvegarde.enregistrer_record(donnees_niveau.get("id", ""),
		temps_niveau, morts, haricots_pris)
	etat = "transition"
	var tw := create_tween()
	tw.tween_property(voile, "position:x", 0.0, 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		etat = "fini"
		niveau_fin.emit({
			"id": donnees_niveau.get("id", ""),
			"nom": donnees_niveau.get("nom", ""),
			"temps": temps_niveau,
			"morts": morts,
			"haricots": haricots_pris,
			"total_haricots": haricots.size(),
			"par_temps": float(donnees_niveau.get("parTemps", 0)),
		}))

func _respawn(defaillante: bool) -> void:
	joueur.reinitialiser(point_respawn.x, point_respawn.y)
	if defaillante:
		morts += 1
		shake = 0.7
		# fondu court pour cacher le saut (comme lancerFondu(0.4) du web)
		rect_fondu.color = Color(0.02, 0.02, 0.05, 1.0)
		var tw := create_tween()
		tw.tween_property(rect_fondu, "color:a", 0.0, 0.4)

# ============================================================
# Particules manuelles (portage de poussiere/explosion du web)
# ============================================================

func _poussiere(pos: Vector2, n: int, dir: float) -> void:
	# poussière chaude rasante (cohérence palette aube), dérive lente
	for i in n:
		parts.append({
			"pos": pos,
			"vel": Vector2((randf() - 0.5) * 55.0 - dir * 26.0, -randf() * 42.0),
			"vie": 0.0, "duree": 0.55 + randf() * 0.5,
			"r": 2.2 + randf() * 3.6,
			"col": Color("#e9cba6"),
		})

func _explosion(pos: Vector2, col: Color, n: int) -> void:
	for i in n:
		var a := randf() * TAU
		var v := 60.0 + randf() * 260.0
		parts.append({
			"pos": pos,
			"vel": Vector2(cos(a) * v, sin(a) * v - 60.0),
			"vie": 0.0, "duree": 0.5 + randf() * 0.5,
			"r": 1.5 + randf() * 3.0,
			"col": col,
		})

func _maj_particules(delta: float) -> void:
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		p["vie"] += delta
		if p["vie"] > p["duree"]:
			parts.remove_at(i)
			continue
		p["vel"].y += 150.0 * delta
		p["vel"] *= 1.0 - 1.6 * delta
		p["pos"] += p["vel"] * delta

func _maj_motes_porte(delta: float) -> void:
	# motes dorées qui montent autour de la porte de lumière
	if sortie_rect.size != Vector2.ZERO and randf() < delta * 8.0:
		mote_porte.append({
			"pos": Vector2(sortie_rect.position.x + randf() * sortie_rect.size.x,
				sortie_rect.end.y - randf() * 8.0),
			"vel": Vector2((randf() - 0.5) * 8.0, -14.0 - randf() * 10.0),
			"vie": 0.0, "duree": 1.6 + randf(),
		})
	for i in range(mote_porte.size() - 1, -1, -1):
		var m: Dictionary = mote_porte[i]
		m["vie"] += delta
		if m["vie"] > m["duree"]:
			mote_porte.remove_at(i)
			continue
		m["pos"] += m["vel"] * delta

# ============================================================
# Rendu du plan de jeu (d'après plateformeLisse / ronceLisse /
# drapeauLisse de rendu_peinture.js — courbes, dégradés, halos)
# ============================================================

var _tex_bandes: ImageTexture
var _tex_halo_or: ImageTexture
var _tex_halo_vert: ImageTexture
var _tex_particule: ImageTexture
var _tex_feve: Texture2D = null
var _tex_mousse: ImageTexture
var _tex_ao: ImageTexture
var _tex_grad: ImageTexture
var _tex_halo_droit: ImageTexture
var _tex_roche: Texture2D   # bruit minéral procédural doux (REFONTE DA)

func _draw() -> void:
	if donnees_niveau.is_empty():
		return   # menu principal : aucun niveau chargé
	var col_corps := Utl.hc(theme.get("corps", "#2a1a33"))
	var col_bord := Utl.hc(theme.get("bord", "#e8a05a"))
	var col_prof := Utl.hc(theme.get("prof", "#160a18"))
	var col_lum := Utl.hc(theme.get("lum", "#ffc08a"))
	if _tex_bandes == null:
		_tex_bandes = TexProc.bande_degrade(Color(0, 0, 0, 1.0), 0.55)
		_tex_halo_or = TexProc.halo(48, 0.8)
		_tex_halo_vert = TexProc.halo(36, 0.8)
		_tex_mousse = TexProc.bande_degrade(col_bord, 0.5)
		_tex_ao = TexProc.bande_degrade(Color(0, 0, 0, 1.0), 0.26)
		# corps : roche réchauffée vers le soleil → silhouette qui s'enfonce
		# (DA aube : plus de gris délavé, la masse dialogue avec le ciel)
		_tex_grad = TexProc.degrade_3_couleurs(
			Utl.melanger(col_corps, col_lum, 0.16),
			Utl.assombrir(col_corps, 0.18),
			Utl.assombrir(col_prof, 0.40), 0.45)
		# halo solaire : dégradé horizontal lissé (zéro seam, vs les 14
		# bandes draw_rect qui quadrillait la roche)
		_tex_halo_droit = TexProc.degrade_horizontal(0.05)
		# REFONTE DA « silhouette d'aube » : la matière minérale est un
		# bruit procédural DOUX (peint à la main en code). Les photos
		# calcaires (Poly Haven / ambientCG) sont supprimées : leur grain
		# photographic salissait l'image et cassait la cohérence lumière.
		_tex_roche = TexProc.bruit_roche(256, 0.10)
		# particules : puff radial doux (plus de cercle dur)
		_tex_particule = TexProc.halo(24, 0.9)
		# sprite « fève de haricot » dorée (lumière rasante d'aube)
		if ResourceLoader.exists("res://assets/textures/haricot_feve.png"):
			_tex_feve = load("res://assets/textures/haricot_feve.png")

	# ---- structures porteuses : la matière continue derrière les
	# plateformes (massif rocheux sous les plateformes volantes) ----
	for s in solides:
		if s.get("org", false):
			continue
		var r: Rect2 = s["r"]
		if r.size.y > 60.0:
			continue    # les blocs hauts sont déjà des massifs
		var prof_fond := Utl.assombrir(col_corps, 0.35)
		var pts := PackedVector2Array([
			Vector2(r.position.x + 4.0, r.end.y - 2.0),
			Vector2(r.position.x + r.size.x * 0.22, r.end.y + 46.0),
			Vector2(r.position.x + r.size.x * 0.5, r.end.y + 62.0),
			Vector2(r.position.x + r.size.x * 0.78, r.end.y + 46.0),
			Vector2(r.position.x + r.size.x - 4.0, r.end.y - 2.0),
		])
		draw_polygon(pts, PackedColorArray([
			Color(prof_fond.r, prof_fond.g, prof_fond.b, 0.85),
			Color(prof_fond.r, prof_fond.g, prof_fond.b, 0.85),
			Color(prof_fond.r, prof_fond.g, prof_fond.b, 0.85),
			Color(prof_fond.r, prof_fond.g, prof_fond.b, 0.85),
			Color(prof_fond.r, prof_fond.g, prof_fond.b, 0.85)]))

	# ---- massifs organiques (terrain « roche ») ----
	for m in massifs:
		_dessiner_massif(m, col_corps, col_bord, col_prof, col_lum)

	# ---- plateformes (portage fidèle de plateformeLisse) ----
	var idx := 0
	for s in solides:
		if s.get("org", false):
			continue
		idx += 1
		_dessiner_plateforme(s["r"], bool(s.get("glace", false)),
			col_corps, col_bord, col_prof, col_lum, idx)

	# ---- piques : rangées de triangles sombres, pointes avertissantes ----
	for p in piques:
		if p.get("coupe", "") != "" and joueur.coupe.get(p["coupe"], false):
			continue    # ronce coupée : plus mortelle (mécanique IX)
		var r: Rect2 = p["r"]
		var nb := maxi(1, int(r.size.x / 10.0))
		var pas := r.size.x / nb
		for k in nb:
			var x0 := r.position.x + k * pas
			var pts2 := PackedVector2Array([
				Vector2(x0, r.end.y),
				Vector2(x0 + pas * 0.5, r.position.y - 2.0),
				Vector2(x0 + pas, r.end.y),
			])
			draw_polygon(pts2, PackedColorArray([
				Utl.hc("#3a1d2e"), Utl.hc("#3a1d2e"), Utl.hc("#3a1d2e")]))
			# pointe claire : le danger se lit d'un coup d'œil
			draw_circle(Vector2(x0 + pas * 0.5, r.position.y), 1.3,
				Color("#e06a7a", 0.9))

	# ---- haricots : fève dorée (sprite) qui flotte, halo (lumière = gameplay)
	for h in haricots:
		if h["pris"]:
			continue
		var pos: Vector2 = h["pos"]
		var flot := sin(tps * 2.0 + h["phase"]) * 3.0
		var c := pos + Vector2(0.0, flot)
		draw_texture_rect(_tex_halo_or, Rect2(c.x - 26.0, c.y - 26.0, 52, 52),
			false, Color(1.0, 0.84, 0.37, 0.26))
		# fève peinte à la main : graine dorée ovale (corps ambre, cœur
		# lumineux, spéculaire, liseré chaud) — plus lisible et « premium »
		# que le sprite photo qui ressemblait à une patate
		var rot: float = -0.35 + sin(tps * 1.1 + float(h["phase"])) * 0.22
		draw_set_transform(c, rot, Vector2.ONE)
		var ell := PackedVector2Array()
		var cols_ell := PackedColorArray()
		for j in 16:
			var a := TAU * float(j) / 16.0
			ell.append(Vector2(cos(a) * 9.5, sin(a) * 6.2))
			cols_ell.append(Color(0.62, 0.36, 0.14, 0.95))
		draw_polygon(ell, cols_ell)
		var ell2 := PackedVector2Array()
		var cols2 := PackedColorArray()
		for j in 16:
			var a2 := TAU * float(j) / 16.0
			ell2.append(Vector2(cos(a2) * 6.0 + 1.6, sin(a2) * 3.6 - 1.2))
			cols2.append(Color(1.0, 0.84, 0.37, 0.92))
		draw_polygon(ell2, cols2)
		# liseré chaud du corps (la lumière d'aube accroche la graine)
		draw_polyline(ell, Color(1.0, 0.72, 0.30, 0.35), 1.2, true)
		# spéculaire (côté soleil)
		draw_circle(Vector2(3.2, -2.2), 1.7, Color(1.0, 0.98, 0.88, 0.85))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# ---- nœuds de vigne dorés (interrupteurs) : orbe pulsant ----
	for it in interrupteurs:
		if it["actif"]:
			continue
		var posn: Vector2 = it["pos"]
		var puls := 0.75 + 0.25 * sin(tps * 4.0)
		draw_texture_rect(_tex_halo_or,
			Rect2(posn.x - 24.0, posn.y - 24.0, 48, 48), false,
			Color(1.0, 0.84, 0.37, 0.22 * puls))
		# vrille de vigne : deux arcs dorés qui enlacent l'orbe
		var rot := tps * 1.2
		var c1 := posn + Vector2(cos(rot), sin(rot)) * 10.5
		var c2 := posn - Vector2(cos(rot), sin(rot)) * 10.5
		draw_arc(c1, 3.2, 0.0, TAU, 10, Color(0.55, 0.85, 0.45, 0.55), 1.4, true)
		draw_arc(c2, 3.2, 0.0, TAU, 10, Color(0.55, 0.85, 0.45, 0.55), 1.4, true)
		# orbe : cœur blanc chaud, couronne ambre, liseré
		draw_circle(posn, 7.2, Color(1.0, 0.72, 0.30, 0.9))
		draw_circle(posn, 5.4, Color(1.0, 0.84, 0.37, 0.98))
		draw_circle(posn, 2.6, Color(1.0, 0.98, 0.88, 0.95))

	# ---- porte de lumière (ex-drapeau) ----
	if sortie_rect.size != Vector2.ZERO:
		_dessiner_porte(sortie_rect)

	# ---- motes de la porte ----
	for m in mote_porte:
		var a: float = 1.0 - (float(m["vie"]) / float(m["duree"]))
		draw_circle(m["pos"], 1.6, Color("#ffe090", a * 0.8))

	# ---- particules : bouffées radiales douces (aucun cercle dur) ----
	for p in parts:
		var t_p := clampf(float(p["vie"]) / float(p["duree"]), 0.0, 1.0)
		var alpha: float = (1.0 - t_p) * (1.0 - t_p)
		var col: Color = p["col"]
		var rr := float(p["r"]) * (1.0 + t_p * 0.9)
		draw_texture_rect(_tex_particule,
			Rect2(p["pos"].x - rr * 2.2, p["pos"].y - rr * 2.2,
				rr * 4.4, rr * 4.4),
			false, Color(col.r, col.g, col.b, alpha * 0.8))

	# ---- abysse : le vide est une ombre totale. En tombant, le joueur voit
	# le noir monter au lieu du dessous des blocs ou de l'image de fond ---
	var ab_y0 := hauteur - 280.0
	var pts_ab := PackedVector2Array([
		Vector2(-600.0, ab_y0),
		Vector2(-600.0, hauteur - 140.0),
		Vector2(-600.0, hauteur - 20.0),
		Vector2(-600.0, hauteur + 700.0),
		Vector2(largeur + 600.0, hauteur + 700.0),
		Vector2(largeur + 600.0, hauteur - 20.0),
		Vector2(largeur + 600.0, hauteur - 140.0),
		Vector2(largeur + 600.0, ab_y0)])
	var cols_ab := PackedColorArray([
		Color(0.02, 0.01, 0.03, 0.0),
		Color(0.01, 0.005, 0.02, 0.45),
		Color(0.0, 0.0, 0.0, 0.98),
		Color(0.0, 0.0, 0.0, 1.0),
		Color(0.0, 0.0, 0.0, 1.0),
		Color(0.0, 0.0, 0.0, 0.98),
		Color(0.01, 0.005, 0.02, 0.45),
		Color(0.02, 0.01, 0.03, 0.0)])
	draw_polygon(pts_ab, cols_ab)

# ============================================================
# Terrain organique « roche » : la plateforme devient une paroi de
# montagne — toit ondulé déterministe (2 octaves de sinusoïdes,
# enveloppe nulle aux bords pour préserver les hauteurs de saut
# conçues), collision en colonnes AABB fines épousant la courbe.
# ============================================================

func _scinder_massif(r: Rect2) -> Dictionary:
	var graine := r.position.x * 0.173 + r.position.y * 0.311
	var pas := 16.0
	var nb := maxi(3, int(r.size.x / pas))
	pas = r.size.x / float(nb)
	var f1 := 1.5 + Utl.hachoir(graine) * 1.2
	var f2 := 3.2 + Utl.hachoir(graine * 2.3) * 2.2
	var p1 := Utl.hachoir(graine * 4.1) * TAU
	var p2 := Utl.hachoir(graine * 6.7) * TAU
	var toits := PackedVector2Array()
	for i in nb + 1:
		var t := float(i) / float(nb)
		var env := pow(sin(PI * t), 0.7)
		var n := (sin(t * TAU * f1 + p1) * 7.0 \
			+ sin(t * TAU * f2 + p2) * 4.0) * env
		toits.append(Vector2(r.position.x + float(i) * pas, r.position.y + n))
	# colonnes AABB : toit = point le plus haut du segment (le joueur ne
	# coule jamais dans la roche), base = pied du massif
	var colonnes: Array = []
	for i in nb:
		var y_top := minf(toits[i].y, toits[i + 1].y)
		colonnes.append({"r": Rect2(toits[i].x, y_top, pas + 0.5,
			r.end.y - y_top)})
	return {"r": r, "toits": toits, "colonnes": colonnes, "graine": graine}

func _surface_y(m: Dictionary, xx: float) -> float:
	var toits: PackedVector2Array = m["toits"]
	for i in range(toits.size() - 1):
		if xx <= toits[i + 1].x:
			var t := (xx - toits[i].x) \
				/ maxf(0.001, toits[i + 1].x - toits[i].x)
			return lerpf(toits[i].y, toits[i + 1].y, t)
	return toits[toits.size() - 1].y

# Rendu du massif : corps en polygone le long du toit (dégradé par
# profondeur via couleurs de sommets), matière rocheuse par colonne,
# couronne + ligne de surface suivant la courbe, pierroseries, strates
# ondulées, fissures partant de la surface locale.
func _dessiner_massif(m: Dictionary, corps: Color, bord: Color,
		prof: Color, lum: Color) -> void:
	var r: Rect2 = m["r"]
	var toits: PackedVector2Array = m["toits"]
	var graine: float = m["graine"]
	var h := r.size.y
	var corps_haut := Utl.melanger(corps, lum, 0.13)
	var corps_bas := Utl.assombrir(prof, 0.30)

	# --- corps : polygone toit → flancs érodés → base, dégradé vertical.
	# Les flancs ne sont plus droits : encoches déterministes qui cassent
	# la silhouette rectangulaire (paroi de montagne érodée par le temps) ---
	var nb_enc := maxi(3, int(h / 55.0))
	var flanc_d := PackedVector2Array()
	var flanc_g := PackedVector2Array()
	for k in nb_enc + 1:
		var t_e := float(k) / float(nb_enc)
		var yy_e := lerpf(r.position.y + 4.0, r.end.y - 2.0, t_e)
		var jd := (Utl.hachoir(graine * 1.73 + k * 9.31) - 0.5) * 9.0
		var jg := (Utl.hachoir(graine * 2.91 + k * 7.77) - 0.5) * 9.0
		flanc_d.append(Vector2(r.end.x + jd, yy_e))
		flanc_g.append(Vector2(r.position.x + jg, yy_e))
	var poly := PackedVector2Array()
	var cols := PackedColorArray()
	for p in toits:
		poly.append(p)
	for p in flanc_d:
		poly.append(p)
	poly.append(Vector2(r.end.x + 2.0, r.end.y + 2.0))
	poly.append(Vector2(r.position.x - 2.0, r.end.y + 2.0))
	for k in range(flanc_g.size() - 1, -1, -1):
		poly.append(flanc_g[k])
	for p in poly:
		var t := clampf((p.y - r.position.y) / h, 0.0, 1.0)
		cols.append(Utl.melanger(corps_haut, corps_bas, t))
	draw_polygon(poly, cols)

	# REFONTE DA : la photo rocheuse est supprimée (grain sale, lumière
	# incohérente). Le dégradé peint ci-dessus porte la masse ; la
	# gradation « aube » ci-dessous sculpte la lumière : chaud en
	# hauteur (soleil rasant), froid en profondeur vers la base.
	var cols_aube := PackedColorArray()
	for p in poly:
		var ta := clampf((p.y - r.position.y) / h, 0.0, 1.0)
		var ca := Utl.melanger(lum, prof, ta)
		cols_aube.append(Color(ca.r, ca.g, ca.b, lerpf(0.08, 0.26, ta)))
	draw_polygon(poly, cols_aube)

	# --- facettes rocheuses : plaques anguleuses aux tons légèrement
	# différents, arête supérieure rase par la lumière du matin — donne
	# au corps des formes de roche fracturée plutôt qu'une surface plate ---
	var nb_fac := maxi(3, int(r.size.x / 85.0))
	for k in nb_fac:
		var fx := r.position.x + 14.0 \
			+ Utl.hachoir(graine + k * 21.7) * maxf(8.0, r.size.x - 28.0)
		var fy := _surface_y(m, fx) + 24.0 \
			+ Utl.hachoir(graine + k * 15.1) * maxf(30.0, h - 80.0)
		if fy > r.end.y - 24.0:
			continue
		var fw := 24.0 + Utl.hachoir(graine + k * 8.3) * 42.0
		var fh := 16.0 + Utl.hachoir(graine + k * 4.9) * 28.0
		var t_loc := clampf((fy - r.position.y) / h, 0.0, 1.0)
		var cf := Utl.melanger(corps_haut, corps_bas, t_loc)
		if Utl.hachoir(graine + k * 3.1) > 0.45:
			cf = Utl.melanger(cf, lum, 0.08 + Utl.hachoir(graine + k * 6.1) * 0.10)
		else:
			cf = Utl.assombrir(cf, 0.14 + Utl.hachoir(graine + k * 6.1) * 0.14)
		var poly_f := PackedVector2Array([
			Vector2(fx, fy),
			Vector2(fx + fw * 0.62, fy - fh * 0.34),
			Vector2(fx + fw, fy + fh * 0.18),
			Vector2(fx + fw * 0.70, fy + fh * 0.62),
			Vector2(fx + fw * 0.18, fy + fh * 0.50)])
		var cols_f := PackedColorArray()
		for j in poly_f.size():
			cols_f.append(Color(cf.r, cf.g, cf.b, 0.26))
		draw_polygon(poly_f, cols_f)
		draw_polyline(PackedVector2Array([
			Vector2(fx, fy), Vector2(fx + fw * 0.62, fy - fh * 0.34)]),
			Color(lum.r, lum.g, lum.b, 0.20), 1.2)

	# --- bis de lumière : bande chaude sous la ligne de toit (la même
	# lumière du matin que rasent les crêtes de l'arrière-plan) ---
	for i in range(toits.size() - 1):
		var p0: Vector2 = toits[i]
		var p1: Vector2 = toits[i + 1]
		var band := PackedVector2Array([
			p0, p1, p1 + Vector2(0, 26.0), p0 + Vector2(0, 26.0)])
		var cb := PackedColorArray([
			Color(lum.r, lum.g, lum.b, 0.13),
			Color(lum.r, lum.g, lum.b, 0.13),
			Color(lum.r, lum.g, lum.b, 0.0),
			Color(lum.r, lum.g, lum.b, 0.0)])
		draw_polygon(band, cb)

	# --- halo solaire : dégradé horizontal lissé depuis la droite ---
	draw_texture_rect(_tex_halo_droit,
		Rect2(r.position.x - 3.0, r.position.y - 12.0, r.size.x + 6.0, h + 12.0),
		false, Color(lum.r, lum.g, lum.b, 1.0))

	# --- couronne chaude + ligne de surface suivant la courbe ---
	draw_polyline(toits, Color(bord.r, bord.g, bord.b, 0.30), 4.5, true)
	var milieu_x := r.position.x + r.size.x * 0.55
	var pts_g := PackedVector2Array()
	var pts_d := PackedVector2Array()
	for p in toits:
		if p.x <= milieu_x:
			pts_g.append(p)
			pts_d.append(p)
		else:
			if pts_d.is_empty():
				pts_d.append(p)
			pts_d.append(p)
	if pts_g.size() >= 2:
		var col_g := Utl.melanger(bord, prof, 0.35)
		draw_polyline(pts_g, Color(col_g.r, col_g.g, col_g.b, 0.40), 2.0, true)
	if pts_d.size() >= 2:
		var col_d := Utl.clairer(lum, 0.2)
		draw_polyline(pts_d, Color(col_d.r, col_d.g, col_d.b, 0.75), 2.2, true)

	# --- éclairage directionnel : liseré chaud droite / ombre gauche ---
	var liseré := PackedVector2Array([
		Vector2(r.end.x - 2.0, r.position.y + 8.0),
		Vector2(r.end.x + 1.0, r.position.y + h * 0.5),
		Vector2(r.end.x - 2.0, r.end.y - 8.0)])
	draw_polyline(liseré, Color(lum.r, lum.g, lum.b, 0.30), 2.6, true)
	var ombre_g := PackedVector2Array([
		Vector2(r.position.x + 2.0, r.position.y + 10.0),
		Vector2(r.position.x - 1.0, r.position.y + h * 0.5),
		Vector2(r.position.x + 2.0, r.end.y - 8.0)])
	draw_polyline(ombre_g, Color(0.01, 0.01, 0.06, 0.22), 3.0, true)

	# --- v30 : végétation en silhouette sur les arêtes — ancre les
	# plateformes dans le décor (touffes le long de la courbe, lianes
	# pendantes sur les flancs). Déterministe via la graine du massif. ---
	var vert_prof := Utl.melanger(prof, Color(0.10, 0.22, 0.16), 0.55)
	var vert_lum := Utl.melanger(Utl.assombrir(vert_prof, 0.25), lum, 0.30)
	var pas_v := 26.0
	var nb_touffes := int(r.size.x / pas_v)
	for k in nb_touffes:
		var vx := r.position.x + 8.0 + Utl.hachoir(graine * 3.1 + k * 7.3) \
			* (r.size.x - 16.0)
		var vy := _surface_y(m, vx)
		var densite := Utl.hachoir(graine * 5.9 + k * 2.1)
		if densite < 0.35:
			continue  # espacements naturels entre les touffes
		var cote_droit := vx > r.position.x + r.size.x * 0.55
		var col_touffe := vert_lum if cote_droit else vert_prof
		var nb_brins := 3 + int(Utl.hachoir(graine + k * 1.7) * 4.0)
		for b in nb_brins:
			var hb := 6.0 + Utl.hachoir(graine * 2.7 + k * 0.9 + b) * 9.0
			var lean := (Utl.hachoir(graine * 4.3 + k + b * 1.3) - 0.5) * 7.0
			var bx := vx + (float(b) - float(nb_brins) * 0.5) * 2.6
			# brin d'herbe : 3 points (fine lame incurvée)
			var poly_b := PackedVector2Array([
				Vector2(bx - 1.2, vy + 1.0),
				Vector2(bx + lean * 0.4, vy - hb * 0.6),
				Vector2(bx + lean, vy - hb),
				Vector2(bx + lean * 0.5 + 1.0, vy - hb * 0.55),
				Vector2(bx + 1.2, vy + 1.0)])
			var cols_b := PackedColorArray()
			for j in poly_b.size():
				cols_b.append(Color(col_touffe.r, col_touffe.g, col_touffe.b,
					0.85))
			draw_polygon(poly_b, cols_b)
	# lianes pendantes sur les flancs (2-3 max, sur les bords)
	var nb_lianes := maxi(2, int(h / 90.0))
	for k in nb_lianes:
		var cote_gauche := Utl.hachoir(graine * 8.1 + k * 3.9) < 0.5
		var ly := r.position.y + 30.0 + Utl.hachoir(graine + k * 6.1) * (h - 60.0)
		var lx := r.position.x + 1.0 if cote_gauche else r.end.x - 1.0
		var lg := 18.0 + Utl.hachoir(graine * 3.7 + k) * 30.0
		var sway := (Utl.hachoir(graine * 2.9 + k) - 0.5) * 8.0
		var col_liane := Utl.melanger(vert_prof, Color(0, 0, 0), 0.2)
		var pts_l := PackedVector2Array([
			Vector2(lx, ly),
			Vector2(lx + sway * 0.3, ly + lg * 0.4),
			Vector2(lx + sway, ly + lg)])
		draw_polyline(pts_l, Color(col_liane.r, col_liane.g, col_liane.b, 0.70), 1.6)
		# petites feuilles sur la liane
		for f: float in [0.45, 0.75]:
			var fx := lx + sway * f * f
			var fy := ly + lg * f
			var sg_l := 1.0 if f > 0.5 else -1.0
			draw_circle(Vector2(fx + sg_l * 2.2, fy), 2.0,
				Color(col_liane.r, col_liane.g, col_liane.b, 0.75))

	# --- pierres saillantes débordant des flancs ---
	var nb_pierres := maxi(3, int(h / 55.0))
	for k in nb_pierres:
		var py := r.position.y + 40.0 + Utl.hachoir(graine + k * 17.9) * (h - 80.0)
		var cote_gauche := Utl.hachoir(graine + k * 5.3) < 0.5
		var saillie := 10.0 + Utl.hachoir(graine + k * 11.1) * 16.0
		var ep := 26.0 + Utl.hachoir(graine + k * 3.7) * 34.0
		var xb := r.position.x - 2.0 if cote_gauche else r.end.x + 2.0
		var sg := -1.0 if cote_gauche else 1.0
		var t_loc := clampf((py - r.position.y) / h, 0.0, 1.0)
		# v31 : la pierre appartient au massif — teinte locale enfoncée
		# vers la profondeur (lecture silhouette), à peine de chaleur sur
		# le côté face au soleil
		var col_pierre := Utl.melanger(corps_haut, corps_bas, t_loc)
		col_pierre = Utl.melanger(col_pierre, corps_bas, 0.30)
		col_pierre = Utl.assombrir(col_pierre, 0.16 + Utl.hachoir(graine + k) * 0.14)
		if not cote_gauche:
			col_pierre = Utl.melanger(col_pierre, lum, 0.06)
		var poly_p := PackedVector2Array([
			Vector2(xb, py - ep * 0.5),
			Vector2(xb + sg * saillie * 0.55, py - ep * 0.42),
			Vector2(xb + sg * saillie, py - ep * 0.1),
			Vector2(xb + sg * saillie * 0.8, py + ep * 0.32),
			Vector2(xb + sg * saillie * 0.2, py + ep * 0.5),
			Vector2(xb, py + ep * 0.45)])
		var cols_p := PackedColorArray()
		for j in poly_p.size():
			cols_p.append(col_pierre)
		draw_polygon(poly_p, cols_p)
		var c_ar := Utl.clairer(bord, 0.10)
		draw_polyline(PackedVector2Array([
			Vector2(xb, py - ep * 0.5),
			Vector2(xb + sg * saillie * 0.55, py - ep * 0.42),
			Vector2(xb + sg * saillie, py - ep * 0.1)]),
			Color(c_ar.r, c_ar.g, c_ar.b, 0.28), 1.4)

	# --- strates sédimentaires ondulées (sous la surface) ---
	var nb_strates := mini(5, maxi(2, int(h / 70.0)))
	for k in nb_strates:
		var base_sy := r.position.y + 30.0 + h * (0.15 + k * 0.16) \
			+ Utl.hachoir(graine + k * 5.7) * 12.0
		if base_sy > r.end.y - 8.0:
			continue
		var pts_s := PackedVector2Array()
		for j in 6:
			var sxj := lerpf(r.position.x - 4.0, r.end.x + 4.0, float(j) / 5.0)
			var sj := base_sy \
				+ (Utl.hachoir(graine + k * 13.3 + j * 3.1) - 0.5) * 7.0
			pts_s.append(Vector2(sxj, sj))
		draw_polyline(pts_s, Color(0, 0, 0, 0.065), 3.2, true)
		var pts_l := PackedVector2Array()
		for p2 in pts_s:
			pts_l.append(p2 + Vector2(0, -2.8))
		draw_polyline(pts_l, Color(lum.r, lum.g, lum.b, 0.055), 1.3, true)

	# --- fissures descendant de la surface locale ---
	var nb_fiss := mini(5, maxi(2, int(r.size.x / 90.0)))
	for k in nb_fiss:
		var fx0 := r.position.x + 12.0 \
			+ Utl.hachoir(graine + k * 3.9) * (r.size.x - 24.0)
		var pts_f := PackedVector2Array()
		var yy := _surface_y(m, fx0) + 5.0
		pts_f.append(Vector2(fx0, yy))
		var y_max := r.end.y - 6.0
		while yy < y_max:
			yy += 9.0 + Utl.hachoir(graine + k * 7.1 + yy * 0.13) * 15.0
			pts_f.append(Vector2(
				fx0 + (Utl.hachoir(graine + k * 5.7 + yy * 0.29) - 0.5) * 9.0,
				minf(yy, y_max)))
		if pts_f.size() >= 2:
			draw_polyline(pts_f, Color(0.02, 0.01, 0.05, 0.16), 1.6, true)

	# --- grain minéral ---
	var nb_grains := mini(9, int(r.size.x / 40.0))
	for k in nb_grains:
		var gx := r.position.x + 10.0 + Utl.hachoir(graine + k * 3.3) * (r.size.x - 20.0)
		var gy := _surface_y(m, gx) + 16.0 \
			+ Utl.hachoir(graine + k * 9.1) * maxf(16.0, h - 40.0)
		if gy > r.end.y - 6.0:
			continue
		draw_circle(Vector2(gx, gy), 1.0 + Utl.hachoir(graine + k) * 1.4,
			Color(1, 1, 1, 0.06))

# ============================================================
# plateformeLisse (rendu_peinture.js) : silhouette ondulée, dégradé
# vertical, ombre de profondeur, veinage, strates, grain minéral,
# lumière de bord, couronne mousse — plus pierres saillantes sur les
# massifs (demande utilisateur : paroi de montagne à pierres ressortant).
# ============================================================

func _dessiner_plateforme(r: Rect2, est_glace: bool,
		corps: Color, bord: Color, prof: Color, lum: Color, idx: int) -> void:
	var graine := r.position.x * 0.173 + r.position.y * 0.311
	var h := minf(r.size.y, 420.0)
	var ile := r.size.y < 120.0
	# palette aube : roche réchauffée vers le soleil, silhouette qui
	# s'enfonce vers le bas (profondeur de paroi)
	var corps_haut := Utl.clairer(corps, 0.55) if est_glace \
		else Utl.melanger(corps, lum, 0.13)
	var corps_bas := Utl.assombrir(prof, 0.30)

	# --- bord supérieur ondulé doucement (±2 px, seuil de lisibilité) ---
	var pts_top := PackedVector2Array()
	var pas_x := 30.0
	var nb_pts := int(r.size.x / pas_x)
	for i in nb_pts + 1:
		var xx := minf(r.position.x + i * pas_x, r.end.x)
		pts_top.append(Vector2(xx,
			r.position.y + (Utl.hachoir(graine + i * 7.3) - 0.5) * 4.0))
	if pts_top.size() < 2 or pts_top[-1].x < r.end.x:
		pts_top.append(Vector2(r.end.x,
			r.position.y + (Utl.hachoir(graine + 99.0) - 0.5) * 4.0))

	# --- corps : dégradé vertical lissé corpsHaut→corps→profondeur ---
	if ile:
		# îles flottantes : silhouette organique effilée vers une pointe
		# arrondie (bord supérieur large, flancs courbes convergents,
		# dégradé corpsHaut→corpsBas — aucune marche visible)
		var ile_seg := 10
		var ile_pts := PackedVector2Array()
		var ile_cols := PackedColorArray()
		var ile_cx := r.position.x + r.size.x * 0.5
		# flanc droit : du coin haut vers la pointe (easing t² = courbe)
		for kk in ile_seg + 1:
			var ile_t := float(kk) / float(ile_seg)
			var ile_inset := ile_t * ile_t * r.size.x * 0.46
			var ile_wob := (Utl.hachoir(graine + kk * 7.7) - 0.5) * 9.0 * ile_t
			ile_pts.append(Vector2(r.end.x - ile_inset + ile_wob,
				r.position.y + ile_t * h))
			ile_cols.append(Utl.melanger(corps_haut, corps_bas, ile_t))
		# pointe arrondie (légèrement sous la base)
		ile_pts.append(Vector2(ile_cx, r.position.y + h + 4.0))
		ile_cols.append(Utl.assombrir(corps_bas, 0.20))
		# flanc gauche : de la pointe vers le coin haut (miroir)
		for kk in ile_seg + 1:
			var ile_t2 := 1.0 - float(kk) / float(ile_seg)
			var ile_inset2 := ile_t2 * ile_t2 * r.size.x * 0.46
			var ile_wob2 := (Utl.hachoir(graine + 53.0 + kk * 7.7) - 0.5) \
				* 9.0 * ile_t2
			ile_pts.append(Vector2(r.position.x + ile_inset2 + ile_wob2,
				r.position.y + ile_t2 * h))
			ile_cols.append(Utl.melanger(corps_haut, corps_bas, ile_t2))
		draw_polygon(ile_pts, ile_cols)
	else:
		draw_texture_rect(_tex_grad,
			Rect2(r.position.x - 3.0, r.position.y, r.size.x + 6.0, h),
			false, Color(1, 1, 1, 1.0))
		# matière : tavelures minérales procédurales (bruit doux) sur le
		# dégradé peint — recadrage aléatoire dans la texture 256² →
		# chaque bloc a sa propre veine, sans grain photographic
		var cw := minf(256.0, maxf(48.0, r.size.x))
		var ch := minf(256.0, maxf(48.0, h))
		var sx_r := fposmod(graine * 0.3731, 1.0) * (256.0 - cw)
		var sy_r := fposmod(graine * 0.7919, 1.0) * (256.0 - ch)
		draw_texture_rect_region(_tex_roche,
			Rect2(r.position.x - 3.0, r.position.y, r.size.x + 6.0, h),
			Rect2(sx_r, sy_r, cw, ch), Color(1, 1, 1, 0.65))

	# --- grosses assises rocheuses : grands polygones anguleux aux
	# variations de teinte subtiles — la paroi a une structure de masse
	# (lectures « AAA »), pas seulement un dégradé plat ---
	if not ile:
		var nb_assises := maxi(3, int(r.size.x / 160.0 + h / 140.0))
		for k in nb_assises:
			var ccx := r.position.x + Utl.hachoir(graine + k * 19.3) * r.size.x
			var ccy := r.position.y + 20.0 + Utl.hachoir(graine + k * 23.7) * maxf(30.0, h - 40.0)
			var nb_som := 6
			var poly_a := PackedVector2Array()
			for j in nb_som:
				var ang_a := TAU * float(j) / float(nb_som) \
					+ Utl.hachoir(graine + k * 7.7 + j * 3.3) * 0.7
				var rad_a := (46.0 + Utl.hachoir(graine + k * 11.9 + j * 5.1) * 90.0)
				poly_a.append(Vector2(ccx + cos(ang_a) * rad_a * 1.4,
					ccy + sin(ang_a) * rad_a * 0.6))
			var cols_a := PackedColorArray()
			if Utl.hachoir(graine + k * 31.1) < 0.5:
				var c_a := Color(0, 0, 0, 0.05)
				for j in nb_som:
					cols_a.append(c_a)
			else:
				var c_a := Color(lum.r, lum.g, lum.b, 0.035)
				for j in nb_som:
					cols_a.append(c_a)
			draw_polygon(poly_a, cols_a)

	# --- bandeau supérieur ondulé (corps haut, suit la silhouette) ---
	var poly_haut := PackedVector2Array()
	for p in pts_top:
		poly_haut.append(p)
	poly_haut.append(Vector2(r.end.x + 3.0, r.position.y + 10.0))
	poly_haut.append(Vector2(r.position.x - 3.0, r.position.y + 10.0))
	var cols_haut := PackedColorArray()
	for k in poly_haut.size():
		cols_haut.append(corps_haut)
	draw_polygon(poly_haut, cols_haut)

	# --- pierres saillantes sur les massifs hauts : la paroi de montagne
	# refuse des blocs qui débordent du flanc (pierres qui ressortent) ---
	if not ile and r.size.y > 60.0:
		var nb_pierres := int(r.size.y / 110.0)
		for k in nb_pierres:
			var py := r.position.y + 40.0 + Utl.hachoir(graine + k * 17.9) * (h - 80.0)
			var cote_gauche := Utl.hachoir(graine + k * 5.3) < 0.5
			var saillie := 6.0 + Utl.hachoir(graine + k * 11.1) * 9.0
			var ep := 18.0 + Utl.hachoir(graine + k * 3.7) * 22.0
			var xb := r.position.x - 2.0 if cote_gauche else r.end.x + 2.0
			var s := -1.0 if cote_gauche else 1.0
			# la pierre fait partie de la paroi : teinte locale enfoncée
			# vers corps_bas (silhouette lisible, plus d'« patate tan »)
			var t_loc := clampf((py - r.position.y) / h, 0.0, 1.0)
			var col_pierre := Utl.melanger(corps_haut, corps_bas, t_loc)
			col_pierre = Utl.melanger(col_pierre, corps_bas, 0.35)
			col_pierre = Utl.assombrir(col_pierre,
				0.18 + Utl.hachoir(graine + k) * 0.15)
			# bloc rocheux massif (pas une brindille) : silhouette irrégulière
			var poly_pierre := PackedVector2Array([
				Vector2(xb, py - ep * 0.5),
				Vector2(xb + s * saillie * 0.55, py - ep * 0.42),
				Vector2(xb + s * saillie, py - ep * 0.1),
				Vector2(xb + s * saillie * 0.8, py + ep * 0.32),
				Vector2(xb + s * saillie * 0.2, py + ep * 0.5),
				Vector2(xb, py + ep * 0.45)])
			var cols_pierre := PackedColorArray()
			for kq in poly_pierre.size():
				cols_pierre.append(col_pierre)
			draw_polygon(poly_pierre, cols_pierre)
			# arête à peine éclairée sur le dessus (soleil levant, discret)
			draw_polyline(PackedVector2Array([
				Vector2(xb, py - ep * 0.5),
				Vector2(xb + s * saillie * 0.55, py - ep * 0.42),
				Vector2(xb + s * saillie, py - ep * 0.1)]),
				Color(Utl.clairer(bord, 0.10).r, Utl.clairer(bord, 0.10).g,
					Utl.clairer(bord, 0.10).b, 0.22), 1.4)

	# --- blocs posés sur la surface : les pierres qui ressortent du bord
	# (demande utilisateur) ; biaisés vers les extrémités pour garder le
	# centre jouable lisible ---
	if not ile:
		var nb_blocs := maxi(2, int(r.size.x / 300.0))
		for k in nb_blocs:
			var fx := Utl.hachoir(graine + k * 8.7)
			var cx := r.position.x + (0.05 + fx * 0.20) * r.size.x \
				if fx < 0.5 else r.position.x + (0.75 + fx * 0.20) * r.size.x
			var bw := 7.0 + Utl.hachoir(graine + k * 2.9) * 9.0
			var bh := 3.5 + Utl.hachoir(graine + k * 6.1) * 4.0
			var yb := r.position.y + 1.0
			var col_bloc := Utl.assombrir(
				Utl.melanger(corps_haut, corps, 0.35),
				0.10 + Utl.hachoir(graine + k * 4.3) * 0.20)
			var poly_bloc := PackedVector2Array([
				Vector2(cx - bw * 0.5, yb),
				Vector2(cx - bw * 0.32, yb - bh * 0.75),
				Vector2(cx + bw * 0.10, yb - bh),
				Vector2(cx + bw * 0.45, yb - bh * 0.5),
				Vector2(cx + bw * 0.5, yb)])
			var cols_bloc := PackedColorArray()
			for kb in poly_bloc.size():
				cols_bloc.append(col_bloc)
			draw_polygon(poly_bloc, cols_bloc)
			# arête éclairée (le soleil se lève à droite)
			draw_polyline(PackedVector2Array([
				Vector2(cx - bw * 0.32, yb - bh * 0.75),
				Vector2(cx + bw * 0.10, yb - bh),
				Vector2(cx + bw * 0.45, yb - bh * 0.5)]),
				Color(lum.r, lum.g, lum.b, 0.35), 1.2, true)

	# --- ombre de profondeur sous le bord (la masse a du volume) ---
	draw_texture_rect(_tex_ao, Rect2(r.position.x - 4.0, r.position.y,
			r.size.x + 8.0, 30.0), false, Color(1, 1, 1, 1.0))

	# --- veinage doux de la roche (quelques courbes sombres) ---
	# (réservé aux massifs : sur les îles effilées les courbes débordaient
	# de la silhouette en traits gris flottants)
	if not ile:
		for k in 3:
			var vy := r.position.y + 26.0 + Utl.hachoir(graine + k * 13.1) * maxf(20.0, h - 40.0)
			var sag := 10.0 - Utl.hachoir(graine + k) * 20.0
			var veinage := PackedVector2Array([
				Vector2(r.position.x + 6.0, vy),
				Vector2(r.position.x + r.size.x * 0.5, vy + sag),
				Vector2(r.end.x - 6.0, vy + 4.0)])
			draw_polyline(veinage, Color(0, 0, 0, 0.10), 2.0, true)

	# --- fissures verticales : craquelures sombres descendant du bord ---
	if not ile:
		var nb_fiss := mini(4, maxi(1, int(r.size.x / 180.0)))
		for k in nb_fiss:
			var fx0 := r.position.x + 12.0 \
				+ Utl.hachoir(graine + k * 3.9) * (r.size.x - 24.0)
			var pts_f := PackedVector2Array()
			pts_f.append(Vector2(fx0, r.position.y + 5.0))
			var yy := r.position.y + 5.0
			var y_max := minf(r.end.y - 6.0, r.position.y + h * 0.85)
			while yy < y_max:
				yy += 9.0 + Utl.hachoir(graine + k * 7.1 + yy * 0.13) * 15.0
				pts_f.append(Vector2(
					fx0 + (Utl.hachoir(graine + k * 5.7 + yy * 0.29) - 0.5) * 9.0,
					minf(yy, y_max)))
			if pts_f.size() >= 2:
				draw_polyline(pts_f, Color(0.02, 0.01, 0.05, 0.16), 1.6, true)

	# --- strates sédimentaires : polyligne ondulée (une seule ligne
	# continue, pas de segments → plus de marches ni d'arêtes verticales
	# qui quadrillaient la roche). Le rebord éclairé suit la même courbe.
	if not ile:
		var nb_strates := mini(5, maxi(2, int(h / 70.0)))
		for k in nb_strates:
			var base_sy := r.position.y + h * (0.18 + k * 0.17) \
				+ Utl.hachoir(graine + k * 5.7) * 12.0
			if base_sy > r.end.y - 8.0:
				continue
			var pts_s := PackedVector2Array()
			var nb_j := 5
			for j in nb_j + 1:
				var sxj := lerpf(r.position.x - 4.0, r.end.x + 4.0, float(j) / float(nb_j))
				var sj := base_sy \
					+ (Utl.hachoir(graine + k * 13.3 + j * 3.1) - 0.5) * 7.0
				pts_s.append(Vector2(sxj, sj))
			draw_polyline(pts_s, Color(0, 0, 0, 0.075), 5.0, true)
			var pts_l := PackedVector2Array()
			for p2 in pts_s:
				pts_l.append(p2 + Vector2(0, -2.8))
			draw_polyline(pts_l, Color(lum.r, lum.g, lum.b, 0.055), 1.3, true)

	# --- grain minéral : points clairs épars (cristaux / cailloux) ---
	# (réservé aux massifs : les points débordaient des flancs des îles)
	if not ile:
		var nb_grains := mini(8, int(r.size.x / 40.0))
		for k in nb_grains:
			var gx := r.position.x + 10.0 + Utl.hachoir(graine + k * 3.3) * (r.size.x - 20.0)
			var gy := r.position.y + 18.0 + Utl.hachoir(graine + k * 9.1) * maxf(16.0, h - 30.0)
			draw_circle(Vector2(gx, gy), 1.0 + Utl.hachoir(graine + k) * 1.4,
				Color(1, 1, 1, 0.06))

	# --- halo solaire : dégradé chaud lissé pénétrant depuis le flanc
	# droit (le soleil se lève à droite). Texture unique étirée : aucun
	# seam vertical (les 14 bandes empilées quadrillaient la roche). ---
	if not ile:
		draw_texture_rect(_tex_halo_droit,
			Rect2(r.position.x - 3.0, r.position.y, r.size.x + 6.0, h),
			false, Color(lum.r, lum.g, lum.b, 1.0))

	# --- éclairage directionnel : liseré chaud flanc DROIT (le soleil se
	# lève à droite dans le ciel aube), ombre froide flanc gauche ---
	# (les flancs suivent le rectangle : sur les îles effilées ils
	# décrochaient de la silhouette → réservés aux massifs)
	if not ile:
		var liseré_droit := PackedVector2Array([
			Vector2(r.end.x - 2.0, r.position.y + 8.0),
			Vector2(r.end.x + 1.0, r.position.y + h * 0.5),
			Vector2(r.end.x - 2.0, r.position.y + h - 8.0)])
		draw_polyline(liseré_droit, Color(lum.r, lum.g, lum.b, 0.20), 2.6, true)
		var ombre_gauche := PackedVector2Array([
			Vector2(r.position.x + 2.0, r.position.y + 10.0),
			Vector2(r.position.x - 1.0, r.position.y + h * 0.5),
			Vector2(r.position.x + 2.0, r.position.y + h - 8.0)])
		draw_polyline(ombre_gauche, Color(0.01, 0.01, 0.06, 0.22), 3.0, true)

	# --- couronne chaude mince : la surface capte la lumière ---
	draw_texture_rect(_tex_mousse,
		Rect2(r.position.x - 4.0, r.position.y - 2.0, r.size.x + 8.0, 6.0),
		false, Color(1, 1, 1, 1.0))

	# --- ligne de surface : éteinte à gauche, vive côté soleil ---
	var milieu_x := r.position.x + r.size.x * 0.55
	var pts_gauche := PackedVector2Array()
	var pts_droit := PackedVector2Array()
	for p in pts_top:
		if p.x <= milieu_x:
			pts_gauche.append(p)
			pts_droit.append(p)
		else:
			if pts_droit.is_empty():
				pts_droit.append(p)
			pts_droit.append(p)
	if pts_gauche.size() >= 2:
		var col_g := Utl.melanger(bord, prof, 0.35)
		draw_polyline(pts_gauche, Color(col_g.r, col_g.g, col_g.b, 0.40), 2.0, true)
	if pts_droit.size() >= 2:
		var col_d := Utl.clairer(lum, 0.2)
		draw_polyline(pts_droit, Color(col_d.r, col_d.g, col_d.b, 0.75), 2.2, true)

# ---- la porte : arc doré, lueur pulsée, voile de lumière ----

func _dessiner_porte(r: Rect2) -> void:
	var centre := r.get_center()
	var pulse := sin(t_porte * 1.8) * 0.5 + 0.5
	# grand halo doré
	draw_texture_rect(_tex_halo_or,
		Rect2(centre.x - 60.0, centre.y - 60.0, 120, 120), false,
		Color("#ffd75e", 0.16 + pulse * 0.08))
	# voile intérieur (rectangle lumineux qui respire)
	draw_texture_rect(_tex_halo_or,
		Rect2(r.position.x - 10.0, r.position.y - 6.0, r.size.x + 20.0, r.size.y + 12.0),
		false, Color("#ffe090", 0.35 + pulse * 0.15))
	# montants courbes (deux branches de liane dorée qui se rejoignent)
	var col_or := Color("#e8a05a")
	for cote in [-1.0, 1.0]:
		var x_base: float = centre.x + cote * 14.0
		var pts := PackedVector2Array([
			Vector2(x_base, r.end.y + 2.0),
			Vector2(x_base + cote * 3.0, centre.y),
			Vector2(centre.x + cote * 4.0, r.position.y - 4.0),
		])
		draw_polyline(pts, col_or, 3.0, true)
		draw_polyline(pts, Color("#ffd75e", 0.5), 1.4, true)
	# couronne : arc au-dessus
	var arc := PackedVector2Array()
	for k in range(0, 9):
		var a := PI + (float(k) / 8.0) * PI
		arc.append(Vector2(centre.x + cos(a) * 14.0, r.position.y - 4.0 + sin(a) * 7.0))
	draw_polyline(arc, col_or, 3.0, true)
	draw_polyline(arc, Color("#ffd75e", 0.5), 1.4, true)