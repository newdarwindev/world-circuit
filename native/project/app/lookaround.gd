extends SubViewport
## Fixed optical centre. Room A–D keep their own full 3D parallax.
var artist:=""
var picture:ColorRect
var projector:=ShaderMaterial.new()
var aim:=Vector2.ZERO
var field:=68.
var dragging:=false
var pinned:=Vector2.ZERO
var yaw_from:=Vector2.ZERO
var tall:=false
var lite:=false

func _init()->void:
	disable_3d=true
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED

func prepare(who:String,phone:bool,low:bool)->bool:
	if artist==who and lite==low and tall==phone:return true
	var file:="res://skies/"+who+".jpg"
	if not FileAccess.file_exists(file):return false
	var source:=Image.load_from_file(file)
	if not source or source.get_size()!=Vector2i(4096,2048):return false
	artist=who
	lite=low
	tall=phone
	if not picture:
		picture=ColorRect.new()
		projector.shader=Shader.new()
		projector.shader.code=FileAccess.get_file_as_string("res://app/lookaround.gdshader")
		picture.material=projector
		add_child(picture)
	if lite:source.resize(1536,768,Image.INTERPOLATE_LANCZOS)
	source.generate_mipmaps()
	projector.set_shader_parameter("panorama",ImageTexture.create_from_image(source))
	compose(false)
	center()
	return true

func compose(big:bool)->void:
	var next:=Vector2i(960,540) if lite else Vector2i(1920,1080) if big else Vector2i(1120,630)
	if tall and not big: next=Vector2i(540,940)
	if size!=next:
		size=next
		picture.size=size
		draw_angle()

func center()->void:
	dragging=false
	view(Vector2.ZERO,68.)

func draw_angle()->void:
	var half:=tan(deg_to_rad(field)*.5)
	projector.set_shader_parameter("orientation",Basis.from_euler(Vector3(aim.y,-aim.x,0.)))
	projector.set_shader_parameter("half_view",Vector2(half*size.aspect(),half))
	render_target_update_mode=SubViewport.UPDATE_ONCE

func view(angle:Vector2,fov:float)->void:
	aim.x=wrapf(angle.x,-PI,PI)
	aim.y=clampf(angle.y,-PI*.5,PI*.5)
	field=clampf(fov,34.,95.)
	draw_angle()

func begin(uv:Vector2)->void:
	dragging=true
	pinned=uv
	yaw_from=aim

func move(uv:Vector2)->void:
	if not dragging:return
	var span:=2.*tan(deg_to_rad(field)*.5)
	view(yaw_from+(uv-pinned)*Vector2(-size.aspect(),1.)*span,field)

func key(code:int)->bool:
	match code:
		KEY_LEFT, KEY_RIGHT: view(aim+Vector2(.204 if code==KEY_RIGHT else -.204,0.),field)
		KEY_UP, KEY_DOWN: view(aim+Vector2(0.,.157 if code==KEY_UP else -.157),field)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: view(aim,field-6.)
		KEY_MINUS, KEY_KP_SUBTRACT: view(aim,field+6.)
		KEY_0, KEY_HOME: center()
		_:return false
	return true
