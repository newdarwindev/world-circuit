extends SubViewport
## The portrait has its own clothed body, articulated face and world,
## so it cannot show the monitor onto which it is projected.
const Orchard=preload("res://portrait/orchard.gd")
const Wardrobe=preload("res://portrait/wardrobe.gd")
const Mantle=preload("res://portrait/mantle.gd")
const Head=preload("res://portrait/head.gd")
const Strand=preload("res://portrait/strand.gd")
const Production=preload("res://app/production.gd")
const TORCH=preload("res://app/lights.gd")
const Motion=preload("res://app/motion.gd")
const ELBOW_L:=Vector3(-.47,.62,.108)
const ELBOW_R:=Vector3(.47,.62,.108)
const OFFSET:=Vector3(0,.275,0)
var artist:=""
var unit:Production
var lens:=Camera3D.new()
var frame_fov:=20.
var frame_aim:=1.46
# Calibrated on the dressed silhouettes, including ears, jewelry and crest.
const PORTRAIT_LENS={
	"owl": Vector2(1.445,19.65), "frog": Vector2(1.429,19.80),
	"bear": Vector2(1.507,20.20), "panda": Vector2(1.541,20.55),
	"lion": Vector2(1.565,21.00), "cat": Vector2(1.524,20.65),
	"eagle": Vector2(1.462,20.50), "tiger": Vector2(1.514,20.25),
	"ganesha": Vector2(1.573,22.50), "fox": Vector2(1.497,21.05),
	"bat": Vector2(1.464,21.85), "wolf": Vector2(1.505,21.85)
}
var fixture:=TORCH.new()
var performer:=Motion.new()
var clothes:=Node3D.new()
var left:=Node3D.new()
var right:=Node3D.new()
var beads:=Strand.new()
var info:={}
var diadem:Node3D
var eyes:=[]
var curl:Node3D
var curl_base:=Transform3D.IDENTITY
var gaze:=Vector2.ZERO
var interest:=Vector2.ZERO
var live_mark:=Vector2.ZERO
var response:=-10.
var won:=false
var tempo:=1.
var curiosity:=1.
var reaction:=-10.
var shown_time:=-1.
var frame_count:=0
var settling:=0
var has_outfit:=false
var weather:ShaderMaterial

static func supported(who:String) -> bool: return Wardrobe.COLORS.has(who)

func _init() -> void:
	gui_disable_input=true
	world_3d=World3D.new()
	render_target_update_mode=SubViewport.UPDATE_DISABLED

func prepare(who:String,detail:int,high:=false) -> bool:
	if not supported(who) or artist!="": return false
	var lite:=detail>0
	size=Vector2i(960,540) if lite else Vector2i(1920,1080) if high else Vector2i(1440,810)
	msaa_3d=Viewport.MSAA_DISABLED if lite else Viewport.MSAA_2X
	screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	artist=who
	tempo={"owl":.84,"eagle":.89,"bear":.78,"panda":.80,"ganesha":.73,"bat":1.23,"frog":1.19,"fox":1.10,"cat":1.14}.get(who,1.)
	curiosity={"owl":1.34,"cat":1.12,"fox":1.08,"eagle":1.12,"ganesha":.72,"bear":.84,"lion":.89,"bat":1.26}.get(who,1.)
	unit=Production.new()
	unit.detail_level=detail
	add_child(unit)
	if not unit.populate(who,true): return false
	if artist=="ganesha":
		if not portrait_head(): return false
	else: info=Head.isolate(unit)
	if info.is_empty() or info.retained_triangles<300: return false
	performer.bind(who,unit.rig)
	unit.rig.reset_bone_poses()
	unit.puppet.position=OFFSET
	add_child(clothes)
	clothes.position=OFFSET
	clothes.add_child(Mantle.build(who,lite))
	for branch in [left,right,beads]: clothes.add_child(branch)
	var missing:=[]
	for item in ["coat","left","right"]:
		var piece:=Wardrobe.costume(unit,item)
		if not piece:
			missing.append(item)
			continue
		var mount:Node3D={"coat":clothes,"left":left,"right":right}[item]
		if item=="coat":piece.scale=Vector3(1.15,1.02,1.)
		mount.add_child(piece)
	has_outfit=missing.is_empty()
	info["missing"]=missing
	info["solids"]=Wardrobe.bind_solids(self)
	beads.prepare(Wardrobe.COLORS[who])
	stage_lighting(lite)
	if not lite:
		var backdrop:=Orchard.build(self,who)
		if not backdrop:return false
		info["vista"]=Orchard.ROOMS[who].view
		weather=backdrop.get_meta("weather")
	if artist=="owl":
		for cover in unit.lids.get_children():
			if cover is MeshInstance3D:
				cover.scale.z=.094
				cover.material_override.set_shader_parameter("pigment",Color("dbb586"))
	frame_count=0
	settling=6
	sample(0.)
	return true

