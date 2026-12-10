extends Node2D
# Falaise — couche « paroi » du premier plan (thèmes avec "falaise": true).
#
# Mode « mur »   : paroi rocheuse continue en parallaxe 0,90 DERRIÈRE les
#                  plateformes (z_index -5) — les cornes jouables semblent
#                  taillées dans la falaise. Désaturée vers la teinte du ciel
#                  pour la distinguer du premier plan utilisable. Dans les
#                  vides entre grappes de rocher : CREVASSE — puits sombre
#                  qui plunge dans le néant, bords éclairés par la lumière
#                  rasante (cohérence fond ↔ premier plan).
# Mode « avant » : feuillages pendants ancrés écran (z_index 6) — le joueur
#                  passe DERRIÈRE quand il saute haut. Silhouettes sombres,
#                  rares, jamais au centre de la ligne de jeu.

const PARALLAXE_MUR := 0.90
const PARALLAXE_AVANT := 1.05   # quasi écran, micro-dérive organique

var mode := "mur"               # "mur" | "avant"
var rects: Array = []           # Rect2 bruts (avant scission organique)
var largeur := 2000.0
var hauteur := 1000.0
var theme := {}
var cam_ref: Camera2D
var t := 0.0
var _tex_roche: Texture2D = null
var _tex_strates: Texture2D = null   # DA 2026-12 : tuile roche PEINTE (Qwen), strates du mur
var _tex_brume_crevasse: ImageTexture = null   # v32 : halo doux des crevasses


func construire(rects_: Array, largeur_: float, hauteur_: float,
		theme_: Dictionary, cam: Camera2D, mode_: String = "mur") -> void:
	rects = rects_
	largeur = largeur_
	hauteur = hauteur_
	theme = theme_
	cam_ref = cam
	mode = mode_
	z_index = -5 if mode == "mur" else 6
	if mode == "mur":
		var chemin_strates := String(theme.get("mur_strates", ""))
		if chemin_strates != "" and ResourceLoader.exists(chemin_strates) and _tex_strates == null:
			_tex_strates = load(chemin_strates) as Texture2D
		_construire_nodes_mur()
	queue_redraw()


func _process(delta: float) -> void:
	t += delta
	if cam_ref == null:
		return
	var c: Vector2 = cam_ref.get_screen_center_position()
	if mode == "mur":
		# parallaxe 0,90 : la paroi dérive lentement → profondeur
		position = c * (1.0 - PARALLAXE_MUR)
	else:
		# feuillages ancrés écran + micro-oscillation organique
		var cam_tl := c - Vector2(Donnees.vw, Donnees.vh) * 0.5
		position = cam_tl + Vector2(sin(t * 0.30) * 3.0, cos(t * 0.23) * 2.0)
		queue_redraw()


func _draw() -> void:
	if mode == "mur":
		_dessiner_mur()
	else:
		_dessiner_feuillages()


# ------------------------------------------------------------------ mur --

# Grappes de rocher contiguouses (faille > 26 px = grappes séparées).
func _calculer_grappes() -> Array:
	var rs: Array = rects.duplicate()
	rs.sort_custom(func(a, b): return a.position.x < b.position.x)
	var groupes: Array = []
	var cur: Dictionary = {}
	for r in rs:
		if cur.is_empty():
			cur = {"x0": r.position.x, "x1": r.end.x, "top": r.position.y}
		elif r.position.x <= float(cur["x1"]) + 26.0:
			cur["x1"] = maxf(float(cur["x1"]), r.end.x)
			cur["top"] = minf(float(cur["top"]), r.position.y)
		else:
			groupes.append(cur)
			cur = {"x0": r.position.x, "x1": r.end.x, "top": r.position.y}
	if not cur.is_empty():
		groupes.append(cur)
	return groupes


# Échantillonnage périodique en MIROIR : continu et sans couture aux
# bords de la tuile (répétition tampon → retournée → tampon…).
func _miroir_mod(v: float, p: float) -> float:
	var m := fmod(v, 2.0 * p)
	if m < 0.0:
		m += 2.0 * p
	if m > p:
		m = 2.0 * p - m
	return m


