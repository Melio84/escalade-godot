extends Node
# Entrees — actions logiques + binds personnalisables (réattribution
# prévue au menu Paramètres, phase méta). Portage de js/input.js.
# NB : le plein écran N'est PAS lié à F par défaut (demande utilisateur) :
# action dédiée « plein_ecran », F11 par défaut, réattribuable.

const ACTIONS := [
	"gauche", "droite", "haut", "bas",
	"saut", "dash", "action", "pause", "plein_ecran",
]

const BINDS_DEFAUT := {
	"gauche": [KEY_LEFT, KEY_A, KEY_Q],
	"droite": [KEY_RIGHT, KEY_D],
	"haut": [KEY_UP, KEY_Z, KEY_W],
	"bas": [KEY_DOWN, KEY_S],
	"saut": [KEY_SPACE, KEY_Z, KEY_UP, KEY_W],
	"dash": [KEY_X, KEY_SHIFT, KEY_K],
	"action": [KEY_E],
	"pause": [KEY_ESCAPE],
	"plein_ecran": [KEY_F11],
}

const CHEMIN_PARAM := "user://parametres.json"

var binds: Dictionary = {}        # action -> Array[int] (Key)
var _enfonce: Dictionary = {}     # Key -> bool
var _appuis: Dictionary = {}      # action -> appui en attente de consommation

# mode démo (--demo) : surcharges logiques utilisées par le test
# automatisé du niveau (course + sauts au bord des plateformes)
var debug_enfonce: Dictionary = {}   # action -> bool
var debug_appuis: Array = []         # actions à consommer une fois

func appuyer_demo(a: String) -> void:
	if not debug_appuis.has(a):
		debug_appuis.append(a)

func _ready() -> void:
	changer_binds()

func changer_binds() -> void:
	var s: Dictionary = {}
	if FileAccess.file_exists(CHEMIN_PARAM):
		var f := FileAccess.open(CHEMIN_PARAM, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text())
		f.close()
		if d is Dictionary:
			s = d.get("binds", {})
	binds = {}
	for a in ACTIONS:
		var liste = s.get(a, null)
		if liste is Array and not liste.is_empty():
			binds[a] = liste.duplicate()
		else:
			binds[a] = BINDS_DEFAUT[a].duplicate()

func sauver_binds() -> void:
	var f := FileAccess.open(CHEMIN_PARAM, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"binds": binds}))

func relier_action(a: String, touche: Key) -> void:
	# retire cette touche des autres actions (pas de conflits, comme le web)
	for autre in ACTIONS:
		if autre == a:
			continue
		var l: Array = binds[autre]
		l.erase(touche)
	binds[a] = [touche]
	sauver_binds()

func reinit_binds() -> void:
	if FileAccess.file_exists(CHEMIN_PARAM):
		DirAccess.remove_absolute(CHEMIN_PARAM)
	changer_binds()

# ---- état des touches ----

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode != KEY_NONE:
		if event.pressed and not event.echo:
			_enfonce[event.keycode] = true
			for a in ACTIONS:
				if (binds.get(a, []) as Array).has(event.keycode):
					_appuis[a] = true
		elif not event.pressed:
			_enfonce[event.keycode] = false
	elif event is InputEventScreenTouch and not event.pressed:
		# sécurité focus perdue : tout relâcher
		for k in _enfonce.keys():
			_enfonce[k] = false

func est_enfonce(a: String) -> bool:
	if debug_enfonce.has(a):
		return bool(debug_enfonce[a])
	for k in binds.get(a, []):
		if _enfonce.get(k, false):
			return true
	return false

# vrai une fois par appui physique, consommé par consommer_appui()
func consommer_appui(a: String) -> bool:
	if debug_appuis.has(a):
		debug_appuis.erase(a)
		return true
	if _appuis.get(a, false):
		_appuis[a] = false
		return true
	return false

func appui_en_attente(a: String) -> bool:
	if debug_appuis.has(a):
		return true
	return _appuis.get(a, false)

func relacher_tout() -> void:
	for k in _enfonce.keys():
		_enfonce[k] = false

# purge complète (menus ↔ jeu) : évite qu'un appui « périmé »
# (ex. Échap pressé pour revenir au menu) ne re-pause le niveau suivant
# dès son lancement — bug de non-chargement d'un autre niveau.
func purger() -> void:
	relacher_tout()
	_appuis.clear()
	debug_appuis.clear()

# libellés lisibles des touches (UI réattribution)
static func libelle_touche(touche: int) -> String:
	match touche:
		KEY_LEFT: return "◀"
		KEY_RIGHT: return "▶"
		KEY_UP: return "▲"
		KEY_DOWN: return "▼"
		KEY_SPACE: return "ESPACE"
		KEY_SHIFT: return "MAJ"
		KEY_CTRL: return "CTRL"
		KEY_ENTER: return "ENTRÉE"
		KEY_ESCAPE: return "ÉCHAP"
		KEY_TAB: return "TAB"
		_:
			var s := OS.get_keycode_string(touche)
			return s.to_upper()