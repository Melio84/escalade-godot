extends Node2D
# ============================================================
# Joueur — portage fidèle de js/game.js (physique(), bougeAxe())
# avec les constantes PHYS de js/core.js. Collision AABB pure
# (aucun nœud physique : même comportement au pixel près).
# Rendu : par défaut SPRITE « Jacques » peint (AnimatedSprite2D +
# AnimationPlayer, sheets assets/sprites/, voir PROMPTS-SPRITES-JOUEUR
# §3 ter). Repli procédural (rendu_sprites=false) : capsule lisse
# dégradée, écharpe ruban, squash/stretch, traînées de dash.
# ============================================================

signal dash_lance(position: Vector2)
signal saut_effectue(position: Vector2)
signal atterrissage_effectue(position: Vector2, vy: float, vx: float)
signal haricot_pris(position: Vector2)
signal joueur_mort(causes: String)
signal niveau_termine()
signal noeud_coupe(position: Vector2)

var x := 0.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var au_sol := false
var dash_dispo := true
var etat := "normal"          # normal | dash
var dash_t := 0.0
var dash_dx := 0.0
var dash_dy := 0.0
var coyote := 0.0
var buffer := 0.0
var t_cut := false
var sauts_restants := 0       # double saut (compétence niveau XVI)
var squash_x := 1.0
var squash_y := 1.0
var face := 1
var mort := false
var mort_t := 0.0
var gagne := false
var scarf: Array = []         # traînée de l'écharpe (positions monde)

# données de collision fournies par le Niveau
var solides: Array = []       # [{r: Rect2, glace: bool}]
var piques: Array = []        # [{r: Rect2, coupe: String}]
var coupe: Dictionary = {}    # ids de ronceux coupés
var interrupteurs: Array = [] # [{pos: Vector2, id: String, actif: bool}] nœuds de vigne (mécanique IX)
var hauteur_niveau := 1000.0
var sortie: Rect2 = Rect2()   # zone de sortie (ex-drapeau)

# animation
var tps := 0.0                # horloge d'animation (comme tpsGlobal du web)
var tps_course := 0.0

# textures procédurales (régénérées selon le skin)
var _tex_corps: ImageTexture
var _tex_jambe: ImageTexture
var _tex_calotte: ImageTexture
var _tex_halo_joueur: ImageTexture
var _tex_halo_pieds: ImageTexture

# --- rendu SPRITE « Jacques » (lot 1, docs PROMPTS-SPRITES-JOUEUR §3 ter) ---
# AnimatedSprite2D (SpriteFrames construites en code depuis les sheets
# 96×96 ou HD 192×192 de assets/sprites/) + AnimationPlayer (flash dégâts).
# rendu_sprites=false → capsule procédurale d'origine (repli / test A-B).
const CHEMIN_SPRITES := "res://assets/sprites/"
const CELLE := 96             # côté des cellules des sheets
const HAUTEUR_PERSO := 66.0   # hauteur normalisée des poses détourées
# HD (mission DA 2026-12-10) : si les sheets *_hd (cellules 192×192,
# tools/detourage_jacques.py --hd) existent, ils sont préférés
# automatiquement — MÊME taille logique (échelle ph/132 au lieu de
# ph/66, baseline 180 au lieu de 90), seule la densité de pixels double
# (rendu net en 1080p natif). Les sheets 96 restent le repli.
const CELLE_HD := 192
const HAUTEUR_PERSO_HD := 132.0
const BASELINE := 90.0        # baseline des pieds dans une cellule 96
const BASELINE_HD := 180.0    # baseline des pieds dans une cellule 192
var _celle := CELLE
var _hauteur_perso := HAUTEUR_PERSO
var _baseline := BASELINE
var _suffixe := ""            # "_hd" si les sheets HD sont présents
var rendu_sprites := true
var _anim: AnimatedSprite2D
var _anim_player: AnimationPlayer
var _land_t := 0.0            # minuteur de la pose « land » (one-shot)
var _etait_mort := false      # anti-re-déclenchement du flash de dégâts

func configurer(p_solides: Array, p_piques: Array, p_hauteur: float, p_sortie: Rect2) -> void:
	solides = p_solides
	piques = p_piques
	hauteur_niveau = p_hauteur
	sortie = p_sortie
	_creer_textures()
	_creer_animations()

