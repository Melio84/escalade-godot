extends Control
# Aperçu du joueur pour l'écran ÉQUIPEMENT : le grimpeur dessiné en
# grosses formes vectorielles avec les couleurs du skin (corps,
# salopette, écharpe, cheveux, chapeau). Placeholder jusqu'aux vrais
# sprites animés (lot « joueur AAA » — cf. docs/PROMPT-REFONTE-2026.md).

var skin: Dictionary = {}

func _draw() -> void:
	var sk := skin
	var col_corps := Utl.hc(String(sk.get("corps", "#f4f6ff")))
	var col_salo := Utl.hc(String(sk.get("salopette", "#3d7bff")))
	var col_echarpe := Utl.hc(String(sk.get("echarpe", "#ff5b6a")))
	var col_cheveux := Utl.hc(String(sk.get("cheveux", "#8a4a3a")))
	var cx := size.x * 0.5
	var pied := size.y - 14.0

	# ombre au sol
	draw_circle(Vector2(cx, pied + 4.0), 22.0, Color(0, 0, 0, 0.25))
	# jambes (salopette)
	draw_rect(Rect2(cx - 12.0, pied - 26.0, 9.0, 26.0), col_salo.darkened(0.15))
	draw_rect(Rect2(cx + 3.0, pied - 26.0, 9.0, 26.0), col_salo)
	# torse (capsule : rectangle + deux cercles)
	var haut := pied - 66.0
	draw_rect(Rect2(cx - 15.0, haut + 8.0, 30.0, 34.0), col_corps)
	draw_circle(Vector2(cx, haut + 10.0), 15.0, col_corps.lightened(0.08))
	draw_circle(Vector2(cx, haut + 40.0), 15.0, col_corps.darkened(0.06))
	# écharpe (bandeau noué, flotte à gauche — vent constant du conte)
	draw_rect(Rect2(cx - 15.0, haut + 4.0, 30.0, 7.0), col_echarpe)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 13.0, haut + 8.0), Vector2(cx - 34.0, haut + 20.0),
		Vector2(cx - 28.0, haut + 26.0), Vector2(cx - 11.0, haut + 14.0)]),
		col_echarpe.darkened(0.1))
	# tête + cheveux
	draw_circle(Vector2(cx, haut - 8.0), 11.0, Utl.clairer(col_corps, 0.25))
	draw_rect(Rect2(cx - 11.0, haut - 19.0, 22.0, 8.0), col_cheveux)
	draw_rect(Rect2(cx - 11.0, haut - 14.0, 5.0, 7.0), col_cheveux)
	# chapeau (skin « Tenue de l'Ancien »)
	if sk.get("chapeau", null) != null:
		var col_chapeau := Utl.hc(String(sk["chapeau"]))
		draw_rect(Rect2(cx - 16.0, haut - 18.0, 32.0, 4.0), col_chapeau)
		draw_rect(Rect2(cx - 9.0, haut - 26.0, 18.0, 9.0), col_chapeau)