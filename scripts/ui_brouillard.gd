extends Control
# Brouillard des niveaux VERROUILLÉS : au lieu d'un cadenas 🔒, une
# nappe de brouillard recouvre chaque nœud verrouillé et le tronçon de
# liane qui mène jusqu'à lui. Bouffées lentes qui dérivent (sin/cos +
# hachoir déterministe) — ambiance « le chemin se découvrira en grimpant ».
# Couche AU-DESSUS des boutons (z order) mais mouse_filter IGNORE :
# les clics restent possibles sur ce qui dépasse, le brouillard est
# purement décoratif.

var _texture: ImageTexture
var _bouffees := []        # Array[Dictionary] : {pos, rayon, phase, alphas}
var _tps := 0.0
var _actif := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_construire_texture()

func _process(delta: float) -> void:
	if not _actif:
		return
	_tps += delta
	queue_redraw()

# positions : Array[Dictionary] {pos: Vector2, rayon: float} — nœuds
# verrouillés + points intermédiaires le long de la liane parent→enfant.
func definir_brouillard(positions: Array) -> void:
	_bouffees.clear()
	var i := 0
	for entree in positions:
		var pos: Vector2 = entree["pos"]
		var rayon: float = entree.get("rayon", 44.0)
		var graine := Utl.hachoir(pos.x * 3.7 + pos.y * 1.3) * 6.28
		# 3 bouffées par point, décalées et de tailles variées
		for k in range(3):
			var a := graine + k * 2.1
			_bouffees.append({
				"pos": pos + Vector2(cos(a) * 9.0, sin(a) * 6.0),
				"rayon": rayon * (0.75 + Utl.hachoir(a) * 0.5),
				"phase": a,
				"vitesse": 0.25 + Utl.hachoir(a * 1.7) * 0.3,
				"amplitude": 5.0 + Utl.hachoir(a * 2.3) * 7.0,
			})
		i += 1
	_actif = not _bouffees.is_empty()
	visible = _actif
	queue_redraw()

func _construire_texture() -> void:
	# dégradé radial blanc → transparent (bord lissé par smoothstep)
	var taille := 96
	var im := Image.create(taille, taille, false, Image.FORMAT_RGBA8)
	var centre := float(taille) * 0.5
	for y in range(taille):
		for x in range(taille):
			var d := Vector2(x - centre, y - centre).length() / centre
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)          # smoothstep → bord doux
			im.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_texture = ImageTexture.create_from_image(im)

func _draw() -> void:
	if not _actif or _texture == null:
		return
	var teinte := Color(0.78, 0.84, 0.95)        # bleu-gris « brume matinale »
	for b in _bouffees:
		var pos: Vector2 = b["pos"]
		var phase: float = b["phase"]
		var vitesse: float = b["vitesse"]
		var amplitude: float = b["amplitude"]
		# dérive lente : la bouffée respire et glisse sans jamais se répéter
		var dx: float = sin(_tps * vitesse + phase) * amplitude
		var dy: float = cos(_tps * vitesse * 0.7 + phase * 1.3) * amplitude * 0.5
		var pouls: float = 1.0 + sin(_tps * 0.4 + phase) * 0.06
		var r: float = b["rayon"] * pouls
		var alpha := 0.40 + sin(_tps * 0.3 + phase * 2.0) * 0.07
		var rect := Rect2(pos + Vector2(dx, dy) - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
		draw_texture_rect(_texture, rect, false, Color(teinte.r, teinte.g, teinte.b, alpha))