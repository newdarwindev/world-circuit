extends RefCounted
## Editing session for the local 24 fps cue-sheet exchange. Accept a complete
## document in one step, or keep the previous take unchanged.
const Catalog = preload("res://app/catalog.gd")
const Motion = preload("res://app/motion.gd")
const ORIGINAL := "res://takes/owl.godot-cues.json"
const GLASS := ["mock-card",0.65,0.06,0.3,0.3,0.75,1]
const LENSES := {
	"A":{"mm":42,"aim":"eyes","path":"locked"},
	"B":{"mm":70,"aim":"card","path":"desk-slide-v1","focusM":[1.1,.85],"fStop":4}
}
const SCENE_IDS := ["mock-card","studio-browser","camera-two","game","recorded-r1"]
var history: Array[Dictionary] = []
var revision := 0
var slot := ""
var changed := false
var error := ""
var applied := ""
var actor := ""
var extern := false

func setup(test: bool, path: String) -> void:
	slot = path
	if slot.is_empty():
		slot = OS.get_user_data_dir().path_join("checks/director-%d" % OS.get_process_id() if test else "Director")
	if not slot.is_absolute_path() or "://" in slot or slot.begins_with("//"):
		slot = ""

static func bounded(v: Variant, low: float, high: float) -> bool:
	return (v is int or v is float) and is_finite(v) and v>=low and v<=high

static func sequence(v: Variant, count: int, low: float, high: float) -> bool:
	if not v is Array or v.size()!=count: return false
	for x in v:
		if not bounded(x,low,high): return false
	return true

static func known_name(id: Variant) -> bool:
	if not id is String or id.is_empty() or id.length()>72: return false
	for ch in id:
		if not ch in "abcdefghijklmnopqrstuvwxyz0123456789_-": return false
	return true

static func camera_valid(c: Variant) -> bool:
	if not c is Dictionary: return false
	if not bounded(c.get("mm"),18,120) or not c.get("aim") in ["card","eyes"]: return false
	if not c.get("path","locked") in ["locked","desk-slide-v1"]: return false
	if not c.get("ease","smooth") in ["linear","smooth","ease-in","ease-out"]: return false
	if not bounded(c.get("roll",0),-45,45) or not bounded(c.get("fStop",4),1.2,22.): return false
	if not sequence(c.get("focusM",[1.,1.]),2,.1,100.): return false
	for key in ["position","target"]:
		if key in c and not sequence(c[key],3,-100.,100.): return false
	if not bounded(c.get("safeMargin",.05),0,.2) or not bounded(c.get("aspect",1.6),.5,3.): return false
	return true

static func layout_valid(rows: Variant) -> bool:
	if not rows is Array or rows.size()>2 or rows.is_empty(): return false
	var ids := []
	for row in rows:
		if not row is Array or row.size()!=7 or row[0] in ids: return false
		if row[0] not in ["mock-card","program"]: return false
		for idx in range(1,6):
			if not bounded(row[idx],0,1): return false
		if not bounded(row[6],0,8) or row[6]!=floor(row[6]): return false
		if row[3]<=0 or row[4]<=0 or row[1]+row[3]>1 or row[2]+row[4]>1: return false
		if row[0]=="program" and (row[1]!=0 or row[2]!=0 or row[3]!=1 or row[4]!=1 or row[5]!=1 or row[6]!=0): return false
		ids.append(row[0])
	return "program" in ids

