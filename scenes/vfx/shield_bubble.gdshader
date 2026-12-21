shader_type spatial;
// Shield bubble: clear in the middle, bright at the rim, so the player inside stays readable.
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.3, 0.7, 1.0, 0.4);
uniform float rim_power = 2.0;
uniform float center_share = 0.3;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = tint.rgb;
	ALPHA = clamp(tint.a * (center_share + 2.0 * rim), 0.0, 1.0);
}
