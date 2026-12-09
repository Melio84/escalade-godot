extends CanvasLayer
# ============================================================
# Menu — accès COMPLET au jeu (priorité 0 de la refonte 2026) :
#   MENU (titre) → SÉLECTION (arbre de la liane, 16 niveaux) → jeu
#   + ÉQUIPEMENT (skins) + PARAMÈTRES (touches, options) + HISTOIRE.
# Données de l'arbre : data/niveaux.json ("arbre" — même structure que
# l'ARBRE du web). Déverrouillage : nœud parent terminé, ou mode
# « tout déverrouiller » (équivalent du mode dév F2 du web).
# ============================================================

signal niveau_demande(id: String)

const Polices := preload("res://scripts/ui_polices.gd")
const ToileScript := preload("res://scripts/ui_toile_selection.gd")
const ApercuScript := preload("res://scripts/ui_apercu_skin.gd")
const PanneauTouchesScript := preload("res://scripts/ui_panneau_touches.gd")
const BrouillardScript := preload("res://scripts/ui_brouillard.gd")
const SKINS_ORDRE := ["alpiniste", "dore"]

# pages d'histoire (portage de HISTOIRE de js/monde.js) — jouées avant
# le niveau « haricot » (VI) à la première grimpe de l'histoire.
const HISTOIRE := [
	"Après la tempête, au sommet de la montagne, une graine dorée attendait Jacques…",
	"Tu la sèmes dans une fissure. En un clin d'œil, un haricot géant traverse les nuages.",
	"Là-haut, le Château du Nuage — et le secret qu'il cache depuis des siècles.",
	"Grimme, grimpe encore. Le sommet est à ta portée.",
]

const TYPES_LIBELLES := {
	"prologue": "Prologue", "tronc": "Tronc principal",
	"branche": "Branche", "sommet": "Sommet de branche",
}
const TYPES_COULEURS := {
	"prologue": Color("#8fd07c"), "tronc": Color("#e8a05a"),
	"branche": Color("#6fc3d0"), "sommet": Color("#ffd75e"),
}

var etat := "menu"          # menu | selection | equipement | parametres
var _racine: Control
var _rect_fondu: ColorRect

var _ecrans := {}           # état -> Control
var _noeuds := {}           # id -> Button (sélection)
var _ordre := []            # ids triés par y croissant (navigation clavier)
var _cible := "eveil"       # nœud visé (souris ou clavier)
var _toile: Control
var _brouillard: Control
var _bande_titre: Label
var _bande_info: Label
var _bande_mentor: Label
var _bande_aide: Label

var _cartes := {}           # equipement : id -> Panel
var _panneau_param
var _chk_tous := []         # CheckButtons « tout déverrouiller » (2 écrans)

var _cl_histoire: ColorRect
var _lab_histoire: Label
var _lab_histoire_bas: Label
var _i_histoire := 0
var _apres_histoire := ""

func _ready() -> void:
	layer = 12
	_racine = Control.new()
	_racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_racine)
	_racine.add_theme_font_override("font", Polices.texte())

	_construire_fond()
	_construire_ecran_menu()
	_construire_ecran_selection()
	_construire_ecran_equipement()
	_construire_ecran_parametres()
	_construire_histoire()
	_afficher("menu", false)

func ouvrir_ecran(nom: String) -> void:
	# utilisé par --ecran= (captures du menu)
	if _ecrans.has(nom):
		_afficher(nom, false)

# ============================================================
# Fond : ciel d'aube peint (asset validé) + voile de mise en valeur
# ============================================================

func _construire_fond() -> void:
	var ciel := TextureRect.new()
	ciel.texture = load("res://assets/fonds/aube/aube_ciel.png")
	ciel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ciel.stretch_mode = TextureRect.STRETCH_SCALE
	ciel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_racine.add_child(ciel)
	# voile sombre en bas + vignette douce pour la lisibilité du texte
	var voile := ColorRect.new()
	voile.color = Color(0.06, 0.03, 0.10, 0.38)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_racine.add_child(voile)
	_rect_fondu = ColorRect.new()
	_rect_fondu.color = Color(0.02, 0.02, 0.05, 0.0)
	_rect_fondu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect_fondu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_racine.add_child(_rect_fondu)

