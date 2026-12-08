extends RefCounted
# Polices modernes embarquées (licence OFL, 100 % hors-ligne) :
# - Cinzel (titres, boutons) : capitales gravées, élégantes — DA « conte
#   alpin » (haricot géant, château du nuage).
# - Inter (textes courants) : lisibilité UI.
# Ce sont des polices VARIABLES : l'instance « Bold » est activée au
# premier usage (Godot 4 gère les axes de variables).

static var _titre: Font = null
static var _texte: Font = null

static func titre() -> Font:
	if _titre == null:
		_titre = load("res://assets/fonts/Cinzel.ttf")
		_activer_instance(_titre, "Bold")
	return _titre

static func texte() -> Font:
	if _texte == null:
		_texte = load("res://assets/fonts/Inter.ttf")
	return _texte

static func _activer_instance(f: Font, instance: String) -> void:
	if f.has_method("has_named_instance") and f.has_method("set_named_instance") \
			and f.has_named_instance(instance):
		f.set_named_instance(instance)