extends SubViewport
## A die-cast game camera over the same game state as the classic surface.
## Coordinates use the plane of play. The reference window, ledger and
## input owners remain in the existing single game process.
const Catalog=preload("res://app/catalog.gd")
const Inlay=preload("res://plinth/inlay.gd")
const Lettering=preload("res://plinth/lettering.gd")
const DYES:=["12484b","243652","55315a","163755","432432","153c4e","363369","492b41"]
const TRIM:=["67ffd3","ffb55d","ff99dc","95cdff","ff956e","66f4eb","c7a9ff","ffba7f"]
var director:=Camera3D.new()
var deck:=Node3D.new()
var cabinet:=preload("res://plinth/proscenium.gd").new()
var previous_size:=Vector2.ZERO
var previous_tint:=-1
var source_frame:Texture2D
var surround:=MeshInstance3D.new()
var felt:=ShaderMaterial.new()
const SoundStage=preload("res://plinth/soundstage.gd")
var drama:SoundStage
var casting:=false
var interface_layer:=TextureRect.new()
var cutout:=ShaderMaterial.new()
var fitted:=true
var recorded:=false
var sequence:=-1
var drawn:=-1
var inlay:=Inlay.new()
var title:=Lettering.new()
var table:=MeshInstance3D.new()
var finish:=ShaderMaterial.new()
var extent:=Vector2.ZERO
var aperture:=Rect2()
var frame_id:=""
var mode:=""
var sample_key:=""
var surfaces:=0
var active:=false
var slope:=true
var reduced:=false
var focus:=Vector2.ZERO
var last_palette:=-1
var points:=0
var intended:=false
var horizon:=float(0)
var board_points:=[]
var active_time:=0.
var last_uv:=Vector2(-1,-1)
const FRAME:=Vector2(1200.,720.)

func setup(low:=false)->void:
	reduced=low
	size=Vector2i(1200,720) if low else Vector2i(1600,960)
	world_3d=World3D.new()
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("0a1021")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("cbd8ff")
	sky.ambient_light_energy=.40
	sky.tonemap_mode=Environment.TONE_MAPPER_ACES
	sky.tonemap_exposure=.88
	sky.glow_enabled=not low
	sky.glow_intensity=.105
	sky.glow_strength=.66
	sky.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	add_child(director)
	director.position=Vector3(0,0,15)
	director.environment=sky
	director.projection=Camera3D.PROJECTION_ORTHOGONAL
	director.keep_aspect=Camera3D.KEEP_HEIGHT
	director.size=7.2
	director.current=true
	var key:=DirectionalLight3D.new()
	add_child(key)
	key.position=Vector3(-3.,4.,6.)
	key.look_at(Vector3.ZERO)
	key.shadow_enabled=not low
	key.shadow_normal_bias=.64
	key.shadow_bias=.027
	key.shadow_opacity=.57
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance=25.
	key.light_angular_distance=1.3
	key.light_energy=1.17
	key.light_color=Color("ffe7c2")
	var rim:=OmniLight3D.new()
	add_child(rim)
	rim.position=Vector3(3.4,2.4,2.2)
	rim.omni_range=11.0
	rim.light_energy=1.12
	rim.light_color=Color("779fff")
	var textile:=QuadMesh.new()
	textile.size=Vector2(12.01,7.21)
	surround.mesh=textile
	surround.position.z=-1.8
	felt.shader=preload("res://plinth/felt.gdshader")
	felt.set_shader_parameter("reduced",reduced)
	surround.material_override=felt
	surround.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surround)
	add_child(deck)
	deck.add_child(table)
	deck.add_child(cabinet)
	# A single forward face has UV 0–1 in both axes. A BoxMesh packs
	# its sides into an atlas and crops a source projected into the front.
	var slab:=QuadMesh.new()
	slab.size=Vector2.ONE
	table.mesh=slab
	table.position.z=-.001
	finish.shader=preload("res://plinth/marquetry.gdshader")
	table.material_override=finish
	inlay.make(deck,low)
	add_child(interface_layer)
	interface_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	interface_layer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	interface_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	cutout.shader=preload("res://plinth/controls.gdshader")
	interface_layer.material=cutout
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE

func source(picture:Texture2D,frame:int)->void:
	sequence=frame
	if picture!=source_frame:
		source_frame=picture
		interface_layer.texture=picture
		finish.set_shader_parameter("relay",picture)
		finish.set_shader_parameter("routed",picture!=null)

func cast_feed(data:Dictionary)->bool:
	if not data.is_empty():
		if not drama:
			drama=SoundStage.new()
			add_child(drama)
			drama.mount(reduced)
		casting=drama.present(data)
	else:casting=false
	finish.set_shader_parameter("live_cast",casting)
	if casting:
		finish.set_shader_parameter("production",drama.get_texture())
	elif drama:
		drama.stop()
		finish.set_shader_parameter("production",null)
	return casting

func off()->void:
	if casting:cast_feed({})
	source(null,-1)
	if not active:return
	active=false
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	frame_id=""
	sample_key=""
	boards_clear()

func boards_clear()->void:
	board_points=[]
	aperture=Rect2()
	points=0

func change_angle()->void:
	if fitted:
		fitted=false
		slope=true
	elif slope:slope=false
	else:fitted=true
	sample_key=""

func update(shot:Dictionary,armed:bool,dt:float,allow_ready:=false)->bool:
	var view:Dictionary=shot.get("board",{})
	var next_mode:String=shot.get("mode","")
	if not armed or view.get("v",0)!=1 or next_mode not in Catalog.MODES or view.get("phase","") not in (["play","watch","ready","paused","finish"] if allow_ready else ["play","watch"]):
		off()
		return false
	var items:Array=view.get("items",[])
	var rect:Array=view.get("viewport",[])
	var native_size:Array=view.get("size",[])
	if not items or items.size()>150 or rect.size()!=4 or native_size.size()!=2:
		off()
		return false
	var dimensions:=Vector2(native_size[0],native_size[1])
	var bounds:=Rect2(rect[0],rect[1],rect[2],rect[3])
	if not dimensions.is_finite() or not bounds.is_finite() or minf(dimensions.x,dimensions.y)<4. or not bounds.has_area():
		off()
		return false
	if not allow_ready and not Rect2(Vector2.ZERO,FRAME).intersects(bounds):
		off()
		return false
	var key:="%s/%s/%d/%d/%d"%[next_mode,view.variant,shot.get("visit",0),shot.get("tick",0),hash(view)]
	aperture=bounds
	if active and key==sample_key:
		if drawn!=sequence:
			render_target_update_mode=SubViewport.UPDATE_ONCE
			drawn=sequence
		return true
	drawn=sequence
	active=true
	sample_key=key
	mode=next_mode
	var page:=Catalog.MODES.find(mode)
	var accent:=Color(TRIM[page])
	# A small pitch makes the relief visible. Orthographic projection keeps
	# hit-testing independent of model height and lens distance.
	var beta:=-.339 if slope and not fitted else 0.
	var yaw:=.07 if slope and not fitted else 0.
	var dx:=dimensions.x*absf(cos(yaw))+dimensions.y*absf(sin(yaw)*sin(beta))
	var dy:=dimensions.y*absf(cos(beta))
	var scale_factor:=minf(10.69/dx,4.95/dy)
	var mount:=Vector3(0,-.04,0)
	var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,beta)
	if fitted:
		var scaled:=bounds.size/dimensions*.01
		scale_factor=minf(scaled.x,scaled.y)
		var centre:=(bounds.get_center()-.5*FRAME)*.01
		mount=Vector3(centre.x,-centre.y,0)
		basis=basis.scaled(Vector3(scaled.x/scale_factor,scaled.y/scale_factor,1.))
	extent=dimensions*scale_factor
	deck.transform=Transform3D(basis,mount)
	cabinet.visible=not fitted
	surround.visible=not fitted
	title.visible=not fitted
	interface_layer.visible=fitted and source_frame!=null
	table.scale=Vector3(extent.x,extent.y,1.)
	var t:=float(shot.get("tick",0))/60.
	active_time=t
	if not fitted:felt.set_shader_parameter("clock_seconds",t)
	if not fitted and (not extent.is_equal_approx(previous_size) or page!=last_palette or previous_tint!=page):
		cabinet.configure(extent,accent,reduced)
		previous_size=extent
		previous_tint=page
	if page!=last_palette:
		last_palette=page
		felt.set_shader_parameter("tint",accent)
		finish.set_shader_parameter("paint",Color(DYES[page]))
		finish.set_shader_parameter("brass",accent)
	var corner:=bounds.position/FRAME
	var ratio:=bounds.size/FRAME
	var crop:=Vector4(corner.x,corner.y,ratio.x,ratio.y)
	finish.set_shader_parameter("window",crop)
	cutout.set_shader_parameter("opening",crop)
	finish.set_shader_parameter("pitch",extent*1.66)
	finish.set_shader_parameter("beat",fposmod(t,8.)*TAU/8.)
	var filming:=cast_feed(view.get("cue",{}) if mode=="director-cut" else {})
	inlay.begin(t,extent.x,extent.y)
	var dye:=Color("ba7e46")
	# Milled base, brass perimeter, gauge ticks and corner fasteners.
	inlay.mark("enamel",Vector2.ZERO,-.20,Vector3(extent.x+.35,extent.y+.35,.27),Color("0f1f39"))
	for i in [-1.,1.]:
		var hx:=extent.x*.5+.062
		var hy:=extent.y*.5+.062
		inlay.mark("gold",Vector2(0,i*hy),-.016,Vector3(extent.x+.24,.096,.106),dye)
		inlay.mark("gold",Vector2(i*hx,0),-.016,Vector3(.096,extent.y+.13,.106),dye)
		for k in [-1.,1.]:
			inlay.mark("opal",Vector2(k*hx,i*hy),.044,Vector3(.125,.125,.091),Color("ffe0a4"))
		for n in range(-9,10):
			inlay.mark("gold",Vector2(n*extent.x*.05,i*hy),.044,Vector3(.019,.061 if n%3==0 else .027,.023),accent)
	for row in items:
		if filming:break
		if not row is Array or row.size()!=8 or not row[0] is String:continue
		inlay.place(row,scale_factor)
	inlay.send()
	points=items.size()
	board_points=items
	frame_id=view.variant
	surfaces+=1
	title.present(Catalog.label_for(mode),view.variant,shot.get("readout",""),accent,slope,"recorded" if recorded else view.phase)
	render_target_update_mode=SubViewport.UPDATE_ONCE
	return true

