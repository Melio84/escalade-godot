extends Node
# Donnees — charge data/niveaux.json (généré par tools/exporter_niveaux.js
# côté projet web : la source de vérité reste le jeu web, aucune duplication).
# Expose aussi les constantes physiques et les ambiances par thème.

const CHEMIN_JSON := "res://data/niveaux.json"

var donnees: Dictionary = {}
var niveaux: Array = []
var arbre: Array = []
var ambiances: Dictionary = {}
var phys: Dictionary = {}
var skins: Dictionary = {}

var vw := 960
var vh := 540
var pw := 14
var ph := 22

var niveau_courant: Dictionary = {}
var theme_courant: Dictionary = {}

func _ready() -> void:
	var f := FileAccess.open(CHEMIN_JSON, FileAccess.READ)
	if f == null:
		push_error("Escalade : impossible d'ouvrir " + CHEMIN_JSON
			+ " — lancez `node tools/exporter_niveaux.js` côté projet web.")
		return
	donnees = JSON.parse_string(f.get_as_text())
	f.close()
	niveaux = donnees.get("niveaux", [])
	arbre = donnees.get("arbre", [])
	ambiances = donnees.get("ambiances", {})
	phys = donnees.get("phys", {})
	skins = donnees.get("skins", {})
	vw = int(donnees.get("meta", {}).get("vw", 960))
	vh = int(donnees.get("meta", {}).get("vh", 540))
	pw = int(donnees.get("meta", {}).get("pw", 14))
	ph = int(donnees.get("meta", {}).get("ph", 22))

func niveau_par_id(id: String) -> Dictionary:
	for n in niveaux:
		if n.get("id", "") == id:
			return n
	return {}

func ambiance_du_theme(theme_id: String) -> Dictionary:
	return ambiances.get(theme_id, ambiances.get("montagne", {}))

# récompenses actives (dérivées des records de sauvegarde — voir Sauvegarde)
func recompenses_actives() -> Dictionary:
	var out := {"skins": [], "competences": {}}
	for n in arbre:
		var r = n.get("recompense", null)
		if r == null:
			continue
		if Sauvegarde.meilleur(n.get("id", "")) == null:
			continue
		if r.get("type", "") == "skin":
			out["skins"].append(r.get("id", ""))
		else:
			out["competences"][r.get("id", "")] = true
	return out

func noeud_arbre(id: String) -> Dictionary:
	for n in arbre:
		if n.get("id", "") == id:
			return n
	return {}

# un nœud est déverrouillé si son parent de l'arbre est terminé,
# ou si le mode « tout déverrouiller » est actif (équivalent du mode
# dév F2 du web — demande utilisateur : accès immédiat à tous les niveaux).
func niveau_deverrouille(id: String) -> bool:
	if bool(Sauvegarde.options.get("tout_deverrouille", false)):
		return true
	var n := noeud_arbre(id)
	if n.is_empty():
		return false
	if n.get("parent", null) == null:
		return true
	return Sauvegarde.meilleur(String(n["parent"])) != null

func libelle_recompense(r) -> String:
	if r == null:
		return ""
	if r.get("type", "") == "skin":
		var sk = skins.get(String(r.get("id", "")), {})
		return "Skin : " + String(sk.get("nom", r.get("id", "")))
	if r.get("id", "") == "doubleSaut":
		return "Capacité : Double Saut"
	return String(r.get("id", ""))

# prochain nœud à grimper : premier déverrouillé non terminé (ordre de
# l'arbre = ordre de progression) ; sinon le dernier nœud.
func prochain_noeud() -> String:
	for n in arbre:
		var nid := String(n.get("id", ""))
		if niveau_deverrouille(nid) and Sauvegarde.meilleur(nid) == null:
			return nid
	if not arbre.is_empty():
		return String(arbre[arbre.size() - 1].get("id", "eveil"))
	return "eveil"

func skin_actif() -> Dictionary:
	var id: String = Sauvegarde.options.get("skin", "alpiniste")
	if skins.has(id) and Sauvegarde.skin_disponible(id):
		return skins[id]
	return skins.get("alpiniste", {})