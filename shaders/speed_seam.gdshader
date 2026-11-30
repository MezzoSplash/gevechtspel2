shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

// Randgloed voor #326: alleen de silhouet van een pop licht op, niet het vlak. Fresnel op de
// kijkhoek, dus het werkt vanuit elke camera zonder per-pawn data.

uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 1.0);
uniform float level : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float fres = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = tint.rgb * level;
	ALPHA = pow(fres, 2.2) * level;
}
