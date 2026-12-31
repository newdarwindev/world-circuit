extends Node3D
## Perspective diorama for the observed Floor Is Lava course.
## Geometry is presentation only; every moving position comes from view.items.

const BOARD_SIZE := Vector2(1002.0, 514.0)
const PX := 0.0105
const ROOM_NAMES := ["Archive Perch", "Lantern Ruins", "Glacier Workshop", "Floating Garden"]
const HEROES := ["owl", "fox", "bear", "frog"]
const TOPS := [Color("#f5bd68"), Color("#ffbd60"), Color("#a9e8ff"), Color("#c8ef83")]
const STONES := [Color("#322346"), Color("#4a223d"), Color("#233556"), Color("#173b3c")]
const EDGES := [Color("#a84f69"), Color("#cb6948"), Color("#507ac2"), Color("#3f8e6a")]
const GLOWS := [Color("#ffb45c"), Color("#ff9844"), Color("#9be8ff"), Color("#b7f36b")]

var kit
var reduced := false
var room_index := -1
var skyline_roots: Array[Node3D] = []
var room_roots: Array[Node3D] = []
var sky_cards: Array[Dictionary] = []
var platforms: Array[Dictionary] = []
var windows: Array[Dictionary] = []
var gems: Array[Dictionary] = []
var hazards: Array[Dictionary] = []
var flags: Array[Dictionary] = []
var beams: Array[MeshInstance3D] = []
var sparks: Array[MeshInstance3D] = []
var lava_plane: MeshInstance3D
var lava_bank: MeshInstance3D
var lava_lip: MeshInstance3D
var lava_material: ShaderMaterial
var gate: Node3D
var runner_shadow: MeshInstance3D
var last_runner_x := -1.0
var runner_direction := 1.0
var clock := 0.0
var title := "Archive Perch"

func setup(host: Node, low: bool) -> void:
	kit = host
	reduced = low
	if get_parent() == null:
		host.add_child(self)
	var lens: Camera3D = kit.lens
	lens.position = Vector3(0.0, 0.88, 16.0)
	lens.look_at(Vector3(0.0, 0.02, -0.15), Vector3.UP)
	lens.fov = 25.0
	lens.near = 0.08
	lens.far = 90.0
	_build_skyline()
	_build_variants()
	_build_course_pool()
	_build_lava()
	_build_gate()
	_build_sparks()

