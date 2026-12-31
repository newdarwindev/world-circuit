extends SceneTree
const Portrait = preload("res://portrait/booth.gd")
const Strand = preload("res://portrait/strand.gd")
const Palette = preload("res://portrait/wardrobe.gd")
var data:={"schema":"wc-studio-portrait/1","errors":[],"actors":{}}
var args:=OS.get_cmdline_user_args()
func arg(k:String,v:String) -> String:
	var i:=args.find(k)
	return args[i+1] if i>=0 and i<args.size()-1 else v

func _initialize()->void: start.call_deferred()
func start() -> void:
	var out:=arg("--out","")
	if not out.is_absolute_path() or not "--qa" in args: quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	var pictures:=DisplayServer.get_name()!="headless"
	data.engine=Engine.get_version_info().string
	data.pictures=pictures
	data.instance_check="submitted + GPU readback" if pictures else "submitted transforms only"
	var names:=arg("--subset",",".join(Palette.COLORS.keys()))
	for unknown in ["otter","beetle","leopard"]:
		if Portrait.supported(unknown): data.errors.append("Unverified portrait "+unknown)
	var preview:=TextureRect.new()
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for name in names.split(","):
		var b:=Portrait.new()
		root.add_child(b)
		var start_us:=Time.get_ticks_usec()
		if not b.prepare(name,int(arg("--lod","0")),"--hd" in args):
			data.errors.append(name+" failed to load")
			b.queue_free()
			continue
		var row:=b.info.duplicate(true)
		data.actors[name]=row
		row.load_ms=(Time.get_ticks_usec()-start_us)*.001
		row.source=FileAccess.get_sha256(b.unit.stats.cast_file)
		row.detail=b.unit.detail_level
		row.parts={}
		for id in ["coat","left","right"]:
			if id in row.missing:
				data.errors.append(name+" missing "+id)
				continue
			var file:=Palette.path(name,id)
			row.parts[id]={"file":file.get_file(),"sha256":FileAccess.get_sha256(file),"triangles":b.unit.stats["wardrobe_"+id].triangles}
		var markers:=[]
		var shortest:=1.
		var longest:=0.
		var drift:=0.
		var blink:=0.
		var nearest:=1.
		for f in 192:
			b.sample(f/24.)
			var grip:=b.left.transform*Strand.GRASP
			var string:=b.beads.stones
			var poses:=b.beads.poses
			drift=maxf(drift,grip.distance_to(poses[0].origin))
			for n in Strand.COUNT:
				if pictures and not poses[n].is_equal_approx(string.get_instance_transform(n)):
					data.errors.append(name+" instance mismatch at %d / %d"%[f,n])
				var a:=poses[n].origin
				var next:=poses[(n+1)%Strand.COUNT].origin
				shortest=minf(shortest,a.distance_to(next))
				longest=maxf(longest,a.distance_to(next))
				var uv:=b.lens.unproject_position(b.clothes.to_global(a))/Vector2(b.size)
				nearest=minf(nearest,minf(minf(uv.x,uv.y),minf(1-uv.x,1-uv.y)))
			blink=maxf(blink,b.unit.lids.amount)
			markers.append([b.unit.rig.get_bone_global_pose(row.joint),b.left.transform,b.right.transform,b.beads.tail.transform])
		var mismatches:=0
		for f in range(191,-1,-1):
			b.sample(f/24.)
			var current:=[b.unit.rig.get_bone_global_pose(row.joint),b.left.transform,b.right.transform,b.beads.tail.transform]
			if current!=markers[f]: mismatches+=1
		row.motion={"seek_mismatch":mismatches,"blink_envelope":blink,"grip_error_mm":1000*drift,"bead_min_mm":shortest*1000,"bead_max_mm":longest*1000,"margin":nearest}
		if mismatches or blink<.98 or drift>.001 or shortest<.063 or longest>.081 or nearest<.05:
			data.errors.append(name+" motion "+str(row.motion))
		if pictures:
			preview.texture=b.get_texture()
			row.stills=[]
			for which in arg("--shots","0,42,96,140").split(","):
				var frame:=int(which)
				for step in 6:
					b.sample(frame/24.)
					await RenderingServer.frame_post_draw
				var still:=b.get_texture().get_image()
				var file:=name+"-%03d.png"%frame
				if not still or still.is_empty() or still.save_png(out.path_join(file))!=OK:
					data.errors.append(name+" render "+which)
				else:
					var clipped:=0
					var bib:=0
					var dark_bib:=0
					var total:=0
					for y in range(2,still.get_height(),9):
						for x in range(2,still.get_width(),9):
							total+=1
							var color:=still.get_pixel(x,y)
							var unlit:=maxf(color.r,maxf(color.b,color.g))<.008
							if unlit: clipped+=1
							if absf(x*1./still.get_width()-.50)<.051 and absf(y*1./still.get_height()-.635)<.05:
								bib+=1
								if unlit: dark_bib+=1
					var fraction:=float(clipped)/total
					if float(dark_bib)/maxi(1,bib)>.035: data.errors.append(name+" neckline dark "+str(dark_bib)+"/"+str(bib))
					if fraction>.012: data.errors.append(name+" unlit pixels "+str(fraction))
					row.stills.append({"neck_black_fraction":float(dark_bib)/maxi(1,bib),"black_fraction":fraction,"file":file,"frame":frame,"sha256":FileAccess.get_sha256(out.path_join(file))})
			preview.texture=null
		print("PORTRAIT_ACTOR ",name," ",row.retained_triangles," missing ",row.missing)
		b.queue_free()
		await process_frame
	var s:=FileAccess.open(out.path_join("portraits.json"),FileAccess.WRITE)
	s.store_string(JSON.stringify(data,"\t"))
	s.close()
	print("PORTRAIT_TEST ",data.actors.size()," ",data.errors)
	quit(0 if not data.errors else 1)
