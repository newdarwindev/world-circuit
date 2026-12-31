extends SceneTree
## Headless check of Tiger's skinned geometry and physical wrist contacts.
## Sample the same glass and camera rays as prop_visibility.gd. GPU shots
## still check materials, the housing, and the rest of the scene.

const Kit = preload("res://arena/kit.gd")
const Ensemble = preload("res://floor/ensemble.gd")
const DeckProp = preload("res://floor/deck_prop.gd")
const ACTIONS := ["", "read", "show-screen", "bow", "nod", "wave", "raise"]
const GRID := Vector2i(35, 25)
const GRIP_LIMIT := .002

var ensemble := Ensemble.new()
var prop := DeckProp.new()
var errors: Array[String] = []
var cases: Array[Dictionary] = []
var max_error := 0.0
var samples := 0


func _initialize() -> void:
	measure.call_deferred()


func measure() -> void:
	var args := OS.get_cmdline_user_args()
	if "--qa" not in args:
		quit(2)
		return
	var low := "--low" in args
	var kit := Kit.new()
	root.add_child(kit)
	kit.start(low)
	kit.add_child(ensemble)
	ensemble.setup(kit, low)
	kit.add_child(prop)
	prop.setup(kit, low)
	await process_frame
	for side in 2:
		var cast := ["tiger", "bear"] if side == 0 else ["fox", "tiger"]
		for kind in ["tablet", "handheld"]:
			prop.present(kind, null, "", 0.0, false)
			for action in ACTIONS:
				for frame in 192:
					var p := float(frame % 48) / 47.0
					ensemble.perform(cast, side, side, action, p, frame / 24.0, prop, true)
					var expected := 1 if action in ["wave", "raise"] else 2
					_check_grip(side, expected, frame)
					if frame in [0, 24, 54, 72, 90, 120, 144, 186]:
						_check_screen(side, frame)
			for owner in 2:
				for start in [0.0, 2.0, 3.0]:
					for frame in 61:
						var p := frame / 60.0
						ensemble.perform(cast, owner, owner, "hand-over", p, start + frame / 24.0, prop, true)
						var phase := p if owner == side else 1.0 - p
						# The outside paw releases first, then the supporting paw.
						var expected := 2 if phase <= .04 else (1 if phase <= .55 else 0)
						_check_grip(side, expected, frame)
						if start == 0.0 and frame % 6 == 0 and phase <= .55:
							_check_screen(side, frame)
		await process_frame
	var report := {
		"schema": "wc-tiger-device-geometry/2", "low": low, "wrist_samples": samples,
		"max_error_mm": max_error * 1000.0, "cases": cases, "errors": errors
	}
	var out := ProjectSettings.globalize_path("res://out/rehearsal/tiger-grip")
	DirAccess.make_dir_recursive_absolute(out)
	var path := out.path_join("tiger-geometry-low.json" if low else "tiger-geometry.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	else:
		errors.append("Could not write geometry report")
	print("TIGER GRIP low=", low, " wrist samples=", samples, " max mm=", max_error * 1000.0,
		" screen poses=", cases.size(), " errors=", errors.size(), " ", errors.slice(0, 5))
	kit.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)


func _check_grip(side: int, expected: int, frame: int) -> void:
	var grip := ensemble.grip_metrics()
	var count := 0
	for hand in grip.hands:
		if hand.seat != side:
			continue
		count += 1
		samples += 1
		max_error = maxf(max_error, hand.error)
		if not is_finite(hand.error) or hand.error >= GRIP_LIMIT:
			errors.append("%s seat %d %s frame %d wrist %s drift %.3f mm" %
				[prop.device_kind, side, grip.action, frame, hand.side, hand.error * 1000.0])
	if count < expected:
		errors.append("Missing grip for %s seat %d %s frame %d" % [prop.device_kind, side, grip.action, frame])


func _check_screen(side: int, frame: int) -> void:
	var actor: Node3D = ensemble.actors[side]
	var result := _scan_actor(actor, prop, side)
	var grip := ensemble.grip_metrics()
	var row := {"device": prop.device_kind, "seat": side, "action": grip.action,
		"progress": grip.progress, "frame": frame, "geometry": result}
	cases.append(row)
	if result.triangles == 0 or result.front.core > 0 or result.angled.core > 0:
		errors.append(JSON.stringify(row))