# Bandes verticales de 28 px suivant la crête facettée : chaque bande
# échantillonne la tuile en espace MONDE (strates horizontales stable,
# ancrées au sol, pas à la crête). Alpha faible + teinte sombre : la
# tuile enrichit la matière sans éclaircir la paroi (règle DA).
func _dessiner_strates(g: Dictionary, x0: float, x1: float, bas: float) -> void:
	var pas := 28.0
	var period := float(_tex_strates.get_width())
	var modu := Color(0.62, 0.58, 0.66, 0.34)
	var x := x0
	while x < x1:
		# +6 px : marge de sécurité sous la crête facettée (les bandes ne
		# doivent jamais déborder dans le ciel entre deux échantillons 43 px)
		var yt := _top_y(g, x + pas * 0.5) + 6.0
		var sx := _miroir_mod(x + 311.0, period)
		var rest := bas - yt
		var sy := _miroir_mod(yt + 97.0, period)
		while rest > 0.5:
			var hc := minf(rest, period - sy)
			draw_texture_rect_region(_tex_strates,
				Rect2(x, yt, pas, hc),
				Rect2(sx, sy, pas, hc), modu, false)
			sy = 0.0
			rest -= hc
		x += pas


# Ligne de crête organique d'une grappe (facettes rocheuses déterministes).
func _top_y(g: Dictionary, x: float) -> float:
	var sem := float(g["top"]) - 190.0
	return sem + sin(x * 0.011 + float(g["x0"]) * 0.01) * 20.0 \
		+ (Utl.hachoir(floor(x / 43.0) * 3.7 + float(g["x0"])) - 0.5) * 34.0

# REFONTE DA « silhouette d'aube » : le Polygon2D texturé photo
# (tuile calcaire 2048²) est supprimé — son grain photographic couvrait
# tout l'écran d'un bruit sale et rendait fond et premier plan illisibles.
# La paroi est désormais entièrement PEINTE dans _dessiner_mur :
# dégradé vertical peint, strates douces, arête chaude rasante.
func _construire_nodes_mur() -> void:
	pass


