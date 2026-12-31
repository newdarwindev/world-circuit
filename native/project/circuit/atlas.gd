extends RefCounted
## One index aligns with RC6's catalog and the Windowball passport.
const CATALOG = preload("res://app/catalog.gd")
const COURTS := ["Canopy","Desk","Mirror","Lantern","Cinder","Aperture","Fold","Echo"]
const REGIONS := ["Harbor","Harbor","Ridge","Harbor","Mesa","All worlds","Ridge","Mesa"]
const SEATS := ["Solo","1–2 players","Solo","1–2 players","Solo","1–2 players","2 players  ·  Co-op","1–2 players"]
const BLURBS := [
	"Vote for a portal, then steer a frog, light up the harbor or align a pair of comets.",
	"Pass parcels and build devices across four very different shifts. Beat the closing bell.",
	"Choose a new rule and adapt as the next round changes under your feet.",
	"Race for the flag or use your camera to keep a moving runner in the frame.",
	"Vote for a world, dodge its monsters and keep climbing ahead of the lava.",
	"Send a ball through linked courts. A good return can change the next world.",
	"Line up an impossible bridge with the camera. Hold it steady while your partner crosses.",
	"Choreograph a scene in time with the cues, or learn a creature’s moves in Monster Mimic."
]
const ACTIONS := [
	"Aim with the arrows. Press Space to hop in Frogfall.",
	"Choose a shift with 1–4. Press Enter to clock in.",
	"Vote with A or B. Move with the arrows and act with Space.",
	"Run with WASD and dash with Space. Aim with J and L.",
	"Move with A and D. Space jumps and X dashes.",
	"Serve with Space. Move your paddle with W and S.",
	"Tilt with A and D. Walk with the left and right arrows.",
	"Perform with 1–5. Press 6 to cut the scene."
]
const HUES := ["59e1cd","ffc575","bbabff","8bcdff","ff956a","87e7cb","bcb4ff","f29dbb"]
const LABELS := ["Portal","Zoo Shift","Mutation","Camera","Lava","Windowball","Perspective","Director"]

static func id(index: int) -> String:
	return CATALOG.MODES[posmod(index,CATALOG.MODES.size())]

static func title(index: int) -> String:
	return CATALOG.TITLES[posmod(index,CATALOG.MODES.size())]

static func color(index: int) -> Color:
	return Color(HUES[posmod(index,HUES.size())])