func _scan_actor(actor: Node3D, deck: Node3D, side: int) -> Dictionary:
	var rig: Skeleton3D = actor.rig
	rig.force_update_all_bone_transforms()
	var center: Vector3 = deck.to_local(deck.screen_point(Vector2(.5, .5)))
	var size := Vector2(deck.screen_width, deck.screen_height)
	var front := center + Vector3(0, .18, 1.44)
	var angled := front + Vector3(.52 if side == 0 else -.52, 0, 0)
	var straight_hits := {}
	var angled_hits := {}
	var surfaces := {}
	var triangles := 0
	var to_prop := deck.global_transform.affine_inverse()
	for item in actor.unit.puppet.find_children("*", "MeshInstance3D", true, false):
		var node := item as MeshInstance3D
		if not node.is_visible_in_tree() or not node.mesh:
			continue
		var transforms: Array[Transform3D] = []
		var skin := node.skin
		if skin:
			for bind in skin.get_bind_count():
				var bone := skin.get_bind_bone(bind)
				if not skin.get_bind_name(bind).is_empty():
					bone = rig.find_bone(skin.get_bind_name(bind))
				if bone < 0 or bone >= rig.get_bone_count():
					errors.append("Invalid bind on " + str(node.name))
					return {"triangles": 0}
				transforms.append(to_prop * rig.global_transform * rig.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
		for surface in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(surface)
			var points := _skin(arrays, transforms, to_prop * node.global_transform)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var covered := {}
			for tri in range(0, index.size() if index.size() else points.size(), 3):
				var a := points[index[tri] if index.size() else tri]
				var b := points[index[tri + 1] if index.size() else tri + 1]
				var c := points[index[tri + 2] if index.size() else tri + 2]
				triangles += 1
				if maxf(a.z, maxf(b.z, c.z)) < center.z:
					continue
				_rays(a, b, c, center, size, front, straight_hits, covered)
				_rays(a, b, c, center, size, angled, angled_hits, covered)
			if not covered.is_empty():
				surfaces[node.mesh.surface_get_name(surface)] = _counts(covered)
	return {"triangles": triangles, "front": _counts(straight_hits),
		"angled": _counts(angled_hits), "surfaces": surfaces}


func _skin(arrays: Array, transforms: Array[Transform3D], rigid: Transform3D) -> PackedVector3Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if points.is_empty() or transforms.is_empty() or arrays[Mesh.ARRAY_BONES] == null:
		return rigid * points
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := int(bones.size() / points.size())
	for v in points.size():
		var p := Vector3.ZERO
		var total := 0.0
		for k in stride:
			var slot := v * stride + k
			if weights[slot] <= 0.0:
				continue
			p += (transforms[bones[slot]] * points[v]) * weights[slot]
			total += weights[slot]
		points[v] = p / total if total > .0001 else rigid * points[v]
	return points


func _counts(covered: Dictionary) -> Dictionary:
	var core := 0
	for pixel in covered:
		var uv := (Vector2(pixel) + Vector2(.5, .5)) / Vector2(GRID)
		if uv.x > .15 and uv.x < .85 and uv.y > .1 and uv.y < .84:
			core += 1
	return {"blocked": covered.size(), "core": core}


func _project(p: Vector3, eye: Vector3, center: Vector3, size: Vector2) -> Vector2:
	var q := eye.lerp(p, (eye.z - center.z) / (eye.z - p.z)) - center
	return (Vector2(q.x, -q.y) / size + Vector2(.5, .5)) * Vector2(GRID) - Vector2(.5, .5)


func _rays(a: Vector3, b: Vector3, c: Vector3, center: Vector3, size: Vector2, eye: Vector3, hits: Dictionary, covered: Dictionary) -> void:
	# Bound the candidate rays by the projected triangle, then test actual
	# eye-to-glass segments. This also catches surfaces entirely in front.
	var pa := _project(a, eye, center, size)
	var pb := _project(b, eye, center, size)
	var pc := _project(c, eye, center, size)
	var low := Vector2i(pa.min(pb).min(pc).ceil()).max(Vector2i.ZERO)
	var high := Vector2i(pa.max(pb).max(pc).floor()).min(GRID - Vector2i.ONE)
	for i in range(low.x, high.x + 1):
		for j in range(low.y, high.y + 1):
			var uv := Vector2(i + .5, j + .5) / Vector2(GRID)
			var target := center + Vector3((uv.x - .5) * size.x, (.5 - uv.y) * size.y, 0.0)
			if Geometry3D.segment_intersects_triangle(eye, target, a, b, c) != null:
				hits[Vector2i(i, j)] = true
				covered[Vector2i(i, j)] = true