func _dessiner_mur() -> void:
	if rects.is_empty():
		return
	var grappes := _calculer_grappes()
	var cciel1 := Utl.hc(String(theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])[1]))
	var corps := Utl.hc(String(theme.get("corps", "#2a1a33")))
	var prof := Utl.hc(String(theme.get("prof", "#160a18")))
	var bord := Utl.hc(String(theme.get("bord", "#e8a05a")))
	var lum := Utl.hc(String(theme.get("lum", "#ffc08a")))
	var bas := hauteur + 320.0

	# REFONTE DA : la paroi est un élément D'ARRIÈRE-PLAN — elle doit
	# rester plus sombre que le ciel et les crêtes lointaines, sinon elle
	# domine l'image (mur purple plat). Mélange réduit vers le ciel
	# (0,55 → 0,24) : silhouette sombre et lisible, la lumière joue
	# sur les arêtes plutôt que sur la masse.
	var mur_col := Utl.melanger(corps, cciel1, 0.24)
	var mur_haut := Utl.melanger(mur_col, Utl.hc(
		String(theme.get("ciel", ["#2a2050", "#8a4a6a", "#f0a860"])[2])), 0.30)

	# référence verticale commune à toutes les grappes : les dégradés
	# sont continus d'une paroi à l'autre (aucune couture rectiligne)
	var top_global := 1e9
	for g in grappes:
		top_global = minf(top_global, float(g["top"]))

	for g in grappes:
		var x0: float = float(g["x0"]) - 70.0
		var x1: float = float(g["x1"]) + 70.0
		# --- silhouette : crête facettée, flancs verticaux ---
		var pts := PackedVector2Array()
		pts.append(Vector2(x0, bas))
		var x := x0
		while x <= x1:
			pts.append(Vector2(x, _top_y(g, x)))
			x += 43.0
		pts.append(Vector2(x1, _top_y(g, x1)))
		pts.append(Vector2(x1, bas))
		draw_colored_polygon(pts, mur_col)

		# --- DA 2026-12 : strates PEINTES (tuile Qwen 2048, échantillonnée
		# en miroir pour un raccord sans couture). Superposées sous les ombrages
		# existants : la paroi garde sa teinte sombre (règle DA « plus sombre
		# que le ciel »), la tuile n'apporte que du DÉTAIL géologique. ---
		if _tex_strates != null:
			_dessiner_strates(g, x0, x1, bas)

		# --- ombrage vertical : dégradé continu vers le bas appliqué sur la
		# silhouette elle-même (au lieu de bandes rectangulaires visibles) ---
		var y_ref := top_global - 100.0
		var cols_om := PackedColorArray()
		for p in pts:
			var tg := clampf((p.y - y_ref) / (bas - y_ref), 0.0, 1.0)
			cols_om.append(Color(prof.r, prof.g, prof.b,
				lerpf(0.06, 0.52, tg * tg)))
		draw_polygon(pts, cols_om)
		# liseré clair sous la crête (lumière du ciel sur la paroi), en
		# dégradé le long de la crête facettée plutôt qu'un rectangle dur
		var pts_lis := PackedVector2Array()
		var cols_lis := PackedColorArray()
		for i in range(1, pts.size() - 1):
			pts_lis.append(pts[i])
		for i in range(pts.size() - 2, 0, -1):
			pts_lis.append(pts[i] + Vector2(0.0, 42.0))
		var nb_cret := pts.size() - 2
		for i in range(pts_lis.size()):
			var al := 0.22 if i < nb_cret else 0.0
			cols_lis.append(Color(mur_haut.r, mur_haut.g, mur_haut.b, al))
		draw_polygon(pts_lis, cols_lis)

		# REFONTE DA : variation de ton à grande échelle par grappe
		# (certaines masses captent plus de ciel que d'autres) + coulures
		# verticales d'érosion — la paroi devient PEINTE au lieu d'être
		# un aplat uniforme
		var teinte_g := (Utl.hachoir(float(g["x0"]) * 0.77) - 0.5) * 0.24
		var col_var := mur_col
		if teinte_g > 0.0:
			col_var = Utl.melanger(mur_col, mur_haut, teinte_g)
		else:
			col_var = Utl.melanger(mur_col, prof, -teinte_g)
		draw_colored_polygon(pts, Color(col_var.r, col_var.g, col_var.b, 0.55))
		# coulures d'érosion (stries verticales sombres, déterministes)
		var nb_stries := maxi(3, int((x1 - x0) / 130.0))
		for j in range(nb_stries):
			var sx := x0 + 30.0 \
				+ Utl.hachoir(float(g["x0"]) * 1.9 + j * 11.3) * (x1 - x0 - 60.0)
			var sy0 := _top_y(g, sx) + 8.0
			var lg := 60.0 + Utl.hachoir(j * 7.7 + float(g["x0"])) * 160.0
			var wig := (Utl.hachoir(j * 3.1) - 0.5) * 12.0
			draw_polyline(PackedVector2Array([
				Vector2(sx, sy0),
				Vector2(sx + wig * 0.4, sy0 + lg * 0.5),
				Vector2(sx + wig, sy0 + lg)]),
				Color(prof.r, prof.g, prof.b, 0.14),
				3.0 + Utl.hachoir(j * 5.9) * 4.0, true)

		# --- strates horizontales ---
		for j in range(6):
			var ys := float(g["top"]) + 30.0 + float(j) * 52.0 \
				+ Utl.hachoir(float(g["x0"]) + j) * 14.0
			draw_line(Vector2(x0 + 6.0, ys), Vector2(x1 - 6.0, ys + 4.0),
				Color(prof.r, prof.g, prof.b, 0.04), 2.0)

		# --- pierres saillantes sur la paroi (silhouettes anguleuses) ---
		var nb := maxi(2, int((x1 - x0) / 220.0))
		for j in range(nb):
			var px := x0 + 40.0 + Utl.hachoir(float(g["x0"]) * 1.3 + j * 7.7) \
				* (x1 - x0 - 90.0)
			var py := float(g["top"]) + 20.0 + Utl.hachoir(j * 5.1 + float(g["x0"])) * 200.0
			var pw := 30.0 + Utl.hachoir(j * 9.3) * 45.0
			var ph := 16.0 + Utl.hachoir(j * 4.9 + 2.0) * 22.0
			var rocher := PackedVector2Array([
				Vector2(px, py),
				Vector2(px + pw * 0.35, py - ph * 0.7),
				Vector2(px + pw * 0.8, py - ph * 0.35),
				Vector2(px + pw, py + ph * 0.3),
				Vector2(px + pw * 0.5, py + ph * 0.55)])
			draw_colored_polygon(rocher, Color(prof.r, prof.g, prof.b, 0.18))
			draw_polyline(PackedVector2Array([rocher[0], rocher[1], rocher[2]]),
				Color(lum.r, lum.g, lum.b, 0.14), 1.5)

		# --- arête chaude de la crête (cohérence lumière aube) ---
		var ar := PackedVector2Array()
		x = x0
		while x <= x1:
			ar.append(Vector2(x, _top_y(g, x)))
			x += 43.0
		ar.append(Vector2(x1, _top_y(g, x1)))
		# REFONTE DA : l'arête de crête capte la lumière du soleil levant
		# — liseré chaud DISCRET (un néon trop franc fait « vectoriel »)
		draw_polyline(ar, Color(bord.r, bord.g, bord.b, 0.30), 2.0, true)
		draw_polyline(ar, Color(lum.r, lum.g, lum.b, 0.10), 4.0, true)

	# --- crevasses : puits sombres dans les vides entre grappes ---
	for i in range(grappes.size() - 1):
		var ga: Dictionary = grappes[i]
		var gb: Dictionary = grappes[i + 1]
		var cx0: float = float(ga["x1"]) - 10.0
		var cx1: float = float(gb["x0"]) + 10.0
		var cy0: float = minf(float(ga["top"]), float(gb["top"])) - 6.0
		var gr2 := float(ga["x0"]) * 1.37 + float(gb["x1"]) * 0.71
		var nb2 := 20
		# bords très dentelés (v29) : la crevasse est étroite en haut,
		# s'élargit en profondeur, sommet en V — plus de boîte rectiligne
		var bord_g := PackedVector2Array()
		var bord_d := PackedVector2Array()
		for j in range(nb2 + 1):
			var f := float(j) / float(nb2)
			var yy := lerpf(cy0, bas, f)
			var elarg := 10.0 * f
			var jl := (Utl.hachoir(gr2 + j * 7.7) - 0.5) * 26.0 * (0.35 + f * f * 1.8)
			var jr := (Utl.hachoir(gr2 + j * 5.3) - 0.5) * 26.0 * (0.35 + f * f * 1.8)
			bord_g.append(Vector2(cx0 - elarg + jl, yy))
			bord_d.append(Vector2(cx1 + elarg + jr, yy))
		var poly_c := PackedVector2Array()
		var cols_c := PackedColorArray()
		for j in range(nb2 + 1):
			poly_c.append(bord_g[j])
			var ac := lerpf(0.30, 0.82,
				clampf(float(j) / float(nb2) * 1.6, 0.0, 1.0))
			cols_c.append(Color(prof.r, prof.g, prof.b, ac))
		for j in range(nb2, -1, -1):
			poly_c.append(bord_d[j])
			var ac2 := lerpf(0.30, 0.82,
				clampf(float(j) / float(nb2) * 1.6, 0.0, 1.0))
			cols_c.append(Color(prof.r, prof.g, prof.b, ac2))
		# sommet en V : la fermeture supérieure s'enfonce au centre (creux
		# organique plutôt qu'arête horizontale)
		var xm := (cx0 + cx1) * 0.5
		poly_c.append(Vector2(xm + (cx1 - cx0) * 0.26, cy0 + 22.0))
		cols_c.append(Color(prof.r, prof.g, prof.b, 0.34))
		poly_c.append(Vector2(xm, cy0 + 46.0))
		cols_c.append(Color(prof.r, prof.g, prof.b, 0.40))
		poly_c.append(Vector2(xm - (cx1 - cx0) * 0.26, cy0 + 22.0))
		cols_c.append(Color(prof.r, prof.g, prof.b, 0.34))
		draw_polygon(poly_c, cols_c)
		# brume lointaine dans la crevasse (le fond « se recule ») —
		# v32 : halo radial étiré au lieu d'un draw_rect (le rectangle
		# aux bords durs se voyait comme une forme géométrique)
		if _tex_brume_crevasse == null:
			_tex_brume_crevasse = TexProc.disque_radial(64,
				Color(lum.r, lum.g, lum.b, 0.055),
				Color(lum.r, lum.g, lum.b, 0.0))
		draw_texture_rect(_tex_brume_crevasse,
			Rect2(cx0 - 10.0, cy0 + 170.0, cx1 - cx0 + 20.0, 200.0),
			false, Color(1, 1, 1, 1.0))
		# bords de faille éclairés par la lumière rasante (polylignes)
		draw_polyline(bord_g, Color(bord.r, bord.g, bord.b, 0.20), 1.6, true)
		draw_polyline(bord_d, Color(bord.r, bord.g, bord.b, 0.12), 1.4, true)


