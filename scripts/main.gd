extends Node
# ============================================================
# Main — amorçage, états de session (menu / jeu / pause / bilan),
# capture d'écran pour les boucles d'amélioration DA.
#
# Démarrage : MENU principal (menu.gd) → sélection des 16 niveaux → jeu.
# Exceptions (boucles de captures / tests automatisés) : --niveau=,
# --demo, --veille-plans chargent le niveau directement.
#
# Captures :  godot --path escalade-godot -- --capture=chemin.png
#             [--capture-attendre=4.0] [--niveau=id] [--joueur=x,y]
#             [--demo] [--pause] [--ecran=menu|selection|equipement|parametres]
#             [--rendu=2d|25d] force le mode de rendu (captures 2.5D)
# En jeu : F12 → user://captures/.
# ============================================================

const NiveauScript := preload("res://scripts/niveau.gd")
const NiveauScript3D := preload("res://scripts/niveau_3d.gd")
const HudScript := preload("res://scripts/hud.gd")
const MenuScript := preload("res://scripts/menu.gd")
const PanneauTouchesScript := preload("res://scripts/ui_panneau_touches.gd")
const PolicesScript := preload("res://scripts/ui_polices.gd")

var niveau: Node
var hud: CanvasLayer
var cl_pause: CanvasLayer
var cl_bilan: CanvasLayer
var menu: CanvasLayer
var etat_session := "menu"    # menu | jeu | pause | bilan
var t_capture := 0.0
var capture_chemin := ""
var capture_attente := 3.5
var joueur_debug := ""      # --joueur=x,y : cadrer une capture ailleurs dans le niveau
var demo := false           # --demo : course auto + sauts au bord (test jouabilité)
var capture_dash := false   # --capture-dash : capture la frame où le dash est actif
var pause_debug := false    # --pause : ouvrir le menu pause (capture de l'UI)
var veille_plans := false   # --veille-plans : éveiller tous les plans de haricot (captures)
var niveau_debug := ""      # --niveau=id : charger un niveau précis (captures DA par zone)
var ecran_debug := ""       # --ecran=… : ouvrir directement un écran du menu (captures)
var test_bug_selection := false  # --test-bug-selection : rejoue « finir un niveau → menu → sélection » (diagnostic bug écran vide)
var test_chute := false        # --test-chute : vérifie que la chute dans le vide tue sur chaque niveau
var _suivant_id := ""          # niveau proposé par le bouton « Niveau suivant » du bilan
var t_saut_demo := 0.0
var t_dash_demo := 3.0        # démo : cadence du dash automatique (captures)
var rendu_force := ""      # --rendu=2d|25d : force le mode de rendu (captures/tests)
var zoom_debug := 0.0      # --zoom=N : divise la size caméra ortho (captures gros plan)
var liste_noeuds := false  # --liste-noeuds : dump des nœuds 3D visibles (diagnostic DA)
var masquer_noms: Array = []  # --masquer=a,b : masque les nœuds dont le nom contient a/b (diagnostic DA)
var _mode_rendu := "2d"    # mode de rendu du nœud de niveau courant

var _niveau: Node
var _hud: CanvasLayer
var _panneau_pause

