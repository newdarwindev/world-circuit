extends SubViewport
## The original rules produce read-only typed snapshots. All field geometry,
## live camera angles, stage lighting, bone poses and hit rays are native.
const Catalog=preload("res://app/catalog.gd")
const Kit=preload("res://arena/kit.gd")
const SoundStage=preload("res://plinth/soundstage.gd")
const FRAME:=Vector2(1200.,720.)
const LOCATIONS:=["portal","zoo","mutation","camera_tag","lava","windowball","perspective",""]
var active:=false
var casting:=false
var recorded:=false
var fitted:=true
var slope:=true
var reduced:=false
var source_frame:Texture2D
var sequence:=-1
var sample_key:=""
var mode:=""
var active_time:=0.
var aperture:=Rect2()
var kit:Kit
var driver
var title:=preload("res://arena/ribbon.gd").new()
var interface_layer:=TextureRect.new()
var drama:SoundStage
var count:=0
var prior_time:=-1.
var session:=-1
var angle:=0

func setup(low:=false)->void:
	own_world_3d=true
	size=Vector2i(960,576) if low else Vector2i(1600,960)
	reduced=low
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	positional_shadow_atlas_size=1024 if low else 2048
	interface_layer.visible=false
	interface_layer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	for node in [interface_layer,title]:
		add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func source(picture:Texture2D,frame:int)->void:
	source_frame=picture
	sequence=frame

func off()->void:
	if drama and casting:drama.stop()
	visible_shot(false)
	source(null,-1)
	sample_key=""
	aperture=Rect2()
	prior_time=-1.

func visible_shot(on:bool)->void:
	active=on
	render_target_update_mode=SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	if not active:casting=false

func change_angle()->void:
	if fitted:
		fitted=false
		slope=true
	elif slope:slope=false
	else:fitted=true
	sample_key=""

func mount(next:String)->bool:
	if kit:
		remove_child(kit)
		kit.queue_free()
		kit=null
		driver=null
	if drama:drama.stop()
	interface_layer.visible=next=="director-cut"
	prior_time=-1.
	casting=false
	mode=""
	if next=="director-cut":
		if not drama:
			drama=SoundStage.new()
			add_child(drama)
			drama.mount(reduced)
		interface_layer.texture=drama.get_texture()
	else:
		var path:String="res://arena/"+LOCATIONS[Catalog.MODES.find(next)]+".gd"
		var instance:Script=load(path)
		if not instance or not instance.can_instantiate():return false
		kit=Kit.new()
		add_child(kit)
		kit.start(reduced)
		driver=instance.new()
		kit.add_child(driver)
		driver.setup(kit,reduced)
	mode=next
	return true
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
	aperture=bounds
	angle=0 if fitted else 1 if slope else 2
	var visit:=int(shot.get("visit",0))
	var tick:=int(shot.get("tick",0))
	var key:="%s/%d/%d/%d/%d"%[next_mode,angle,visit,tick,hash(view)]
	if active and key==sample_key:return true
	if mode!=next_mode and not mount(next_mode):
		off()
		return false
	var seconds:=float(tick)/60.
	var step:=seconds-prior_time
	if prior_time<0. or step<0. or step>.32 or session!=visit:step=0.
	var captions:Array=[]
	if mode=="director-cut":
		drama.angle=angle
		casting=drama.present(view.get("cue",{}))
		if not casting:
			off()
			return false
		var mimic:bool=view.cue.get("mimic",false)
		captions=["Monster Mimic" if mimic else "Director’s Cut","Watch the movement. Repeat the sequence." if mimic else "Follow the cue on each beat.","1  Bow      2  Hop      3  Wave      4  Gasp      5  Grin      6  Cut"]
	else:
		kit.view_index=angle
		kit.time_step(seconds)
		driver.play(view,shot,seconds,step)
		kit.finish()
		captions=driver.captions()
		casting=not kit.active.is_empty()
	title.show_frame(Catalog.MODES.find(mode),captions,shot,recorded,angle)
	session=visit
	active_time=seconds
	prior_time=seconds
	sample_key=key
	count+=1
	visible_shot(true)
	return true

func screen_at(uv:Vector2)->Vector2:
	if not active:return -Vector2.ONE
	if not kit:return uv
	var xyz:Vector3=driver.at(uv)
	return kit.lens.unproject_position(xyz)/Vector2(size)

func pick(uv:Vector2,force:=false)->Vector2:
	if not active or not uv.is_finite():return -Vector2.ONE
	var target:Vector2=title.pad_target(uv)
	if target.x>=0. and not force:return target
	var projected:Vector2=driver.pick(uv,force) if kit else uv
	if not projected.is_finite() or projected.x<0. or projected.y<0.:return -Vector2.ONE
	var normalized:Vector2=(aperture.position+aperture.size*projected)/FRAME
	if force:return normalized.clamp(Vector2.ZERO,Vector2.ONE)
	return normalized if normalized==normalized.clamp(Vector2.ZERO,Vector2.ONE) else -Vector2.ONE
