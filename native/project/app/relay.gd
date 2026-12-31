extends RefCounted
## Size the second 3D camera in projected pixels, never from measured speed.
## Keep an exact 16:9 image. The outer monitor and pointer transform are stable.
const SIZES:=[448,640,816,1024,1280,1440,1600,1920]
var chosen:=-1
var small_world:Environment
var host:Environment
var live_artist:=""

func choose(px:float,low:bool,wide:bool)->int:
	var hi:=816 if low else 1920
	var want:=maxf(0.,px)
	var candidate:=hi
	for value:int in SIZES:
		if value>hi:break
		if value>=want*(1. if wide else 1.08):
			candidate=value
			break
	if chosen>0 and candidate!=chosen and chosen<=hi:
		# A small camera move across a threshold must not keep reallocating.
		if candidate>chosen and want<=chosen*.99:return chosen
		if candidate<chosen and SIZES.find(chosen)==SIZES.find(candidate)+1 and want>candidate*.83:return chosen
	chosen=candidate
	return candidate

func fit(stage,rect:Rect2)->void:
	var source:SubViewport=stage.alternate
	if source.render_target_update_mode==SubViewport.UPDATE_DISABLED:return
	var wide:bool=stage.view_mode in ["screen","split"] and not stage.board.enabled
	var pixels:=minf(rect.size.x,rect.size.y*16./9.)
	if stage.board.enabled:
		var ink:Rect2=stage.board.inks.get("camera",Rect2(0,0,480,270))
		pixels=ink.size.x
	elif stage.view_mode=="cinema":
		pixels*=.56
	elif not wide:
		var a:Vector2=stage.device.position_on_screen(stage.program,Vector2(0.,.5))
		var b:Vector2=stage.device.position_on_screen(stage.program,Vector2(1.,.5))
		pixels=a.distance_to(b)
	var width:=choose(pixels,stage.lite,wide)
	if width!=source.size.x:
		source.size=Vector2i(width,width*9/16)
	if not stage.lite and not wide and width<=816:
		if not small_world or host!=stage.lights.environment or live_artist!=stage.artist:
			host=stage.lights.environment
			live_artist=stage.artist
			small_world=host.duplicate()
			small_world.ssao_enabled=false
			small_world.glow_enabled=false
		stage.camera_two.environment=small_world
	else:stage.camera_two.environment=null
