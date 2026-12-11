shader_type spatial;
// ============================================================
// Tissu flottant — ripple UV pour cape (sens 0, chute verticale)
// et écharpe (sens 1, dérive horizontale). L'amplitude croît avec
// la distance au point d'attache (col / nœud) ; pilotée depuis
// joueur_cutout_3d.gd selon la vitesse (« amp »).
// Un shader spatial qui écrit ALPHA est traité en transparent ;
// cull désactivé pour survivre au flip scale.x = −1 du rig.
// ============================================================
render_mode unshaded, cull_disabled, blend_mix, depth_draw_opaque;

uniform sampler2D tex_albedo : source_color, hint_default_white;
uniform vec3 teinte = vec3(1.0);
uniform float amp : hint_range(0.0, 0.25) = 0.03;
uniform float freq : hint_range(0.0, 20.0) = 6.0;
uniform float vitesse : hint_range(0.0, 12.0) = 3.0;
uniform float sens : hint_range(0.0, 1.0) = 0.0;
uniform float fondu : hint_range(0.0, 1.0) = 1.0;   // fondu de mort

void fragment() {
	vec2 uv = UV;
	if (sens < 0.5) {
		// Cape : attache en haut (UV.y = 0), ourlet libre en bas.
		float w = UV.y;
		uv.x += sin(TIME * vitesse + UV.y * freq) * amp * w;
		uv.y += sin(TIME * vitesse * 0.7 + UV.y * freq * 0.6) * amp * 0.5 * w;
	} else {
		// Écharpe : nœud à droite (UV.x = 1), queue libre à gauche.
		float w = 1.0 - UV.x;
		uv.y += sin(TIME * vitesse + UV.x * freq * 1.4) * amp * w;
		uv.x += sin(TIME * vitesse * 0.8 + UV.x * freq) * amp * 0.4 * w;
	}
	vec4 c = texture(tex_albedo, uv);
	ALBEDO = c.rgb * teinte;
	ALPHA = c.a * fondu;
}