# ============================================================
# Écran MENU : titre + boutons
# ============================================================

func _construire_ecran_menu() -> void:
	var e := Control.new()
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	_racine.add_child(e)
	_ecrans["menu"] = e

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -220.0
	vb.offset_top = -190.0
	vb.offset_right = 220.0
	vb.offset_bottom = 120.0
	vb.add_theme_constant_override("separation", 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	e.add_child(vb)

	var titre := Label.new()
	titre.text = "ESCALADE"
	titre.add_theme_font_override("font", Polices.titre())
	titre.add_theme_font_size_override("font_size", 64)
	titre.add_theme_color_override("font_color", Color("#f5e9d5"))
	titre.add_theme_color_override("font_outline_color", Color("#2a1a33", 0.8))
	titre.add_theme_constant_override("outline_size", 8)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(titre)

	var sous := Label.new()
	sous.text = "Le haricot géant — grimpe vers le Château du Nuage"
	sous.add_theme_font_size_override("font_size", 14)
	sous.add_theme_color_override("font_color", Color("#ffd75e", 0.85))
	sous.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sous)

	var esp1 := Control.new()
	esp1.custom_minimum_size = Vector2(0, 26)
	vb.add_child(esp1)

	vb.add_child(_bouton_grand("JOUER", _afficher_selection))
	vb.add_child(_bouton_grand("ÉQUIPEMENT", _afficher_equipement))
	vb.add_child(_bouton_grand("PARAMÈTRES", _afficher_parametres))
	vb.add_child(_bouton_grand("QUITTER", func() -> void: get_tree().quit()))

	# mode « tout déverrouiller » (équivalent F2 du web : accès immédiat
	# à tous les niveaux — demande explicite de l'utilisateur)
	var chk := CheckButton.new()
	chk.text = "Tout déverrouiller (accès immédiat à tous les niveaux)"
	chk.add_theme_font_size_override("font_size", 12)
	chk.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	chk.button_pressed = bool(Sauvegarde.options.get("tout_deverrouille", false))
	chk.toggled.connect(_sur_tout_deverrouiller)
	chk.position = Vector2(Donnees.vw - 350.0, Donnees.vh - 40.0)
	e.add_child(chk)
	_chk_tous.append(chk)

	var pied := Label.new()
	pied.text = "Une grimpe de précision — 16 niveaux, une montagne"
	pied.add_theme_font_size_override("font_size", 11)
	pied.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	pied.position = Vector2(18.0, Donnees.vh - 30.0)
	e.add_child(pied)

func _afficher_selection() -> void:
	_afficher("selection")

func _afficher_equipement() -> void:
	_rafraichir_cartes()
	_afficher("equipement")

func _afficher_parametres() -> void:
	_afficher("parametres")

func _sur_tout_deverrouiller(v: bool) -> void:
	Sauvegarde.options["tout_deverrouille"] = v
	Sauvegarde.sauver()
	for c in _chk_tous:
		c.button_pressed = v   # synchronise les deux écrans