func _creer_textures() -> void:
	var sk: Dictionary = Donnees.skin_actif()
	var corps := Utl.hc(sk.get("corps", "#f4f6ff"))
	var salo := Utl.hc(sk.get("salopette", "#3d7bff"))
	var cheveux := Utl.hc(sk.get("cheveux", "#8a4a3a"))
	# capsule du torse : dégradé clair → assombri (comme gradV + clairer/assombrir)
	_tex_corps = TexProc.capsule(Donnees.pw, int(Donnees.ph * 0.72), 6.0,
		Utl.clairer(corps, 0.12), Utl.assombrir(corps, 0.14))
	_tex_jambe = TexProc.capsule(5, 6, 2.0,
		Utl.assombrir(salo, 0.25), Utl.assombrir(salo, 0.25))
	_tex_calotte = TexProc.demi_cercle(Donnees.pw + 2, 6, cheveux)
	var lum := Color(1, 1, 1)
	if Donnees.theme_courant.has("lum"):
		lum = Utl.hc(Donnees.theme_courant["lum"])
	_tex_halo_joueur = TexProc.halo(30, 0.8)
	_tex_halo_pieds = TexProc.halo(12, 0.8)
	_halo_col = lum

var _halo_col := Color(1, 1, 1)

# ============================================================
# Animations sprite « Jacques » — SpriteFrames en code + AnimationPlayer
# ============================================================

func _creer_animations() -> void:
	if ResourceLoader.exists(CHEMIN_SPRITES + "joueur_idle_hd.png"):
		_celle = CELLE_HD
		_hauteur_perso = HAUTEUR_PERSO_HD
		_baseline = BASELINE_HD
		_suffixe = "_hd"
	if not ResourceLoader.exists(CHEMIN_SPRITES + "joueur_idle" + _suffixe + ".png"):
		rendu_sprites = false   # sheets absents → repli procédural
		return
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	# (nom, fichier, nb de frames, fps, boucle) — cellules alignées horizontalement
	_ajouter_sheet(sf, "idle", "joueur_idle" + _suffixe + ".png", 1, 4.0, true)
	# run : 10 frames (in-betweenings optical flow — tools/inbetweens_run.py)
	# si le sheet existe : même durée de boucle (0,5 s) mais le double de
	# frames → fluidité ; sinon repli sur le cycle peint 5 frames.
	if ResourceLoader.exists(CHEMIN_SPRITES + "joueur_run10" + _suffixe + ".png"):
		_ajouter_sheet(sf, "run", "joueur_run10" + _suffixe + ".png", 10, 20.0, true)
	else:
		_ajouter_sheet(sf, "run", "joueur_run" + _suffixe + ".png", 5, 10.0, true)
	_ajouter_sheet(sf, "walk", "joueur_walk" + _suffixe + ".png", 1, 6.0, true)
	_ajouter_sheet(sf, "jump", "joueur_jump" + _suffixe + ".png", 1, 8.0, true)
	_ajouter_sheet(sf, "fall", "joueur_falling" + _suffixe + ".png", 1, 8.0, true)
	_ajouter_sheet(sf, "land", "joueur_land" + _suffixe + ".png", 1, 8.0, false)
	_ajouter_sheet(sf, "hurt", "joueur_hurt" + _suffixe + ".png", 1, 8.0, false)
	# dash : sheet en cours de régénération → animation absente, repli sur « jump »
	# (absence attendue et gérée plus bas via has_animation("dash") : pas
	# d'appel à _ajouter_sheet pour ne pas polluer les logs de warning)
	if ResourceLoader.exists(CHEMIN_SPRITES + "joueur_dash" + _suffixe + ".png"):
		_ajouter_sheet(sf, "dash", "joueur_dash" + _suffixe + ".png", 1, 12.0, true)

	_anim = AnimatedSprite2D.new()
	_anim.name = "SpriteJacques"
	_anim.sprite_frames = sf
	# ancre = pieds : la baseline est sous le centre de la cellule → offset
	# négatif pour la poser sur l'origine du nœud (96→-42, 192→-84)
	_anim.offset = Vector2(0.0, _celle * 0.5 - _baseline)
	add_child(_anim)

	# AnimationPlayer : flash de dégâts (modulate uniquement — le transform
	# reste piloté par _process pour éviter tout conflit de pistes)
	_anim_player = AnimationPlayer.new()
	_anim_player.name = "AnimJoueur"
	add_child(_anim_player)
	var lib := AnimationLibrary.new()
	var an := Animation.new()
	an.length = 0.45
	var tr := an.add_track(Animation.TYPE_VALUE)
	an.track_set_path(tr, NodePath("SpriteJacques:modulate"))
	an.track_insert_key(tr, 0.0, Color(2.4, 2.4, 2.4, 1.0))
	an.track_insert_key(tr, 0.10, Color(1.0, 0.35, 0.40, 1.0))
	an.track_insert_key(tr, 0.45, Color(1.0, 1.0, 1.0, 1.0))
	lib.add_animation("degats", an)
	_anim_player.add_animation_library("", lib)

