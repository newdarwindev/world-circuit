extends Node3D
## Two tactile, printed paper tickets for the fictional offline call rehearsal.

const CardFace = preload("res://floor/cards_face.gd")
const CARD_SIZE := Vector2(0.82, 0.51)
const CARD_GAP := 0.035
const EVIDENCE := {
	"A": {"times":["18:10", "18:40"], "labels":[], "departure_supported":false},
	"B": {"times":["18:10", "18:40"], "labels":["BOARDING", "DEPARTURE"], "departure":"18:40"}
}

var kit: Node
var low_detail := false
var cards: Dictionary = {}
var viewports: Dictionary = {}
var faces: Dictionary = {}
var active_card := ""
var side_by_side := false

func setup(host: Node, low: bool) -> void:
	kit = host
	low_detail = low or bool(kit.reduced)
	for which in ["A", "B"]:
		_build_ticket(which)
	hide()

func present(which: String, prop: Node3D, both: bool = false) -> void:
	var selected := which.strip_edges().to_upper()
	active_card = selected if selected in ["A", "B"] else ""
	side_by_side = both and not active_card.is_empty()
	if active_card.is_empty() or not is_instance_valid(prop):
		visible = false
		for card in cards.values():
			(card as Node3D).visible = false
		return
	global_transform = prop.global_transform
	visible = true
	for id in ["A", "B"]:
		var should_show: bool = side_by_side or id == active_card
		var card: Node3D = cards[id]
		card.visible = should_show
		card.position = Vector3((-0.5 if id == "A" else 0.5) * (CARD_SIZE.x + CARD_GAP), 0.0, 0.012) if side_by_side else Vector3(0.0, 0.0, 0.012)
		card.rotation = Vector3.ZERO

func texture(which: String) -> Texture2D:
	var id := which.strip_edges().to_upper()
	if not viewports.has(id):
		return null
	return (viewports[id] as SubViewport).get_texture()

func evidence(which: String) -> Dictionary:
	var id := which.strip_edges().to_upper()
	return (EVIDENCE[id] as Dictionary).duplicate(true) if EVIDENCE.has(id) else {}

func _build_ticket(which: String) -> void:
	var card := Node3D.new()
	card.name = "Printed Ferry 7 ticket " + which
	card.visible = false
	add_child(card)
	cards[which] = card
	# A dark, foil edged core gives the printed stock a visible cut edge.
	var backing: MeshInstance3D = kit.box(card, Vector3.ZERO, Vector3(CARD_SIZE.x, CARD_SIZE.y, 0.022), Color("19313b"), 0.52, 0.0, 0.018)
	backing.name = "Foil ticket edge"
	var stock: MeshInstance3D = kit.box(card, Vector3(0, 0, 0.012), Vector3(CARD_SIZE.x - 0.012, CARD_SIZE.y - 0.012, 0.012), Color("e9ddc1"), 0.0, 0.0, 0.014)
	stock.name = "Warm cotton ticket stock"
	var viewport := SubViewport.new()
	viewport.name = "Ticket A print" if which == "A" else "Ticket B print"
	viewport.size = Vector2i(1600, 1000) if not low_detail else Vector2i(1200, 750)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	# The two ticket faces are immutable once printed. Keep their textures
	# for the lifetime of the scene without repainting them every frame.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	viewports[which] = viewport
	var face: Control = CardFace.new()
	face.set_card(which)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(face)
	faces[which] = face
	var print_mesh := QuadMesh.new()
	print_mesh.size = CARD_SIZE - Vector2(0.024, 0.024)
	var print := MeshInstance3D.new()
	print.name = "Archival ink print " + which
	print.mesh = print_mesh
	print.position = Vector3(0, 0, 0.019)
	print.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.resource_name = "Ticket " + which + " pigment"
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.albedo_texture = viewport.get_texture()
	print.material_override = ink
	card.add_child(print)
	# A fine raised crease and ticket perforations make the stub feel printed.
	var crease: MeshInstance3D = kit.box(card, Vector3(CARD_SIZE.x * 0.30, 0, 0.020), Vector3(0.0015, CARD_SIZE.y * 0.78, 0.001), Color("b48b52"), 0.12, 0.0, 0.0004)
	crease.name = "Perforated ticket stub crease"
	for i in 9:
		var y := -CARD_SIZE.y * 0.36 + float(i) * CARD_SIZE.y * 0.09
		var perforation: MeshInstance3D = kit.orb(card, Vector3(CARD_SIZE.x * 0.30, y, 0.021), Vector3(0.004, 0.004, 0.001), Color("c9b994"))
		perforation.name = "Printed stub perforation"
	# The score line crosses only the stock, leaving the pigment intact.
	var score: MeshInstance3D = kit.box(card, Vector3(-CARD_SIZE.x * 0.28, 0, 0.020), Vector3(0.001, CARD_SIZE.y * 0.86, 0.001), Color("d5c9ae"), 0.0, 0.0, 0.0004)
	score.name = "Soft paper fold"