func _ready() -> void:
	# options de ligne de commande (captures automatisées)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			capture_chemin = a.substr("--capture=".length())
		elif a.begins_with("--capture-attendre="):
			capture_attente = float(a.substr("--capture-attendre=".length()))
		elif a.begins_with("--joueur="):
			joueur_debug = a.substr("--joueur=".length())
		elif a == "--demo":
			demo = true
		elif a == "--capture-dash":
			capture_dash = true
		elif a == "--veille-plans":
			veille_plans = true
		elif a.begins_with("--niveau="):
			niveau_debug = a.substr("--niveau=".length())
		elif a == "--pause":
			pause_debug = true
		elif a.begins_with("--ecran="):
			ecran_debug = a.substr("--ecran=".length())
		elif a.begins_with("--rendu="):
			rendu_force = a.substr("--rendu=".length())
		elif a.begins_with("--zoom="):
			zoom_debug = float(a.substr("--zoom=".length()))
		elif a == "--liste-noeuds":
			liste_noeuds = true
		elif a.begins_with("--masquer="):
			for nom in a.substr("--masquer=".length()).split(","):
				if nom != "":
					masquer_noms.append(nom)
		elif a == "--test-bug-selection":
			test_bug_selection = true
		elif a == "--test-chute":
			test_chute = true

	# démarrage en jeu direct uniquement pour les boucles automatiques ;
	# sinon : MENU principal (accès à tous les niveaux via la sélection)
	var demarrage_jeu := niveau_debug != "" or demo or veille_plans or test_chute

	_mode_rendu = _mode_rendu_courant()
	_niveau = _creer_noeud_niveau(demarrage_jeu)
	add_child(_niveau)
	# diagnostic zoom (captures uniquement) : gros plan sur le joueur
	if zoom_debug > 0.0:
		for c in _niveau.find_children("*", "Camera3D", true, false):
			(c as Camera3D).size /= zoom_debug
	_connecter_niveau()

	_hud = HudScript.new()
	_hud.name = "HUD"
	add_child(_hud)
	_hud.menu_demande.connect(_ouvrir_pause)

	_creer_pause()
	_creer_bilan()

	if demarrage_jeu:
		# ---- jeu direct (captures, démo, --niveau=) ----
		etat_session = "jeu"
		_hud.construire(
			String(_niveau.donnees_niveau.get("nom", "")),
			String(_niveau.donnees_niveau.get("indice", "")))
		# état initial du HUD : le niveau s'est chargé (et a émis haricots_changes)
		# avant la connexion du signal et la création du HUD — on repousse l'état
		_sur_haricots(_niveau.haricots_pris, _niveau.haricots.size())

		# capture de l'UI pause (boucles d'amélioration)
		if pause_debug:
			_niveau.etat = "pause"
			etat_session = "pause"
			cl_pause.visible = true

		# niveau forcé (captures DA par ambiance) + HUD à jour
		if niveau_debug != "":
			_niveau.charger_niveau(niveau_debug)
			_hud.construire(
				String(_niveau.donnees_niveau.get("nom", "")),
				String(_niveau.donnees_niveau.get("indice", "")))
			_sur_haricots(_niveau.haricots_pris, _niveau.haricots.size())

		# position debug (captures ciblées : porte de lumière, checkpoint…)
		# APRÈS charger_niveau : sinon la position est réinitialisée par le
		# chargement (les captures « ailleurs dans le niveau » étaient fausses)
		if joueur_debug != "":
			var p := joueur_debug.split(",")
			if p.size() == 2:
				_niveau.placer_joueur_debug(float(p[0]), float(p[1]))

		# diagnostic DA : masquer des nœuds par nom (élimination binaire
		# des sources d'artefacts visuels, ex. ovales bleus niveau IV)
		if not masquer_noms.is_empty():
			var caches := 0
			var noms_caches: Array = []
			for n in _niveau.find_children("*", "Node", true, false):
				for motif in masquer_noms:
					if String(n.name).contains(String(motif)):
						n.visible = false
						caches += 1
						noms_caches.append(String(n.name))
						break
			print("MASQ motifs=", masquer_noms, " caches=", caches, " ", noms_caches)
			if OS.get_environment("JAKOBOU_DEBUG_245") != "":
				get_tree().create_timer(1.7).timeout.connect(_dbg245)

		# éveil des plans de haricot (captures du checkpoint éveillé)
		if veille_plans:
			for plan in _niveau.plans:
				plan.activer()
				plan._croissance = 1.0   # croissance terminée pour la capture

		# mode démo : le joueur court à droite et saute au bord des plateformes
		if demo:
			Entrees.debug_enfonce = {"droite": true, "saut": false}

		# diagnostic DA : lister les nœuds 3D visibles (classe, position,
		# matériau) puis quitter — identification sans capture d'objets
		# suspects (ex. ovales bleus inconnus, niveau IV).
		if liste_noeuds:
			get_tree().create_timer(2.0).timeout.connect(_dump_noeuds_3d)

		# test automatisé : la chute dans le vide doit tuer sur chaque niveau
		if test_chute:
			_scenario_test_chute()
	else:
		# ---- MENU principal ----
		etat_session = "menu"
		_hud.visible = false
		_niveau.visible = false
		_definir_simulation(false)
		menu = MenuScript.new()
		menu.name = "Menu"
		add_child(menu)
		menu.niveau_demande.connect(_lancer_niveau)
		if ecran_debug != "":
			menu.ouvrir_ecran(ecran_debug)
		if test_bug_selection:
			_scenario_bug_selection()

