shader_type canvas_item;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.45, 1.0) = 0.77;
uniform vec4 weather : source_color = vec4(0.28, 0.37, 0.66, 1.0);
uniform vec2 lantern = vec2(0.5);
void fragment() {
	float edge = smoothstep(0.12, 0.61, distance(UV, lantern));
	float evening = dusk * mix(0.10, 0.47, edge);
	float attenuation = (1.0 - brightness) * 0.72;
	COLOR = vec4(mix(vec3(0.095,0.105,0.092),weather.rgb * 0.35,dusk),clamp(evening+attenuation,0.0,0.78));
}

