extends SceneTree
## T-OW-21 - a yard set close, picked by name, and one block from above. UW_CITY=LA|NY, UW_CAPTURE_DIR,
## UW_SHOTS=pool,cookout,... or above. Renderer: Tools/godot_phase8_capture.sh --renderer fwdplus.
const LEAD := {"pool": "SM_LA_Pool", "cookout": "SM_LA_Grill", "garden": "SM_LA_RaisedBed", "laundry": "SM_LA_Clothesline", "hoop": "SM_LA_Hoop",
	"tyres": "SM_LA_TirePile", "containers": "SM_LA_Container", "wall": "SM_LA_ACUnit", "fence": "SM_LA_WoodFence", "bush": "SM_LA_Bush",
	"tree": "SM_Veg_PlaneTree_01", "pallets": "SM_Prop_Pallet"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := "NY" if OS.get_environment("UW_CITY") == "NY" else "LA"
	var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	for layer in w.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	w.add_child(cam)
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	w.player.visible = false
	for shot in OS.get_environment("UW_SHOTS").split(",", false):
		var above := shot == "above"
		var piece: String = LEAD.get(shot, "SM_LA_Pool")
		for y: Dictionary in WorldLayout.data().yards:
			var c := WorldLayout.v3(y.pos)
			if not above and shot not in ["wall", "fence", "bush", "tree"] and not (y.sets as Array).has(shot):
				continue
			w.player.global_position = c + Vector3(0, 0.3, 0)
			for i in 30:
				await physics_frame
			var began := Time.get_ticks_msec()
			while not streamer.pending.is_empty() and Time.get_ticks_msec() - began < 30000:
				await process_frame
			var from := c + Vector3(24, 34, 30)
			var to := c
			if not above:
				var target: Node3D = null
				for p: Node3D in (streamer.loaded[WorldLayout.cell_of(c)] as Node3D).get_node("Props").get_children():
					if p.scene_file_path.ends_with(piece + ".glb") and p.global_position.distance_to(c) < (45.0 if shot == "tree" else 30.0) and p.position.y < 1.0:
						target = p
						break
				if target == null:
					continue
				to = target.global_position + Vector3(0, 3.0 if shot == "tree" else 0.7, 0)
				var best := -1.0                    # the side from which one sees most of it
				for k in 16:
					var d := Vector3(0, 0, 1).rotated(Vector3.UP, target.global_rotation.y + (k - 8) * TAU / 16.0)
					var reach := 12.0 if shot == "tree" else 6.5
					var hit := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3(0, 1.2, 0) + d * 1.5, to + Vector3(0, 1.2, 0) + d * reach, 1))
					var free: float = reach if hit.is_empty() else (hit.position as Vector3).distance_to(to)
					free += 0.6 * d.dot(Vector3(0, 0, 1).rotated(Vector3.UP, target.global_rotation.y))
					if free > best:
						best = free
						from = to + d * (minf(free, reach) - 0.5) + Vector3(0, 1.0, 0)
			cam.global_position = from
			cam.look_at(to)
			cam.make_current()
			for i in 40:
				await process_frame
			root.get_texture().get_image().save_png(OS.get_environment("UW_CAPTURE_DIR").path_join("%s_%s.png" % [city, shot]))
			print("[YARDS] ", city, " ", shot, " ", y.id)
			break
	quit()
