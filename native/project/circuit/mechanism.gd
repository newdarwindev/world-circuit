extends RefCounted
## A wind-up display model. These actions are ornamental and have no access
## to the run, the camera samples or the progression journal.
const LINKS := [["Leap"],["Parcel"],["Rule1","Rule2","Rule3"],["Lens"],["Flame"],["Ball"],["Compass"],["Mimic","Strings"]]
var screws := []
var slot := -1
var elapsed := 0.0

func bind(which: int, display: Node3D) -> bool:
	screws.clear()
	slot=which
	elapsed=0.
	for label in LINKS[slot]:
		var part:=display.find_child(label,true,false) as Node3D
		if part: screws.append([part,part.transform])
	return screws.size()==LINKS[slot].size()

func reset() -> void:
	for row in screws:
		if is_instance_valid(row[0]): row[0].transform=row[1]

func step(delta: float, still: bool) -> void:
	if slot<0 or screws.size()!=LINKS[slot].size(): return
	if still:
		reset()
		return
	elapsed=fposmod(elapsed+delta,24.)
	var t:=TAU*elapsed/8.
	for i in screws.size():
		var obj:Node3D=screws[i][0]
		if not is_instance_valid(obj): return
		var ref:Transform3D=screws[i][1]
		obj.transform=ref
		match slot:
			0:
				# A short ballistic hop, with a crouch at the contact.
				var cycle:=fposmod(elapsed+.3,2.)
				var u:=clampf((cycle-.30)/.80,0.,1.)
				var lift:=4.*u*(1.-u)
				var squat:=maxf(0.,1.-minf(absf(cycle-.25),absf(cycle-1.14))/.15)
				obj.position.y+=.225*lift-.023*squat
				obj.position.x-=.19*lift
				obj.position.z+=.064*sin(TAU*u)
				obj.rotation.x=-.22*sin(TAU*u)+.054*squat
				obj.rotation.z=.14*lift
			1:
				var belt:=sin(t*3.)
				obj.position.x+=.102*belt
				obj.position.y+=.048*absf(sin(t*6.))
				obj.rotation.z=-.08*belt
			2:
				var w:=t*2.+i*TAU/3.
				obj.position.y+=.063*sin(w)
				obj.rotation.y=.26*sin(w)
				obj.rotation.z=.06*cos(w)
			3:
				obj.rotation.y=.5*sin(2.*t)
				obj.rotation.x=.07*sin(4.*t)
			4:
				var height:=.94+.24*sin(7.*t)+.15*sin(12.*t)
				obj.scale=Vector3(1./sqrt(height),height,1./sqrt(height))
				obj.rotation.z=.12*sin(t*4.)
			5:
				var v:=fposmod(elapsed,1.6)/.80
				var u:=v if v<1. else 2.-v
				obj.position=Vector3(-.36+u*.72,.68+.28*4.*u*(1.-u),.24-u*.39)
				obj.rotation.z=-TAU*u
				obj.rotation.x=TAU*t/PI
			6:
				obj.rotation.y=2.*t
				obj.rotation.z=.23*sin(3.*t)
				obj.position.y+=.025*sin(3.*t)
			7:
				var dance:=.063*sin(4.*t)+.016*sin(8.*t)
				if i==0:
					obj.position.y+=dance
					obj.rotation.z=.064*cos(2.*t)
				else:
					# Keep the strings attached to the top crosspiece.
					obj.scale.y=maxf(.6,1.-dance/.39)
