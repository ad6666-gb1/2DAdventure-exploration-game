shader_type canvas_item;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.45, 1.0) = 0.77;
uniform vec4 weather : source_color = vec4(0.28, 0.37, 0.66, 1.0);
uniform vec2 screen_extent = vec2(1280.0, 800.0);
uniform vec3 flames[10];
void fragment() {
	float glow = 0.0;
	for (int i = 0; i < 10; i++) {
		vec3 flame = flames[i];
		if (flame.z > 1.0) {
			float radius = flame.z * (0.975 + 0.025 * sin(TIME * 9.0 + float(i) * 1.9));
			glow = max(glow, 1.0 - smoothstep(0.10, 1.0, distance(UV * screen_extent, flame.xy) / radius));
		}
	}
	float evening = dusk * mix(0.69, 0.045, glow);
	float attenuation = (1.0 - brightness) * mix(0.72, 0.39, glow * dusk);
	vec3 shade = mix(vec3(0.06,0.075,0.09),weather.rgb * 0.21,dusk);
	shade = mix(shade,vec3(0.36,0.18,0.045),glow*dusk*0.62);
	COLOR = vec4(shade,clamp(evening+attenuation,0.0,0.91));
}