static func valid(d: Variant) -> String:
	if not d is Dictionary or d.get("schema")!="godot-cues/1": return "Unknown cue sheet format"
	if not known_name(d.get("take_id")): return "Invalid take name"
	if not sequence(d.get("fps"),2,1,24) or d.fps[0]!=24 or d.fps[1]!=1: return "Expected 24 fps"
	if not sequence(d.get("frame_range"),2,0,192) or d.frame_range[0]!=0 or d.frame_range[1]!=192 or d.get("end_exclusive")!=true: return "Expected frames 0–191"
	if d.get("media_kind")!="synthetic" or d.get("media")!="mock-card": return "Unknown source"
	if not d.get("permission_at_export") is bool: return "Missing output scope"
	if not d.get("fit","contain") in ["contain","cover"]: return "Unknown fit"
	if not layout_valid(d.get("views",[["program",0,0,1,1,1,0],GLASS])): return "View outside the program frame"
	if d.get("camera_space","godot-y-up")!="godot-y-up": return "Unsupported camera space"
	if not d.get("cameras",LENSES) is Dictionary: return "Bad lens table"
	var optics: Dictionary = d.get("cameras",LENSES)
	if optics.size()!=2 or not camera_valid(optics.get("A")) or not camera_valid(optics.get("B")): return "Invalid camera values"
	if not d.get("cuts") is Array or d.cuts.is_empty() or d.cuts.size()>192: return "Missing edit list"
	var cursor := -1
	for cut in d.cuts:
		if not cut is Array or cut.size()!=2 or cut[1] not in ["A","B"]: return "Unknown camera"
		if not bounded(cut[0],0,191) or floor(cut[0])!=cut[0] or cut[0]<=cursor: return "Out of order cut"
		cursor = int(cut[0])
	if d.cuts[0][0]!=0: return "Missing opening camera"
	if not d.get("cues") is Array or d.cues.size()!=192: return "Missing cues"
	var active := 0
	var lead := ""
	for f in 192:
		var row: Variant = d.cues[f]
		if not row is Dictionary or row.get("frame")!=f: return "Invalid frame %d"%f
		if active+1<d.cuts.size() and d.cuts[active+1][0]==f: active+=1
		if row.get("camera")!=d.cuts[active][1]: return "Cut mismatch at frame %d"%f
		if row.get("actor") not in Catalog.ARTISTS: return "Unknown character"
		if f==0: lead=row.actor
		if row.actor!=lead: return "Expected one cast member per take"
		if row.get("pose") not in Motion.POSES or row.get("emotion") not in Motion.EXPRESSIONS: return "Unknown pose or emotion"
		if not bounded(row.get("clip_time"),0,8) or not bounded(row.get("intensity"),0,1): return "Invalid clip time or expression"
		if not bounded(row.get("speed",1),.1,4) or not bounded(row.get("blend_frames",8),0,48): return "Invalid motion settings"
		if row.get("contact","none") not in ["none","table","card"] or row.get("eye_target","eyes") not in ["eyes","desk","card"]: return "Unknown acting target"
		if row.get("root_path","locked") not in ["locked","desk-slide-v1"]: return "Unsupported root path"
		if row.get("media") not in [null,"mock-card"]: return "External media is not part of this format"
		for flag in ["inset","preview_granted","output_granted"]:
			if not row.get(flag) is bool: return "Missing source controls"
		if row.inset and (row.media!="mock-card" or not row.output_granted or not d.permission_at_export): return "Unapproved output cue"
	return ""

func read(path: String) -> Dictionary:
	error = ""
	if path!=ORIGINAL and (not path.is_absolute_path() or "://" in path or not path.ends_with(".godot-cues.json")):
		error = "Select a local .godot-cues.json file"
		return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>524288:
		error = "The cue file is missing or exceeds 512 KiB"
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text())!=OK:
		error = "Invalid cue file"
		return {}
	var d: Variant = parser.data
	error = valid(d)
	if not error.is_empty(): return {}
	if not d.has("views"): d.views=[["program",0,0,1,1,1,0],GLASS.duplicate()]
	if not d.has("fit"): d.fit="contain"
	if not d.has("cameras"): d.cameras=LENSES.duplicate(true)
	return d

func accept(path: String, data: Dictionary) -> void:
	actor = data.cues[0].actor
	history.clear()
	revision += 1
	applied = path
	extern = path!=ORIGINAL
	changed = false

func begin(sheet: Dictionary) -> void:
	if history.size()==16: history.pop_front()
	history.append(sheet.duplicate(true))
	changed = true
	revision+=1

