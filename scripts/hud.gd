extends CanvasLayer
# HUD discret (contrat : l'UI ne masque jamais le joueur ni les dangers) :
# nom du niveau + indice en haut à gauche, haricots + chrono en haut à droite.

signal menu_demande()

var lab_niveau: Label
var lab_indice: Label
var lab_haricots: Label
var lab_chrono: Label
var t_affichage := 0.0

func construire(nom: String, indice: String) -> void:
	layer = 5
	# nettoyage si reconstruit (rechargement de niveau, capture --niveau)
	for c in get_children():
		c.free()
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(racine)

	# ---- haut gauche : nom + indice ----
	var gauche := VBoxContainer.new()
	gauche.position = Vector2(18, 14)
	gauche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(gauche)

	lab_niveau = _etiquette(nom, 15, Color(1, 1, 1, 0.75))
	gauche.add_child(lab_niveau)

	lab_indice = _etiquette(indice, 11, Color(1, 1, 1, 0.5))
	gauche.add_child(lab_indice)

	# ---- haut droite : haricots + chrono ----
	var droite := HBoxContainer.new()
	droite.position = Vector2(Donnees.vw - 250.0, 14)
	droite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.add_child(droite)

	lab_haricots = _etiquette("Haricots 0/0", 13, Color("#ffd75e", 0.9))
	lab_haricots.custom_minimum_size = Vector2(110, 0)
	droite.add_child(lab_haricots)

	lab_chrono = _etiquette("00:00.0", 13, Color(1, 1, 1, 0.8))
	lab_chrono.custom_minimum_size = Vector2(70, 0)
	droite.add_child(lab_chrono)
	lab_chrono.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# bouton « Menu » discret sous le chrono : accès direct pause →
	# « Menu principal » (rechange de niveau sans fermer le jeu)
	var b_menu := Button.new()
	b_menu.text = "≡ Menu  (Échap)"
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.position = Vector2(Donnees.vw - 132.0, 40.0)
	b_menu.add_theme_font_size_override("font_size", 11)
	b_menu.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	b_menu.add_theme_color_override("font_hover_color", Color("#ffd75e"))
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.04, 0.03, 0.09, 0.45)
	bs.set_corner_radius_all(6)
	b_menu.add_theme_stylebox_override("normal", bs)
	b_menu.add_theme_stylebox_override("hover", bs)
	b_menu.add_theme_stylebox_override("pressed", bs)
	b_menu.pressed.connect(func() -> void: menu_demande.emit())
	racine.add_child(b_menu)

func _etiquette(txt: String, taille: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.06, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func maj_haricots(pris: int, total: int) -> void:
	# garde : charger_niveau() émet haricots_changes AVANT construire() au
	# premier lancement depuis le menu → les étiquettes sont alors Null.
	if lab_haricots == null:
		return
	lab_haricots.text = "Haricots %d/%d" % [pris, total]

func maj_chrono(temps: float) -> void:
	if lab_chrono == null:
		return
	lab_chrono.text = Utl.format_temps(temps)

func _process(delta: float) -> void:
	t_affichage += delta
	# l'indice s'efface après 8 secondes (le level design prend le relais)
	if lab_indice:
		lab_indice.modulate.a = clampf(1.0 - (t_affichage - 8.0) / 2.0, 0.0, 1.0)