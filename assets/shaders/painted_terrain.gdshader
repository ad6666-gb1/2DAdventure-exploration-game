shader_type canvas_item;
render_mode unshaded;

uniform sampler2D cells : filter_nearest, repeat_disable;
uniform sampler2D materials : source_color, filter_linear, repeat_disable;
uniform vec2 dimensions = vec2(1.0);
uniform vec2 map_origin = vec2(0.0);
uniform int biome = 0;
uniform bool interior = false;
varying vec2 world;

void vertex() {
	world = VERTEX;
}

ivec4 read_region(vec2 grid) {
	vec2 at = grid - map_origin;
	if (any(lessThan(at, vec2(-1.0))) || any(greaterThanEqual(at, dimensions))) {
		return ivec4(5);
	}
	return ivec4(round(texture(cells, (at + 1.5) / (dimensions + 1.0)) * 255.0));
}

vec3 swatch(int id, vec2 coordinates) {
	vec2 cell_origin = vec2(float(id % 4), floor(float(id) * 0.25));
	vec2 sample_at = (cell_origin * 134.0 + vec2(3.5) + fract(coordinates) * 128.0) / 536.0;
	return texture(materials, sample_at).rgb;
}

float pigment(vec2 at) {
	return sin(at.x * 0.020 + at.y * 0.014) * cos(at.y * 0.027 - at.x * 0.012)
		+ sin(at.x * 0.049 - at.y * 0.039) * 0.25;
}

vec3 ground(int kind, vec2 at, float wash) {
	if (interior && kind == 5) {
		return vec3(0.105, 0.088, 0.075) + wash * 0.008;
	}
	float period = 133.0;
	int selected = biome;
	if (kind == 1 || kind == 8) {
		selected = 7;
	} else if (kind == 2 || kind == 9) {
		selected = 9;
		period = 112.0;
	} else if (kind == 3) {
		selected = 10;
		period = 116.0;
	} else if (kind == 4) {
		selected = 8;
	} else if (kind == 5) {
		selected = 12;
		period = 170.0;
		at.x += TIME * 1.15 + sin(at.y * 0.044) * 2.2;
		at.y += sin(at.x * 0.030 + TIME * 0.62) * 1.8;
	} else if (kind == 6 || kind == 10) {
		selected = 11;
		period = 96.0;
	} else if (kind == 7) {
		selected = biome == 4 ? 13 : (biome == 5 ? 15 : 14);
		period = 117.0;
	}
	vec2 terrain_uv = at / period;
	// Vary the pigment continuously as the camera moves, leaving wood and paving aligned.
	if (kind == 0 || kind == 1 || kind == 4 || kind == 7) {
		terrain_uv += vec2(sin(at.y * 0.025) * 0.047, cos(at.x * 0.026) * 0.057);
	}
	vec3 painted = swatch(selected, terrain_uv);
	if (kind == 0) {
		if (biome == 0 || biome == 1) {
			painted = mix(painted, vec3(0.54, 0.57, 0.37), 0.28);
		} else if (biome == 5) {
			painted = mix(painted, vec3(0.67, 0.73, 0.75), 0.20);
		}
	} else if (kind == 1) {
		if (biome == 2) {
			painted = mix(painted, vec3(0.49, 0.39, 0.46), 0.51);
		} else if (biome == 3) {
			painted = mix(painted, vec3(0.51, 0.57, 0.46), 0.45);
		} else if (biome == 5) {
			painted = mix(painted, vec3(0.68, 0.70, 0.69), 0.64);
		} else if (biome == 4 || biome == 6) {
			painted = mix(painted, biome == 4 ? vec3(0.52, 0.43, 0.36) : vec3(0.48, 0.43, 0.55), 0.68);
		}
	} else if (kind == 5) {
		painted = mix(painted, biome == 5 ? vec3(0.32, 0.46, 0.55) : vec3(0.25, 0.46, 0.45), 0.32);
	} else if (kind == 8) {
		painted = mix(painted, vec3(0.48, 0.41, 0.30), 0.32);
	} else if (kind == 9) {
		painted = mix(painted, vec3(0.49, 0.43, 0.34), 0.20);
	} else if (kind == 10) {
		painted = painted * vec3(0.68, 0.67, 0.69);
	}
	if (interior && (kind == 2 || kind == 9)) {
		painted = mix(painted,vec3(0.51,0.44,0.37),0.26);
	}
	return painted + wash * (kind == 5 ? 0.026 : 0.039);
}

void fragment() {
	vec2 curved = world / 32.0 + vec2(
		sin(world.y * 0.058 + world.x * 0.017) * 0.069 + sin(world.y * 0.113) * 0.038,
		cos(world.x * 0.057 - world.y * 0.019) * 0.063 + sin(world.x * 0.127) * 0.032
	);
	vec2 region = floor(curved - 0.5);
	vec2 blend = smoothstep(vec2(0.34), vec2(0.66), fract(curved - 0.5));
	ivec4 neighborhood = read_region(region);
	int a = neighborhood.x;
	int b = neighborhood.y;
	int c = neighborhood.z;
	int d = neighborhood.w;
	if (a <= 1 && b <= 1 && c <= 1 && d <= 1) {
		blend = smoothstep(vec2(0.14), vec2(0.86), fract(curved - 0.5));
	}
	float wash = pigment(world);
	vec3 color = ground(a, world, wash);
	if (a != b || a != c || a != d) {
		vec3 right = b == a ? color : ground(b, world, wash);
		vec3 bottom = c == a ? color : ground(c, world, wash);
		vec3 corner = d == a ? color : (d == c ? bottom : ground(d, world, wash));
		color = mix(mix(color, right, blend.x), mix(bottom, corner, blend.x), blend.y);
		vec4 water = vec4(float(a == 5), float(b == 5), float(c == 5), float(d == 5));
		float wet = mix(mix(water.x, water.y, blend.x), mix(water.z, water.w, blend.x), blend.y);
		if (!interior && wet > 0.01 && wet < 0.99) {
			float wash_up = smoothstep(0.05, 0.45, wet) * (1.0 - smoothstep(0.45, 0.90, wet));
			color = mix(color, swatch(8, world * 0.011), wash_up * (biome == 5 ? 0.21 : 0.39));
			float pace = sin((world.x + world.y) * 0.094 - TIME * 1.92);
			float foam = 1.0 - smoothstep(0.04, 0.16, abs(wet - (0.62 + pace * 0.075)));
			float broken = 0.55 + sin(world.x * 0.215 - world.y * 0.187 + TIME * 0.92) * 0.25;
			color = mix(color, vec3(0.79,0.86,0.74), foam * broken * 0.61);
		}
	}
	COLOR = vec4(color, 1.0);
}
