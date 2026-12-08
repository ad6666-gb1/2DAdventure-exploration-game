shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.3, 0.85, 0.4, 1.0);
uniform float radius = 2.0;
uniform float shine = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 p = TEXTURE_PIXEL_SIZE * radius;
	float edge = max(max(texture(TEXTURE, UV+vec2(p.x,0)).a, texture(TEXTURE, UV-vec2(p.x,0)).a),
		max(texture(TEXTURE, UV+vec2(0,p.y)).a, texture(TEXTURE, UV-vec2(0,p.y)).a));
	vec4 glow = vec4(tint.rgb, edge * (0.7 + shine * 0.3 * sin(TIME * 5.0 + UV.x * 24.0)));
	COLOR = mix(glow, tex, smoothstep(0.0, 0.85, tex.a));
}