# bouton de menu principal : Cinzel, contour chaud au survol
func _bouton_grand(txt: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(300, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Polices.titre())
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", Color("#f5e9d5", 0.92))
	b.add_theme_color_override("font_hover_color", Color("#ffd75e"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.10, 0.55)
	style.border_color = Color("#e8a05a", 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", style)
	var survol := style.duplicate()
	survol.bg_color = Color(0.09, 0.06, 0.14, 0.75)
	survol.border_color = Color("#e8a05a", 0.9)
	b.add_theme_stylebox_override("hover", survol)
	b.add_theme_stylebox_override("pressed", survol)
	b.pressed.connect(fn)
	return b

# ============================================================
# Écran SÉLECTION : l'arbre vertical (liane + 16 nœuds)
# ============================================================

func _construire_ecran_selection() -> void:
	var e := Control.new()
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	_racine.add_child(e)
	_ecrans["selection"] = e

	# peinture : lianes + château (derrière les nœuds)
	_toile = ToileScript.new()
	_toile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toile.arbre = Donnees.arbre
	for n in Donnees.arbre:
		var _pid := String(n["id"])
		_toile.positions[_pid] = Vector2(
			float(n["pos"]["x"]), float(n["pos"]["y"]))
		_toile.types[_pid] = String(n.get("type", "prologue"))
	e.add_child(_toile)

	# boutons-retour
	e.add_child(_bouton_retour(Vector2(16.0, 12.0), _afficher_menu))

	# nœuds de l'arbre
	for n in Donnees.arbre:
		var id := String(n["id"])
		var pos: Vector2 = Vector2(float(n["pos"]["x"]), float(n["pos"]["y"]))
		var b := Button.new()
		b.custom_minimum_size = Vector2(40.0, 40.0)
		b.position = pos - Vector2(20.0, 20.0)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", Polices.titre())
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(_sur_noeud.bind(id))
		b.mouse_entered.connect(_sur_survol.bind(id))
		e.add_child(b)
		_noeuds[id] = b

	# brouillard des niveaux verrouillés — AU-DESSUS des boutons
	_brouillard = BrouillardScript.new()
	_brouillard.set_anchors_preset(Control.PRESET_FULL_RECT)
	e.add_child(_brouillard)

	# ordre clavier : du haut de l'écran vers le bas (y croissant)
	var paires := []
	for n in Donnees.arbre:
		paires.append([float(n["pos"]["y"]), String(n["id"])])
	paires.sort_custom(func(a, b): return a[0] < b[0])
	_ordre = []
	for entree in paires:
		_ordre.append(entree[1])

	# bandeau de détail (bas de l'écran)
	var bande := Panel.new()
	bande.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bande.offset_left = 0.0
	bande.offset_right = 0.0
	bande.offset_top = -96.0
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.04, 0.03, 0.09, 0.88)
	bs.border_color = Color("#e8a05a", 0.3)
	bs.set_border_width_all(1)
	bs.corner_radius_top_left = 14
	bs.corner_radius_top_right = 14
	bande.add_theme_stylebox_override("panel", bs)
	e.add_child(bande)

	_bande_titre = Label.new()
	_bande_titre.position = Vector2(24.0, Donnees.vh - 90.0)
	_bande_titre.add_theme_font_override("font", Polices.titre())
	_bande_titre.add_theme_font_size_override("font_size", 17)
	_bande_titre.add_theme_color_override("font_color", Color("#ffd75e"))
	e.add_child(_bande_titre)

	_bande_info = Label.new()
	_bande_info.position = Vector2(24.0, Donnees.vh - 64.0)
	_bande_info.add_theme_font_size_override("font_size", 12)
	_bande_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	e.add_child(_bande_info)

	_bande_mentor = Label.new()
	_bande_mentor.position = Vector2(24.0, Donnees.vh - 44.0)
	_bande_mentor.add_theme_font_size_override("font_size", 12)
	_bande_mentor.add_theme_color_override("font_color", Color("#9ad0c0", 0.9))
	_bande_mentor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bande_mentor.custom_minimum_size = Vector2(Donnees.vw - 48.0, 0)
	e.add_child(_bande_mentor)

	_bande_aide = Label.new()
	_bande_aide.text = "↑↓ : choisir · Clic / ENTRÉE : grimper · ÉCHAP : retour"
	_bande_aide.add_theme_font_size_override("font_size", 11)
	_bande_aide.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_bande_aide.position = Vector2(Donnees.vw - 330.0, Donnees.vh - 22.0)
	e.add_child(_bande_aide)

func _afficher_menu() -> void:
	_afficher("menu")

func _rafraichir_selection() -> void:
	# (re)calcule les états des nœuds : déverrouillé / terminé / verrouillé
	for n in Donnees.arbre:
		var id := String(n["id"])
		var b: Button = _noeuds[id]
		var niv := Donnees.niveau_par_id(id)
		var ouvert := Donnees.niveau_deverrouille(id)
		var fini := Sauvegarde.meilleur(id) != null
		var type := String(n.get("type", "prologue"))
		var col_type: Color = TYPES_COULEURS.get(type, Color("#e8a05a"))
		var indice := String(niv.get("nom", "?")).split("—")[0].strip_edges()

		if not ouvert:
			# pas de cadenas 🔒 : l'indice grisé + le brouillard dessus
			b.text = indice
			b.add_theme_font_override("font", Polices.titre())
			b.add_theme_font_size_override("font_size", 13)
			b.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
			_style_noeud(b, Color(0.06, 0.05, 0.10, 0.8), Color(1, 1, 1, 0.22), 2)
		else:
			b.text = indice
			b.add_theme_font_override("font", Polices.titre())
			b.add_theme_font_size_override("font_size", 13)
			if fini:
				_style_noeud(b, Color(col_type.r, col_type.g, col_type.b, 0.30), col_type, 2)
				b.add_theme_color_override("font_color", Color("#f5e9d5"))
			else:
				_style_noeud(b, Color(0.06, 0.05, 0.10, 0.8), col_type, 2)
				b.add_theme_color_override("font_color", col_type.lightened(0.2))
		b.scale = Vector2.ONE

	# brouillard : chaque nœud verrouillé + le tronçon de liane qui y mène
	var _varrouillees := []
	for n in Donnees.arbre:
		var id := String(n["id"])
		if Donnees.niveau_deverrouille(id):
			continue
		_varrouillees.append({"pos": _toile.positions[id], "rayon": 46.0})
		var parent = n.get("parent", null)
		if parent != null and _toile.positions.has(String(parent)):
			var p0: Vector2 = _toile.positions[String(parent)]
			var p1: Vector2 = _toile.positions[id]
			for t in [0.35, 0.6, 0.85]:
				_varrouillees.append({"pos": p0.lerp(p1, t), "rayon": 34.0})
	_brouillard.definir_brouillard(_varrouillees)

	# cible par défaut : le prochain nœud à grimper
	if not _noeuds.has(_cible) or not Donnees.niveau_deverrouille(_cible):
		_cible = Donnees.prochain_noeud()
	_maj_bande()
	_maj_cible_visuelle()

func _style_noeud(b: Button, fond: Color, bord: Color, ep: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = bord
	s.set_border_width_all(ep)
	s.set_corner_radius_all(20)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	b.add_theme_stylebox_override("focus", s)

func _sur_survol(id: String) -> void:
	_cible = id
	_maj_bande()
	_maj_cible_visuelle()

func _sur_noeud(id: String) -> void:
	_cible = id
	_maj_bande()
	_demander_niveau(id)

func _demander_niveau(id: String) -> void:
	if not Donnees.niveau_deverrouille(id):
		return
	# histoire (portage web) : avant le niveau « haricot » (VI), une fois
	if id == "haricot" and not bool(Sauvegarde.options.get("histoire_vu", false)):
		_lancer_histoire(id)
		return
	niveau_demande.emit(id)

func _maj_cible_visuelle() -> void:
	for id in _noeuds:
		var b: Button = _noeuds[id]
		if id == _cible:
			b.scale = Vector2(1.18, 1.18)
			b.pivot_offset = Vector2(20.0, 20.0)
		else:
			b.scale = Vector2.ONE

func _deplacer_cible(d: int) -> void:
	var i := _ordre.find(_cible)
	if i < 0:
		i = 0
	i = clampi(i + d, 0, _ordre.size() - 1)
	_cible = _ordre[i]
	_maj_bande()
	_maj_cible_visuelle()

func _maj_bande() -> void:
	var id := _cible
	var n := Donnees.noeud_arbre(id)
	if n.is_empty():
		return
	var niv := Donnees.niveau_par_id(id)
	var best = Sauvegarde.meilleur(id)
	var ouvert := Donnees.niveau_deverrouille(id)
	var recomp = n.get("recompense", null)

	_bande_titre.text = String(niv.get("nom", id)) + "   ·   " \
		+ String(TYPES_LIBELLES.get(String(n.get("type", "")), ""))

	if not ouvert:
		_bande_info.text = ""
		if n.get("porte", false):
			_bande_info.text = "Porte verrouillée — la clé se gagne au « X — L'Averse »"
		else:
			var parent := Donnees.noeud_arbre(String(n.get("parent", "")))
			var nom_parent := String(Donnees.niveau_par_id(
				String(parent.get("id", ""))).get("nom", "?"))
			_bande_info.text = "Verrouillé — termine « " + nom_parent + " »"
		_bande_mentor.text = ""
	elif recomp != null and best == null:
		_bande_info.text = "Récompense au bout de la branche : " \
			+ Donnees.libelle_recompense(recomp) \
			+ "   ·   Haricots : %d/%d" % [
				int(best.get("haricots", 0)) if best != null else 0,
				(niv.get("etoiles", []) as Array).size()]
	else:
		var total := (niv.get("etoiles", []) as Array).size()
		# clamp : les vieilles sauvegardes de tests peuvent dépasser le total
		var pris := mini(int(best.get("haricots", 0)) if best != null else 0, total)
		var record := Utl.format_temps(float(best.get("temps", 0.0))) if best != null else "--:--.-"
		_bande_info.text = "Haricots : %d/%d    Meilleur : %s    Par : %s" % [
			pris, total, record, Utl.format_temps(float(niv.get("parTemps", 0)))]
		if recomp != null:
			_bande_info.text += "    ✓ " + Donnees.libelle_recompense(recomp)
	# conseil du mentor (Maître ChiFou) — nœuds déverrouillés uniquement
	if ouvert and n.get("mentor", null) != null:
		_bande_mentor.text = "Maître ChiFou : " + String(n["mentor"])
	else:
		_bande_mentor.text = ""

func _bouton_retour(pos: Vector2, fn: Callable) -> Button:
	var b := Button.new()
	b.text = "←  Menu"
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	b.add_theme_color_override("font_hover_color", Color("#ffd75e"))
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.04, 0.10, 0.55)
	s.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", s)
	b.add_theme_stylebox_override("pressed", s)
	b.pressed.connect(fn)
	return b

# ============================================================
# Écran ÉQUIPEMENT : skins (récompenses de l'arbre)
# ============================================================

func _construire_ecran_equipement() -> void:
	var e := Control.new()
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	_racine.add_child(e)
	_ecrans["equipement"] = e
	e.add_child(_bouton_retour(Vector2(16.0, 12.0), _afficher_menu))

	var titre := Label.new()
	titre.text = "ÉQUIPEMENT"
	titre.add_theme_font_override("font", Polices.titre())
	titre.add_theme_font_size_override("font_size", 30)
	titre.add_theme_color_override("font_color", Color("#f5e9d5"))
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.position = Vector2(0.0, 26.0)
	titre.custom_minimum_size = Vector2(Donnees.vw, 0)
	e.add_child(titre)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_top = 76.0
	hb.offset_bottom = -20.0
	hb.add_theme_constant_override("separation", 26)
	e.add_child(hb)
	for id in SKINS_ORDRE:
		if not Donnees.skins.has(id):
			continue
		var carte := _construire_carte(id)
		hb.add_child(carte)
		_cartes[id] = carte

func _construire_carte(id: String) -> Panel:
	var sk: Dictionary = Donnees.skins[id]
	var carte := Panel.new()
	carte.custom_minimum_size = Vector2(230, 300)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.04, 0.10, 0.8)
	s.border_color = Color("#e8a05a", 0.4)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	carte.add_theme_stylebox_override("panel", s)
	carte.gui_input.connect(_sur_clic_carte.bind(id))

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16.0
	vb.offset_top = 12.0
	vb.offset_right = -16.0
	vb.offset_bottom = -12.0
	vb.add_theme_constant_override("separation", 6)
	carte.add_child(vb)

	var apercu := ApercuScript.new()
	apercu.skin = sk
	apercu.custom_minimum_size = Vector2(0, 130)
	apercu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(apercu)

	var nom := Label.new()
	nom.text = String(sk.get("nom", id))
	nom.add_theme_font_override("font", Polices.titre())
	nom.add_theme_font_size_override("font_size", 15)
	nom.add_theme_color_override("font_color", Color("#ffd75e"))
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nom)

	var desc := Label.new()
	desc.text = String(sk.get("desc", "L'équipement du grimpeur."))
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	# l'état (équipé / disponible / verrouillé) est calé en bas de la carte
	var esp := Control.new()
	esp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(esp)
	var etat_lbl := Label.new()
	etat_lbl.name = "Etat"
	etat_lbl.add_theme_font_size_override("font_size", 12)
	etat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(etat_lbl)
	return carte

