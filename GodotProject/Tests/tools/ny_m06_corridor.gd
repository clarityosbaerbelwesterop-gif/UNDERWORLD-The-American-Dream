extends SceneTree
## Manual diagnostic, not a merge gate. The shape query moves; the player only receives input.
## Exit 1 if the corridor is obstructed or the walk fails to start the landlord objective.
const LIFT := 0.05
const X := -77.0
const Z_MIN := 12.0
const Z_MAX := 21.0
const STEP := 0.05
const HALF_WIDTH := 0.5

func _initialize() -> void:
	_run.call_deferred()

func _describe(body: Node) -> String:
	var source := body
	while source != null and not source.scene_file_path.ends_with(".glb"):
		source = source.get_parent()
	if source is Node3D:
		return "%s asset=%s pivot=%s" % [body.get_path(), source.scene_file_path, source.global_position]
	return str(body.get_path())

func _scan(player: PlayerController) -> bool:
	var cs := player.get_node(player.collision_shape_path) as CollisionShape3D
	var cylinder := cs.shape as CylinderShape3D
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cs.shape
	q.collision_mask = 1
	q.exclude = player.get_self_rids()
	var pose := cs.global_transform.translated(Vector3.UP * LIFT)
	q.transform = pose
	var here := space.intersect_shape(q, 32)
	print("[M06] spawn=", player.global_position, " radius=", cylinder.radius, " height=", cylinder.height,
		" lift=", LIFT, " World hits=", here.size())
	for hit in here:
		print("[M06] spawn collider ", _describe(hit.collider))
	# Include the two corridor edges and the centre. Report each contiguous blocked interval.
	for x in [X - HALF_WIDTH, X, X + HALF_WIDTH]:
		var active := {}
		# One empty sample beyond the end closes any final interval.
		for i in range(roundi((Z_MAX - Z_MIN) / STEP) + 2):
			var z := Z_MIN + STEP * i
			var found := {}
			if z <= Z_MAX:
				q.transform = pose.translated(Vector3(x - player.global_position.x, 0, z - player.global_position.z))
				for hit in space.intersect_shape(q, 32):
					var body := hit.collider as Node
					found[body] = true
					if not active.has(body):
						active[body] = z
			for body in active.keys():
				if not found.has(body):
					print("[M06] x=%.2f blocked z=%.2f..%.2f %s" % [x, active[body], z - STEP, _describe(body)])
					active.erase(body)
	# A continuous World query for the entire swept strip, including the player radius at both ends.
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * (HALF_WIDTH + cylinder.radius), cylinder.height, Z_MAX - Z_MIN + 2.0 * cylinder.radius)
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, Vector3(X, pose.origin.y, (Z_MIN + Z_MAX) * 0.5))
	var overlaps := space.intersect_shape(q, 32)
	print("[M06] corridor centre=", q.transform.origin, " size=", box.size, " hits=", overlaps.size())
	for hit in overlaps:
		print("[M06] corridor collider ", _describe(hit.collider))
	return here.is_empty() and overlaps.is_empty()

func _run() -> void:
	var world := (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate() as WorldRoot
	world.save_slot = ""
	root.add_child(world)
	var p := world.player
	var story := world.get_node("Story") as StoryMissions
	for i in 240:
		await physics_frame
		if p.is_on_floor() and is_instance_valid(story.marker):
			break
	if not p.is_on_floor() or not is_instance_valid(story.marker):
		push_error("No Brooklyn floor or marker")
		quit(2)
		return
	print("[M06] marker=", story.marker.global_position)
	var clear := _scan(p)
	var seen := {}
	Input.action_press("move_forward")
	for i in 180:
		await physics_frame
		for j in p.get_slide_collision_count():
			var collision := p.get_slide_collision(j)
			var body := collision.get_collider() as Node
			if body == null or seen.has(body) or collision.get_normal().y > 0.7:
				continue
			seen[body] = true
			print("[M06] step=", i + 1, " feet=", p.global_position, " contact=", collision.get_position(), " ", _describe(body))
		if story.manager != null and story.manager.state == MissionManager.State.RUNNING:
			break
	Input.action_release("move_forward")
	var objective := story.manager.objective_text() if story.manager != null else "none"
	var started: bool = story.current.get("id") == "M06_NewYork" and objective == "Pay the landlord for the room."
	print("[M06] end=", p.global_position, " clear=", clear, " started=", started, " objective=", objective)
	world.queue_free()
	for i in 5:
		await process_frame
	quit(0 if clear and started else 1)