func _ajouter_sheet(sf: SpriteFrames, nom: String, fichier: String,
		nb_frames: int, fps: float, boucle: bool) -> void:
	var chemin := CHEMIN_SPRITES + fichier
	if not ResourceLoader.exists(chemin):
		push_warning("Escalade : sheet manquant — " + chemin)
		return
	var tex := load(chemin) as Texture2D
	sf.add_animation(nom)
	sf.set_animation_loop(nom, boucle)
	sf.set_animation_speed(nom, fps)
	for i in nb_frames:
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(i * _celle, 0.0, _celle, _celle)
		sf.add_frame(nom, a)

func _process(delta: float) -> void:
	if not rendu_sprites or _anim == null:
		return
	if _land_t > 0.0:
		_land_t -= delta
	# flash de dégâts : joué une seule fois au passage en état « mort »
	if mort and not _etait_mort:
		_etait_mort = true
		if _anim_player != null and _anim_player.has_animation("degats"):
			_anim_player.play("degats")
	elif not mort:
		_etait_mort = false
	var nom := _animation_courante()
	if _anim.animation != nom:
		_anim.play(nom)
	_anim.flip_h = face < 0
	# même transformation que le corps procédural : ancre aux pieds,
	# inclinaison + squash/stretch, échelle sprite (66 ou 132) px → hauteur
	# logique identique dans les deux cas (Donnees.ph / hauteur)
	var s := Donnees.ph / _hauteur_perso
	var tilt := 0.0
	if etat == "dash":
		tilt = dash_dx * 0.14
	elif au_sol:
		if abs(vx) > 40.0:
			tilt = face * 0.08
	else:
		tilt = clampf(vx * 0.00012, -0.1, 0.1)
	_anim.transform = Transform2D(tilt, Vector2(x + Donnees.pw * 0.5, y + Donnees.ph)) \
		.scaled_local(Vector2(squash_x * s, squash_y * s))

func _animation_courante() -> String:
	if mort:
		return "hurt"
	if _land_t > 0.0:
		return "land"
	if etat == "dash":
		if _anim.sprite_frames.has_animation("dash"):
			return "dash"
		return "jump"    # sheet dash pas encore régénéré
	if not au_sol:
		return "jump" if vy < 0.0 else "fall"
	if abs(vx) > 30.0:
		return "run"
	return "idle"

func reinitialiser(px: float, py: float) -> void:
	x = px
	y = py
	vx = 0.0
	vy = 0.0
	etat = "normal"
	dash_dispo = true
	mort = false
	mort_t = 0.0
	squash_x = 1.0
	squash_y = 1.0
	scarf.clear()
	sauts_restants = 0
	buffer = 0.0
	coyote = 0.0
	t_cut = false
	au_sol = false
	queue_redraw()
	_land_t = 0.0
	_etait_mort = false
	if _anim != null:
		_anim.modulate = Color(1, 1, 1)

# ---- collisions AABB (portage de bougeAxe) ----

