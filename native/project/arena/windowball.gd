extends Node3D
## The original sport occupies x,z. The same authoritative ball crosses
## three physical courts. Rebound rules never change with the camera.
const AQUA:=Color("39e8cd")
const GOLD:=Color("ffc765")
const CORAL:=Color("ff685d")
const BOARD:=Color("15223d")
const PEARL:=Color("fff3d9")
const COPPER:=Color("bc7844")
const COURTS:=["canopy","desk","mirror","lantern","cinder","aperture","fold","echo"]
const INK:=[Color("42b989"),Color("ffbe58"),Color("9b91f2"),Color("77baff"),Color("fd6759"),Color("56e5d5"),Color("d387fc"),Color("ffa485")]
const TRIM:=[AQUA,GOLD,CORAL]
var kit
var small:=false
var floor_ink:=ShaderMaterial.new()
var glaze:=ShaderMaterial.new()
var ball:MeshInstance3D
var rail:=[]
var sparks:=[]
var shutters:=[]
var sticks:=[]
var hoops:=[]
var tags:=[]
var strips:=[]
var sides:=[]
var skin:=[]
var server:=0
var previous:=Vector3.INF
var player_motion:=[0.,0.]
var bat_z:=[0.,0.]
var gate:=1
var heat:=0.
var glow:=0.
var hit:=0.
var last_score:=-1
var jump:=0.
var reveal:=0.
var speed:=0.
var course:=-1
var crossing:=0
var challenge:=false
var solo:=true
var stands:Node3D
var stripe:MeshInstance3D
var halo:OmniLight3D
var orbit:=[]
var seats:=[]
var gates:=[]
var front:Node3D
var normal_titles:=[["NORMAL","100% SPEED"],["BANK","+1 REBOUND"],["SLOW","75% SPEED"]]

func setup(host:Node, low:bool)->void:
	kit=host
	small=low
	kit.lens.near=.08
	kit.lens.far=150.
	kit.sky(Color("171744"),Color("ea906a"),Color("173248"))
	kit.sun.position=Vector3(-5.6,8.,2.7)
	kit.sun.look_at(Vector3.ZERO)
	kit.sun.light_color=Color("ffe0c0")
	kit.sun.light_energy=1.66
	kit.rim.light_color=Color("8de4ff")
	kit.rim.light_energy=.96
	kit.environment.fog_density=.007
	var path:="res://arena/amphitheatre.gd"
	if FileAccess.file_exists(path):
		stands=load(path).new()
		add_child(stands)
		stands.setup(kit,small)
	kit.box(self,Vector3(0,-.43,0),Vector3(18.84,.81,7.17),Color("3b2840"),.45,.0,.20)
	kit.box(self,Vector3(0,-.177,0),Vector3(18.89,.173,7.205),COPPER,.69,.06,.081)
	var court:=MeshInstance3D.new()
	var surface:=PlaneMesh.new()
	surface.size=Vector2(18.,6.3)
	court.mesh=surface
	floor_ink.shader=preload("res://arena/court.gdshader")
	floor_ink.set_shader_parameter("team_a",Color("19adc0"))
	floor_ink.set_shader_parameter("team_b",Color("e77969"))
	floor_ink.set_shader_parameter("gold",Color("888bf6"))
	court.material_override=floor_ink
	add_child(court)
	front=Node3D.new()
	add_child(front)
	for i in 3:
		var color:Color=TRIM[i]
		var colx:=(float(i)-1.)*6.
		kit.box(front,Vector3(colx,.31,-3.56),Vector3(5.91,.77,.19),BOARD,.49)
		var strip:MeshInstance3D=kit.box(front,Vector3(colx,.733,-3.56),Vector3(5.8,.056,.19),color,.34,1.1)
		strips.append(strip)
		kit.box(front,Vector3(colx,.031,3.34),Vector3(5.94,.15,.275),BOARD,.36)
		kit.box(front,Vector3(colx,.116,3.34),Vector3(5.94,.025,.073),color,.3,.75)
		var label:Label3D=kit.signboard(front,Vector3(colx-.91,.335,-3.44),normal_titles[i][0],.344,color)
		var sub:Label3D=kit.signboard(front,Vector3(colx+1.01,.335,-3.44),normal_titles[i][1],.193,PEARL)
		label.rotation.x=-.32
		sub.rotation.x=-.32
		tags.append([label,sub])
		for end in [-1.,1.]:
			kit.box(front,Vector3(colx+end*2.77,.32,-3.445),Vector3(.075,.41,.055),color,.35,.18)
	for seat in 2:
		assemble_goal(seat)
		assemble_wicket(seat)
		assemble_bat(seat)
	assemble_ball()

