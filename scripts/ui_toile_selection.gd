extends Control
# Peinture de l'écran de SÉLECTION : le HARICOT GÉANT du conte.
#
# DEUX modes :
# 1. TEXTURE PEINTE (préférentielle) — assets/ui/haricot_selection.png,
#    générée par tools/generer_haricot_selection.py (Pillow, ×2 le repère
#    logique, contour net, ombrage cylindrique, torsades, feuilles, fleurs,
#    gousses, motte de terre, nuages, château). Rendu propre/professionnel
#    inspiré des plans de haricot de référence fournis par l'utilisateur.
#    Re-générer après chaque modification du générateur :
#        python tools/generer_haricot_selection.py
# 2. REPLI PROCÉDURAL — tiges de Bézier + feuilles ellipses (ancien rendu,
#    utilisé uniquement si la texture est absente).
#
# Les nœuds (boutons) sont posés PAR-DESSUS par menu.gd ; positions de
# data/niveaux.json ("arbre" — la texture est générée à partir des MÊMES
# positions). Le brouillard des niveaux verrouillés est dessiné PAR-DESSUS
# tout (ui_brouillard.gd).
#
# Règles d'uniformité DA 2026 : lumière HAUTE-DROITE → liseré chaud sur
# le bord droit/haut des tiges ; valeurs sombres pour le premier plan ;
# palette dérivée du thème aube (verts + liseré #e8a05a).

const Polices := preload("res://scripts/ui_polices.gd")

const POS_CHATEAU := Vector2(480.0, 44.0)
const CHEMIN_TEXTURE := "res://assets/ui/haricot_selection.png"

const COL_OMBRE := Color(0.05, 0.09, 0.06, 0.95)      # cœur des tiges
const COL_TIGE := Color("#3d5c3a")                    # teinte verte du thème
const COL_TIGE_CLAIR := Color("#527a4a")              # brin éclairé
const COL_LISERE := Color("#e8a05a", 0.4)             # lumière chaude haut-droite
const COL_FLEUR := Color("#f2a8c8")                   # fleurs du haricot éveillé
const COL_FLEUR_CLAIR := Color("#ffe4ef")
const COL_HARICOT := Color("#ffd75e")                 # haricots dorés (rewards)

var arbre: Array = []
var positions := {}        # id -> Vector2 (centre du nœud)
var types := {}            # id -> type ("sommet" → haricot doré suspendu)
var _texture: Texture2D = null   # haricot peint (generer_haricot_selection.py)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(CHEMIN_TEXTURE):
		_texture = load(CHEMIN_TEXTURE)

func _draw() -> void:
	# ---- mode texture peinte : l'image contient déjà tiges, décor, château ----
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
		_dessiner_etiquette_chateau(POS_CHATEAU)
		return
	# ---- REPLI PROCÉDURAL (texture absente) ----
	# ---- 1. racine au sol : bas de l'écran → premier nœud (L'Éveil) ----
	var premier: Vector2 = positions.get("eveil", Vector2(415, 400))
	_tracer_tige(Vector2(468.0, 560.0), premier, 11.0, 0.0, true)

	# ---- 2. tiges parent → enfant (l'arbre grimpe vers le haut) ----
	for n in arbre:
		var parent = n.get("parent", null)
		if parent == null:
			continue
		var p0: Vector2 = positions.get(String(parent), Vector2.ZERO)
		var p1: Vector2 = positions.get(String(n.get("id", "")), Vector2.ZERO)
		if p0 == Vector2.ZERO or p1 == Vector2.ZERO:
			continue
		var ep := 8.0 if String(n.get("type", "")) == "tronc" else 5.5
		_tracer_tige(p0, p1, ep, Utl.hachoir(String(parent).hash()) * 6.28, false)

	# ---- 3. pointe du tronc : dernier nœud → château ----
	var dernier := Vector2(560.0, 90.0)   # « X — L'Averse », pointe du tronc
	if positions.has("averse"):
		dernier = positions["averse"]
	_tracer_tige(dernier, POS_CHATEAU + Vector2(0, 24), 7.0, 3.7, false)

	# ---- 4. fleurs + haricots dorés près des nœuds ----
	for n in arbre:
		var id := String(n.get("id", ""))
		var p: Vector2 = positions.get(id, Vector2.ZERO)
		if p == Vector2.ZERO:
			continue
		var ph := Utl.hachoir(id.hash()) * 6.28
		_dessiner_fleurs(p + Vector2(cos(ph) * 24.0, sin(ph) * 20.0 - 12.0), ph)
		if String(types.get(id, "")) == "sommet":
			_dessiner_haricot(p + Vector2(14.0, 26.0), ph)

	# ---- 5. le Château du Nuage (couronne du haricot géant) ----
	_dessiner_chateau(POS_CHATEAU)

# ============================================================
# Tige de haricot (repli procédural) : DOUBLE BRIN TRESSÉ autour d'une
# Bézier. Deux sinusoïdes en opposition tournent autour du chemin →
# tresse ; ombre portée, teinte, brin éclairé et liseré chaud (HD).
# ============================================================