# --------------------------------------------------------------- avant --

# Feuillages pendants en silhouette, ancrés écran : le joueur passe derrière.
func _dessiner_feuillages() -> void:
	var prof := Utl.hc(String(theme.get("prof", "#160a18")))
	# REFONTE DA : les feuillages de premier plan ne sont plus des
	# gribouillis noirs d'encodeur — silhouette teintée vers le ciel
	# (profondeur atmosphérique) et alpha abaissé : ils encadrent sans
	# agresser l'image
	var silhouette := Utl.melanger(prof, Utl.hc(String(theme.get("ciel",
			["#2a2050", "#8a4a6a", "#f0a860"])[1])), 0.22)
	var vw := float(Donnees.vw)
	var vh := float(Donnees.vh)
	var positions := [0.10, 0.42, 0.72, 0.93]
	for i in range(positions.size()):
		var h1 := Utl.hachoir(i * 7.7 + 3.0)
		var bx := vw * float(positions[i]) + (h1 - 0.5) * 60.0
		var longueur := 60.0 + h1 * 90.0
		var sway := sin(t * 0.7 + i * 2.2) * 4.0
		# branche principale : courbe descendante
		var pts := PackedVector2Array()
		var n := 6
		for j in range(n + 1):
			var f := float(j) / float(n)
			pts.append(Vector2(bx + sway * f * f + sin(f * 2.6 + i) * 7.0 * f,
				-6.0 + f * longueur))
		# branche principale effilée : segments de largeur décroissante
		for j in range(n):
			var f3 := float(j) / float(n)
			draw_line(pts[j], pts[j + 1],
				Color(silhouette.r, silhouette.g, silhouette.b, 0.78),
				lerpf(3.6, 1.2, f3), true)
		# feuilles le long de la branche
		for j in range(2, n, 2):
			var ancrage: Vector2 = pts[j]
			var cote := 1.0 if (i + j) % 2 == 0 else -1.0
			var ang := PI * 0.5 + cote * (0.7 + Utl.hachoir(i * 3.0 + j) * 0.5)
			_feuille_avant(ancrage, ang, 13.0 + Utl.hachoir(j * 5.0 + i) * 8.0, silhouette)
		# vrille au bout
		var bout: Vector2 = pts[n]
		var vpts := PackedVector2Array()
		for j in range(9):
			var f2 := float(j) / 9.0
			var ang2 := f2 * 4.2
			vpts.append(bout + Vector2(cos(ang2) * 4.0 * (1.0 - f2 * 0.7),
				sin(ang2) * 3.0 * (1.0 - f2 * 0.6) + f2 * 5.0))
		draw_polyline(vpts, Color(silhouette.r, silhouette.g, silhouette.b, 0.75), 1.2, true)


func _feuille_avant(base: Vector2, angle: float, longueur: float, col: Color) -> void:
	var dir := Vector2.RIGHT.rotated(angle)
	var perp := Vector2(-dir.y, dir.x)
	var n := 5
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var u := float(i) / float(n)
		pts.append(base + dir * longueur * u + perp * sin(u * PI) * longueur * 0.30)
	for i in range(n + 1):
		var u := 1.0 - float(i) / float(n)
		pts.append(base + dir * longueur * u - perp * sin(u * PI) * longueur * 0.30)
	draw_colored_polygon(pts, col)