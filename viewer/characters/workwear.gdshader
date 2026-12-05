// Puts a person in work clothes without new art: everything below the collar line is a
// coverall, the feet are boots, and the head keeps its own texture. Heights are in metres
// above the person's feet, set from walk.gd each frame.
shader_type spatial;

uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform vec4 coverall : source_color = vec4(0.17, 0.23, 0.33, 1.0);
uniform vec4 stripe : source_color = vec4(0.85, 0.8, 0.2, 1.0);
uniform vec4 boots : source_color = vec4(0.22, 0.16, 0.1, 1.0);
uniform float feet_y = 0.0;
uniform float collar = 1.43;
uniform float boot_top = 0.12;

varying float h;

void vertex() {
	h = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - feet_y;
}

void fragment() {
	vec3 c = texture(skin_tex, UV).rgb * skin_tint.rgb;
	ROUGHNESS = 0.6;
	if (h < boot_top) {
		c = boots.rgb;
		ROUGHNESS = 0.4;
	} else if (h < collar) {
		c = coverall.rgb;
		// reflective band across the chest and on the legs, like site workwear
		if (abs(h - collar * 0.72) < 0.025 || abs(h - collar * 0.3) < 0.02) {
			c = stripe.rgb;
		}
		ROUGHNESS = 0.85;
	}
	ALBEDO = c;
}
