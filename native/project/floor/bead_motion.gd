extends RefCounted
## The same closed path serves a single advance and the continuous gesture.
## Sample by distance so a bead never crowds its neighbours at either wrist.

static var _rest := _loop(0.)
static var _raised := _loop(1.)

# The widest bead must clear either neighbour through the tightest turn.
static func diameter(index: int) -> float:
	if index == 0:
		return .057
	return .045 if index%3 else .047

static func _loop(pull: float) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = .002
	# The left grip stays put. The right grip follows the wrist's inward lift.
	# Extra slack falls into the top span while the lower loop hangs freely.
	var left := Vector3(-.224,.032,.132)
	var right := Vector3(.224-.037*pull,.032+.035*pull,.132)
	var mid := (left.x+right.x)*.5
	var across := Vector3(mid,.014,.136)
	var bottom := Vector3(mid,-.330+.006*pull,.154+.009*pull)
	var enter := Vector3(.085,.080,0.)
	var leave := Vector3(.085,-.080,0.)
	curve.add_point(left,-enter,enter)
	curve.add_point(across,Vector3.LEFT*.09,Vector3.RIGHT*.09)
	curve.add_point(right,-leave,leave)
	curve.add_point(bottom,Vector3.RIGHT*.20,Vector3.LEFT*.20)
	curve.add_point(left,-enter,enter)
	return curve

static func at(u: float, pull: float) -> Vector3:
	var phase := fposmod(u,1.)
	var rest := _rest.sample_baked(phase*_rest.get_baked_length())
	var raised := _raised.sample_baked(phase*_raised.get_baked_length())
	return rest.lerp(raised,pull)