func stage_lighting(lite:bool) -> void:
	add_child(fixture)
	fixture.setup(lite)
	fixture.relight(artist)
	fixture.position=Vector3(.29,.18,0.)
	fixture.key.look_at(Vector3(-.12,1.61,.0))
	fixture.key.light_energy=2.08
	fixture.key.light_color=Color("ffe1bd")
	fixture.practical.light_energy=.19
	fixture.environment.adjustment_saturation=.96
	fixture.environment.adjustment_contrast=1.024
	fixture.rim.position.x=.1
	fixture.rim.light_color=Color("ffc681")
	fixture.rim.light_energy=1.25
	fixture.screen.light_energy=.185
	fixture.screen.position=Vector3(.47,1.42,.83)
	fixture.environment.ambient_light_energy=.55
	fixture.environment.ambient_light_color=Color("d4deff")
	fixture.sunlight.light_color=Color("ffe3b9")
	fixture.sunlight.light_energy=.54
	add_child(lens)
	lens.current=true
	lens.position=Vector3(0,1.617,3.96)
	var framing:Vector2=PORTRAIT_LENS[artist]
	frame_fov=framing.y
	frame_aim=framing.x
	lens.look_at(Vector3(0,frame_aim,.025))
	lens.fov=frame_fov
	lens.near=.1
	lens.far=15.
	if fixture.cinematic:
		var aperture:=CameraAttributesPractical.new()
		aperture.dof_blur_far_enabled=true
		aperture.dof_blur_far_distance=4.08
		aperture.dof_blur_far_transition=.91
		aperture.dof_blur_amount=.091
		lens.attributes=aperture

func watch(uv:Vector2) -> void:
	interest=(uv-Vector2(.5,.46))*2. if uv.x>=0. and uv.y>=0. else Vector2.ZERO
	interest=interest.limit_length(1.)

func follow(shot:Dictionary) -> void:
	live_mark=Vector2.ZERO
	var point:Variant=shot.get("point")
	if point is Array and point.size()==2:
		live_mark=((Vector2(float(point[0]),float(point[1]))-Vector2(.5,.5))*1.51).limit_length(.74)

func outcome(success:bool) -> void:
	response=0.
	won=success
	if success:wave()

func wave() -> void: reaction=0.

func evaluate(seconds:float,delta:float,hold:bool) -> void:
	if not hold:
		gaze=gaze.lerp((interest+live_mark).limit_length(1.),1.-exp(-minf(.10,delta)*9.))
		if response>=0.:
			response+=delta
			if response>2.: response=-10.
		if reaction>=0.:
			reaction+=delta
			if reaction>1.85: reaction=-10.
	if settling>0: settling-=1
	elif is_equal_approx(shown_time,seconds): return
	sample(seconds)

