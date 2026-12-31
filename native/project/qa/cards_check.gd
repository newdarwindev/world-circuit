extends SceneTree
## Headless checks for the printed itinerary variants and deck placement.

const Cards = preload("res://floor/cards.gd")

class CardKitStub extends Node3D:
	var reduced := false

	func box(parent: Node, position: Vector3, dimensions: Vector3, color: Color, _metal := 0.0, _glow := 0.0, _bevel := 0.035) -> MeshInstance3D:
		var mesh := BoxMesh.new()
		mesh.size = dimensions.abs().max(Vector3.ONE * 0.0008)
		return _install(parent, mesh, position, color)

	func orb(parent: Node, position: Vector3, dimensions: Vector3, color: Color, _metal := 0.0, _glow := 0.0) -> MeshInstance3D:
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		var piece := _install(parent, mesh, position, color)
		piece.scale = dimensions
		return piece

	func _install(parent: Node, mesh: Mesh, position: Vector3, color: Color) -> MeshInstance3D:
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.position = position
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		piece.material_override = material
		parent.add_child(piece)
		return piece

var errors: Array[String] = []

func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	# A small fixture host avoids creating the full stage Kit's unparented
	# camera/light nodes, which otherwise survive this isolated check.
	var kit := CardKitStub.new()
	root.add_child(kit)
	var cards: Node3D = Cards.new()
	kit.add_child(cards)
	cards.setup(kit, true)
	var deck := Node3D.new()
	deck.name = "Deck transform fixture"
	root.add_child(deck)
	deck.global_transform = Transform3D(Basis.from_euler(Vector3(-0.5,0.2,0.0)), Vector3(-1.2,1.0,1.3))
	await process_frame
	if cards.texture("A") == null or cards.texture("B") == null: errors.append("missing print texture")
	if cards.texture("A") == cards.texture("B"): errors.append("ticket variants share a texture")
	var a: Dictionary = cards.evidence("A")
	var b: Dictionary = cards.evidence("B")
	if a.get("times",[]) != ["18:10","18:40"] or a.get("labels",["missing"]) != [] or bool(a.get("departure_supported",true)):
		errors.append("Card A changed or labeled the source's unlabeled times")
	if b.get("times",[]) != ["18:10","18:40"] or b.get("labels",[]) != ["BOARDING","DEPARTURE"] or b.get("departure","") != "18:40":
		errors.append("Card B does not preserve the labeled source rows")
	var source := FileAccess.get_file_as_string("res://../partners/meetings/stage-source.json")
	if not source.contains("18:10 as boarding and 18:40 as departure") or not source.contains("Card A has two times and no row labels"):
		errors.append("meeting stage source no longer matches the ticket beats")
	cards.present("A",deck,false)
	if not cards.visible or not cards.cards.A.visible or cards.cards.B.visible: errors.append("single A display state is wrong")
	if cards.global_transform != deck.global_transform: errors.append("ticket does not follow deck transform")
	cards.present("B",deck,false)
	if not cards.cards.B.visible or cards.cards.A.visible: errors.append("single B display state is wrong")
	cards.present("A",deck,true)
	if not cards.cards.A.visible or not cards.cards.B.visible: errors.append("side-by-side state is wrong")
	cards.present("",deck,true)
	if cards.visible or cards.cards.A.visible or cards.cards.B.visible: errors.append("empty card selection did not hide geometry")
	root.remove_child(deck)
	deck.free()
	root.remove_child(kit)
	kit.free()
	await process_frame
	print("CARDS CHECK ", errors)
	quit(0 if errors.is_empty() else 1)
