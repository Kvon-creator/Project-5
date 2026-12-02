shader_type canvas_item;
// A cheap 4-tap silhouette outline: any transparent texel next to an opaque
// one is painted outline_color. Works on the Compatibility renderer (plain
// fragment shader, no advanced features) and never touches collision shapes
// - it only changes what gets drawn.

uniform vec4 outline_color : source_color = vec4(0.094, 0.012, 0.039, 1.0);
uniform float outline_width : hint_range(0.0, 4.0) = 1.0;
// Enemies painted in the game's dark palette read as near-invisible against
// the floor. A flat multiply (modulate > 1) barely helps since it can't lift
// a near-black pixel; this is a "screen" blend instead, which lifts shadows
// a lot while barely touching already-bright pixels.
uniform float brightness_lift : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	vec4 raw = texture(TEXTURE, UV);
	raw.rgb = 1.0 - (1.0 - raw.rgb) * (1.0 - brightness_lift);
	// COLOR going in is the node's modulate/self_modulate (vertex colour),
	// not yet the pixel colour - capture it before overwriting COLOR below,
	// or hit-flashes, the death fade and the boosted tint all stop working
	// since the shader would always draw the raw texture regardless of tint.
	vec4 modulate = COLOR;
	vec4 tex = raw * modulate;
	if (tex.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float neighbour_a = texture(TEXTURE, UV + vec2(px.x, 0.0)).a
				+ texture(TEXTURE, UV + vec2(-px.x, 0.0)).a
				+ texture(TEXTURE, UV + vec2(0.0, px.y)).a
				+ texture(TEXTURE, UV + vec2(0.0, -px.y)).a;
		COLOR = neighbour_a > 0.0 ? vec4(outline_color.rgb, modulate.a) : tex;
	} else {
		COLOR = tex;
	}
}
