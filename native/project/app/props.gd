extends RefCounted
## Height above the 780 mm polished table. All items originate in the
## stationery asset. Unused pieces are removed before the first render.
const STYLES := {
	"owl":["Folios","China","Orchids"],
	"eagle":["Tea","Pen","Folios"],
	"ganesha":["Tea","Pen"],
	"bat":["Folios","China","Pen"],
	"cat":["China","Pen","Folios"],
	"lion":["Tea","Pen","Folios"],
	"bear":["Tea","Pen"],
	"otter":["Folios","Pen","Orchids"],
	"panda":["Tea","Folios","Pen"],
	"beetle":["Folios","China","Orchids"],
	"frog":["Orchids","Folios","Pen"],
	"fox":["Tea","Orchids","Folios"],
	"wolf":["China","Pen"],
	"leopard":["Tea","Pen","Orchids"],
	"tiger":["Orchids","Pen","Folios"]
}
const LEFT_STACK := ["owl","bat","frog","panda"]
const SCREEN_TALL := ["panda","frog","otter","fox"]

static func place(actor: String, inventory: Node3D) -> Dictionary:
	var options: Array = STYLES[actor]
	var report := {}
	for node in inventory.find_children("*","MeshInstance3D",true,false):
		var item := node as MeshInstance3D
		var piece := String(item.name)
		if piece not in options:
			item.visible = false
			item.queue_free()
			continue
		var pos := Vector3.ZERO
		var spin := 0.0
		var height := 0.78
		var ratio := 1.0
		match piece:
			"Tea","China":
				pos = Vector3(-1.036,height,0.796)
				spin = 0.32
				ratio = 1.05
				if actor in ["owl","bat"]:
					pos = Vector3(-1.012,height+.118,0.938)
					spin = -.3
					ratio = .84
				if actor in ["beetle","ganesha"]:
					pos = Vector3(0.776 if actor=="beetle" else .104,height,0.914)
					spin = -2.6
				if actor=="panda": pos.z = .625
			"Folios":
				pos = Vector3(-1.061 if actor in LEFT_STACK else 1.158,height,.949)
				spin = .12 if actor in LEFT_STACK else -.33
				ratio = .92
				if actor in SCREEN_TALL and actor not in LEFT_STACK: pos.x = .846
				if actor == "beetle": pos.x = -1.062
			"Pen":
				pos = Vector3(-.432,height,1.004)
				spin = -.165
				if actor=="eagle": pos.x = -.602
				if actor=="ganesha":
					pos.x = -.027
					pos.z = 1.045
				if actor in SCREEN_TALL or actor=="bear": pos.x = .078
			"Orchids":
				pos = Vector3(1.091,height,.938)
				spin = .40
				if actor in SCREEN_TALL: pos.x=.94
				if actor in ["tiger","ganesha","beetle"]: pos = Vector3(-1.17,height,.65)
				ratio = .83
		item.position = pos
		item.rotation.y = spin
		item.scale = Vector3.ONE * ratio
		var count := 0
		for k in item.mesh.get_surface_count():
			count += item.mesh.surface_get_array_index_len(k) / 3
		report[piece] = {"triangles":count,"surfaces":item.mesh.get_surface_count()}
	return report