func assemble_goal(i:int)->void:
	var side:=float(i)*2.-1.
	var color:Color=CORAL if i else AQUA
	var x:=side*9.14
	kit.box(self,Vector3(x,-.045,0),Vector3(.33,.147,6.76),BOARD,.34)
	kit.box(self,Vector3(side*8.94,.034,0),Vector3(.08,.051,6.1),color,.4,1.3)
	for end in [-1.,1.]:
		var pt:=Vector3(x,0,end*3.14)
		kit.post(self,pt+Vector3.UP*.70,.093,1.4,COPPER,.68)
		kit.post(self,pt+Vector3.UP*.74,.098,.75,color,.27,.67)
		kit.orb(self,pt+Vector3.UP*1.43,Vector3.ONE*.19,PEARL,.38,.35)
	kit.bar(self,Vector3(x,1.4,-3.14),Vector3(x,1.4,3.14),.029,color,.3,.46)
	kit.box(self,Vector3(x,.66,0),Vector3(.033,1.35,6.14),Color(color,.083),.0,.18,.0)

func assemble_wicket(i:int)->void:
	var x:=(2.*i-1.)*3.
	var color:Color=AQUA if i==0 else CORAL
	var structure:=Node3D.new()
	add_child(structure)
	structure.position.x=x
	sides.append(structure)
	for end in [-1.,1.]:
		var pt:=Vector3(0,0,3.255*end)
		kit.post(structure,pt+Vector3.UP*.13,.19,.26,BOARD,.26)
		kit.post(structure,pt+Vector3.UP*.254,.172,.068,COPPER,.81,.18)
		kit.post(structure,pt+Vector3.UP*1.53,.045,2.53,BOARD,.36)
		kit.post(structure,pt+Vector3.UP*1.56,.052,2.37,color,.22,.45)
		kit.orb(structure,pt+Vector3.UP*2.865,Vector3.ONE*.172,PEARL,.46,.57)
		kit.bar(structure,pt+Vector3(0,2.18,0),pt+Vector3(0,2.86,-end*.65),.045,COPPER,.73,.11)
	kit.bar(structure,Vector3(0,2.86,-3.255),Vector3(0,2.86,3.255),.027,color,.34,.64)
	var film:=MeshInstance3D.new()
	var screen:=QuadMesh.new()
	screen.size=Vector2(6.3,2.85)
	film.mesh=screen
	film.rotation.y=-PI/2.
	film.position=Vector3(0,1.425,0)
	film.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gate_mat:=ShaderMaterial.new()
	gate_mat.shader=preload("res://arena/transfer.gdshader")
	gate_mat.set_shader_parameter("tint",color)
	film.material_override=gate_mat
	structure.add_child(film)
	shutters.append(gate_mat)
	var link:=Node3D.new()
	add_child(link)
	link.position=Vector3(x,.86,(float(i)*2.-1.)*3.)
	kit.hoop(link,Vector3.ZERO,.87,.114,BOARD,.56).rotation.x=PI*.5
	var ring:MeshInstance3D=kit.hoop(link,Vector3.ZERO,.74,.072,color,.65,1.32)
	ring.rotation.x=PI*.5
	gates.append(link)
	link.visible=false

func assemble_bat(i:int)->void:
	var color:Color=CORAL if i else AQUA
	var player:=Node3D.new()
	add_child(player)
	sticks.append(player)
	var wood:MeshInstance3D=kit.box(player,Vector3(0,.44,0),Vector3(.25,.67,1.53),BOARD,.64,.0,.115)
	wood.rotation.z=.085*(-1. if i else 1.)
	kit.box(player,Vector3(0,.78,0),Vector3(.255,.094,1.51),color,.25,1.08)
	kit.box(player,Vector3(0,.12,0),Vector3(.233,.086,1.51),color,.35,.29)
	var face:MeshInstance3D=kit.box(player,Vector3(.142*(-1. if i else 1.),.46,0),Vector3(.046,.56,1.4),color,.34,.52)
	skin.append(face)
	for sign_z in [-1.,1.]:
		kit.post(player,Vector3(0,.445,sign_z*.738),.123,.65,COPPER,.45,.27)
		kit.orb(player,Vector3(0,.75,sign_z*.738),Vector3.ONE*.203,PEARL,.38,.35)
	var circle:MeshInstance3D=kit.hoop(self,Vector3.ZERO,.685,.036,color,.38,.58)
	hoops.append(circle)