func _dbg245() -> void:
	for n in _niveau.find_children("*", "Node", true, false):
		if String(n.name).contains("245"):
			print("DBG245 t1.7 ", n.get_class(), " ", n.name, " pos=", n.global_transform.origin, " visible=", n.visible)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		print("DBG245 cam=", cam.global_transform.origin)

func _dump_noeuds_3d() -> void:
	print("DIAG-NODES debut")
	for n in _niveau.find_children("*", "Node3D", true, false):
		var noeud := n as Node3D
		if not noeud.visible:
			continue
		# nœud parent masqué → tout l'enfant est invisible
		var parent := noeud.get_parent()
		var masque := false
		while parent != null:
			if parent is CanvasItem and not (parent as CanvasItem).visible:
				masque = true
				break
			parent = parent.get_parent()
		if masque:
			continue
		var o := noeud.global_transform.origin
		var ligne := noeud.get_class() + " '" + noeud.name + "' pos=" \
			+ str(Vector3i(roundi(o.x), roundi(o.y), roundi(o.z)))
		var mat: Material = null
		if noeud is MeshInstance3D:
			var mi := noeud as MeshInstance3D
			if mi.mesh != null:
				ligne += " mesh=" + mi.mesh.get_class()
			mat = mi.material_override
		if noeud is MultiMeshInstance3D:
			ligne += " [MultiMesh]"
			mat = (noeud as MultiMeshInstance3D).material_override
		elif noeud is Sprite3D:
			mat = (noeud as Sprite3D).material_override
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			var c := sm.albedo_color
			ligne += " albedo=" + str(Vector4i(roundi(c.r * 255.0), \
				roundi(c.g * 255.0), roundi(c.b * 255.0), \
				roundi(c.a * 255.0))) \
				+ " tex=" + str(sm.albedo_texture != null)
		print(ligne)
	print("DIAG-NODES fin")
	get_tree().quit()

# Diagnostic du bug « écran vide après avoir fini un niveau » :
# menu → sélection → lancer un niveau → finir (bilan) → retour menu → sélection.
func _scenario_bug_selection() -> void:
	menu.ouvrir_ecran("selection")
	get_tree().create_timer(1.5).timeout.connect(func(): _lancer_niveau("eveil"))
	# t=3.0 : on simule la FIN du niveau — le voile coulissant reste à x=0
	# (état réel après _sur_sortie) puis bilan
	get_tree().create_timer(3.0).timeout.connect(func():
		if _niveau.voile != null:
			_niveau.voile.position = Vector2.ZERO
		_sur_fin({"temps": 12.0, "par_temps": 25.0, "nom": "Test",
			"haricots": 1, "total_haricots": 3, "morts": 0}))
	get_tree().create_timer(4.5).timeout.connect(_retour_menu)
	# t=6.0 : l'utilisateur CHANGE de niveau → c'est ici que l'écran vide
	# apparaissait (voile toujours à x=0). Sans le fix, la capture est noire.
	get_tree().create_timer(6.0).timeout.connect(func(): _lancer_niveau("eveil"))
	get_tree().create_timer(7.5).timeout.connect(_diagnostic_selection)

# ---- test automatisé : mort par chute dans le vide, niveau par niveau ----
# godot --headless --path . -- --test-chute [--rendu=2d]
# Téléporte le joueur sous chaque niveau et vérifie que joueur_mort("chute")
# se déclenche. Code de sortie : 0 si tous les niveaux tuent, 1 sinon.
var _chute_cause := ""