func _sur_clic_carte(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if Sauvegarde.skin_disponible(id):
			Sauvegarde.options["skin"] = id
			Sauvegarde.sauver()
			_rafraichir_cartes()

func _rafraichir_cartes() -> void:
	for id in _cartes:
		var carte: Panel = _cartes[id]
		var lbl: Label = carte.find_child("Etat", true, false)
		var actif: bool = String(Sauvegarde.options.get("skin", "alpiniste")) == id
		var dispo := Sauvegarde.skin_disponible(id)
		if actif:
			lbl.text = "✓  ÉQUIPÉ"
			lbl.add_theme_color_override("font_color", Color("#7cffb2"))
		elif dispo:
			lbl.text = "Disponible — cliquer pour équiper"
			lbl.add_theme_color_override("font_color", Color("#ffd75e", 0.9))
		else:
			# déduction du nœud qui donne ce skin
			var ou := _noeud_recompense(id)
			lbl.text = "Verrouillé — termine « " + ou + " »" \
				if ou != "" else "Verrouillé"
			lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))

func _noeud_recompense(id_skin: String) -> String:
	for n in Donnees.arbre:
		var r = n.get("recompense", null)
		if r != null and r.get("type", "") == "skin" and r.get("id", "") == id_skin:
			var niv := Donnees.niveau_par_id(String(n["id"]))
			return String(niv.get("nom", "?"))
	return ""