func _p(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3((x - BOARD_SIZE.x * 0.5) * PX, (BOARD_SIZE.y * 0.5 - y) * PX, z)

func at(uv: Vector2) -> Vector3:
	return _p(uv.x * BOARD_SIZE.x, uv.y * BOARD_SIZE.y, 0.0)

func pick(uv: Vector2, force: bool) -> Vector2:
	var lens: Camera3D = kit.lens
	var vp := lens.get_viewport()
	if vp == null or vp.size.x <= 0 or vp.size.y <= 0:
		return Vector2(-1, -1)
	var pixel := uv * Vector2(vp.size)
	var origin := lens.project_ray_origin(pixel)
	var direction := lens.project_ray_normal(pixel)
	var hit: Variant = Plane(Vector3.FORWARD, 0.0).intersects_ray(origin, direction)
	if hit == null:
		return Vector2(-1, -1)
	var point: Vector3 = hit
	var result := Vector2(point.x / PX + BOARD_SIZE.x * 0.5, BOARD_SIZE.y * 0.5 - point.y / PX) / BOARD_SIZE
	if force:
		return result.clamp(Vector2.ZERO, Vector2.ONE)
	return result if result.x >= 0.0 and result.x <= 1.0 and result.y >= 0.0 and result.y <= 1.0 else Vector2(-1, -1)

func captions() -> Array:
	return [title, "Climb four rooftops and reach the gate before the lava rises.", "←/→ or A/D move · Space/↑ jump · X dash · E bridge"]

func play(view: Dictionary, shot: Dictionary, t: float, dt: float) -> void:
	if view.is_empty() or not view.has("items") or not view.has("size"):
		_hide_gameplay()
		return
	clock = t
	var idx := _variant_index(String(view.get("variant", "")))
	if idx < 0:
		_hide_gameplay()
		return
	room_index = idx
	title = ROOM_NAMES[idx]
	if lava_plane: lava_plane.visible = true
	if lava_bank: lava_bank.visible = true
	if lava_lip: lava_lip.visible = true
	kit.sky(_sky_top(idx), _sky_horizon(idx), STONES[idx].darkened(0.2))
	for i in skyline_roots.size(): skyline_roots[i].visible = i == idx
	for i in room_roots.size(): room_roots[i].visible = i == idx
	for i in sky_cards.size():
		var card := sky_cards[i]
		if int(card.idx) != idx: continue
		var lantern: MeshInstance3D = card.lantern
		if not reduced:
			lantern.position.x = float(card.x) + sin(t * 0.045 + float(card.phase)) * 0.045
			lantern.position.y = float(card.y) + sin(t * 1.3 + float(card.phase)) * 0.035
	if lava_material:
		lava_material.set_shader_parameter("lava_time", 0.0 if reduced else t)
	var platform_used := 0
	var gem_used := 0
	var hazard_used := 0
	var flag_used := 0
	var beam_used := 0
	var runner: Array = []
	var shadow: Array = []
	var lava_item: Array = []
	var gate_item: Array = []
	for item in view.items:
		if not item is Array or item.size() < 8: continue
		var kind := String(item[0])
		match kind:
			"platform":
				if platform_used < platforms.size():
					_update_platform(platforms[platform_used], item, idx)
					platform_used += 1
			"gem":
				if gem_used < gems.size():
					_update_gem(gems[gem_used], item, t, idx)
					gem_used += 1
			"enemy":
				if hazard_used < hazards.size():
					_update_hazard(hazards[hazard_used], item, t, idx)
					hazard_used += 1
			"flag":
				if flag_used < flags.size():
					_update_flag(flags[flag_used], item, idx)
					flag_used += 1
			"bridge", "trail":
				if beam_used < beams.size():
					_update_beam(beams[beam_used], item, idx, kind == "trail")
					beam_used += 1
			"runner": runner = item
			"shadow": shadow = item
			"lava": lava_item = item
			"gate": gate_item = item
	if not shadow.is_empty():
		runner_shadow.visible = true
		runner_shadow.position = _p(float(shadow[1]), float(shadow[2]), 0.34)
	else:
		runner_shadow.visible = false
	for i in platform_used: _set_group_visible(platforms[i], true)
	for i in range(platform_used, platforms.size()): _set_group_visible(platforms[i], false)
	for i in gem_used: gems[i].root.visible = true
	for i in range(gem_used, gems.size()): gems[i].root.visible = false
	for i in hazard_used: hazards[i].root.visible = true
	for i in range(hazard_used, hazards.size()): hazards[i].root.visible = false
	for i in flag_used: flags[i].root.visible = true
	for i in range(flag_used, flags.size()): flags[i].root.visible = false
	for i in beam_used: beams[i].visible = true
	for i in range(beam_used, beams.size()): beams[i].visible = false
	if not lava_item.is_empty():
		var lava_top := float(lava_item[2]) - float(lava_item[4]) * 0.5
		lava_plane.position.y = _p(0, lava_top).y
		lava_bank.position.y = _p(0, lava_top).y - 0.16
		lava_lip.position.y = _p(0, lava_top).y + 0.04
	gate.visible = not gate_item.is_empty()
	if not gate_item.is_empty():
		gate.position = _p(float(gate_item[1]), float(gate_item[2]), 0.28)
		gate.scale = Vector3(float(gate_item[3]) * PX / 0.85, float(gate_item[4]) * PX / 1.05, 1.0)
	if not runner.is_empty():
		_update_runner(runner, shadow, view, shot, t, dt, idx)
	else:
		kit.actor("lava-runner", HEROES[idx], Vector3(0, -20, 0), Vector3.RIGHT, 1.08, "idle", t, 0.0)
	for i in sparks.size():
		var spark := sparks[i]
		var active := i < sparks.size() and not reduced
		spark.visible = active
		if active:
			var phase := t * (0.55 + float(i % 4) * 0.13) + i * 1.73
			spark.position = Vector3(-5.0 + fposmod(i * 1.17 + t * 0.07, 10.0), lava_plane.position.y + 0.15 + fposmod(phase, 1.8), 2.0 + sin(phase) * 0.4)

func _variant_index(variant: String) -> int:
	if variant.contains("archive-perch"): return 0
	if variant.contains("lantern-ruins"): return 1
	if variant.contains("glacier-workshop"): return 2
	if variant.contains("floating-garden"): return 3
	return -1

func _sky_top(idx: int) -> Color:
	return [Color("#16132f"), Color("#29172f"), Color("#10233f"), Color("#102c38")][idx]
func _sky_horizon(idx: int) -> Color:
	return [Color("#753d5b"), Color("#a65345"), Color("#496e9e"), Color("#4b936b")][idx]

func _unit_box(parent: Node, pos: Vector3, color: Color, metal := 0.0, glow := 0.0, bevel := 0.03) -> MeshInstance3D:
	var n: MeshInstance3D = kit.box(parent, pos, Vector3.ONE, color, metal, glow, bevel)
	return n

func _build_skyline() -> void:
	var palette := [Color("#201b3a"), Color("#30203b"), Color("#1b3150"), Color("#183d42")]
	for idx in 4:
		var root := Node3D.new()
		root.name = "Distant Skyline %s" % ROOM_NAMES[idx]
		add_child(root)
		skyline_roots.append(root)
		var wall: Color = palette[idx]
		for b in (4 if reduced else 6):
			var x := -4.7 + b * 1.86
			var h := 1.35 + fposmod(float(b * 13 + idx * 9), 9.0) * 0.22
			var width := 0.86 + fposmod(float(b * 5 + 2), 4.0) * 0.10
			var z := -4.4 - fposmod(float(b), 3.0) * 0.48
			var building := _unit_box(root, Vector3(x, -2.8 + h * 0.5, z), wall.lightened(fposmod(float(b), 3.0) * 0.07), 0.1, 0.0, 0.02)
			building.scale = Vector3(width, h, 0.7)
			var roof: MeshInstance3D = kit.box(root, Vector3(x, -2.8 + h + 0.03, z + 0.02), Vector3(width + 0.14, 0.09, 0.78), EDGES[idx], 0.18, 0.0, 0.025)
			if idx == 0:
				var peak: MeshInstance3D = kit.box(root, Vector3(x, -2.8 + h + 0.21, z), Vector3(width * 0.58, 0.35, 0.62), wall.lightened(0.13), 0.1, 0.0, 0.02)
				peak.rotation.z = 0.0
			if idx == 1:
				var eave: MeshInstance3D = kit.box(root, Vector3(x, -2.8 + h + 0.12, z + 0.07), Vector3(width + 0.32, 0.12, 0.9), Color("#d0784f"), 0.18, 0.04, 0.035)
				eave.rotation.z = 0.025 if b % 2 == 0 else -0.025
			if idx == 2:
				var crystal: MeshInstance3D = kit.orb(root, Vector3(x, -2.8 + h + 0.17, z), Vector3(0.24, 0.42, 0.23), Color("#8ed6ff"), 0.2, 0.22)
				crystal.rotation.z = float(b % 3 - 1) * 0.12
			if idx == 3:
				for l in 2:
					var leaf: MeshInstance3D = kit.orb(root, Vector3(x + (l - 0.5) * 0.34, -2.8 + h + 0.18, z + 0.05), Vector3(0.3, 0.45, 0.16), Color("#4a9c60"), 0.0, 0.03)
					leaf.rotation.z = float(l) * 0.65 - 0.32
			for row in (1 if reduced else 2):
				for col in 2:
					var wx := x + (float(col) - 0.5) * width * 0.55
					var wy := -2.8 + 0.42 + row * 0.42
					var window_color: Color = GLOWS[idx] if (b + row + col) % 4 != 0 else Color("#36405c")
					var win: MeshInstance3D = kit.box(root, Vector3(wx, wy, z + 0.37), Vector3(0.105, 0.16, 0.035), window_color, 0.08, 0.28 if window_color == GLOWS[idx] else 0.0, 0.01)
		var moon: MeshInstance3D = kit.orb(root, Vector3(4.8, 2.6, -4.7), Vector3(0.68, 0.68, 0.18), Color("#ffe2b2"), 0.06, 0.75)
		moon.name = "Moon"
		var halo: MeshInstance3D = kit.hoop(root, Vector3(4.8, 2.6, -4.58), 0.47, 0.018, Color("#ffc976"), 0.2, 0.18)
		var clouds := 2 if reduced else 5
		for c in clouds:
			var cx := -5.2 + c * 1.42
			var cy := 2.65 + sin(float(c) * 3.1) * 0.37
			var cloud_color: Color = [Color("#74627f"), Color("#b06f67"), Color("#9ebdd6"), Color("#77a786")][idx].darkened(0.1)
			for blob in 2:
				var cloud: MeshInstance3D = kit.orb(root, Vector3(cx + (blob - 0.5) * 0.24, cy + (0.06 if blob == 1 else 0.0), -3.9), Vector3(0.52, 0.22, 0.20), cloud_color, 0.0, 0.06)
			# Hanging lanterns / moon lamps sit in the foreground layer.
		for c in (1 if reduced else 3):
			var lx := -4.3 + c * 4.2
			var ly := 2.8 + sin(float(c) * 4.3) * 0.28
			var chain: MeshInstance3D = kit.bar(root, Vector3(lx, ly + 0.28, 1.9), Vector3(lx, ly - 0.22, 1.9), 0.018, Color("#493450"), 0.4)
			var cap: MeshInstance3D = kit.box(root, Vector3(lx, ly - 0.02, 1.9), Vector3(0.34, 0.075, 0.30), Color("#37243b"), 0.24, 0.05, 0.035)
			var lamp: MeshInstance3D = kit.orb(root, Vector3(lx, ly - 0.20, 1.9), Vector3(0.23, 0.32, 0.22), GLOWS[idx], 0.05, 0.75)
			var bottom: MeshInstance3D = kit.box(root, Vector3(lx, ly - 0.39, 1.9), Vector3(0.34, 0.065, 0.30), Color("#3c2939"), 0.32, 0.02, 0.025)
			var card := {"idx":idx, "x":lx, "y":ly - 0.20, "phase":float(c), "lantern":lamp}
			sky_cards.append(card)

func _build_variants() -> void:
	for idx in 4:
		var root := Node3D.new()
		root.name = ["Archive Library Roofs", "Lantern Ruins Roofs", "Glacier Workshop Roofs", "Floating Garden Roofs"][idx]
		add_child(root)
		room_roots.append(root)
		# A near architectural frame gives the moving course a physical rooftop scale.
		for side in [-1, 1]:
			var tower_h := 4.6 if idx != 2 else 4.0
			var tower: MeshInstance3D = kit.box(root, Vector3(float(side) * 5.25, -0.62, -1.75), Vector3(1.25, tower_h, 0.85), STONES[idx], 0.12, 0.0, 0.055)
			var crown: MeshInstance3D = kit.box(root, Vector3(float(side) * 5.25, 1.8, -1.67), Vector3(1.6, 0.22, 1.05), EDGES[idx], 0.22, 0.02, 0.045)
			for row in (1 if reduced else 2):
				for col in 1:
					var wx := float(side) * (4.95 + col * 0.38)
					var wy := -1.7 + row * 1.10
					var window_color: Color = GLOWS[idx] if (row + col + idx) % 3 else Color("#263149")
					var pane: MeshInstance3D = kit.box(root, Vector3(wx, wy, -1.30), Vector3(0.19, 0.42, 0.045), window_color, 0.12, 0.22, 0.018)
					if not reduced:
						var mullion: MeshInstance3D = kit.box(root, Vector3(wx, wy, -1.27), Vector3(0.025, 0.42, 0.03), Color("#6f5e6d"), 0.35, 0.0, 0.008)
			if idx == 0:
				# Oversized volumes read as library towers with books and arch lintels.
				for row in (1 if reduced else 2):
					var shelf_y := -1.95 + row * 0.86
					var rail: MeshInstance3D = kit.box(root, Vector3(float(side) * 5.25, shelf_y, -1.22), Vector3(1.04, 0.075, 0.34), Color("#a46d4c"), 0.25, 0.0, 0.018)
					for book in (2 if reduced else 3):
						var book_color: Color = [Color("#b94f5f"), Color("#6556a0"), Color("#3c8b95"), Color("#d59654")][(book + row) % 4]
						var spine: MeshInstance3D = kit.box(root, Vector3(float(side) * 4.758 + (book - 1.5) * 0.19, shelf_y + 0.19, -1.16), Vector3(0.12, 0.34 + float(book % 2) * 0.11, 0.14), book_color, 0.08, 0.02, 0.015)
			if idx == 1:
				# Layered ruined eaves, broken capitals, and fire bowls.
				for tier in (1 if reduced else 3):
					var roof: MeshInstance3D = kit.box(root, Vector3(float(side) * 5.25, 0.65 + tier * 0.63, -1.15), Vector3(1.78 - tier * 0.19, 0.12, 1.25), Color("#79415a"), 0.22, 0.04, 0.04)
					roof.rotation.z = float(side) * 0.035
				var brazier: MeshInstance3D = kit.orb(root, Vector3(float(side) * 5.25, 0.0, -0.98), Vector3(0.28, 0.26, 0.26), Color("#ff9c46"), 0.1, 0.65)
			if idx == 2:
				# Blue-white frozen buttresses and faceted frost crowns.
				for rib in (1 if reduced else 3):
					var ice: MeshInstance3D = kit.box(root, Vector3(float(side) * (4.86 + rib * 0.34), -0.25 + rib * 0.42, -1.18), Vector3(0.18, 3.6 - rib * 0.25, 0.30), Color("#80c6ef"), 0.16, 0.18, 0.025)
					ice.rotation.z = float(side) * 0.08
				var peak: MeshInstance3D = kit.orb(root, Vector3(float(side) * 5.25, 2.15, -1.12), Vector3(1.5, 0.42, 0.55), Color("#d9f3ff"), 0.08, 0.12)
			if idx == 3:
				# Thick climbing vines and a few luminous flower pods.
				for vine in (2 if reduced else 5):
					var x := float(side) * (4.9 + vine * 0.20)
					var v: MeshInstance3D = kit.bar(root, Vector3(x, 2.1, -1.2), Vector3(x + float(side) * 0.15, -2.4 + float(vine % 2) * 0.6, -1.2), 0.045, Color("#337e5a"), 0.0)
					var pod: MeshInstance3D = kit.orb(root, Vector3(x + float(side) * 0.14, -0.2 + float(vine % 3) * 0.55, -1.04), Vector3(0.28, 0.34, 0.20), Color("#b8e979"), 0.0, 0.19)
			if idx == 0 or idx == 1:
				var arch_top: MeshInstance3D = kit.box(root, Vector3(float(side) * 4.75, 2.22, -1.03), Vector3(1.6, 0.18, 0.20), Color("#bb8456"), 0.26, 0.02, 0.03)
				var arch_post: MeshInstance3D = kit.box(root, Vector3(float(side) * 4.75, 0.4, -1.03), Vector3(0.14, 3.5, 0.20), Color("#856044"), 0.18, 0.0, 0.02)

func _build_course_pool() -> void:
	var count := 4 if reduced else 7
	for i in count:
		var root := Node3D.new()
		root.name = "Rooftop %02d" % i
		add_child(root)
		var facade := _unit_box(root, Vector3.ZERO, Color("#332c44"), 0.12, 0.0, 0.02)
		var crown: MeshInstance3D = kit.box(root, Vector3.ZERO, Vector3(1, 1, 1), Color("#e2ab68"), 0.22, 0.02, 0.035)
		var lip: MeshInstance3D = kit.box(root, Vector3.ZERO, Vector3(1, 1, 1), Color("#bb6a49"), 0.16, 0.0, 0.02)
		var panes: Array[MeshInstance3D] = []
		for j in (0 if reduced else 2):
			var pane: MeshInstance3D = kit.box(root, Vector3.ZERO, Vector3(1, 1, 1), Color("#ffd477"), 0.08, 0.24, 0.012)
			panes.append(pane)
		platforms.append({"root":root, "facade":facade, "crown":crown, "lip":lip, "windows":panes})
	for i in (3 if reduced else 6):
		var root := Node3D.new()
		root.name = "Lava shard %02d" % i
		add_child(root)
		var halo: MeshInstance3D = kit.hoop(root, Vector3.ZERO, 0.18, 0.025, Color("#ffc454"), 0.12, 0.56)
		var gem: MeshInstance3D = kit.orb(root, Vector3.ZERO, Vector3(0.18, 0.26, 0.14), Color("#ffe07b"), 0.18, 0.55)
		gems.append({"root":root, "gem":gem, "halo":halo})
	for i in (1 if reduced else 3):
		var root := Node3D.new()
		root.name = "Patrol %02d" % i
		add_child(root)
		var body: MeshInstance3D = kit.orb(root, Vector3.ZERO, Vector3(0.32, 0.25, 0.24), Color("#d979ff"), 0.12, 0.58)
		var eye_l: MeshInstance3D = kit.orb(root, Vector3(0.055, 0.02, 0.13), Vector3(0.045, 0.055, 0.035), Color("#ffe7be"), 0.0, 0.28)
		var eye_r: MeshInstance3D = kit.orb(root, Vector3(-0.055, 0.02, 0.13), Vector3(0.045, 0.055, 0.035), Color("#ffe7be"), 0.0, 0.28)
		var lower: MeshInstance3D = kit.box(root, Vector3(0, -0.095, 0.128), Vector3(0.12, 0.025, 0.025), Color("#2b1839"), 0.0, 0.0, 0.006)
		hazards.append({"root":root, "body":body})
	for i in (1 if reduced else 3):
		var root := Node3D.new()
		root.name = "Checkpoint %02d" % i
		add_child(root)
		var pole: MeshInstance3D = kit.post(root, Vector3.ZERO, 0.035, 1.05, Color("#d0b384"), 0.55)
		var flag: MeshInstance3D = kit.box(root, Vector3(0.15, 0.40, 0), Vector3(0.42, 0.28, 0.06), Color("#f3bb62"), 0.12, 0.12, 0.025)
		var jewel: MeshInstance3D = kit.orb(root, Vector3(0.15, 0.41, 0.05), Vector3(0.09, 0.09, 0.06), Color("#fff1b0"), 0.1, 0.32)
		flags.append({"root":root, "flag":flag})
	for i in (1 if reduced else 4):
		var b: MeshInstance3D = kit.box(self, Vector3.ZERO, Vector3.ONE, Color("#ff9943"), 0.0, 0.65, 0.015)
		beams.append(b)
	runner_shadow = kit.orb(self, Vector3(0, -20, 0.34), Vector3(0.40, 0.035, 0.08), Color("#161523"), 0.0, 0.0)

func _set_group_visible(group: Dictionary, value: bool) -> void:
	group.root.visible = value

func _update_platform(group: Dictionary, item: Array, idx: int) -> void:
	var x := float(item[1]); var y := float(item[2]); var w := maxf(float(item[3]), 1.0); var h := maxf(float(item[4]), 1.0)
	var top_y := y - h * 0.5 + 12.0
	var bottom_y := minf(BOARD_SIZE.y + 60.0, top_y + 250.0)
	var width := w * PX
	var height := (bottom_y - top_y) * PX
	var center := _p(x, (top_y + bottom_y) * 0.5, -0.55)
	var facade: MeshInstance3D = group.facade
	facade.position = center
	facade.scale = Vector3(width, height, 0.90)
	facade.material_override = kit.mat(STONES[idx].lightened(0.08), 0.16)
	var crown: MeshInstance3D = group.crown
	crown.position = _p(x, top_y - 2.0, 0.02)
	crown.scale = Vector3(width + 0.18, 0.17, 1.48)
	crown.material_override = kit.mat(TOPS[idx], 0.23, 0.05)
	var lip: MeshInstance3D = group.lip
	lip.position = _p(x, top_y + 6.0, 0.81)
	lip.scale = Vector3(width, 0.095, 0.08)
	lip.material_override = kit.mat(EDGES[idx], 0.18, 0.02)
	var panes: Array = group.windows
	for j in panes.size():
		var pane: MeshInstance3D = panes[j]
		var col := j % 2
		var row := int(j / 2)
		var wx := x + (float(col) - 0.5) * width * 0.34
		var wy := top_y + 35.0 + row * 48.0
		pane.position = _p(wx, wy, -0.06)
		pane.scale = Vector3(0.12, 0.20, 0.035)
		pane.visible = height > (wy - top_y) * PX + 0.10
		pane.material_override = kit.mat(GLOWS[idx], 0.08, 0.24)

func _update_gem(group: Dictionary, item: Array, t: float, idx: int) -> void:
	var root: Node3D = group.root
	root.position = _p(float(item[1]), float(item[2]), 0.42)
	root.rotation.z = 0.0 if reduced else t * 0.7
	var scale := maxf(0.75, float(item[3]) * PX / 0.22)
	root.scale = Vector3.ONE * scale
	group.gem.material_override = kit.mat(TOPS[idx].lightened(0.26), 0.16, 0.4)
	group.halo.visible = not reduced

func _update_hazard(group: Dictionary, item: Array, t: float, idx: int) -> void:
	group.root.position = _p(float(item[1]), float(item[2]), 0.72)
	group.root.position.y += 0.06 if reduced else 0.08 * sin(t * 3.0 + float(item[1]) * 0.01)
	group.root.rotation.z = 0.12 * sin(t * 1.7) if not reduced else 0.0
	group.body.material_override = kit.mat([Color("#67ffe0"), Color("#ffda79"), Color("#a0eeff"), Color("#c2ff7e")][idx], 0.0, 0.54)

func _update_flag(group: Dictionary, item: Array, idx: int) -> void:
	group.root.position = _p(float(item[1]), float(item[2]) + 20.0, 0.35)
	group.flag.material_override = kit.mat(Color("#f5ca72") if int(item[6]) == 3 else GLOWS[idx], 0.08, 0.12)

func _update_beam(node: MeshInstance3D, item: Array, idx: int, trail: bool) -> void:
	var length := maxf(float(item[3]) * PX, 0.08)
	node.position = _p(float(item[1]), float(item[2]), 0.58 if trail else 0.16)
	node.rotation.z = -deg_to_rad(float(item[5]))
	node.scale = Vector3(length, 0.13 if trail else 0.10, 0.14)
	node.material_override = kit.mat(GLOWS[idx] if trail else Color("#d29a60"), 0.12, 0.72 if trail else 0.06)

func _update_runner(item: Array, shadow: Array, view: Dictionary, shot: Dictionary, t: float, dt: float, idx: int) -> void:
	var x := float(item[1]); var y := float(item[2]); var height_px := float(item[4])
	if last_runner_x >= 0.0 and absf(x - last_runner_x) > 0.2:
		runner_direction = signf(x - last_runner_x)
	last_runner_x = x
	var action := "run" if dt > 0.0 else "idle"
	if String(view.get("phase", "")) == "ready": action = "wave"
	elif String(view.get("phase", "")) == "paused": action = "idle"
	elif String(view.get("phase", "")) == "finish": action = "celebrate" if String(shot.get("caption", "")) != "miss" else "stagger"
	else:
		var foot_y := y + height_px * 0.5
		var on_roof := false
		for item2 in view.items:
			if item2 is Array and item2.size() >= 5 and String(item2[0]) == "platform":
				var left := float(item2[1]) - float(item2[3]) * 0.5
				var right := float(item2[1]) + float(item2[3]) * 0.5
				var top := float(item2[2]) - float(item2[4]) * 0.5 + 12.0
				if x >= left and x <= right and absf(foot_y - top) < 11.0:
					on_roof = true
					break
		if not on_roof: action = "jump"
	if String(shot.get("pose", "")) == "celebrate" and view.phase == "finish": action = "celebrate"
	var foot := _p(x, y + height_px * 0.5, 0.55)
	var face := Vector3(runner_direction, 0, 0)
	kit.actor("lava-runner", HEROES[idx], foot, face, 1.08, action, t, 1.0)

func _build_lava() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(14.5, 6.2)
	mesh.subdivide_width = 56 if not reduced else 32
	mesh.subdivide_depth = 10 if not reduced else 6
	lava_plane = MeshInstance3D.new()
	lava_plane.name = "Luminous lava tide"
	lava_plane.mesh = mesh
	lava_plane.position = Vector3(0, _p(0, 464.0).y, 1.45)
	lava_material = ShaderMaterial.new()
	lava_material.shader = preload("res://arena/lava_surface.gdshader")
	lava_material.set_shader_parameter("lava_time", 0.0)
	lava_plane.material_override = lava_material
	add_child(lava_plane)
	lava_bank = kit.box(self, Vector3(0, _p(0, 465.0).y - 0.16, 0.28), Vector3(15.0, 0.32, 5.1), Color("#702b37"), 0.06, 0.12, 0.055)
	lava_lip = kit.box(self, Vector3(0, _p(0, 464.0).y + 0.04, 0.94), Vector3(15.0, 0.085, 0.34), Color("#ff9a41"), 0.08, 0.82, 0.025)

func _build_gate() -> void:
	gate = Node3D.new()
	gate.name = "Four room exit gate"
	add_child(gate)
	var stone := Color("#31243e")
	var gold := Color("#f4c56f")
	var left: MeshInstance3D = kit.box(gate, Vector3(-0.35, 0, 0), Vector3(0.16, 1.1, 0.22), stone, 0.2, 0.0, 0.025)
	var right: MeshInstance3D = kit.box(gate, Vector3(0.35, 0, 0), Vector3(0.16, 1.1, 0.22), stone, 0.2, 0.0, 0.025)
	var lintel: MeshInstance3D = kit.box(gate, Vector3(0, 0.48, 0), Vector3(0.85, 0.17, 0.25), gold, 0.35, 0.15, 0.03)
	var portal: MeshInstance3D = kit.hoop(gate, Vector3(0, 0.02, 0.12), 0.29, 0.025, Color("#ffd875"), 0.15, 0.48)

func _build_sparks() -> void:
	for i in (3 if reduced else 10):
		var particle: MeshInstance3D = kit.orb(self, Vector3.ZERO, Vector3(0.035, 0.07, 0.035), Color("#ffb247"), 0.0, 0.8)
		particle.name = "Ember %02d" % i
		sparks.append(particle)

func _hide_gameplay() -> void:
	for root in skyline_roots: root.visible = false
	for root in room_roots: root.visible = false
	if lava_plane: lava_plane.visible = false
	if lava_bank: lava_bank.visible = false
	if lava_lip: lava_lip.visible = false
	if kit and room_index >= 0:
		kit.actor("lava-runner", HEROES[room_index], Vector3(0, -20, 0), Vector3.RIGHT, 1.08, "idle", clock, 0.0)
	for group in platforms: _set_group_visible(group, false)
	for group in gems: group.root.visible = false
	for group in hazards: group.root.visible = false
	for group in flags: group.root.visible = false
	for node in beams: node.visible = false
	for node in sparks: node.visible = false
	if runner_shadow: runner_shadow.visible = false
	if gate: gate.visible = false