func _scenario_test_chute() -> void:
	await get_tree().process_frame
	_niveau.joueur.joueur_mort.connect(func(c: String): _chute_cause = c)
	var echecs: Array = []
	for n in Donnees.niveaux:
		var id := String(n.get("id", ""))
		if id == "":
			continue
		_chute_cause = ""
		_niveau.charger_niveau(id)
		var h := float(n.get("h", 1000))
		var w := float(n.get("w", 2000))
		_niveau.placer_joueur_debug(w * 0.5, h + 120.0)
		var t_fin := Time.get_ticks_msec() + 5000
		var mort := false
		while Time.get_ticks_msec() < t_fin:
			await get_tree().physics_frame
			if _niveau.joueur.mort:
				mort = true
				break
		var ok := mort and _chute_cause == "chute"
		print("TEST-CHUTE ", id, " → mort=", mort, " cause=", _chute_cause,
			" — ", "OK" if ok else "ECHEC")
		if not ok:
			echecs.append(id)
	print("TEST-CHUTE FIN — échecs: ",
		str(echecs) if not echecs.is_empty() else "aucun")
	get_tree().quit(1 if not echecs.is_empty() else 0)

func _diagnostic_selection() -> void:
	print("DIAG-BUG etat_session=", etat_session, " menu_null=", menu == null)
	if menu != null:
		print("DIAG-BUG menu.visible=", menu.visible, " etat=", menu.etat)
		var scr = menu.get("_ecrans")
		if scr is Dictionary and scr.has("selection"):
			var e = scr["selection"]
			print("DIAG-BUG selection.visible=", e.visible,
				" children=", e.get_child_count())
			for c in e.get_children():
				print("   - ", c.get_class(), " ", c.name,
					" visible=", c.visible, " pos=", c.position)

# ---- mode de rendu : 2D (référence) ou 2.5D (scène parallèle) ----

func _mode_rendu_courant() -> String:
	if rendu_force != "":
		return rendu_force
	return String(Sauvegarde.options.get("rendu", "2d"))

func _creer_noeud_niveau(p_demarrage_jeu: bool) -> Node:
	var noeud: Node
	if _mode_rendu_courant() == "25d":
		noeud = NiveauScript3D.new()
	else:
		noeud = NiveauScript.new()
	noeud.name = "Niveau"
	noeud.demarrage_auto = p_demarrage_jeu
	return noeud

func _connecter_niveau() -> void:
	_niveau.haricots_changes.connect(_sur_haricots)
	_niveau.chrono_change.connect(_sur_chrono)
	_niveau.niveau_fin.connect(_sur_fin)
	_niveau.pause_demandee.connect(_sur_pause)

# reconstruit le nœud de niveau si l'option « Rendu 2D / 2.5D » a changé
func _echanger_mode_rendu() -> void:
	var mode := _mode_rendu_courant()
	if _niveau != null and mode == _mode_rendu:
		return
	var id := ""
	if _niveau != null:
		if not _niveau.donnees_niveau.is_empty():
			id = String(_niveau.donnees_niveau.get("id", "eveil"))
		_niveau.free()
	_mode_rendu = mode
	_niveau = _creer_noeud_niveau(false)
	add_child(_niveau)
	_connecter_niveau()
	if id != "":
		_niveau.charger_niveau(id)

# coupe/rétablit la simulation (2D : le nœud lui-même ; 2.5D : le cerveau)
func _definir_simulation(actif: bool) -> void:
	_niveau.set_physics_process(actif)
	if _niveau.has_method("definir_simulation"):
		_niveau.definir_simulation(actif)

func _sur_haricots(pris: int, total: int) -> void:
	_hud.maj_haricots(pris, total)

func _sur_chrono(temps: float) -> void:
	_hud.maj_chrono(temps)

# bouton « Menu » du HUD : ouvre la pause (d'où « Menu principal »)
func _ouvrir_pause() -> void:
	if _niveau != null and _niveau.etat == "jeu":
		_niveau.etat = "pause"
	_sur_pause()

func _sur_pause() -> void:
	etat_session = "pause" if _niveau.etat == "pause" else "jeu"
	cl_pause.visible = etat_session == "pause"

