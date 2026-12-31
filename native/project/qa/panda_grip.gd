extends SceneTree
## Headless floor-rig measurements. Does not capture or rasterize a viewport.

const Kit = preload("res://arena/kit.gd")
const Ensemble = preload("res://floor/ensemble.gd")
const DeckProp = preload("res://floor/deck_prop.gd")
const PandaGrip = preload("res://floor/panda_grip.gd")

var errors: Array[String] = []

func _initialize() -> void:
	measure.call_deferred()

func measure() -> void:
	var totals := {"samples":0,"max_grip_error_mm":0.0,"max_alignment_before_deg":0.0,"max_alignment_after_deg":0.0,"elbow_front_samples":0,"forearm_cross_samples":0}
	for low in [true,false]:
		var kit: Node3D = Kit.new()
		root.add_child(kit)
		kit.start(low)
		var deck: Node3D = DeckProp.new()
		deck.setup(kit,low)
		kit.add_child(deck)
		deck.present("phone",null,"",0.0,false)
		var ensemble: Node3D = Ensemble.new()
		kit.add_child(ensemble)
		ensemble.setup(kit,low)
		await process_frame
		for frame in [0,24,48,72,96,120,144,168]:
			var t := float(frame)/24.0
			ensemble.perform(["panda","eagle"],0,0,"",0.0,t,deck,true)
			var actor: Node3D = ensemble.actors[0]
			var ids: Vector3i = ensemble._limb(actor.aim,"r")
			if ids.x < 0 or ids.y < 0 or ids.z < 0:
				errors.append("Panda right arm chain missing at LOD " + str(low))
				continue
			var rig: Skeleton3D = actor.rig
			rig.force_update_all_bone_transforms()
			var target: Vector3 = deck.to_global(deck.grip(1))
			var wrist_world: Vector3 = rig.to_global(rig.get_bone_global_pose(ids.z).origin)
			var before_error := wrist_world.distance_to(target)
			var before_angle := PandaGrip.alignment_error_degrees(actor,deck)
			var shoulder: Vector3 = deck.to_local(rig.to_global(rig.get_bone_global_pose(ids.x).origin))
			var elbow: Vector3 = deck.to_local(rig.to_global(rig.get_bone_global_pose(ids.y).origin))
			var wrist: Vector3 = deck.to_local(wrist_world)
			var screen_front: Vector3 = deck.to_local(deck.screen_point(Vector2(0.5,0.5)))
			var screen_z: float = screen_front.z
			var elbow_front: bool = elbow.z > screen_z and absf(elbow.x) < deck.screen_width*.5 and absf(elbow.y-deck.screen_center.y) < deck.screen_height*.5
			var crosses := false
			var dz := wrist.z-elbow.z
			if absf(dz) > .00001:
				var q := (screen_z-elbow.z)/dz
				if q >= 0.0 and q <= 1.0:
					var at := elbow.lerp(wrist,q)
					crosses = absf(at.x) < deck.screen_width*.5 and absf(at.y-deck.screen_center.y) < deck.screen_height*.5
			# Re-seeking the same frame may never accumulate an additional roll.
			ensemble.perform(["panda","eagle"],0,0,"",0.0,t,deck,true)
			rig.force_update_all_bone_transforms()
			wrist_world = rig.to_global(rig.get_bone_global_pose(ids.z).origin)
			var after_error := wrist_world.distance_to(target)
			var after_angle := PandaGrip.alignment_error_degrees(actor,deck)
			var grip_error: float = ensemble.grip_metrics().max_error
			var row := {
				"lod":"low" if low else "full",
				"frame":frame,
				"shoulder_prop_local":shoulder,
				"elbow_prop_local":elbow,
				"wrist_prop_local":wrist,
				"wrist_target_error_before_mm":before_error*1000.0,
				"wrist_target_error_after_mm":after_error*1000.0,
				"palm_alignment_before_deg":before_angle,
				"palm_alignment_after_deg":after_angle,
				"elbow_in_front_of_screen":elbow_front,
				"forearm_crosses_screen_rectangle":crosses,
				"ensemble_grip_error_mm":grip_error*1000.0
			}
			print("PANDA FLOOR GRIP ",JSON.stringify(row))
			totals.samples += 1
			totals.max_grip_error_mm = maxf(float(totals.max_grip_error_mm),grip_error*1000.0)
			totals.max_alignment_before_deg = maxf(float(totals.max_alignment_before_deg),before_angle)
			totals.max_alignment_after_deg = maxf(float(totals.max_alignment_after_deg),after_angle)
			totals.elbow_front_samples += 1 if elbow_front else 0
			totals.forearm_cross_samples += 1 if crosses else 0
			if after_error > 0.001:errors.append("Panda changed grip position on seek")
			if after_angle > 1.0:errors.append("Panda palm did not align on seek")
		root.remove_child(kit)
		kit.free()
		await process_frame
	print("PANDA FLOOR SUMMARY ",JSON.stringify(totals)," errors ",errors)
	quit(0 if errors.is_empty() else 1)
