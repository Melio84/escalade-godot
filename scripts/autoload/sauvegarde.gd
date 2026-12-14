extends Node
# Sauvegarde — JSON dans user:// (équivalent du localStorage du web).
# Records (temps/morts/haricots), options (volumes, skin, checkpoints,
# binds gérés par Entrees), drapeaux narratifs (histoire, mentor).

const CHEMIN := "user://sauvegarde.json"

var best: Dictionary = {}     # { id_niveau: {temps, morts, haricots} }
var options: Dictionary = {}

func _ready() -> void:
	changer()

func defaut_options() -> Dictionary:
	return {
		"musique": 0.7,
		"effets": 0.8,
		"skin": "alpiniste",
		"histoire_vu": false,
		"mentor_vu": false,
		"checkpoints": true,
		"plein_ecran": false,
		"rendu": "25d",
		"tout_deverrouille": false,
	}

func changer() -> void:
	options = defaut_options()
	if FileAccess.file_exists(CHEMIN):
		var f := FileAccess.open(CHEMIN, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text())
		f.close()
		if d is Dictionary:
			best = d.get("best", {})
			var o = d.get("options", {})
			if o is Dictionary:
				for k in o.keys():
					options[k] = o[k]

func sauver() -> void:
	var f := FileAccess.open(CHEMIN, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"best": best, "options": options}))

func meilleur(id_niveau: String):
	return best.get(id_niveau, null)

func enregistrer_record(id_niveau: String, temps: float, morts: int, haricots: int) -> void:
	var p = best.get(id_niveau, null)
	var m := {
		"temps": temps if p == null else min(p.get("temps", temps), temps),
		"morts": morts if p == null else min(p.get("morts", morts), morts),
		"haricots": haricots if p == null else max(int(p.get("haricots", 0)), haricots),
	}
	best[id_niveau] = m
	sauver()

func skin_disponible(id: String) -> bool:
	if id == "alpiniste":
		return true
	var r := Donnees.recompenses_actives()
	return (r["skins"] as Array).has(id)