func _sur_fin(stats: Dictionary) -> void:
	etat_session = "bilan"
	_afficher_bilan(stats)

# ---- navigation menu ↔ jeu ----

# lance un niveau depuis le menu (signal niveau_demande)
func _lancer_niveau(id: String) -> void:
	Entrees.purger()   # plus d'appuis périmés du menu (sinon pause immédiate)
	_echanger_mode_rendu()
	etat_session = "jeu"
	cl_bilan.visible = false   # depuis le bilan (« Niveau suivant »)
	if menu != null:
		menu.visible = false
	_hud.visible = true
	_hud.t_affichage = 0.0
	_niveau.visible = true
	_definir_simulation(true)
	_niveau.charger_niveau(id)
	_hud.construire(
		String(_niveau.donnees_niveau.get("nom", "")),
		String(_niveau.donnees_niveau.get("indice", "")))
	_sur_haricots(_niveau.haricots_pris, _niveau.haricots.size())

# retour au menu principal (depuis la pause ou le bilan)
func _retour_menu() -> void:
	Entrees.purger()
	etat_session = "menu"
	cl_pause.visible = false
	cl_bilan.visible = false
	_hud.visible = false
	_niveau.visible = false
	_definir_simulation(false)
	if menu == null:
		# cas --niveau/--demo sans menu : on en crée un pour revenir en arrière
		menu = MenuScript.new()
		menu.name = "Menu"
		add_child(menu)
		menu.niveau_demande.connect(_lancer_niveau)
	menu.visible = true
	# si on revient sur l'écran de sélection, rafraîchir les états des nœuds
	# (records récents, niveaux déverrouillés depuis la dernière partie)
	if menu.etat == "selection":
		menu.ouvrir_ecran("selection")

# ---- menu pause : reprise + réattribution des touches ----

func _creer_pause() -> void:
	cl_pause = CanvasLayer.new()
	cl_pause.layer = 9
	cl_pause.visible = false
	add_child(cl_pause)
	var fond := ColorRect.new()
	fond.color = Color(0.02, 0.02, 0.06, 0.66)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl_pause.add_child(fond)     # filtres par défaut : bloque les clics au jeu

	var panneau := Panel.new()
	panneau.set_anchors_preset(Control.PRESET_CENTER)
	panneau.offset_left = -210.0
	panneau.offset_top = -235.0
	panneau.offset_right = 210.0
	panneau.offset_bottom = 235.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.10, 0.94)
	style.border_color = Color("#e8a05a", 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	panneau.add_theme_stylebox_override("panel", style)
	cl_pause.add_child(panneau)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 26.0
	vb.offset_top = 18.0
	vb.offset_right = -26.0
	vb.offset_bottom = -18.0
	vb.add_theme_constant_override("separation", 7)
	panneau.add_child(vb)

	var titre := Label.new()
	titre.text = "PAUSE"
	titre.add_theme_font_override("font", PolicesScript.titre())
	titre.add_theme_font_size_override("font_size", 26)
	titre.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(titre)

	# grille de réattribution (partagée avec les paramètres du menu)
	_panneau_pause = PanneauTouchesScript.new()
	_panneau_pause.construire()
	vb.add_child(_panneau_pause)

	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 4)
	vb.add_child(esp)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	var b_menu := Button.new()
	b_menu.text = "Menu principal"
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.pressed.connect(_retour_menu)
	hb.add_child(b_menu)
	var b_rend := Button.new()
	b_rend.text = "Reprendre"
	b_rend.focus_mode = Control.FOCUS_NONE
	b_rend.pressed.connect(_reprendre)
	hb.add_child(b_rend)

	var aide := Label.new()
	aide.text = "Échap — reprendre"
	aide.add_theme_font_size_override("font_size", 11)
	aide.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(aide)

func _reprendre() -> void:
	if _niveau != null and _niveau.etat == "pause":
		_niveau.etat = "jeu"
	etat_session = "jeu"
	cl_pause.visible = false

# ---- bilan : panneau qui glisse depuis la droite (écran coulissant) ----