# ============================================================
# Écran PARAMÈTRES : touches réassignables + options
# ============================================================

func _construire_ecran_parametres() -> void:
	var e := Control.new()
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	_racine.add_child(e)
	_ecrans["parametres"] = e
	e.add_child(_bouton_retour(Vector2(16.0, 12.0), _afficher_menu))

	var titre := Label.new()
	titre.text = "PARAMÈTRES"
	titre.add_theme_font_override("font", Polices.titre())
	titre.add_theme_font_size_override("font_size", 26)
	titre.add_theme_color_override("font_color", Color("#f5e9d5"))
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.position = Vector2(0.0, 14.0)
	titre.custom_minimum_size = Vector2(Donnees.vw, 0)
	e.add_child(titre)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -210.0
	vb.offset_top = -206.0
	vb.offset_right = 210.0
	vb.offset_bottom = 242.0
	vb.add_theme_constant_override("separation", 6)
	e.add_child(vb)

	var sous := Label.new()
	sous.text = "Commandes — cliquez une touche pour la réattribuer"
	sous.add_theme_font_size_override("font_size", 11)
	sous.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	sous.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sous)

	_panneau_param = PanneauTouchesScript.new()
	_panneau_param.construire()
	vb.add_child(_panneau_param)

	var chk_cp := CheckButton.new()
	chk_cp.text = "Checkpoints (réveil des plans de haricot)"
	chk_cp.add_theme_font_size_override("font_size", 13)
	chk_cp.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	chk_cp.button_pressed = bool(Sauvegarde.options.get("checkpoints", true))
	chk_cp.toggled.connect(func(v: bool) -> void:
		Sauvegarde.options["checkpoints"] = v
		Sauvegarde.sauver())
	vb.add_child(chk_cp)

	var chk_fs := CheckButton.new()
	chk_fs.text = "Plein écran (F11 en jeu)"
	chk_fs.add_theme_font_size_override("font_size", 13)
	chk_fs.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	chk_fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	chk_fs.toggled.connect(func(v: bool) -> void:
		Sauvegarde.options["plein_ecran"] = v
		Sauvegarde.sauver()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN
			if v else DisplayServer.WINDOW_MODE_WINDOWED))
	vb.add_child(chk_fs)

	var chk_25d := CheckButton.new()
	chk_25d.text = "Rendu 2.5D (scène 3D temps réel — appliqué au prochain niveau)"
	chk_25d.add_theme_font_size_override("font_size", 13)
	chk_25d.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	chk_25d.button_pressed = String(Sauvegarde.options.get("rendu", "2d")) == "25d"
	chk_25d.toggled.connect(func(v: bool) -> void:
		Sauvegarde.options["rendu"] = "25d" if v else "2d"
		Sauvegarde.sauver())
	vb.add_child(chk_25d)

	var chk_tout2 := CheckButton.new()
	chk_tout2.text = "Tout déverrouiller (tous les niveaux accessibles)"
	chk_tout2.add_theme_font_size_override("font_size", 13)
	chk_tout2.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	chk_tout2.button_pressed = bool(Sauvegarde.options.get("tout_deverrouille", false))
	chk_tout2.toggled.connect(_sur_tout_deverrouiller)
	vb.add_child(chk_tout2)
	_chk_tous.append(chk_tout2)

