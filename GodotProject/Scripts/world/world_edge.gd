## T-QA-28 - the end of the world. The land around both cities (and around the Dead Drop block) is 1.4 km large
## and simply stops. Whoever went over the edge fell for ever: no death, no way out of the car, the save with him.
## Below FLOOR Jason dies like anywhere else, so the game answers with what it already has: WASTED and the
## hospital in the open city, the checkpoint in a mission. His own car stands at home again; a lost mission car
## fails the mission; any other car is gone.
## UW_EDGE_SABOTAGE=fall: nobody is caught. =car: his own car stays lost. =land: see LevelSurroundings.
class_name WorldEdge
extends Node

const FLOOR := -12.0
const CAR_EVERY := 30          # physics frames between two looks at the cars

var _frame := 0

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_EDGE_SABOTAGE") == mode

static func watch(where: Node) -> void:
	if where.get_node_or_null("WorldEdge") == null:
		var e := WorldEdge.new()
		e.name = "WorldEdge"
		where.add_child(e)

func _physics_process(_delta: float) -> void:
	if sabotage("fall"):
		return
	var p := get_tree().get_first_node_in_group(&"player") as PlayerController
	if p != null and p.global_position.y < FLOOR and not p.is_dead():
		_catch(p)
	_frame += 1
	if _frame % CAR_EVERY == 0:
		for car in get_tree().get_nodes_in_group(&"vehicles"):
			if car is Vehicle and (car as Vehicle).global_position.y < FLOOR and (car as Vehicle).driver == null:
				_lost(car)

func _catch(p: PlayerController) -> void:
	# out of the car first: a checkpoint only takes him out of the mission's own car
	if p.vehicle != null and p.vehicle.has_method("eject_driver"):
		p.vehicle.eject_driver()
	var hp := p.get_node_or_null("Health") as DamageReceiver
	if hp == null:
		return
	p.velocity = Vector3.ZERO          # the title should not play over a hundred-metre drop
	var guarded := hp.invulnerable
	hp.invulnerable = false
	var info := DamageInfo.new()
	info.amount = 99999.0
	info.base_damage = 99999.0
	hp.apply_damage(info)
	hp.invulnerable = guarded

func _lost(car: Vehicle) -> void:
	# his own car first: a mission may be using it, and one that starts while it falls would fail for ever
	if car.is_in_group(&"player_owned"):
		if not sabotage("car"):
			_bring_home(car)
	elif car.is_in_group(&"mission_car"):
		car.health = 0.0               # MissionManager: "Sedan destroyed", back to the checkpoint
	elif car.passenger == null:
		car.queue_free()

## The kerb where his car stood on the first day; the next free length of it if another car is there.
func _bring_home(car: Vehicle) -> void:
	var home := WorldLayout.v3((WorldLayout.data().get("anchors", {}) as Dictionary).get("spawn_car"))
	var at := home
	for step: float in [0.0, 7.0, -7.0, 14.0, -14.0]:
		at = home + Vector3(0, 0, step)
		var free := true
		for other in get_tree().get_nodes_in_group(&"vehicles"):
			if other != car and (other as Node3D).global_position.distance_to(at) < 5.5:
				free = false
		if free:
			break
	car.roll_on(Vector3.ZERO)          # from 40 m/s to nothing is no crash
	car.angular_velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), at + Vector3(0, 0.3, 0))
	car.sleeping = false