func _creer_bilan() -> void:
	cl_bilan = CanvasLayer.new()
	cl_bilan.layer = 10
	cl_bilan.visible = false
	add_child(cl_bilan)

func _afficher_bilan(stats: Dictionary) -> void:
	for e in cl_bilan.get_children():
		e.queue_free()
	var temps: float = stats["temps"]
	var par: float = stats["par_temps"]
	var sous_par := temps <= par and par > 0.0

	# niveau suivant proposé (enfant de l'arbre, sinon prochain non terminé)
	var id_courant := ""
	if not _niveau.donnees_niveau.is_empty():
		id_courant = String(_niveau.donnees_niveau.get("id", ""))
	var suivant := _niveau_suivant(id_courant)
	if suivant == id_courant:
		suivant = ""
	_suivant_id = suivant
	var larg := 560.0 if _suivant_id != "" else 420.0

	var panneau := Panel.new()
	panneau.size = Vector2(larg, 300)
	panneau.position = Vector2(Donnees.vw + 20.0, (Donnees.vh - 300.0) * 0.5)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.12, 0.92)
	style.border_color = Color("#e8a05a", 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	panneau.add_theme_stylebox_override("panel", style)
	cl_bilan.add_child(panneau)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 30
	vb.offset_top = 24
	vb.offset_right = -30
	vb.add_theme_constant_override("separation", 10)
	panneau.add_child(vb)

	vb.add_child(_lbl(String(stats["nom"]), 20, Color("#ffd75e")))
	vb.add_child(_lbl("Temps  " + Utl.format_temps(temps)
		+ ("   ★ sous le temps par (%s)" % Utl.format_temps(par) if sous_par
		else "   (par : %s)" % Utl.format_temps(par)), 13, Color(1, 1, 1, 0.85)))
	vb.add_child(_lbl("Haricots  %d/%d" % [stats["haricots"], stats["total_haricots"]],
		13, Color("#ffd75e", 0.9)))
	vb.add_child(_lbl("Chutes  %d" % stats["morts"], 13, Color(1, 1, 1, 0.7)))
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 8)
	vb.add_child(esp)
	vb.add_child(_lbl("La porte de lumière mène plus loin…", 11, Color(1, 1, 1, 0.5)))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	if _suivant_id != "":
		var b_suiv := Button.new()
		b_suiv.text = "Niveau suivant  (Entrée)"
		b_suiv.focus_mode = Control.FOCUS_NONE
		b_suiv.pressed.connect(func(): _lancer_niveau(_suivant_id))
		hb.add_child(b_suiv)
	var b_rejouer := Button.new()
	b_rejouer.text = "Rejouer  (R)"
	b_rejouer.focus_mode = Control.FOCUS_NONE
	b_rejouer.pressed.connect(_redemarrer)
	hb.add_child(b_rejouer)
	var b_menu := Button.new()
	b_menu.text = "Menu  (Échap)"
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.pressed.connect(_retour_menu)
	hb.add_child(b_menu)

	cl_bilan.visible = true
	var tw := create_tween()
	tw.tween_property(panneau, "position:x",
		(Donnees.vw - larg) * 0.5, 0.5) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# identifiant du niveau suivant après id : enfant direct de l'arbre ;
# sinon premier nœud déverrouillé non terminé (prochain_noeud).
func _niveau_suivant(id: String) -> String:
	if id == "":
		return Donnees.prochain_noeud()
	for cand in Donnees.arbre:
		var par = cand.get("parent", null)
		if par != null and String(par) == id:
			return String(cand.get("id", ""))
	var prochain := Donnees.prochain_noeud()
	return "" if prochain == id else prochain

