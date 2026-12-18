class_name FaceGenerator
extends RefCounted
## Rolls random face recipes ("genomes") using the weights in data/faces/face_parts.json.
## A genome is a plain Dictionary, so it saves straight into the save file:
##   seed, skin, hair_color, iris, head_r, jaw, definition, skull, hair, beard,
##   brow, eye, nose, mouth, paint, mark, jersey, neck, collar, stripe, guard
## wild: 0 = natural looks only, 1 = default (rare fantasy skin, some punk hair), 2 = lots.

const VETERAN_JAWS := ["brute", "square", "lantern", "broad", "strongchin"]
const OLD_HAIR_BOOST := ["receding", "deeprecede", "thinning", "monk", "bald", "shinybald", "badcombover", "baldfringe"]
const YOUNG_HAIR_DAMP := ["deeprecede", "monk", "badcombover", "baldfringe", "thinning"]

## Every editable part, in the order the character creator shows them.
const PART_TABLES := {
	"hair": "hairstyles", "beard": "facial_hair", "brow": "brows", "eye": "eyes",
	"nose": "noses", "mouth": "mouths", "jaw": "jaws", "skull": "skulls", "definition": "definitions",
}


static func random_genome(rng: RandomNumberGenerator, age: int = 20, wild: int = 1) -> Dictionary:
	var data := FaceData.get_data()
	var older := age >= 26
	var p_skin: float = [0.0, 0.02, 0.12][wild]
	var p_hair: float = [0.0, 0.12, 0.3][wild]
	var nsk := int(data["skin_natural_count"])
	var nhc := int(data["hair_natural_count"])
	var nir := int(data["iris_natural_count"])
	var gn := {"v": 1, "seed": rng.randi_range(1, 2147483646)}

	if rng.randf() < p_skin:
		gn["skin"] = nsk + rng.randi_range(0, data["skins"].size() - nsk - 1)
	else:
		gn["skin"] = _weighted_index(rng, data["skin_natural_weights"])
	if rng.randf() < p_hair:
		gn["hair_color"] = nhc + rng.randi_range(0, data["hairs"].size() - nhc - 1)
	else:
		gn["hair_color"] = _weighted_index(rng, data["hair_natural_weights"])
	if rng.randf() < p_skin * 0.5:
		gn["iris"] = nir + rng.randi_range(0, data["irises"].size() - nir - 1)
	else:
		gn["iris"] = rng.randi_range(0, nir - 1)

	gn["head_r"] = [16, 17, 17, 18][rng.randi_range(0, 3)]

	var jaw_w: Array = []
	for n in data["jaws"]:
		jaw_w.append(float(data["jaws"][n]["weight"]) * (1.6 if older and n in VETERAN_JAWS else 1.0))
	gn["jaw"] = _weighted_key(rng, data["jaws"].keys(), jaw_w)
	gn["definition"] = _weighted_key(rng, data["definitions"].keys(), data["definitions"].values())
	gn["skull"] = _weighted_key(rng, data["skulls"].keys(), _field(data["skulls"], "weight"))

	var punk: float = [0.3, 1.0, 2.0][wild]
	var hair_w: Array = []
	for n in data["hairstyles"]:
		var w := float(data["hairstyles"][n]["weight"])
		var tags: Array = data["hairstyles"][n]["tags"]
		if "anime" in tags or "wild" in tags:
			w *= punk
		if older and n in OLD_HAIR_BOOST:
			w *= 3.0
		if not older and n in YOUNG_HAIR_DAMP:
			w *= 0.2
		hair_w.append(w)
	gn["hair"] = _weighted_key(rng, data["hairstyles"].keys(), hair_w)

	var beard_w: Array = []
	for n in data["facial_hair"]:
		var w := float(data["facial_hair"][n]["weight"])
		var tags: Array = data["facial_hair"][n]["tags"]
		if n == "clean":
			w *= 0.6 if older else 1.0
		else:
			if older:
				w *= 2.0 if "vet" in tags else 1.4
			elif "vet" in tags:
				w *= 0.4
			if "young" in tags and older:
				w *= 0.3
		beard_w.append(w)
	gn["beard"] = _weighted_key(rng, data["facial_hair"].keys(), beard_w)

	gn["brow"] = _weighted_key(rng, data["brows"].keys(), _field(data["brows"], "weight"))
	gn["eye"] = _weighted_key(rng, data["eyes"].keys(), _field(data["eyes"], "weight"))
	gn["nose"] = _weighted_key(rng, data["noses"].keys(), _field(data["noses"], "weight"))
	gn["mouth"] = _weighted_key(rng, data["mouths"].keys(), _field(data["mouths"], "weight"))

	var p: float = [0.0, 0.05, 0.14][wild]
	var roll := rng.randf()
	gn["paint"] = "clown" if roll < p * 0.15625 else ("half" if roll < p * 0.5 else ("eyeblack" if roll < p + 0.06 else "none"))
	roll = rng.randf()
	gn["mark"] = "scar" if roll < 0.07 else ("bandaid" if roll < 0.13 else ("shiner" if roll < 0.19 else ("earring" if roll < 0.27 else "none")))
	gn["jersey"] = rng.randi_range(0, data["teams"].size() - 1)
	gn["neck"] = [8, 9, 9, 10][rng.randi_range(0, 3)]
	gn["collar"] = data["collars"][rng.randi_range(0, data["collars"].size() - 1)]
	gn["stripe"] = rng.randf() < 0.6
	gn["guard"] = rng.randi_range(0, data["guard_colors"].size() - 1)
	return gn


## Deterministic face for a name + birth year, so older saves without faces get a stable one.
static func genome_for_key(key: String, age: int = 20, wild: int = 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	return random_genome(rng, age, wild)


## Re-roll just one part of an existing face (used by the creator's dice buttons).
static func reroll_part(gn: Dictionary, part: String, rng: RandomNumberGenerator, age: int = 20) -> Dictionary:
	var fresh := random_genome(rng, age, 1)
	var out := gn.duplicate()
	out[part] = fresh[part]
	return out


static func _field(table: Dictionary, field: String) -> Array:
	var out: Array = []
	for k in table:
		out.append(float(table[k][field]))
	return out


static func _weighted_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := rng.randf() * total
	var acc := 0.0
	for i in range(weights.size()):
		acc += float(weights[i])
		if r < acc:
			return i
	return weights.size() - 1


static func _weighted_key(rng: RandomNumberGenerator, keys: Array, weights: Array) -> String:
	return String(keys[_weighted_index(rng, weights)])
