class_name RngUtil
extends RefCounted

static func seeded(world_seed: int, domain: String, cycle: int = 0) -> RandomNumberGenerator:
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.seed = ("%d:%s:%d" % [world_seed, domain, cycle]).hash()
	return generator
