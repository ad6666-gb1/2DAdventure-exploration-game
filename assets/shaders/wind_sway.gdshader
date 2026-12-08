shader_type canvas_item;
render_mode unshaded;

uniform float amplitude = 1.45;
uniform float speed = 1.15;
uniform float bend_radius = 58.0;
uniform vec2 actor_pos = vec2(-9999.0);
varying vec2 world_position;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float weight = pow(max(1.0 - UV.y, 0.0), 1.5);
	float wind = sin(TIME * speed + world.x * 0.041 + world.y * 0.017);
	float push = (1.0 - smoothstep(7.0, bend_radius, distance(actor_pos, world))) * sign(world.x - actor_pos.x);
	VERTEX.x += weight * (wind * amplitude + push * 4.0);
	world_position = world;
}
