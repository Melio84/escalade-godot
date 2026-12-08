extends VBoxContainer
# Grille de réattribution des touches — partagée entre le menu PAUSE
# (jeu) et les PARAMÈTRES du menu principal.
# Clic sur un bouton touche → la prochaine touche pressée est assignée
# (Échap annule l'écoute). Pas de conflits : une touche retirée des
# autres actions (voir Entrees.relier_action).

signal touches_reinitialisees()

const ORDRE_ACTIONS := ["gauche", "droite", "haut", "bas",
	"saut", "dash", "action", "pause", "plein_ecran"]
const LIBELLES_ACTIONS := {
	"gauche": "Gauche", "droite": "Droite", "haut": "Haut", "bas": "Bas",
	"saut": "Saut", "dash": "Dash", "action": "Action",
	"pause": "Pause", "plein_ecran": "Plein écran",
}

var _ecoute := ""          # action en attente de touche
var _boutons := {}         # action -> Button

func construire() -> void:
	add_theme_constant_override("separation", 6)

	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 12)
	grille.add_theme_constant_override("v_separation", 4)
	grille.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(grille)

	_boutons = {}
	for a in ORDRE_ACTIONS:
		var l := Label.new()
		l.text = String(LIBELLES_ACTIONS.get(a, a))
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grille.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(160, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_sur_bouton_touche.bind(a))
		grille.add_child(b)
		_boutons[a] = b

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(hb)
	var b_reinit := Button.new()
	b_reinit.text = "Réinitialiser les touches"
	b_reinit.focus_mode = Control.FOCUS_NONE
	b_reinit.pressed.connect(_sur_reinit)
	hb.add_child(b_reinit)

	rafraichir()

func ecoute_active() -> bool:
	return _ecoute != ""

# Renvoie true si l'événement a été consommé (écoute en cours ou annulation).
func traiter_touche(event: InputEvent) -> bool:
	if _ecoute == "":
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# annulation : Échap ne doit pas dépauser non plus
			Entrees.consommer_appui("pause")
			_ecoute = ""
		elif event.keycode != KEY_NONE:
			Entrees.relier_action(_ecoute, event.keycode)
			_ecoute = ""
		rafraichir()
		return true
	return false

func _sur_bouton_touche(a: String) -> void:
	_ecoute = a
	rafraichir()

func _sur_reinit() -> void:
	Entrees.reinit_binds()
	_ecoute = ""
	rafraichir()
	touches_reinitialisees.emit()

func rafraichir() -> void:
	for a in _boutons:
		var b: Button = _boutons[a]
		if _ecoute == a:
			b.text = "… appuyez sur une touche"
			continue
		var keys: Array = Entrees.binds.get(a, [])
		var txt := ""
		for k in keys.slice(0, 2):
			var lib := Entrees.libelle_touche(int(k))
			txt = lib if txt == "" else txt + " / " + lib
		b.text = txt if txt != "" else "—"