func _chevauche(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.position.x + b.size.x \
		and a.end.x > b.position.x \
		and a.position.y < b.position.y + b.size.y \
		and a.end.y > b.position.y

# marche automatique : franchit les marches de terrain organique
# (colonnes de collision à toits irréguliers) sans se bloquer.
const MARCHE_H := 12.0

func _bouge_axe_marche(dx: float) -> void:
	var y_avant := y
	x += dx
	var hit := Rect2(x, y, Donnees.pw, Donnees.ph)
	for s in solides:
		var r: Rect2 = s["r"]
		if not _chevauche(hit, r):
			continue
		var y_cible := r.position.y - Donnees.ph
		var marche := y_avant - y_cible
		if marche > 0.0 and marche <= MARCHE_H:
			# la marche est assez basse : tester position surmontée
			var hit2 := Rect2(x, y_cible, Donnees.pw, Donnees.ph)
			var bloque := false
			for s2 in solides:
				if _chevauche(hit2, s2["r"]):
					bloque = true
					break
			var sonde := Rect2(x, y_cible + Donnees.ph, Donnees.pw, 3.0)
			var sol := false
			for s3 in solides:
				if _chevauche(sonde, s3["r"]):
					sol = true
					break
			if not bloque and sol:
				y = y_cible
				return
		# blocage normal (mur ou marche trop haute)
		if dx > 0.0:
			x = r.position.x - Donnees.pw
		else:
			x = r.position.x + r.size.x
		return

func bouge_axe(dx: float, dy: float) -> bool:
	x += dx
	y += dy
	var hit := Rect2(x, y, Donnees.pw, Donnees.ph)
	for s in solides:
		var r: Rect2 = s["r"]
		if _chevauche(hit, r):
			if dx > 0.0:
				x = r.position.x - Donnees.pw
			elif dx < 0.0:
				x = r.position.x + r.size.x
			if dy > 0.0:
				y = r.position.y - Donnees.ph
				vy = 0.0
			elif dy < 0.0:
				y = r.position.y + r.size.y
				vy = 0.0
			return true
	return false

# ---- vent (mécanique niveaux VIII) : poussée si le centre est dans la zone ----
var vents: Array = []         # [{r: Rect2, pus: float, rafale: {}}]
var temps_niveau := 0.0

func _rafale_active(v: Dictionary) -> bool:
	if not v.has("rafale"):
		return true
	var per: float = v["rafale"]["periode"]
	var dur: float = v["rafale"]["duree"]
	var dec: float = v["rafale"].get("decalage", 0.0)
	var phase := fmod(temps_niveau + dec, per)
	return phase < dur

func _vent_sur_joueur() -> float:
	var cx := x + Donnees.pw * 0.5
	var cy := y + Donnees.ph * 0.5
	var pus := 0.0
	for v in vents:
		var r: Rect2 = v["r"]
		if cx < r.position.x or cx > r.end.x or cy < r.position.y or cy > r.end.y:
			continue
		if not _rafale_active(v):
			continue
		pus += v["pus"]
	return pus

# ---- un pas de simulation (dt = 1/120, comme le web) ----

func pas_simulation(dt: float) -> void:
	tps += dt
	var P: Dictionary = Donnees.phys
	var E := Entrees

	if etat == "dash":
		dash_t += dt
		bouge_axe(dash_dx * P["dashV"] * dt, 0.0)
		bouge_axe(0.0, dash_dy * P["dashV"] * dt)
		scarf.push_front(Vector2(x + Donnees.pw * 0.5 - float(face) * 5.0, y + 4.0))
		if scarf.size() > 9:
			scarf.pop_back()
		if dash_t >= P["dashDuree"]:
			etat = "normal"
			vx = dash_dx * P["dashV"] * 0.55
			vy = dash_dy * P["dashV"] * 0.35
		queue_redraw()
		return

	# --- lancement du dash (8 directions) ---
	if E.consommer_appui("dash") and dash_dispo:
		var dx := (1.0 if E.est_enfonce("droite") else 0.0) - (1.0 if E.est_enfonce("gauche") else 0.0)
		var dy := (1.0 if E.est_enfonce("bas") else 0.0) - (1.0 if E.est_enfonce("haut") else 0.0)
		if dx == 0.0 and dy == 0.0:
			dx = face
		var l := sqrt(dx * dx + dy * dy)
		dash_dx = dx / l
		dash_dy = dy / l
		etat = "dash"
		dash_t = 0.0
		dash_dispo = false
		dash_lance.emit(Vector2(x + Donnees.pw * 0.5, y + Donnees.ph * 0.5))
		queue_redraw()
		return

	# --- glace : sonde sous les pieds ---
	var sur_glace := false
	if au_sol:
		var sonde := Rect2(x, y + Donnees.ph, Donnees.pw, 2.0)
		for s in solides:
			if s.get("glace", false) and _chevauche(sonde, s["r"]):
				sur_glace = true
				break

	# --- course horizontale ---
	var dir := (1.0 if E.est_enfonce("droite") else 0.0) - (1.0 if E.est_enfonce("gauche") else 0.0)
	if dir != 0.0:
		face = int(sign(dir))
	var acc: float = P["accAir"]
	if au_sol:
		if sur_glace:
			acc = P["accSol"] * 0.5
		else:
			acc = P["accSol"]
	var fr: float = P["fricAir"]
	if au_sol:
		fr = P["fricGlace"] if sur_glace else P["fricSol"]
	if dir != 0.0:
		vx += dir * acc * dt
		vx = clampf(vx, -P["maxRun"], P["maxRun"])
	else:
		var f := fr * dt
		if abs(vx) <= f:
			vx = 0.0
		else:
			vx -= sign(vx) * f

	# --- vent ---
	var pus_vent := _vent_sur_joueur()
	if pus_vent != 0.0:
		vx = clampf(vx + pus_vent * dt, -900.0, 900.0)

	# --- coyote time + jump buffer (+ double saut si compétence) ---
	coyote -= dt
	buffer -= dt
	if E.consommer_appui("saut"):
		buffer = P["buffer"]
	var double_saut: bool = bool(Donnees.recompenses_actives()["competences"].get("doubleSaut", false))
	if buffer > 0.0:
		if au_sol or coyote > 0.0:
			vy = -P["sautV"]
			au_sol = false
			coyote = 0.0
			buffer = 0.0
			t_cut = false
			sauts_restants = 1 if double_saut else 0
			squash_x = 0.7
			squash_y = 1.3
			saut_effectue.emit(Vector2(x + Donnees.pw * 0.5, y + Donnees.ph))
		elif double_saut and sauts_restants > 0:
			vy = -P["sautV"] * 0.92
			sauts_restants -= 1
			buffer = 0.0
			t_cut = false
			squash_x = 0.75
			squash_y = 1.25

	# --- gravité variable ---
	var saut_tenu := E.est_enfonce("saut")
	var g: float = P["gravBas"]
	if vy < 0.0 and not t_cut and saut_tenu:
		g = P["gravHaut"]
	vy = min(vy + g * dt, P["vyMax"])
	if not saut_tenu and vy < 0.0:
		t_cut = true

	# --- déplacement + collisions ---
	var etait_au_sol := au_sol
	var vy_avant := vy
	au_sol = false
	if etait_au_sol and vx != 0.0:
		_bouge_axe_marche(vx * dt)   # terrain organique : marche auto
	else:
		bouge_axe(vx * dt, 0.0)
	if bouge_axe(0.0, vy * dt):
		if vy_avant > 0.0:
			au_sol = true
			dash_dispo = true
			if not etait_au_sol:
				squash_x = 1.35
				squash_y = 0.65
				_land_t = 0.16   # pose « land » peinte pendant un quart de seconde
				atterrissage_effectue.emit(
					Vector2(x + Donnees.pw * 0.5, y + Donnees.ph), vy_avant, vx)
	if au_sol:
		coyote = P["coyote"]
		sauts_restants = 1 if double_saut else 0

	# retour progressif au repos (squash/stretch)
	squash_x = lerp(squash_x, 1.0, min(1.0, dt * 10.0))
	squash_y = lerp(squash_y, 1.0, min(1.0, dt * 10.0))

	# --- écharpe ---
	scarf.push_front(Vector2(x + Donnees.pw * 0.5 - float(face) * 5.0, y + 4.0))
	if scarf.size() > 9:
		scarf.pop_back()

	# --- dangers ---
	var hb := Rect2(x + 2.0, y + 2.0, Donnees.pw - 4.0, Donnees.ph - 4.0)
	for p in piques:
		if p.get("coupe", "") != "" and coupe.get(p["coupe"], false):
			continue
		if _chevauche(hb, p["r"]):
			joueur_mort.emit("piques")
			return
	if y > hauteur_niveau:
		joueur_mort.emit("chute")
		return

	# --- nœuds de vigne dorés (interrupteurs, mécanique IX) : contact →
	# coupe la ronce porteuse de l'id. Portage fidèle de game.js.
	# L'état « coupé » survit au respawn et ne se réinitialise qu'au
	# chargement du niveau (comme niveauEtat.coupes du web).
	for it in interrupteurs:
		if it["actif"]:
			continue
		var pos_noeud: Vector2 = it["pos"]
		if _chevauche(hb, Rect2(pos_noeud.x - 12.0, pos_noeud.y - 12.0, 24.0, 24.0)):
			it["actif"] = true
			coupe[it["id"]] = true
			noeud_coupe.emit(pos_noeud)

	# --- haricots (ex-étoiles) ---
	var centre := Vector2(x + Donnees.pw * 0.5, y + Donnees.ph * 0.5)
	for e in get_meta("haricots", []):
		if e.get("pris", false):
			continue
		if Utl.dist2(centre, e["pos"]) < 576.0:   # 24*24 (ramassage generous)
			e["pris"] = true
			haricot_pris.emit(e["pos"])

	# --- sortie (ex-drapeau : zone de transition vers la salle suivante) ---
	if not gagne and sortie.size != Vector2.ZERO and _chevauche(hb, sortie):
		gagne = true
		niveau_termine.emit()

	queue_redraw()

# ============================================================
# Rendu (d'après joueurLisse / echarpeLisse de rendu_peinture.js)
# ============================================================

func _draw() -> void:
	if mort:
		return
	var sk: Dictionary = Donnees.skin_actif()
	var col_echarpe := Utl.hc(sk.get("echarpe", "#ff5b6a"))
	var col_cheveux := Utl.hc(sk.get("cheveux", "#8a4a3a"))
	var cx := x + Donnees.pw * 0.5
	var cy := y + Donnees.ph

	# halo de présence : le joueur reste lisible sur tous les fonds
	draw_texture_rect(_tex_halo_joueur,
		Rect2(cx - 30.0, y + Donnees.ph * 0.5 - 30.0, 60, 60), false,
		Color(_halo_col.r, _halo_col.g, _halo_col.b, 0.10))

	if rendu_sprites and _anim != null:
		# Jacques peint : l'AnimatedSprite2D (enfant) remplace tout le corps
		# procédural ; on ne conserve que les effets (traînées, halo dash).
		_dessiner_effets()
		return

	# inclinaison (dash / course / air) + squash/stretch autour des pieds
	var tilt := 0.0
	if etat == "dash":
		tilt = dash_dx * 0.14
	elif au_sol:
		if abs(vx) > 40.0:
			tilt = face * 0.08
	else:
		tilt = clamp(vx * 0.00012, -0.1, 0.1)

	# transformation : translation pieds → rotation → échelle → retour
	var xf := Transform2D(tilt, Vector2(cx, cy)) \
		.scaled_local(Vector2(squash_x, squash_y)) \
		* Transform2D(0.0, Vector2(-cx, -cy))
	draw_set_transform_matrix(xf)

	# jambes animées (cycle de course) sous le corps
	var run := 0.0
	if au_sol and abs(vx) > 30.0:
		run = sin(tps * 16.0) * 3.0
	draw_texture_rect(_tex_jambe, Rect2(x + 2.0 + run, y + Donnees.ph - 5.0, 4.5, 5.5), false, Color(1, 1, 1))
	draw_texture_rect(_tex_jambe, Rect2(x + Donnees.pw - 6.5 - run, y + Donnees.ph - 5.0, 4.5, 5.5), false, Color(1, 1, 1))

	# corps : capsule lisse en dégradé
	var h_corps := int(Donnees.ph * 0.72)
	draw_texture_rect(_tex_corps, Rect2(x, y, Donnees.pw, h_corps), false, Color(1, 1, 1))
	# salopette : bas du corps (rect arrondi sombre + liseré d'ombre)
	draw_texture_rect(_tex_corps,
		Rect2(x, y + Donnees.ph * 0.55, Donnees.pw, Donnees.ph * 0.45 + 5.0), false,
		Utl.hc(sk.get("salopette", "#3d7bff")))
	# cheveux : calotte + mèche avant
	draw_texture_rect(_tex_calotte, Rect2(x - 1.0, y - 1.5, Donnees.pw + 2.0, 6.0), false, Color(1, 1, 1))
	if face > 0:
		draw_rect(Rect2(x + Donnees.pw - 4.0, y + 1.0, 4.0, 3.5), col_cheveux)
	else:
		draw_rect(Rect2(x, y + 1.0, 4.0, 3.5), col_cheveux)

	# yeux (avec clignement lent, comme le web)
	var ox := 1.0 if face > 0 else -1.0
	var eh := 1.0 if sin(tps * 1.1 + 2.0) > 0.982 else 3.6
	var col_yeux := Color("#20243a")
	draw_rect(Rect2(cx + ox - 3.4, y + 6.0, 2.0, eh), col_yeux)
	draw_rect(Rect2(cx + ox + 1.4, y + 6.0, 2.0, eh), col_yeux)

	# chapeau (skin « Tenue de l'Ancien »)
	if sk.get("chapeau", null) != null:
		var col_chapeau := Utl.hc(sk["chapeau"])
		draw_rect(Rect2(cx - Donnees.pw * 0.5 - 2.5, y - 2.0, Donnees.pw + 5.0, 2.6), col_chapeau)
		draw_texture_rect(_tex_calotte, Rect2(cx - Donnees.pw * 0.5 + 1.5, y - 7.0, Donnees.pw - 3.0, 4.0), false, col_chapeau)

	draw_set_transform_matrix(Transform2D.IDENTITY)

	# mèche arrière : flotte contre le vent, ondule en l'air
	if sk.get("cheveux", null) != null:
		var flap: float = clampf(-vx * 0.02, -3.0, 3.0)
		if not au_sol:
			flap += sin(tps * 6.0) * 1.2
		var mx: float = x - 1.0 - flap if face > 0 else x + Donnees.pw + 1.0 + flap
		var pts := PackedVector2Array([
			Vector2(cx + (-Donnees.pw * 0.5 if face > 0 else Donnees.pw * 0.5), y + 3.0),
			Vector2(mx, y + 4.0),
			Vector2(mx + (-2.0 if face > 0 else 2.0), y + 7.0),
		])
		draw_polyline(pts, col_cheveux, 2.4, true)

	# écharpe : ruban en segments épaisseurs décroissants
	if scarf.size() >= 2:
		for i in scarf.size() - 1:
			var a: Vector2 = scarf[i]
			var b: Vector2 = scarf[i + 1]
			var ep := 5.0 - (float(i) / float(scarf.size())) * 3.2
			draw_line(a, b, col_echarpe, ep, true)

	_dessiner_effets()


# Effets conservés dans les DEUX modes de rendu (sprite et procédural) :
# traînées de dash + halo « dash prêt » sous les pieds.
func _dessiner_effets() -> void:
	var cx := x + Donnees.pw * 0.5
	# traînées de dash : afterimages du corps (silhouettes douces qui
	# s'estompent) + filets de lumière étirés — plus de lignes dures
	if etat == "dash":
		var h_after := int(Donnees.ph * 0.72)
		for k in range(1, 5):
			var gx := x - dash_dx * (7.0 + k * 9.0)
			var gy := y - dash_dy * (7.0 + k * 9.0)
			var al := 0.30 - k * 0.06
			draw_texture_rect(_tex_corps,
				Rect2(gx, gy, Donnees.pw, h_after), false,
				Color("#cfeeff", al))
		# filets lumineux (seulement si le dash est assez horizontal)
		if abs(dash_dx) > abs(dash_dy) * 0.6:
			for k in range(2):
				var lg := 30.0 - k * 8.0
				var fy := y + 7.0 + k * 9.0
				draw_texture_rect(_tex_halo_pieds,
					Rect2(cx - dash_dx * (18.0 + k * 10.0) - lg * 0.5,
						fy - 2.0, lg, 4.0), false,
					Color("#e8f7ff", 0.20 - k * 0.07))

	# dash prêt : halo doux STATIQUE sous les pieds (aucun scintillement)
	if dash_dispo and au_sol:
		draw_texture_rect(_tex_halo_pieds,
			Rect2(cx - 12.0, y + Donnees.ph - 10.0, 24, 24), false,
			Color("#8be0ff", 0.16))