func undo(sheet: Dictionary) -> Dictionary:
	if history.is_empty(): return sheet
	revision += 1
	changed = true
	return history.pop_back()

static func view(sheet: Dictionary) -> Array:
	for row in sheet.get("views",[]):
		if row[0]=="mock-card": return row
	return []

static func segment(sheet: Dictionary, f: int) -> Vector2i:
	var span := Vector2i(0,192)
	for cut in sheet.cuts:
		if cut[0]<=f: span.x = int(cut[0])
		else:
			span.y = int(cut[0])
			break
	return span

func cue(sheet: Dictionary, f: int, key: String, value: Variant) -> void:
	var span := segment(sheet,f)
	begin(sheet)
	for index in range(span.x,span.y):
		var c: Dictionary = sheet.cues[index]
		if key=="emotion" and c.intensity==0 and value!="neutral": c.intensity = .85
		if key=="emotion" and value=="neutral": c.intensity = 0.
		if key=="intensity" and value>0.0 and c.emotion=="neutral": c.emotion="focus"
		c[key] = value
		if key=="pose":
			var at := Motion.POSES.find(value)
			var starts := [0.,2.,5.]
			var durations := [2.,3.,3.]
			c.clip_time = starts[at]+durations[at]*(index-span.x)/float(span.y-span.x)

func cut(sheet: Dictionary, f: int, unit: String) -> void:
	var span := segment(sheet,f)
	begin(sheet)
	if unit=="remove" and f>0 and span.x==f:
		for i in sheet.cuts.size():
			if sheet.cuts[i][0]==f: sheet.cuts.remove_at(i); break
		unit=sheet.cues[f-1].camera
	else:
		if unit=="remove": unit="A"
		if f==span.x:
			for c in sheet.cuts:
				if c[0]==f: c[1]=unit
		else:
			sheet.cuts.append([f,unit])
			sheet.cuts.sort_custom(func(a,b): return a[0]<b[0])
	for i in range(f,span.y): sheet.cues[i].camera=unit

func save(sheet: Dictionary, performer: String) -> String:
	# No save contains a transferable permission. The local reviewer enables
	# a preview again after opening it. Source fixtures stay read-only.
	error = ""
	if slot.is_empty() or DirAccess.make_dir_recursive_absolute(slot)!=OK:
		error = "Could not open the studio folder"
		return ""
	var copy := sheet.duplicate(true)
	var stamp := Time.get_datetime_string_from_system(true).replace(":","").replace("-","").to_lower()
	copy.source_take_id=copy.get("source_take_id",copy.take_id)
	copy.take_id="%s-%s-%03d" % [performer,stamp,revision]
	copy.permission_at_export=false
	for c in copy.cues:
		c.actor = performer
		c.preview_granted = false
		c.output_granted = false
		c.permission = "revoked" if c.media else "not_used"
		c.inset = false
	error = valid(copy)
	if error: return ""
	var file := slot.path_join(copy.take_id+".godot-cues.json")
	if FileAccess.file_exists(file):
		error = "This revision is already saved"
		return ""
	var tmp := file+".tmp"
	var out := FileAccess.open(tmp,FileAccess.WRITE)
	if not out:
		error = "Cannot create a take here"
		return ""
	out.store_string(JSON.stringify(copy,"  "))
	out.flush()
	var result := out.get_error()
	out.close()
	if result!=OK or not FileAccess.file_exists(tmp) or FileAccess.file_exists(file) or DirAccess.rename_absolute(tmp,file)!=OK:
		error = "The take could not be finalized"
		return ""
	changed = false
	applied = file
	return file

func recent() -> String:
	if slot.is_empty() or not DirAccess.dir_exists_absolute(slot): return ""
	var paths := Array(DirAccess.get_files_at(slot))
	paths.sort()
	var newer := -1
	var file := ""
	for name in paths:
		if name.ends_with(".godot-cues.json"):
			var path := slot.path_join(name)
			var modified := FileAccess.get_modified_time(path)
			if modified>=newer:
				newer = modified
				file = path
	return file