func _tracer_tige(p0: Vector2, p1: Vector2, ep: float, phase: float,
		racine: bool) -> void:
	var dy := p1.y - p0.y
	var dx := p1.x - p0.x
	var c1 := p0 + Vector2(dx * 0.1 + sin(phase) * 16.0, dy * 0.55)
	var c2 := p1 - Vector2(dx * 0.1 - sin(phase + 2.0) * 16.0, dy * 0.45)
	var n := 40
	var pts := _bezier(p0, c1, c2, p1, n)

	# normals (perpendiculaires à la tangente)
	var nrm := PackedVector2Array()
	for i in range(pts.size()):
		var a: Vector2 = pts[maxi(0, i - 1)]
		var b: Vector2 = pts[mini(pts.size() - 1, i + 1)]
		var t := (b - a).normalized()
		nrm.append(Vector2(-t.y, t.x))

	# torsades : ~1 nœud de tresse tous les 26 px
	var longueur := p0.distance_to(p1) + 20.0
	var freq := TAU * longueur / 26.0
	var brin_a := PackedVector2Array()
	var brin_b := PackedVector2Array()
	for i in range(pts.size()):
		var t := float(i) / float(n)
		var off := sin(t * freq + phase) * ep * 0.5
		brin_a.append(pts[i] + nrm[i] * off)
		brin_b.append(pts[i] - nrm[i] * off)

	# ombre portée (épaisse, sombre)
	draw_polyline(brin_a, COL_OMBRE, ep * 0.95, true)
	draw_polyline(brin_b, COL_OMBRE, ep * 0.95, true)
	# remplissage : un brin clair (côté lumière), un brin sombre
	draw_polyline(brin_a, COL_TIGE_CLAIR, ep * 0.6, true)
	draw_polyline(brin_b, COL_TIGE.darkened(0.12), ep * 0.6, true)
	# liseré chaud haut-droite sur le brin éclairé
	var rim := PackedVector2Array()
	for p in brin_a:
		rim.append(p + Vector2(1.3, -1.3))
	draw_polyline(rim, COL_LISERE, maxf(1.2, ep * 0.22), true)

	# grandes feuilles le long de la tige (paires alternées)
	var i := 4
	var k := 0
	while i < pts.size() - 4:
		var cote := 1.0 if (i + int(phase * 3.0)) % 2 == 0 else -1.0
		var angle := nrm[i].angle() + (0.5 if cote > 0 else -0.5)
		var taille := ep * (1.7 + 0.5 * Utl.hachoir(float(i) + phase))
		_dessiner_feuille(pts[i] + nrm[i] * cote * ep * 0.8, angle, taille,
			k % 2 == 0)
		i += 6 if not racine else 4
		k += 1

# feuille : ellipse transformée (2 tons + pointe), jamais un rond plat
func _dessiner_feuille(pos: Vector2, angle: float, taille: float,
	clair: bool) -> void:
	var col := COL_TIGE_CLAIR if clair else COL_TIGE
	col = col.lightened(0.08) if clair else col.darkened(0.05)
	# ombre douce sous la feuille (épaisseur sur la tige)
	draw_set_transform(pos + Vector2(1.5, 2.0), angle, Vector2(taille, taille * 0.42))
	draw_circle(Vector2.ZERO, 1.0, COL_OMBRE)
	# limbe
	draw_set_transform(pos, angle, Vector2(taille, taille * 0.42))
	draw_circle(Vector2.ZERO, 1.0, col)
	# nervure claire côté lumière
	draw_set_transform(pos, angle, Vector2(taille * 0.8, taille * 0.1))
	draw_circle(Vector2(0.0, -0.2), 1.0, col.lightened(0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# bouquet de 3 fleurs roses/blanches (le haricot éveillé en fleur)
func _dessiner_fleurs(pos: Vector2, phase: float) -> void:
	for k in range(3):
		var a := phase + k * 2.1
		var p := pos + Vector2(cos(a) * 7.0, sin(a) * 5.0)
		var r := 3.2 + Utl.hachoir(a) * 1.6
		draw_circle(p + Vector2(1.0, 1.4), r, COL_OMBRE)          # ombre
		draw_circle(p, r, COL_FLEUR if k % 2 == 0 else COL_FLEUR_CLAIR)
		draw_circle(p + Vector2(0.8, -0.8), r * 0.4, Color("#fff6fa"))  # cœur

# haricot doré suspendu (récompense au bout de branche)
func _dessiner_haricot(pos: Vector2, phase: float) -> void:
	# filament vers la tige
	draw_line(pos + Vector2(0.0, -8.0), pos, Color("#527a4a"), 1.5)
	# fève : ellipse dorée + reflet (lumière haute-droite)
	draw_set_transform(pos + Vector2(1.5, 2.0), 0.5, Vector2(7.0, 9.5))
	draw_circle(Vector2.ZERO, 1.0, COL_OMBRE)
	draw_set_transform(pos, 0.5, Vector2(7.0, 9.5))
	draw_circle(Vector2.ZERO, 1.0, COL_HARICOT)
	draw_set_transform(pos, 0.5, Vector2(2.6, 3.4))
	draw_circle(Vector2(-0.3, -0.5), 1.0, Color("#fff2c0"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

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
	_dessiner_etiquette_chateau(c)

# Étiquette dorée du château (commune aux deux modes de rendu).
# Position recalée : le château peint est agrandi ×1.3 (generer_haricot_selection.py).
func _dessiner_etiquette_chateau(c: Vector2) -> void:
	# (décalage recalé : le château peint ×1.3 déborde à droite)
	var f := Polices.titre()
	draw_string(f, Vector2(c.x + 64.0, c.y + 14.0), "LE CHÂTEAU DU NUAGE",
		HORIZONTAL_ALIGNMENT_LEFT, 200.0, 11.0, Color("#ffd75e", 0.85))