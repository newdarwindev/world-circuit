extends Node3D
## Single live set. All glTF data stays independent of Godot's editor import cache.
const Catalog = preload("res://app/catalog.gd")
const Props = preload("res://app/props.gd")
const Surfaces = preload("res://app/surfaces.gd")
var detail_level := 0
var lids := preload("res://app/facial.gd").new()
const ACTOR_LAYER := 4
const BUILDING_LAYER := 1
var artist := ""
var stage_set: Node3D
var puppet: Node3D
var mixer: AnimationPlayer
var rig: Skeleton3D
var clip_name: StringName
var sources: Array = []
var stats: Dictionary
var head: Node3D
var last_error := ""

func import_glb(path: String, layer: int, key := "") -> Node3D:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_file(path, state)
	if err != OK:
		last_error = "Could not open %s (%s)" % [path, error_string(err)]
		return null
	var part := gltf.generate_scene(state, 24.0, false, false) as Node3D
	if part == null:
		last_error = "Empty scene " + path
		return null
	var triangles := 0
	var surfaces := 0
	var meshes := 0
	var dressed := 0
	for obj in part.find_children("*", "MeshInstance3D", true, false):
		var node := obj as MeshInstance3D
		node.layers = layer
		var mesh := node.mesh as ArrayMesh
		if not mesh: continue
		meshes += 1
		surfaces += mesh.get_surface_count()
		for i in mesh.get_surface_count():
			if detail_level==0 and DisplayServer.get_name()!="headless":
				var replacement := Surfaces.adopt(mesh.surface_get_material(i),layer==ACTOR_LAYER,artist in ["owl","eagle"])
				if replacement:
					node.set_surface_override_material(i,replacement)
					dressed += 1
			var indices := mesh.surface_get_array_index_len(i)
			triangles += (indices if indices > 0 else mesh.surface_get_array_len(i)) / 3
	if key.is_empty(): key = "cast" if layer == ACTOR_LAYER else "room"
	stats[key] = {"meshes":meshes, "triangles":triangles, "surfaces":surfaces, "materials_upgraded":dressed}
	return part

func populate(actor: String, portrait_session:=false) -> bool:
	if not actor in Catalog.ARTISTS: return false
	artist = actor
	stats = {"actor":actor,"detail":detail_level}
	stage_set = import_glb("res://sets/%s.glb" % artist, BUILDING_LAYER)
	if stage_set == null: return false
	add_child(stage_set)
	if detail_level==0 and FileAccess.file_exists("res://assets/shelves/%s.glb"%artist):
		var library:=import_glb("res://assets/shelves/%s.glb"%artist,BUILDING_LAYER,"library")
		if not library: return false
		add_child(library)
	if detail_level==0 and FileAccess.file_exists("res://assets/stationery.glb"):
		var accents := import_glb("res://assets/stationery.glb",BUILDING_LAYER,"dressing_library")
		if not accents: return false
		add_child(accents)
		stats["props"] = Props.place(actor,accents)
		var vine:=preload("res://app/conservatory.gd").new()
		vine.name="Winter garden"
		add_child(vine)
		stats["foliage"]=vine.arrange(actor)
	# S3 alternates keep the R1 joint orders. They belong to the portrait
	# camera only and never replace the room, story or cast turntable rigs.
	var root:="res://assets/variants/" if portrait_session and artist in ["owl","frog"] else "res://"
	var file:=root+"cast/%s.glb"%artist
	if detail_level in [1,2]:
		var alternate:=root+"lod%d/%s.glb"%[detail_level,artist]
		if FileAccess.file_exists(alternate): file = alternate
	stats["cast_file"] = file
	puppet = import_glb(file, ACTOR_LAYER)
	if puppet == null: return false
	add_child(puppet)
	puppet.position = Vector3(-0.64, 0.0, 0.0)
	var found := puppet.find_children("*","AnimationPlayer",true,false)
	if found.size() > 0: mixer = found[0]
	if not mixer:
		last_error = artist + " has no animation player"
		return false
	var bones := puppet.find_children("*","Skeleton3D",true,false)
	if bones.size():
		rig = bones[0]
		rig.add_child(lids)
		lids.setup(actor,rig)
		if detail_level==0: lids.ocular.bind(actor,puppet)
		stats["eye_materials"]=lids.ocular.lenses.size()
		var opts:=OS.get_cmdline_user_args()
		if detail_level==0 and DisplayServer.get_name()!="headless" and not "--no-coat" in opts and not "--lite" in opts:
			stats["guard_hairs"]=preload("res://app/groom.gd").add_to(puppet,actor)
	stats["joints"] = rig.get_bone_count() if rig else 0
	for part in puppet.find_children("*","Node3D",true,false):
		if part.name.to_lower() == "head": head = part
	var take := Animation.new()
	var seen := {}
	for clip in mixer.get_animation_list():
		if clip == &"RESET": continue
		var anim := mixer.get_animation(clip)
		sources.append([String(clip),anim.length,anim.get_track_count()])
		for idx in anim.get_track_count():
			var key := "%s#%d" % [anim.track_get_path(idx), anim.track_get_type(idx)]
			if seen.has(key): continue
			anim.copy_track(idx, take)
			seen[key] = true
	if not take.get_track_count():
		last_error = artist + " empty animation"
		return false
	take.length = 8.0
	take.loop_mode = Animation.LOOP_LINEAR
	stats["clips"] = sources
	stats["tracks"] = take.get_track_count()
	var lib := AnimationLibrary.new()
	lib.add_animation(&"Take", take)
	mixer.add_animation_library(&"studio", lib)
	clip_name = &"studio/Take"
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mixer.play(clip_name)
	pose(0.0)
	return true

func pose(seconds: float) -> void:
	if mixer:
		mixer.seek(fposmod(seconds, 8.0), true)

func fingerprint() -> String:
	var sample := PackedStringArray()
	if rig:
		for i in rig.get_bone_count():
			sample.append(str(rig.get_bone_pose(i)))
	if puppet:
		for n in puppet.find_children("*", "Node3D", true, false):
			sample.append(str(n.transform))
			if n is MeshInstance3D:
				for j in n.get_blend_shape_count():
					sample.append(str(n.get_blend_shape_value(j)))
	return "|".join(sample).sha256_text()
