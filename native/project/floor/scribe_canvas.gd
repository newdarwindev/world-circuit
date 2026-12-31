extends Control
## The pen and the live ink share one seekable path through the spoken note.

const INK := Color("16385d")
const DIM := Color("657077")
const PAPER := Color("eee4ce")

# Fractions of the writing take. Finish A on "listen", make the arrow during
# "draw the handoff", and start B on "leave". Gaps are pen-up moves.
const START := [0.0, .202, .292, .494, .61, .832]
const END := [.163, .25, .462, .556, .832, 1.0]
const STEPS := 40

class PenPose:
	var stroke := 0
	var fraction := 0.0
	var progress := 0.0
	var uv := Vector2.ZERO
	var pressure := 0.0
	var lift := 0.0

var progress := 0.0
var completed_strokes := 0
var active_point := Vector2(.22, .64)
var _strokes: Array[PackedVector2Array] = []
var _fraction := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in START.size():
		var line := PackedVector2Array()
		for j in STEPS + 1:
			line.append(_path(i, float(j) / STEPS))
		_strokes.append(line)

func _path(i: int, f: float) -> Vector2:
	# Ease to a stop at the apex, the arrow point and the turn atop the stem.
	match i:
		0:
			var apex := Vector2(.26, .41)
			if f < .5:
				return Vector2(.22, .64).lerp(apex, smoothstep(0., .5, f))
			return apex.lerp(Vector2(.30, .64), smoothstep(.5, 1., f))
		1:
			return Vector2(.238, .535).lerp(Vector2(.282, .535), smoothstep(0., 1., f))
		2:
			var point := Vector2(.655, .535)
			if f < .8:
				return Vector2(.34, .535).lerp(point, smoothstep(0., .8, f))
			return point.lerp(Vector2(.622, .495), smoothstep(.8, 1., f))
		3:
			return Vector2(.655, .535).lerp(Vector2(.622, .575), smoothstep(0., 1., f))
		4:
			if f < .4:
				return Vector2(.72, .64).lerp(Vector2(.72, .41), smoothstep(0., .4, f))
			return _bowl(.41, .52, .80, smoothstep(.4, 1., f))
		_:
			return _bowl(.52, .64, .807, smoothstep(0., 1., f))

func _bowl(top: float, bottom: float, right: float, f: float) -> Vector2:
	var mid := (top + bottom) * .5
	if f < .5:
		return Vector2(.72, top).bezier_interpolate(Vector2(.764, top),
				Vector2(right, top), Vector2(right, mid), f * 2.)
	return Vector2(right, mid).bezier_interpolate(Vector2(right, bottom),
			Vector2(.764, bottom), Vector2(.72, bottom), f * 2. - 1.)

func _pressure(i: int, f: float) -> float:
	var weight := smoothstep(0., .13, f) * (1. - smoothstep(.84, 1., f))
	if i == 0:
		return weight * lerpf(.64, 1., smoothstep(.44, .61, f))
	if i == 1 or i == 3:
		return weight * .68
	return weight * (.81 + .16 * sin(f * PI))

func sample(value: float) -> PenPose:
	var pose := PenPose.new()
	var p := clampf(value, 0., 1.) if is_finite(value) else progress
	for i in START.size():
		if p > END[i]:
			continue
		if p < START[i]:
			var t := inverse_lerp(END[i - 1], START[i], p)
			pose.stroke = i - 1
			pose.fraction = 1.
			pose.progress = END[i - 1]
			pose.uv = _strokes[i - 1][-1].lerp(_strokes[i][0], smoothstep(0., 1., t))
			pose.lift = 16. * t * t * (1. - t) * (1. - t)
		else:
			pose.stroke = i
			pose.fraction = inverse_lerp(START[i], END[i], p)
			pose.progress = p
			var cursor := pose.fraction * STEPS
			var j := mini(floori(cursor), STEPS - 1)
			pose.uv = _strokes[i][j].lerp(_strokes[i][j + 1], cursor - j)
			pose.pressure = _pressure(i, pose.fraction)
		break
	return pose

func set_progress(value: float) -> void:
	commit_pose(sample(value))

func commit_pose(pose: PenPose) -> void:
	# The end of the visible line stays put as the pen moves to the next mark.
	if progress == pose.progress:
		return
	progress = pose.progress
	_fraction = pose.fraction
	completed_strokes = pose.stroke + int(_fraction >= 1.)
	active_point = _strokes[pose.stroke][-1] if pose.lift > 0. else pose.uv
	queue_redraw()

func tip_uv() -> Vector2:
	return active_point

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO,size),PAPER)
	# A warm writing surface, light guide rules, and a quiet header band.
	draw_rect(Rect2(0.0,0.0,w,h*.145),Color("203a50"))
	draw_rect(Rect2(0.0,h*.145,w,h*.008),Color("c08c4b"))
	var font: Font = ThemeDB.fallback_font
	if font:
		draw_string(font,Vector2(w*.055,h*.093),"FIELD NOTES   /   STUDIO CALL",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.042),Color("f3ddb2"))
		draw_string(font,Vector2(w*.055,h*.255),"HANDOFF SEQUENCE",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.033),Color("37515b"))
		draw_string(font,Vector2(w*.055,h*.83),"LISTEN   /   DISTILL   /   FOLLOW THROUGH",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.025),DIM)
	for row in range(3):
		var y := h*(.315+row*.145)
		draw_line(Vector2(w*.055,y),Vector2(w*.945,y),Color("c9bdab"),1.0,true)
	draw_line(Vector2(w*.065,h*.72),Vector2(w*.935,h*.72),Color("d0c2ae"),1.0,true)
	for i in completed_strokes:
		_draw_stroke(i, 1.)
	if completed_strokes < _strokes.size() and _fraction < 1.:
		_draw_stroke(completed_strokes, _fraction)

func _draw_stroke(i: int, fraction: float) -> void:
	# Each stroke has separate round joins. Width depends on the pressure at
	# that point of the take, so old marks keep their weight on a seek.
	var path := _strokes[i]
	var cursor := fraction * STEPS
	for j in ceili(cursor):
		var a := path[j] * size
		var b := path[j + 1] * size if j + 1 <= cursor else active_point * size
		var width := size.y * lerpf(.0065, .014, _pressure(i, (j + .5) / STEPS))
		draw_line(a, b, INK, width, true)
		draw_circle(a, width * .5, INK, true, -1., true)
		if j + 1 >= cursor:
			draw_circle(b, width * .5, INK, true, -1., true)