func sample(seconds:float) -> void:
	var a:=fposmod(seconds,8.)*TAU/8.
	if weather:weather.set_shader_parameter("phase",a)
	var hello:=smoothstep(.0,.22,reaction)*(1.-smoothstep(1.1,1.82,reaction))
	var br:=sin(a*2)
	var checking:=smoothstep(.37,1.23,a)*(1.-smoothstep(1.46,2.17,a))
	# Eyes initiate the glance before the neck follows. A breath, a small
	# anticipatory dip, a held greeting and a soft settle all loop at 8 s.
	var glance:=smoothstep(.29,1.12,a)*(1.-smoothstep(1.35,2.05,a))
	var beat:=(a-3.45)*tempo+3.45
	var windup:=smoothstep(2.29,2.54,beat)*(1.-smoothstep(2.54,2.86,beat))
	var offer:=smoothstep(2.53,2.98,beat)*(1.-smoothstep(3.75,4.37,beat))
	var nod:=smoothstep(4.55,4.85,a)*(1.-smoothstep(4.85,5.27,a))
	var setback:=(0. if won else 1.)*smoothstep(0.,.21,response)*(1.-smoothstep(.98,1.91,response))
	var accent:=minf(1.,offer+hello)
	var lift:=.0056*br+.0037*sin(3*a+.1)+.011*accent-.008*windup-.005*setback
	clothes.position=OFFSET+Vector3(0,lift,0)
	var y:float={"cat":-.056,"owl":-.084,"eagle":-.074,"bat":-.064,"wolf":-.044,"fox":-.045,"bear":-.052,"panda":-.05,"tiger":-.044,"lion":-.05,"frog":-.043}.get(artist,.0)
	unit.puppet.position=clothes.position+Vector3.UP*y
	var wrist:=Vector3(-1.8*sin(3.*a),1.8*cos(a),1.52*sin(a*4)+.6*sin(a*3))
	var welcome:=Vector3(2.5*sin(3*a+.32),2.2*cos(3*a),3.3*sin(2*a)-3.5+2.1*sin(5*a)-hello*(5.+6.*sin(reaction*10.5)))
	wrist+=Vector3(2.6*checking,2.1*accent,-4.5*checking+.8*windup)
	welcome+=Vector3(-4.3*accent,6.*sin(beat*4.)*offer,4.5*windup+offer*(-6.5+5.3*sin(beat*10.))+.9*setback)
	left.transform=pivot(ELBOW_L,wrist)
	right.transform=pivot(ELBOW_R,welcome)
	left.position+=Vector3(-.066,-.036,0)
	right.position+=Vector3(.055+.015*accent,-.008+.037*accent-.011*windup,.021*accent)
	beads.sample(left.transform*Strand.GRASP,a,.042*hello)
	unit.rig.reset_bone_poses()
	var directed:=Vector2(.43*sin(a)-9.2*checking,1.3+4.7*checking+1.32*sin(3.*a)+1.3*sin(2*a))+gaze*Vector2(12.,8.)
	directed+=Vector2(-2.5*(curiosity-1.)*checking+1.2*accent,3.2*nod-2.3*accent+3.4*setback)
	var smile:=clampf(.5+.18*br+.31*accent-.44*setback,0.,1.)
	performer.weight=smile
	performer.gaze=directed
	performer.expression="concern" if setback>.13 else "delight"
	performer.turn("head",Vector3(directed.y,directed.x,1.6*br-hello*3.+curiosity*(3.25*checking-3.1*offer)+3.3*setback))
	if performer.bones.has("neck"): performer.turn("neck",Vector3(0.,sin(2*a)*.77,0.))
	performer.expression_rig(a,.42*checking,smile,setback)
	for side in [".l",".r"]:
		var mirror:=1. if side==".l" else -1.
		performer.turn("ear"+side,Vector3(-hello*6.,0.,mirror*(1.5*sin(5.*a+.4*mirror)-3.+offer*4.2*sin(beat*11.-.5*mirror))))
		performer.turn("eye"+side,Vector3(directed.y*.42,directed.x*.45-7.5*(glance-checking),0.))
		performer.turn("wing"+side,Vector3(4.*sin(a*2),-mirror*2.1*sin(3*a),mirror*(1.8*sin(2*a)-2.1)))
	if diadem:
		diadem.transform=unit.rig.get_bone_global_pose(info.joint)*unit.rig.get_bone_global_rest(info.joint).affine_inverse()
		curl.transform=curl_base*Transform3D(Basis.from_euler(Vector3(.018*sin(3*a),.046*sin(2*a),.026*sin(2*a+.5))),Vector3.ZERO)
		for eye in eyes: eye.rotation=Vector3(directed.y*.006,directed.x*.007,0)
	unit.lids.evaluate(seconds,performer)
	shown_time=seconds
	frame_count+=1
	render_target_update_mode=SubViewport.UPDATE_ONCE

static func pivot(center:Vector3,degrees:Vector3) -> Transform3D:
	var r:=Basis.from_euler(degrees*PI/180.)
	return Transform3D(r,center-r*center)

func portrait_head() -> bool:
	var file:="res://assets/regalia/ganesha-portrait.glb"
	for m in unit.puppet.find_children("*","MeshInstance3D",true,false):
		if not unit.lids.is_ancestor_of(m): m.hide()
	diadem=unit.import_glb(file,4,"portrait_head")
	if not diadem: return false
	unit.rig.add_child(diadem)
	curl=diadem.find_child("Curl",true,false)
	if not curl: return false
	curl_base=curl.transform
	for id in ["EyeL","EyeR"]:
		var eye:=diadem.find_child(id,true,false)
		if not eye: return false
		eyes.append(eye)
	for lid in unit.lids.get_children():
		if not lid is MeshInstance3D: continue
		lid.position=Vector3(signf(lid.position.x)*.135,1.49,.300)
		lid.scale=Vector3(.083,.061,.062)
		lid.material_override.set_shader_parameter("pigment",Color("817c8c"))
	info={"retained_triangles":unit.stats.portrait_head.triangles,"removed_triangles":unit.stats.cast.triangles,"joint":unit.lids.head,"portrait_head":FileAccess.get_sha256(file)}
	return true

var fitted:=Vector2i.ZERO
func fit_output(pixels:float,wide:bool,force_hd:bool) -> void:
	# Match the sampled display, independent of frame rate. Leave the
	# actor, costume, field of view, pose clock, shadows and world intact.
	var simple:=unit.detail_level>0
	var width:=1920 if wide and pixels>1504. else 1440 if wide else 1280 if pixels>1024. else 1024 if pixels>768. else 768
	if simple: width=mini(width,960)
	elif force_hd: width=1920
	var next:=Vector2i(width,width*9/16)
	if fitted==next: return
	fitted=next
	size=next
	var full:=fixture.cinematic and (wide or force_hd)
	msaa_3d=Viewport.MSAA_2X if full else Viewport.MSAA_DISABLED
	fixture.environment.ssao_enabled=full
	fixture.environment.glow_enabled=full
	if lens.attributes: lens.attributes.dof_blur_far_enabled=full
	settling=5
	render_target_update_mode=SubViewport.UPDATE_ONCE
