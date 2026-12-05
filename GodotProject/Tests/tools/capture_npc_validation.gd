extends SceneTree
## T-ART-06 NPC Validation Captures
## 8 NPCs x 3 clips (Idle/Walk/Aim_Pistol_Idle) under gameplay lighting
## UW_CAPTURE_DIR=/abs/out Tools/godot_phase8_capture.sh --renderer compat --res 1920x1080 --fixed-fps 30 --script res://Tests/tools/capture_npc_validation.gd

const NPC_SCENE := "res://Scenes/NPC/PT_NPC_Gunman.tscn"
const CLIPS := ["A_Humanoid_Idle", "A_Humanoid_Walk", "A_Humanoid_Aim_Pistol_Idle"]

# 8 Lane-L4 NPCs from our roster
const NPC_IDS := [
	"SK_NPC_Marco",
	"SK_NPC_Cartel_A",
	"SK_NPC_Cartel_B",
	"SK_NPC_Civilian_Female",
	"SK_NPC_Civ_Kit",
	"SK_NPC_Civilian_C",
	"SK_NPC_Cop_LA",
	"SK_NPC_Sam"
]

func _initialize():
	_run()

func frames(n: int):
	for i in range(n):
		await process_frame

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var r := _find_animation_player(c)
		if r:
			return r
	return null

func _run():
	var out_dir = OS.get_environment("UW_CAPTURE_DIR")
	if out_dir.is_empty():
		out_dir = "/tmp/npc_validation"
	DirAccess.make_dir_recursive_absolute(out_dir)
	
	var stage = Node3D.new()
	root.add_child(stage)
	
	# Simple directional light (midday sun equivalent)
	var sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 3.0
	sun.light_angular_distance = 0.53
	sun.rotation_deg = Vector3(-50, 30, 0)
	stage.add_child(sun)
	
	# WorldEnvironment for tonemap (simple clear color background)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = 0  # BACKGROUND_CLEAR_COLOR
	env.background_color = Color(0.5, 0.6, 0.7)
	we.environment = env
	stage.add_child(we)
	
	# Ground plane
	var ground = MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(80, 80)
	var gm = StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	ground.material_override = gm
	stage.add_child(ground)
	
	# Instantiate all 8 NPCs in a grid line
	var npcs = []
	for i in range(NPC_IDS.size()):
		var id = NPC_IDS[i]
		var npc = (load(NPC_SCENE) as PackedScene).instantiate()
		var model_path = "res://Assets/Characters/%s/%s.glb" % [id, id]
		if ResourceLoader.exists(model_path):
			var vis = npc.get_node("Pose/Visual/CharacterVisual")
			vis.model_scene = load(model_path) as PackedScene
		else:
			print("[NPC_VAL][WARN] GLB not found: %s" % model_path)
		
		# Disable AI for clean poses
		if npc.has_node("Pose"):
			var pose = npc.get_node("Pose")
			pose.process_mode = Node.PROCESS_MODE_DISABLED
		npc.process_mode = Node.PROCESS_MODE_DISABLED
		
		# Position in grid (2.5m spacing, centered)
		npc.position = Vector3(i * 2.5 - 8.75, 0, 0)
		stage.add_child(npc)
		npcs.append([npc, id])
	
	await frames(30)  # idle settle
	
	# For each clip: play on all NPCs, settle, capture PER NPC
	for clip in CLIPS:
		# Start clip on all NPCs
		for pair in npcs:
			var npc = pair[0]
			var id = pair[1]
			var vis = npc.get_node("Pose/Visual/CharacterVisual")
			var ap = _find_animation_player(vis)
			if ap and ap.has_animation(clip):
				ap.play(clip)
				if clip.ends_with("_Idle") or clip.ends_with("_Walk"):
					var anim = ap.get_animation(clip)
					anim.loop_mode = Animation.LOOP_LINEAR
			else:
				print("[NPC_VAL][WARN] %s: clip %s not found in AnimationPlayer" % [id, clip])
		
		await frames(12)  # clip transition settle
		
		# Capture per NPC
		for pair in npcs:
			var npc = pair[0]
			var id = pair[1]
			
			# Capture: Front view (slightly above eye level)
			var cam = Camera3D.new()
			stage.add_child(cam)
			cam.fov = 35
			cam.make_current()
			cam.position = Vector3(0, 1.6, -12)
			cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
			
			await frames(8)
			root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_front.png" % [clip, id]))
			print("[NPC_VAL] %s %s front" % [clip, id])
			
			# Capture: Side view (90 deg)
			cam.position = Vector3(12, 1.6, 0)
			cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
			await frames(4)
			root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_side.png" % [clip, id]))
			print("[NPC_VAL] %s %s side" % [clip, id])
			
			# Capture: 3/4 view
			cam.position = Vector3(8.5, 1.6, -8.5)
			cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
			await frames(4)
			root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_3q.png" % [clip, id]))
			print("[NPC_VAL] %s %s 3q" % [clip, id])
	
	quit(0)