# ============================================================
# Overlay HISTOIRE (portage de js/monde.js) — clic / Entrée : ligne suivante
# ============================================================

func _construire_histoire() -> void:
	_cl_histoire = ColorRect.new()
	_cl_histoire.color = Color(0.02, 0.02, 0.06, 0.94)
	_cl_histoire.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cl_histoire.visible = false
	_racine.add_child(_cl_histoire)
	_cl_histoire.gui_input.connect(_sur_clic_histoire)

	_lab_histoire = Label.new()
	_lab_histoire.set_anchors_preset(Control.PRESET_CENTER)
	_lab_histoire.offset_left = -320.0
	_lab_histoire.offset_top = -60.0
	_lab_histoire.offset_right = 320.0
	_lab_histoire.offset_bottom = 60.0
	_lab_histoire.add_theme_font_override("font", Polices.titre())
	_lab_histoire.add_theme_font_size_override("font_size", 20)
	_lab_histoire.add_theme_color_override("font_color", Color("#f5e9d5"))
	_lab_histoire.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lab_histoire.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lab_histoire.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lab_histoire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cl_histoire.add_child(_lab_histoire)

	_lab_histoire_bas = Label.new()
	_lab_histoire_bas.text = "Clic / ENTRÉE — continuer"
	_lab_histoire_bas.add_theme_font_size_override("font_size", 11)
	_lab_histoire_bas.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_lab_histoire_bas.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lab_histoire_bas.offset_top = -46.0
	_lab_histoire_bas.offset_bottom = -20.0
	_lab_histoire_bas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lab_histoire_bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cl_histoire.add_child(_lab_histoire_bas)