func _lbl(txt: String, taille: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# ---- entrées globales ----

func _unhandled_input(event: InputEvent) -> void:
	# réattribution en cours (menu pause) : la prochaine touche pressée est captée
	if _panneau_pause != null and cl_pause.visible \
			and _panneau_pause.ecoute_active():
		_panneau_pause.traiter_touche(event)
		return
	# plein écran : F11 par défaut (JAMAIS F par défaut — demande utilisateur),
	# réattribuable dans les paramètres (phase méta)
	if event is InputEventKey and event.pressed and not event.echo:
		if (Entrees.binds.get("plein_ecran", []) as Array).has(event.keycode):
			var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_WINDOWED if fs
				else DisplayServer.WINDOW_MODE_FULLSCREEN)
	# menu principal : tout est géré par menu.gd
	if etat_session == "menu":
		return
	# bilan : R rejouer, Échap retour menu
	if etat_session == "bilan" and event is InputEventKey \
			and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_redemarrer()
		elif event.keycode == KEY_ESCAPE:
			_retour_menu()
		elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER \
				or event.keycode == KEY_N) and _suivant_id != "":
			_lancer_niveau(_suivant_id)

func _redemarrer() -> void:
	etat_session = "jeu"
	cl_bilan.visible = false
	if _niveau.donnees_niveau.is_empty():
		_niveau.charger_niveau("eveil")
	else:
		_niveau.charger_niveau(String(_niveau.donnees_niveau.get("id", "eveil")))
	_hud.t_affichage = 0.0

# ---- captures d'écran (boucles d'amélioration DA) ----

func _physics_process(delta: float) -> void:
	# --- mode démo : saut déclenché à l'approche d'un bord ---
	if demo and _niveau != null and _niveau.joueur != null:
		var j = _niveau.joueur
		if not j.mort and _niveau.etat == "jeu":
			# sonde profonde (30 px) : ne déclenche le saut que sur un vrai
			# gouffre, jamais sur les creux du toit organique (sinon le bot
			# saute en milieu de pilier, perd la vitesse et tombe court).
			var pied := Rect2(j.x + Donnees.pw + 4.0, j.y + Donnees.ph - 2.0,
				10.0, 30.0)
			var sol_ahead := false
			for s in _niveau.solides:
				if pied.intersects(s["r"]):
					sol_ahead = true
					break
			if j.au_sol and not sol_ahead:
				Entrees.appuyer_demo("saut")
				t_saut_demo = 0.45        # tenu jusqu'à l'apex : pleine hauteur
		if t_saut_demo > 0.0:
			t_saut_demo -= delta
			Entrees.debug_enfonce["saut"] = true
		else:
			Entrees.debug_enfonce["saut"] = false
		# dash périodique au sol (captures des effets de dash)
		t_dash_demo -= delta
		if t_dash_demo <= 0.0:
			if j.au_sol and absf(j.vx) > 120.0:
				Entrees.appuyer_demo("dash")
				t_dash_demo = 2.5
			else:
				t_dash_demo = 0.3   # réessaie bientôt

func _process(delta: float) -> void:
	if capture_chemin != "":
		t_capture += delta
		# --capture-dash : attendre que le joueur soit VRAIMENT en dash
		# (pose figée au milieu du dash) puis capturer la frame.
		if capture_dash and _niveau != null and _niveau.joueur != null \
				and _niveau.etat == "jeu" \
				and String(_niveau.joueur.etat) == "dash" \
				and float(_niveau.joueur.dash_t) > 0.10:
			_capturer(capture_chemin)
			get_tree().quit()
		elif t_capture >= capture_attente:
			_capturer(capture_chemin)
			get_tree().quit()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F12:
		DirAccess.make_dir_recursive_absolute("user://captures")
		var nom := "user://captures/escalade_%d.png" % Time.get_ticks_msec()
		_capturer(nom)
		print("Capture : ", nom)

func _capturer(chemin: String) -> void:
	# diagnostic de cadre (boucles d'amélioration)
	var n = _niveau
	if n != null and n.joueur != null:
		print("DIAG cam=", n.cam.position, " joueur=(", n.joueur.x, ",", n.joueur.y,
			") cam_x=", n.cam_x, " cam_y=", n.cam_y, " etat=", n.etat)
	else:
		print("DIAG menu (pas de niveau chargé) etat_session=", etat_session)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(chemin)
	if err != OK:
		push_error("Capture impossible : %s (err %d)" % [chemin, err])
	else:
		print("Capture enregistrée : ", chemin)