func assemble_ball()->void:
	glaze.shader=preload("res://arena/sphere.gdshader")
	glaze.set_shader_parameter("varnish",GOLD)
	ball=kit.orb(self,Vector3.ZERO,Vector3.ONE*.48,GOLD,.32,.45)
	ball.material_override=glaze
	halo=kit.light(self,Vector3.ZERO,Color("ffab52"),.52,2.4)
	if not small:
		for i in 9:
			var size_d:=.197*(1.-float(i)/10.)
			var spark:MeshInstance3D=kit.orb(self,Vector3.ZERO,Vector3.ONE*size_d,GOLD,.14,.69)
			spark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spark.visible=false
			sparks.append(spark)
			orbit.append(Vector3.INF)
	stripe=kit.hoop(self,Vector3.ZERO,.38,.022,PEARL,.22,.69)
	stripe.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func at(uv:Vector2)->Vector3:
	return Vector3((uv.x-.5)*18.,0.,(uv.y-.5)*6.3)

func pick(uv:Vector2,force:bool)->Vector2:
	var world:Vector3=kit.intersect_y(uv,0.)
	if not world.is_finite():return -Vector2.ONE
	var p:=Vector2(.5+world.x/18.,.5+world.z/6.3)
	if force:return p.clamp(Vector2.ZERO,Vector2.ONE)
	return p if p==p.clamp(Vector2.ZERO,Vector2.ONE) else -Vector2.ONE

func captions()->Array:
	if challenge:
		return ["World Circuit","Route the ball through a window. First to three.","W / S  Move     D  Power     Q / E  Window     P  Pause"]
	return ["Three courts  /  "+("CPU" if solo else "Local duel"),"First to five. Bank a rebound through the centre.", "W / S  Move     D  Power     P  Pause" if solo else "Cat  W / S  D      Owl  ↑ / ↓  ←      P  Pause"]

func change_venue(location:int)->void:
	course=location
	for i in 2:
		sides[i].visible=not challenge
		gates[i].visible=challenge
	for i in 3:
		tags[i][0].text=(["NORTH",COURTS[course].to_upper(),"SOUTH"][i] if challenge else normal_titles[i][0])
		tags[i][1].text=(["WINDOW","CIRCUIT","WINDOW"][i] if challenge else normal_titles[i][1])
	floor_ink.set_shader_parameter("circuit",challenge)
	floor_ink.set_shader_parameter("location",INK[location])

func play(view:Dictionary,shot:Dictionary,t:float,dt:float)->void:
	var reading:Dictionary=view.get("sport",{})
	var is_circuit:bool=view.variant=="circuit"
	var location:=maxi(COURTS.find(reading.get("venue","canopy")),0) if is_circuit else 0
	solo=view.variant=="classic-cpu"
	if is_circuit!=challenge or location!=course:
		challenge=is_circuit
		change_venue(location)
	var paddles:=[]
	var players:=[]
	var sphere:=[]
	var port:=0
	for row in view.items:
		match row[0]:
			"paddle":paddles.append(row)
			"cat","owl":players.append(row)
			"ball":sphere=row
			"portal":
				if port>=2:continue
				gates[port].scale=Vector3(1.,1.,1.)*(float(row[3])/124.)
				gates[port].position.y=.86 if row[6]==3. else .65
				port+=1
	if sphere.is_empty() or paddles.size()!=2 or players.size()!=2:return
	var point:=at(Vector2(sphere[1]/1200.,sphere[2]/420.))
	var opening:=not previous.is_finite() or previous.distance_to(point)>3.8 or dt<=0.
	var change:=Vector3.ZERO if opening else point-previous
	var advance:float=clampf(dt,0.,.1)
	var quiet:bool=kit.reduced
	var index:=clampi(int((point.x+9.)/6.),0,2)
	if index!=gate:
		crossing=0 if mini(gate,index)==0 else 1
		glow=1. if not opening and not quiet else 0.
		gate=index
	show_court(point,advance,t,quiet)
	move_ball(point,change,sphere,opening,advance,t,quiet)
	var score:Array=reading.get("score",[0,0])
	var total:=int(score[0]+score[1])
	if last_score>=0 and total!=last_score:reveal=1.
	last_score=total
	reveal=maxf(0.,reveal-advance)
	for i in 2:move_actor(i,players[i],paddles[i],point,t,advance,opening)
	if stands:stands.advance(t if not quiet else 0.,course if challenge else 0,0. if quiet else maxf(reveal,hit*.5))
	previous=point
	interview(point,t,quiet)

