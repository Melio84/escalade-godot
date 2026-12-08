extends Control
# Peinture de l'écran de SÉLECTION : liane de haricot géant (courbes de
# Bézier), feuilles, racines au sol et Château du Nuage au sommet.
# Les nœuds (bouttons) sont posés PAR-DESSUS par menu.gd ; les positions
# viennent de data/niveaux.json ("arbre", même DA que l'ARBRE du web).
#
# Règles d'uniformité DA 2026 : lumière HAUTE-DROITE → liseré chaud sur
# le bord droit des lianes ; valeurs sombres pour le premier plan ;
# palette dérivée du thème aube (vert + liseré #e8a05a).

const Polices := preload("res://scripts/ui_polices.gd")

const POS_CHATEAU := Vector2(480.0, 44.0)

var arbre: Array = []
var positions := {}        # id -> Vector2 (centre du nœud)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var col_ombre := Color(0.05, 0.08, 0.06, 0.95)     # cœur de la liane
	var col_liane := Color("#3d5c3a")                  # teinte verte du thème
	var col_liseré := Color("#e8a05a", 0.4)            # lumière chaude haut-droite
	var col_feuille := Color("#4a7a48")
	var col_feuille_claire := Color("#7ca86a")

	# ---- 1. racine au sol : bas de l'écran → premier nœud (L'Éveil) ----
	var premier: Vector2 = positions.get("eveil", Vector2(415, 400))
	_tracer_liane(Vector2(470.0, 560.0), premier, col_ombre, col_liane, col_liseré, col_feuille, 7.0, 0.0)

	# ---- 2. lianes parent → enfant (l'arbregrimpe vers le haut) ----
	for n in arbre:
		var parent = n.get("parent", null)
		if parent == null:
			continue
		var p0: Vector2 = positions.get(String(parent), Vector2.ZERO)
		var p1: Vector2 = positions.get(String(n.get("id", "")), Vector2.ZERO)
		if p0 == Vector2.ZERO or p1 == Vector2.ZERO:
			continue
		var ep := 5.0 if String(n.get("type", "")) == "tronc" else 3.5
		_tracer_liane(p0, p1, col_ombre, col_liane, col_liseré, col_feuille, ep, hash(String(parent)) * 0.001)

	# ---- 3. pointe du tronc : dernier nœud → château ----
	var dernier := Vector2(560.0, 90.0)   # « X — L'Averse », pointe du tronc
	if positions.has("averse"):
		dernier = positions["averse"]
	_tracer_liane(dernier, POS_CHATEAU + Vector2(0, 26), col_ombre, col_liane,
		col_liseré, col_feuille, 6.0, 3.7)

	# ---- 4. le Château du Nuage (couronne de la liane) ----
	_dessiner_chateau(POS_CHATEAU)

# liane = courbe de Bézier cubique échantillonnée + feuilles alternées.
# phase décale le motif des feuilles (varité organique entre lianes).
func _tracer_liane(p0: Vector2, p1: Vector2, col_ombre: Color, col_liane: Color,
		col_liseré: Color, col_feuille: Color, ep: float, phase: float) -> void:
	var dy := p1.y - p0.y
	var dx := p1.x - p0.x
	# points de contrôle : S vertical (la liane grimpe) + légère ondulation
	var c1 := p0 + Vector2(dx * 0.1 + sin(phase * 7.0) * 14.0, dy * 0.55)
	var c2 := p1 - Vector2(dx * 0.1 - sin(phase * 5.0 + 2.0) * 14.0, dy * 0.45)
	var pts := _bezier(p0, c1, c2, p1, 26)
	# ombre portee (épaisse), teinte, puis liseré chaud décalé vers la lumière
	draw_polyline(pts, col_ombre, ep + 2.5, true)
	draw_polyline(pts, col_liane, ep, true)
	var rim := PackedVector2Array()
	for p in pts:
		rim.append(p + Vector2(1.4, -1.4))
	draw_polyline(rim, col_liseré, maxf(1.2, ep * 0.35), true)
	# feuilles : paires alternées le long de la courbe
	var i := 3
	var k := 0
	while i < pts.size() - 3:
		var cote := 1.0 if (i + int(phase * 10.0)) % 2 == 0 else -1.0
		var base: Vector2 = pts[i]
		var pointe: Vector2 = base + Vector2(9.0 * cote, -5.0)
		draw_circle(base + Vector2(4.5 * cote, -2.5), ep * 0.85,
			col_feuille if k % 2 == 0 else col_feuille.darkened(0.2))
		draw_circle(pointe, ep * 0.5, col_feuille.lightened(0.15))
		i += 5
		k += 1

static func _bezier(p0: Vector2, c1: Vector2, c2: Vector2, p1: Vector2,
		n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in range(n + 1):
		var t := float(k) / float(n)
		var u := 1.0 - t
		pts.append(u * u * u * p0 + 3.0 * u * u * t * c1
			+ 3.0 * u * t * t * c2 + t * t * t * p1)
	return pts

# Château du Nuage : silhouette sombre (valeur la plus profonde, premier
# plan) avec fenêtres chaudes — cohérent avec la lumière haute-droite.
func _dessiner_chateau(c: Vector2) -> void:
	var col := Color("#160a18")
	var col_lum := Color("#ffd9a0", 0.9)
	var col_toit := Color("#241226")
	# donjon central
	draw_rect(Rect2(c.x - 10.0, c.y - 16.0, 20.0, 34.0), col)
	# toits pointus des deux tours
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x - 26.0, c.y - 2.0), Vector2(c.x - 18.0, c.y - 18.0),
		Vector2(c.x - 10.0, c.y - 2.0)]), col_toit)
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x + 10.0, c.y - 2.0), Vector2(c.x + 18.0, c.y - 18.0),
		Vector2(c.x + 26.0, c.y - 2.0)]), col_toit)
	# tours est et ouest
	draw_rect(Rect2(c.x - 26.0, c.y - 2.0, 8.0, 20.0), col)
	draw_rect(Rect2(c.x + 18.0, c.y - 2.0, 8.0, 20.0), col)
	# courtine (rempart) + créneaux
	draw_rect(Rect2(c.x - 18.0, c.y + 8.0, 36.0, 10.0), col)
	for i in range(5):
		draw_rect(Rect2(c.x - 16.0 + i * 8.0, c.y + 4.0, 4.0, 5.0), col)
	# fenêtres éclairées (côté lumière : droite du donjon en haut)
	draw_rect(Rect2(c.x + 2.0, c.y - 10.0, 4.0, 6.0), col_lum)
	draw_rect(Rect2(c.x - 6.0, c.y - 2.0, 3.0, 5.0), Color("#ffd9a0", 0.55))
	draw_rect(Rect2(c.x + 20.0, c.y + 2.0, 3.0, 5.0), Color("#ffd9a0", 0.7))
	# étiquette — à DROITE du château (en bas, elle heurtait les nœuds du tronc)
	var f := Polices.titre()
	draw_string(f, Vector2(c.x + 34.0, c.y + 5.0), "LE CHÂTEAU DU NUAGE",
		HORIZONTAL_ALIGNMENT_LEFT, 200.0, 11.0, Color("#ffd75e", 0.85))