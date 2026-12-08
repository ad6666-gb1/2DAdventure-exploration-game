shader_type canvas_item;

uniform sampler2D dye_mask : filter_nearest, repeat_disable;
uniform sampler2D accessory : filter_linear, repeat_disable;
uniform vec2 cel_origin;
uniform vec4 face;
uniform float jaw_width = 1.0;
uniform bool front_facing = true;
uniform vec3 skin;
uniform vec3 hair;
uniform vec3 cloth;
uniform bool cloth_dyed = false;
uniform bool legs_only = false;
uniform vec4 accessory_box;
uniform vec2 brooch = vec2(-20.0);
varying vec4 actor_tone;

void vertex() {
	actor_tone = COLOR;
}

vec3 pigment(vec3 source, vec3 target) {
	float light = dot(source, vec3(0.2126, 0.7152, 0.0722));
	return light < 0.5 ? target * light * 2.0 : mix(target, vec3(1.0), (light - 0.5) * 1.18);
}

vec4 painted_pixel(vec2 pixel, sampler2D body, vec2 texel) {
	float eye_weight = 1.0 - smoothstep(3.0, 13.0, abs(pixel.y - face.y));
	float sy = clamp(pixel.y + (pixel.y - face.y) * face.w * eye_weight, 0.0, 223.0);
	float row = floor(sy);
	float cheek = pixel.y - face.z;
	float jaw = front_facing ? smoothstep(45.0, 67.0, cheek) * (1.0 - smoothstep(79.0, 102.0, cheek)) : 0.0;
	float column = clamp(round(face.x + (pixel.x - face.x) / mix(1.0, jaw_width, jaw)), 0.0, 163.0);
	vec2 source = cel_origin + vec2(column, row) + 0.5;
	vec4 ink = mix(texture(body, source * texel),
		texture(body, (source + vec2(0.0, float(row < 223.0))) * texel), fract(sy));
	if (ink.a < 0.013) {
		return vec4(0.0);
	}
	vec3 dye = texture(dye_mask, source * texel).rgb;
	vec3 result = mix(ink.rgb, pigment(ink.rgb, hair), dye.r * 0.69);
	result = mix(result, ink.rgb * skin, dye.g * 0.88);
	if (cloth_dyed) {
		result = mix(result, pigment(ink.rgb, cloth), dye.b * 0.64);
	}
	float pin = distance(pixel, brooch);
	if (pin <= 3.4 && ink.a > 0.7) {
		result = pin < 2.3 ? vec3(0.7804, 0.6510, 0.4510) : vec3(0.3922, 0.2941, 0.2157);
		ink.a = 1.0;
	}
	return vec4(result, ink.a);
}

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE - cel_origin - 0.5;
	vec2 lo = clamp(floor(pixel), vec2(0.0), vec2(163.0, 223.0));
	vec2 hi = min(lo + 1.0, vec2(163.0, 223.0));
	vec2 mix_by = fract(pixel);
	vec4 top = mix(painted_pixel(lo, TEXTURE, TEXTURE_PIXEL_SIZE),
		painted_pixel(vec2(hi.x, lo.y), TEXTURE, TEXTURE_PIXEL_SIZE), mix_by.x);
	vec4 bottom = mix(painted_pixel(vec2(lo.x, hi.y), TEXTURE, TEXTURE_PIXEL_SIZE),
		painted_pixel(hi, TEXTURE, TEXTURE_PIXEL_SIZE), mix_by.x);
	vec4 tint = mix(top, bottom, mix_by.y);
	if (accessory_box.z > 0.0) {
		vec2 at = (pixel + 0.5 - accessory_box.xy) / accessory_box.zw;
		if (all(greaterThanEqual(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
			vec4 fabric = texture(accessory, at);
			float alpha = fabric.a + tint.a * (1.0 - fabric.a);
			tint.rgb = (fabric.rgb * fabric.a + tint.rgb * tint.a * (1.0 - fabric.a)) / max(0.001, alpha);
			tint.a = alpha;
		}
	}
	if (legs_only) {
		tint.a *= smoothstep(163.0, 170.0, pixel.y);
	}
	COLOR = tint * actor_tone;
}