func show_court(point:Vector3,dt:float,t:float,quiet:bool)->void:
	glow=maxf(0.,glow-2.86*dt)
	floor_ink.set_shader_parameter("position",Vector2(point.x,point.z))
	floor_ink.set_shader_parameter("zone",gate)
	floor_ink.set_shader_parameter("energy",heat)
	floor_ink.set_shader_parameter("pulse",glow)
	for i in 2:
		shutters[i].set_shader_parameter("quiet",quiet)
		shutters[i].set_shader_parameter("clock",t)
		shutters[i].set_shader_parameter("wave",glow if crossing==i else 0.)
		shutters[i].set_shader_parameter("contact",point.z+3.15)

func move_ball(point:Vector3,change:Vector3,row:Array,reset:bool,dt:float,t:float,quiet:bool)->void:
	var v:=0. if reset else change.length()/maxf(.001,dt)
	speed=lerpf(speed,clampf(v,0.,32.),minf(1.,dt*12.))
	hit=maxf(0.,hit-dt*3.8)
	if not reset and (absf(point.x)>7.46 or absf(point.z)>2.72):hit=1.
	heat=clampf(.1+speed*.03+hit*.43,.0,1.) if not quiet else .0
	var radius:=clampf(float(row[3])*.0075,.215,.348)
	var lift:=maxf(0.,1.-pow(absf(point.x)/8.1,2.))
	var center:=point+Vector3.UP*(radius+.246+lift*.49)
	ball.position=center
	ball.scale=Vector3.ONE*(radius*2./.48)
	ball.rotation=Vector3(-point.z*.54,deg_to_rad(float(row[5])),-point.x*1.64)
	glaze.set_shader_parameter("strength",heat)
	halo.position=center
	halo.light_energy=.44+heat*.56
	stripe.position=point+Vector3.UP*.023
	stripe.scale=Vector3.ONE*(1.+lift*.12)
	for j in range(sparks.size()-1,-1,-1):
		var p:Vector3=center if j==0 else orbit[j-1]
		orbit[j]=Vector3.INF if reset else p
		sparks[j].visible=not quiet and not reset and p.is_finite() and p.distance_to(center)>radius and speed>2.
		if sparks[j].visible:sparks[j].position=p

func move_actor(id:int,row:Array,paddle:Array,point:Vector3,t:float,dt:float,reset:bool)->void:
	var bat:=at(Vector2(float(paddle[1])/1200.,float(paddle[2])/420.))
	var foot:=at(Vector2(float(row[1])/1200.,float(row[2])/420.))
	var toward:=1. if id==0 else -1.
	var pace:=0. if reset else clampf((bat.z-bat_z[id])/maxf(.012,dt),-7.,7.)
	player_motion[id]=0. if reset else lerpf(player_motion[id],pace,minf(dt*16.,1.))
	bat_z[id]=bat.z
	sticks[id].position=bat
	sticks[id].scale.z=float(paddle[4])/106.
	var defend:=clampf(1.-bat.distance_to(point)*.39,0.,1.)
	sticks[id].rotation.z=-toward*.12*defend
	var walk:float=player_motion[id]
	var action:="block" if defend>.34 else "run" if absf(walk)>.31 else "crouch"
	var sight:=Vector3(toward*.88,0.,clampf((point.z-foot.z)*.24+.29,-.62,1.))
	var strength:=clampf(.54+absf(walk)*.09+defend*.25,.5,1.)
	kit.actor("sport"+str(id),str(row[0]),foot,sight,1.94 if id==0 else 2.10,action,t,strength)
	hoops[id].position=foot+Vector3.UP*.033
	hoops[id].scale=Vector3.ONE*(.78+defend*.14)

func interview(point:Vector3,t:float,quiet:bool)->void:
	var lens:Camera3D=kit.lens
	lens.fov=47.
	var eye:=Vector3(.0,9.2,13.9)
	var aim:=Vector3(0.,.51,.07)
	if kit.view_index==1:
		eye=Vector3(1.42,5.22,14.9)
		aim=Vector3(.29,.71,.18)
		lens.fov=50.
	elif kit.view_index==2:
		eye=Vector3(0.,15.7,7.8)
		aim=Vector3(0.,.18,0.)
		lens.fov=44.
	elif not quiet:
		eye.x=.38*sin(.55*t)
		aim.x=point.x*.027
	lens.position=eye
	lens.look_at(aim)
