extends RefCounted

const ARTISTS := ["owl","cat","beetle","eagle","ganesha","lion","bear","frog","panda","otter","tiger","bat","wolf","fox","leopard"]
const MODES := ["portal-arcade","zoo-shift","game-mutation","camera-tag","world-anarchy","windowball","perspective-break","director-cut"]
const TITLES := ["Portal Arcade","Zoo Shift","Game Mutation","Camera Tag","Floor Is Lava","Windowball","Perspective Break","Director’s Cut"]
# Setting, device, finish, recommended door. The reference identities stay independent of room rewards.
const SETS := {
	"owl": ["The key study","notebook","7555cd",3],
	"cat": ["The review desk","notebook","158371",0],
	"beetle": ["The garden arcade","handheld","6f61ac",7],
	"eagle": ["The mountain post","notebook","4081b4",1],
	"ganesha": ["The scribe’s alcove","tablet","995f4c",2],
	"lion": ["The skyline suite","notebook","c48543",5],
	"bear": ["The fireside call","handheld","438e72",1],
	"frog": ["The garden mailroom","phone","4da676",0],
	"panda": ["The language garden","phone","ab8750",6],
	"otter": ["The river studio","phone","c67652",2],
	"tiger": ["The workshop","notebook","c66b37",4],
	"bat": ["The midnight observatory","wall","805ab3",7],
	"wolf": ["The dusk workshop","handheld","5064ae",5],
	"fox": ["The lantern gallery","phone","bf604a",4],
	"leopard": ["The city workshop","notebook","238257",6],
}

static func font_file(bold := false) -> Font:
	var f := FontFile.new()
	var name := "res://fonts/bold.ttf" if bold else "res://fonts/regular.ttf"
	if f.load_dynamic_font(name) != OK: return ThemeDB.fallback_font
	f.generate_mipmaps = true
	return f

static func room(animal: String) -> String:
	return SETS[animal][0]

static func label_for(mode: String) -> String:
	var index := MODES.find(mode)
	return TITLES[index] if index != -1 else "World Circuit"
