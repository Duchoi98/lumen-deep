extends RefCounted

# Cost, prerequisite knowledge, observed material, and effect.
# The first invention is the only building available before a nest is built.
const THEORIES = {
	"Fiber binding":[1, "", "Fiber", "Twist strands into strong cords."],
	"Leverage":[2, "Simple nest", "Stone", "Concentrate force at a point."],
}
const INVENTIONS = {
	"Simple nest":[0, "", "Fiber", "Starting shelter: 3 beds, 4 food units (1,200 kcal), and 40 kg materials."],
	"Ladder":[2, "Fiber binding", "Fiber", "Climb with woven rungs."],
	"Stone pick":[2, "Leverage", "Stone", "Level 1 digging. Uses 1 kg stone and 1 kg fiber."],
	"Floor":[2, "Leverage", "Stone", "Bridge gaps with stone slabs."],
}
const BASIC = ["Fiber","Fruit","Dirt"]
const DISCOVERY_BONUS = 2

static func entry(key):
	return THEORIES.get(key,INVENTIONS.get(key))

static func missing(s,key):
	var info = entry(key)
	if info == null:
		return "Unknown research"
	if s.known.has(key):
		return "Learned"
	var needs = []
	if info[1] != "" and not s.known.has(info[1]):
		needs.append(info[1])
	if not s.materials.has(info[2]):
		needs.append("Find "+info[2].to_lower())
	if key not in ["Fiber binding","Simple nest"] and not s.built_nest:
		needs.append("Build a nest")
	if key == "Stone pick" and (s.stock_of("Stone") < 1 or s.stock_of("Fiber") < 1):
		needs.append("1 kg stone + 1 kg fiber")
	if needs.is_empty() and s.rp < info[0]:
		return "Earn %d more RP"%(info[0]-s.rp)
	return " · ".join(needs)

static func learn(s,key):
	var err = missing(s,key)
	if err != "":
		return err
	s.rp -= entry(key)[0]
	if key == "Stone pick":
		s.consume_available("Stone",1)
		s.consume_available("Fiber",1)
	s.known[key] = true
	return ""
