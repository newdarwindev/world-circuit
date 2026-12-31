extends SceneTree
const Lava = preload("res://arena/lava.gd")
class FakeKit:
 extends Node3D
 var lens := Camera3D.new()
 var envnode := WorldEnvironment.new()
 var actors := {}
 func _init():
  add_child(lens)
  add_child(envnode)
  var env=Environment.new(); env.background_mode=Environment.BG_COLOR; envnode.environment=env
 func mat(color:Color,metal:=0.0,glow:=0.0)->StandardMaterial3D:
  var m=StandardMaterial3D.new();m.albedo_color=color;m.metallic=metal;m.emission_enabled=glow>0;m.emission=color;m.emission_energy_multiplier=glow;return m
 func box(parent:Node,at:Vector3,size:Vector3,color:Color,metal:=0.0,glow:=0.0,bevel:=.035)->MeshInstance3D:
  var n=MeshInstance3D.new();var m=BoxMesh.new();m.size=size;n.mesh=m;n.position=at;n.material_override=mat(color,metal,glow);parent.add_child(n);return n
 func orb(parent:Node,at:Vector3,size:Vector3,color:Color,metal:=0.0,glow:=0.0)->MeshInstance3D:
  var n=MeshInstance3D.new();var m=SphereMesh.new();m.radial_segments=12;m.rings=6;n.mesh=m;n.position=at;n.scale=size;n.material_override=mat(color,metal,glow);parent.add_child(n);return n
 func post(parent:Node,at:Vector3,radius:float,length:float,color:Color,metal:=0.0)->MeshInstance3D:
  var n=MeshInstance3D.new();var m=CylinderMesh.new();m.top_radius=radius;m.bottom_radius=radius;m.height=length;n.mesh=m;n.position=at;n.material_override=mat(color,metal);parent.add_child(n);return n
 func bar(parent:Node,a:Vector3,b:Vector3,radius:float,color:Color,metal:=0.0)->MeshInstance3D:
  var n=post(parent,(a+b)*.5,radius,a.distance_to(b),color,metal);n.look_at(b,Vector3.UP);return n
 func hoop(parent:Node,at:Vector3,radius:float,tube:float,color:Color,metal:=0.0,glow:=0.0)->MeshInstance3D:
  var n=MeshInstance3D.new();var m=TorusMesh.new();m.inner_radius=radius-tube;m.outer_radius=radius+tube;m.rings=16;m.ring_segments=6;n.mesh=m;n.position=at;n.material_override=mat(color,metal,glow);parent.add_child(n);return n
 func sky(a:Color,b:Color,c:Color): pass
 func actor(slot:String,name_id:String,feet:Vector3,facing:Vector3,height:float,action:String,t:float,strength:=1.0)->Node3D:
  if not actors.has(slot):
   var n=Node3D.new();add_child(n);actors[slot]=n
  var n:Node3D=actors[slot];n.position=feet;return n
func _initialize(): run.call_deferred()
func run():
 var parsed=JSON.parse_string(FileAccess.get_file_as_string("res://screenings/world-anarchy.json"))
 if parsed==null or parsed.frames.is_empty(): push_error("missing board proof");quit(2);return
 var shot:Dictionary=parsed.frames[0][2]
 for low in [false,true]:
  var host=FakeKit.new();root.add_child(host)
  var lava=Lava.new();lava.setup(host,low)
  for suffix in ["archive-perch","lantern-ruins","glacier-workshop","floating-garden"]:
   var view:Dictionary=shot.board.duplicate(true);view.variant="floor-is-lava-"+suffix
   lava.play(view,shot,0.0,.016)
   var draws=0
   for node in lava.find_children("*","MeshInstance3D",true,false):
    if node.is_visible_in_tree(): draws+=1
   print("LAVA_SCENE low=",low," room=",suffix," visible_meshes=",draws)
  var p=Vector2(.37,.63);var q=lava.pick(Vector2(.5,.5),false)
  print("LAVA_SMOKE low=",low," items=",shot.board.items.size()," center=",q," at=",lava.at(p)," shader=",lava.lava_material.shader!=null)
 quit(0)
