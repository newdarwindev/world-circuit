extends SceneTree
const Acting=preload("res://floor/line_acting.gd")
const Cast=preload("res://arena/runner.gd")
var issues:=[]
var passed:=0
var spans:={}

func _initialize():
	call_deferred("run")

func check(name:String,ok:bool):
	if ok:passed+=1
	else:issues.append(name)

func sample(actor,k:int,packet:Vector4,p:float,quiet:bool,listener:bool=false)->Transform3D:
	Acting.reset_mouth(actor)
	actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",.7,.2)
	Acting.apply(actor,packet,p,listener,1,quiet,actor.artist=="ganesha")
	actor.rig.force_update_all_bone_transforms()
	return actor.rig.get_bone_pose(k)

func run():
	check("empty",Acting.frame("",.5)==Vector4.ZERO)
	check("bad time",Acting.frame("a",NAN)==Vector4.ZERO and Acting.frame("a",-.5)==Vector4.ZERO)
	check("finished",Acting.frame("a",1.)==Vector4.ZERO)
	check("silence",Acting.frame("a",.5,0.).x==0.)
	check("input clamped",Acting.frame("a",.5,10.).x<=1.)
	check("space",Acting.frame("   ",.5).x==0.)
	check("vowel",Acting.frame("aaa",.5).x>Acting.frame("bbb",.5).x)
	check("round",Acting.frame("ooo",.5).y>Acting.frame("aaa",.5).y)
	check("caption cues"," ".join(Acting.BEATS)==Acting.NOTES)
	var shape:=Acting.frame("aaa",.5,.96)
	for lite in [false,true]:
		for name in ["lion","eagle","ganesha","bear","cat","owl"]:
			var actor:=Cast.new()
			root.add_child(actor)
			check("import "+name,actor.prepare(name,lite))
			var key:String={"eagle":"bill","owl":"bill","ganesha":"neck","bear":"jaw"}.get(name,"face.chin")
			var k:int=actor.aim.bones[key]
			var first:=sample(actor,k,Vector4.ZERO,.5,false)
			var second:=sample(actor,k,shape,.5,false)
			var quiet:=sample(actor,k,shape,.5,true)
			var delta:float=first.basis.get_rotation_quaternion().angle_to(second.basis.get_rotation_quaternion())
			var reduced:float=first.basis.get_rotation_quaternion().angle_to(quiet.basis.get_rotation_quaternion())
			var label:=str(name)+("/low" if lite else "/full")
			spans[label]=[rad_to_deg(delta),rad_to_deg(reduced)]
			check(label+" moves",delta>.005 and delta<.32)
			check(label+" quiet",reduced<delta*.55)
			var repeat:Transform3D=second
			for i in 18:repeat=sample(actor,k,shape,.5,false)
			check(label+" stable",repeat.is_equal_approx(second))
			check(label+" neutral",sample(actor,k,Vector4.ZERO,.5,false).is_equal_approx(first))
			var head:int=actor.aim.bones.head
			var actor_head:=sample(actor,head,shape,.77,false)
			var audience_head:=sample(actor,head,shape,.77,false,true)
			check(label+" listening",actor_head.basis.get_rotation_quaternion().angle_to(audience_head.basis.get_rotation_quaternion())>.04)
			actor.free()
	print("LINE_ACTING ",JSON.stringify({"checks":passed,"issues":issues,"angle_degrees":spans}))
	quit(1 if issues else 0)