func _lancer_histoire(apres: String) -> void:
	_apres_histoire = apres
	_i_histoire = 0
	_lab_histoire.text = String(HISTOIRE[0])
	_cl_histoire.visible = true

func _sur_clic_histoire(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_histoire_suivante()

func _histoire_suivante() -> void:
	_i_histoire += 1
	if _i_histoire >= HISTOIRE.size():
		_cl_histoire.visible = false
		Sauvegarde.options["histoire_vu"] = true
		Sauvegarde.sauver()
		niveau_demande.emit(_apres_histoire)
	else:
		_lab_histoire.text = String(HISTOIRE[_i_histoire])

# ============================================================
# Transitions entre écrans + navigation clavier
# ============================================================

func _afficher(nom: String, animer: bool = true) -> void:
	for k in _ecrans:
		_ecrans[k].visible = (k == nom)
	etat = nom
	if nom == "selection":
		_rafraichir_selection()
	if nom == "equipement":
		_rafraichir_cartes()
	if animer:
		_rect_fondu.color.a = 1.0
		var tw := create_tween()
		tw.tween_property(_rect_fondu, "color:a", 0.0, 0.45) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# capture de touche dans les paramètres (panneau partagé avec la pause)
	if etat == "parametres" and _panneau_param != null \
			and _panneau_param.ecoute_active():
		_panneau_param.traiter_touche(event)
		return
	# overlay histoire : clic/Entrée = ligne suivante
	if _cl_histoire.visible:
		if event is InputEventKey and event.pressed and not event.echo \
				and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
			_histoire_suivante()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match etat:
			"selection":
				match event.keycode:
					KEY_ESCAPE:
						_afficher_menu()
					KEY_UP:
						_deplacer_cible(-1)
					KEY_DOWN:
						_deplacer_cible(1)
					KEY_ENTER, KEY_SPACE:
						_demander_niveau(_cible)
			"equipement", "parametres":
				if event.keycode == KEY_ESCAPE:
					_afficher_menu()