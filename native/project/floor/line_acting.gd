extends RefCounted
## Applied to the original skeleton after posing. No transcripts, sound, or
## phoneme lists are stored. The silent path estimates mouth shapes from text.

const NOTES := "First, listen. Then draw the handoff. Leave a clear next step."
const BEATS := ["First, listen.","Then draw the handoff.","Leave a clear next step."]

static func notes_caption(p:float)->String:
	return BEATS[0 if p<.25 else 1 if p<.61 else 2]

static func _shape(glyph:String)->Vector3:
	if glyph in [" ","\n","\t",",",".","!","?",";",":","–","—","…"]:return Vector3.ZERO
	if glyph in ["p","b","m"]:return Vector3(.02,.02,.1)
	if glyph in ["w","o","u"]:return Vector3(.68,1.,.02)
	if glyph in ["a","e","y"]:return Vector3(1.,.01,.72)
	if glyph in ["i","s","z","j"]:return Vector3(.35,0.,.85)
	if glyph in ["f","v","t","l","d","k"]:return Vector3(.31,.04,.25)
	return Vector3(.42,.04,.15)

static func frame(line:String,p:float,level:float=-1.)->Vector4:
	if line.is_empty() or p<0. or p>=1. or not is_finite(p):return Vector4.ZERO
	var n:=line.length()
	var index:=p*n
	var i:=clampi(floori(index),0,n-1)
	var amount:=index-i
	# Anticipate the next vowel. Only three characters are needed, even for
	# a long local exercise with several pages of text.
	var current:=_shape(line[i].to_lower())
	var left:=_shape(line[i-1].to_lower()) if i else Vector3.ZERO
	var right:=_shape(line[i+1].to_lower()) if i+1<n else Vector3.ZERO
	var raw:=left.lerp(current,.5+.5*smoothstep(0.,.43,amount)) if amount<.50 else current.lerp(right,.5*smoothstep(.5,1.,amount))
	var envelope:=smoothstep(0.,minf(.4,.6/n),p)*(1.-smoothstep(1.-minf(.35,.7/n),1.,p))
	var stress:=(.58+.42*absf(sin(index*.88+.16)))*envelope
	var jaw:=raw.x*stress
	if is_finite(level) and level>=0.:jaw=clampf(level,0.,1.)*(.73+.27*raw.x)
	return Vector4(jaw,raw.y*jaw,raw.z*jaw,stress)

static func reset_mouth(actor)->void:
	if not actor or not actor.prepared:return
	var aim=actor.aim
	for key in ["jaw","bill","face.chin","face.snout"]:
		if not aim.bones.has(key):continue
		var k:int=aim.bones[key]
		var rest:Transform3D=aim.rest[k]
		actor.rig.set_bone_pose_rotation(k,rest.basis.orthonormalized().get_rotation_quaternion())

static func apply(actor,packet:Vector4,p:float,listener:bool,side:int,quiet:bool=false,writing:bool=false)->void:
	if not actor or not actor.prepared:return
	var rig=actor.aim
	var movement:=.28 if quiet else 1.
	var weight:=smoothstep(0.,.08,p)*(1.-smoothstep(.91,1.,p))
	if listener:
		# Listen across the set and nod near the end of the line.
		var nod:=smoothstep(.66,.77,p)*(1.-smoothstep(.77,.88,p))
		var sign_x:=1. if side==0 else -1.
		rig.turn("neck",Vector3(1.7*nod,sign_x*7.*weight,-1.3*sign_x*weight)*movement)
		rig.turn("head",Vector3(3.4*nod,sign_x*5.*weight,1.5*sign_x*nod)*movement)
		rig.expression_rig(TAU*p,.42*weight,.23*nod,.11*weight)
		return
	var mouth:=packet.x*movement
	var throat:=movement*(.3*packet.w+.7*packet.x)
	rig.expression_rig(TAU*3.*p,.12*weight,.22*packet.z,.06*packet.y)
	if rig.bones.has("face.chin"):
		rig.offset_feature("face.chin",Vector3(0,-.030*mouth,-.009*mouth))
		rig.offset_feature("face.snout",Vector3(0,.003*mouth,.009*packet.y*movement))
		for pair in [["l",-1.],["r",1.]]:
			rig.offset_feature("face.corner."+str(pair[0]),Vector3(float(pair[1])*(.012*packet.z-.010*packet.y),.003*packet.z-.009*packet.x,.004*packet.y)*movement)
	rig.turn("jaw",Vector3(9.*mouth,0.,0.))
	rig.turn("bill",Vector3(13.*mouth,0.,0.))
	rig.turn("face.chin",Vector3(-5.*mouth,0.,0.))
	# Leave the trunk to the pen solver. Add neck movement before that solve.
	rig.turn("neck",Vector3((1.1 if writing else 2.1)*throat,0.,-.62*throat))
	if not writing:rig.turn("head",Vector3(.8*throat,1.2*sin(TAU*p)*weight*movement,.83*throat))