func screen_at(uv:Vector2)->Vector2:
	var p:=(uv-Vector2.ONE*.5)*extent
	return director.unproject_position(deck.to_global(Vector3(p.x,-p.y,0.)))/Vector2(size)

func pick(uv:Vector2,force:=false)->Vector2:
	var bad:=Vector2(-1,-1)
	if not active or not aperture.has_area() or not uv.is_finite():return bad
	if fitted:return uv.clamp(Vector2.ZERO,Vector2.ONE) if force else uv if Rect2(Vector2.ZERO,Vector2.ONE).has_point(uv) else bad
	var pixel:=uv*Vector2(size)
	var inv:=deck.global_transform.affine_inverse()
	var origin:=inv*director.project_ray_origin(pixel)
	var ray:=inv.basis*director.project_ray_normal(pixel)
	if absf(ray.z)<.01:return bad
	var hit:=origin-ray*(origin.z/ray.z)
	var q:=Vector2(hit.x,-hit.y)/extent+Vector2.ONE*.5
	if not force and not Rect2(Vector2.ZERO,Vector2.ONE).has_point(q):return bad
	var input:=(aperture.position+q.clamp(Vector2.ZERO,Vector2.ONE)*aperture.size)/FRAME
	if not force and not Rect2(Vector2.ZERO,Vector2.ONE).has_point(input):return bad
	return input.clamp(Vector2.ZERO,Vector2.ONE)
