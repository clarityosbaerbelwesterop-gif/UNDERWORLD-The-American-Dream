# UNDERWORLD - connects the player (T-GP-01) to a Weapon (T-GP-02).
# Reads the fire/reload actions, feeds the camera crosshair ray + stance to the weapon,
# applies recoil to the CameraRig, keeps the character facing the shot while hip-firing,
# and re-emits hit markers for the HUD (T-UI-01).
# Weapon attachment: SOCKET_RightHand_Weapon inside the character model (SK_Jason, REQ-GP01-JASON)
# if present, else the PT_ hand marker on the stand-in.
class_name PlayerWeaponController
extends Node

signal hitmarker(info: DamageInfo)
signal shot_fired(shot: Dictionary)

@export var weapon_path: NodePath = ^"../Visual/PT_SOCKET_RightHand_Weapon/Weapon"
## Seconds the character keeps facing the aim direction after a hip-fire shot.
@export var hip_fire_face_time := 0.6
@export var block_fire_while_sprinting := true

var player: PlayerController
var weapon: Weapon
var last_hitmarker: Dictionary = {}
## T-MIS-08: nobody walks through a city with a drawn gun. It comes out with the trigger, the sights, a reload
## or a switch, without costing a frame, and goes away again after a quiet while; in a conversation at once.
const REST_AFTER := 9.0
var _rest := REST_AFTER                ## seconds since it was last needed; the day starts with it put away
var _stowed := false                   ## a scene is played

func _ready() -> void:
	player = get_parent() as PlayerController
	weapon = get_node_or_null(weapon_path) as Weapon
	if weapon != null:
		player.vehicle_changed.connect(_on_vehicle_changed)
		weapon.hit_confirmed.connect(_on_hit)
		weapon.fired.connect(_on_weapon_fired)
		# T-GP-04: the reload CLIP is driven by the weapon's own reload, so animation and
		# gameplay cannot drift apart (both are 1.6 s; the test asserts the clip length).
		weapon.reload_started.connect(func(_d):
			# A grenade is drawn, not reloaded; the hands on a long gun do it themselves (T-ANIM-03).
			if weapon.data == null or not (weapon.data.is_thrown() or LongGunHold.knows(weapon.data.id)):
				_play("reload"))
		_stand_in_parent = weapon.get_parent()
		_init_inventory()
	# Follow model swaps: weapon goes to the model's SOCKET_RightHand_Weapon, and back to
	# the PT_ socket before the old model is freed (else it would be freed with it).
	# (Children are ready before the player, so player.visual is not set yet here.)
	var vis := _visual()
	if vis != null:
		vis.model_changing.connect(_on_model_changing)
		vis.model_changed.connect(func(_m): attach_to_model_socket())
		if vis.model != null:
			attach_to_model_socket()

var _stand_in_parent: Node

## The driver's visual returns as soon as the sit clip starts. Stow the whole
## attachment, leaving the inventory and the thrown model's ammo visibility alone.
func _on_vehicle_changed(_current: Node3D) -> void:
	if OS.is_debug_build() and OS.get_environment("UW_DRIVER_SABOTAGE") == "drawn":
		return
	_show_weapon()

func stow(on: bool) -> void:
	_stowed = on
	if on:
		_rest = REST_AFTER
	_show_weapon()

func is_drawn() -> bool:
	return weapon != null and weapon.visible

func draw() -> void:
	_rest = 0.0
	_show_weapon()

## Both hands are on a crate (T-MIS-09): no gun, no trigger. What he had out comes back when they are free.
func hands_full() -> bool:
	if OS.is_debug_build() and OS.get_environment("UW_CARRY_SABOTAGE") == "gun":
		return false
	return player != null and player.visual != null and player.visual.hands_full()

func _show_weapon() -> void:
	if weapon != null and player != null:
		var resting := _rest >= REST_AFTER and not (OS.is_debug_build() and OS.get_environment("UW_HOLSTER_SABOTAGE") == "1")
		weapon.visible = player.vehicle == null and not (_stowed or resting or hands_full())

func _visual() -> CharacterVisual:
	if player == null:
		return null
	return player.get_node_or_null(player.visual_path) as CharacterVisual

func _on_model_changing(old_model: Node3D) -> void:
	if weapon != null and _stand_in_parent != null and old_model.is_ancestor_of(weapon):
		weapon.reparent(_stand_in_parent, false)
		weapon.transform = Transform3D.IDENTITY

## Move the weapon onto the model's hand socket once a real character model is set.
func attach_to_model_socket() -> bool:
	var vis := _visual()
	if weapon == null or vis == null or vis.model == null:
		return false
	var sock := _find(vis.model, "SOCKET_RightHand_Weapon")
	if sock == null:
		return false
	weapon.reparent(sock, false)
	weapon.transform = Transform3D.IDENTITY
	return true

func _find(n: Node, nm: String) -> Node:
	if String(n.name) == nm:
		return n
	for c in n.get_children():
		var r := _find(c, nm)
		if r != null:
			return r
	return null

func get_stance() -> Dictionary:
	return {"aiming": player.is_aiming, "crouching": player.is_crouching,
		"airborne": not player.is_on_floor(),
		"move_frac": player.get_planar_speed() / maxf(player.run_speed, 0.01)}

func _physics_process(delta: float) -> void:
	if weapon == null or player == null or player.camera_rig == null:
		return
	player.camera_rig.recoil_recovery_rate = weapon.data.recoil_recovery if weapon.data else 8.0
	if not player.input_enabled:
		return
	if hands_full():
		if weapon.is_reloading:
			weapon.cancel_reload()
		_show_weapon()
		return
	if player.is_aiming or player.combat_face_time > 0.0 or weapon.is_reloading or switch_left > 0.0:
		draw()
	elif weapon.visible:
		_rest += delta
		_show_weapon()
	switch_left = maxf(switch_left - delta, 0.0)
	if player.vehicle == null:
		_switch_input()
	if player.is_sprinting and weapon.is_reloading:
		weapon.cancel_reload()  # sprinting interrupts the reload
	if Input.is_action_just_pressed("reload"):
		weapon.start_reload()
	var just := Input.is_action_just_pressed("fire")
	var held := Input.is_action_pressed("fire")
	if not (just or held):
		return
	if block_fire_while_sprinting and player.is_sprinting:
		return
	if not can_fire():
		return
	draw()
	var ray := player.camera_rig.get_aim_ray()
	var exclude: Array[RID] = player.get_self_rids()
	var shot := weapon.trigger(just, held, ray[0], ray[1], get_stance(), player, exclude)
	if not shot.is_empty():
		player.camera_rig.add_recoil(shot["kick_deg"])
		player.combat_face_time = hip_fire_face_time

## Every real shot plays the Shoot clip; the rate limiter is the weapon's own fire rate, so
## holding the trigger at 300 rpm cannot restart the clip 5x per second.
func _on_weapon_fired(shot: Dictionary) -> void:
	var vis := _visual()
	if vis != null:
		vis.shot_from(weapon)
	shot_fired.emit(shot)


func _play(slot: String) -> void:
	var vis := _visual()
	if vis != null:
		vis.play_one_shot(slot)


func _on_hit(info: DamageInfo) -> void:
	last_hitmarker = info.to_dict()
	hitmarker.emit(info)

# --- inventory and switching (T-WPN-06) ---------------------------------------------

signal weapon_switched(data: WeaponData)
signal inventory_changed

## Seconds after a switch before the new weapon fires (holster + draw).
const SWITCH_TIME := 0.3
const SLOT_ACTIONS := ["weapon_slot_1", "weapon_slot_2", "weapon_slot_3", "weapon_slot_4",
	"weapon_slot_5", "weapon_slot_6", "weapon_slot_7"]

## Owned weapons: id -> {"ammo": int, "reserve": int}. The held one is synced on every switch/save.
var owned: Dictionary = {}
var current_id := ""
var switch_left := 0.0
## WeaponData per id; the starting weapon keeps the resource the scene shipped (WPN_Pistol_01.tres).
var _data: Dictionary = {}

func _init_inventory() -> void:
	if weapon == null or weapon.data == null:
		return
	current_id = weapon.data.id
	_data[current_id] = weapon.data
	owned[current_id] = {"ammo": weapon.ammo, "reserve": weapon.reserve}

func data_for(id: String) -> WeaponData:
	if not _data.has(id):
		var wd := CombatDB.weapon(id)
		if wd == null:
			return null
		_data[id] = wd
	return _data[id]

func has_weapon(id: String) -> bool:
	return owned.has(id)

## Owned ids in slot order (melee, pistol, SMG, shotgun, rifle, sniper, thrown), then by id.
func order() -> Array:
	var ids := owned.keys()
	ids.sort_custom(func(a, b):
		var sa := data_for(a).slot() if data_for(a) != null else 9
		var sb := data_for(b).slot() if data_for(b) != null else 9
		return sa < sb or (sa == sb and String(a) < String(b)))
	return ids

## Adds a weapon (with its full magazine + reserve) or, if owned, `rounds` more reserve
## (default: one magazine + its reserve). Returns false for an unknown id.
func give(id: String, rounds := -1) -> bool:
	var wd := data_for(id)
	if wd == null:
		return false
	_sync_current()
	if owned.has(id):
		var add := rounds if rounds >= 0 else wd.magazine_size + wd.reserve_ammo
		owned[id]["reserve"] = int(owned[id]["reserve"]) + add
		if id == current_id and weapon != null:
			weapon.set_ammo(int(owned[id]["ammo"]), int(owned[id]["reserve"]))
	else:
		owned[id] = {"ammo": wd.magazine_size, "reserve": wd.reserve_ammo if rounds < 0 else rounds}
	inventory_changed.emit()
	return true

## Removes a weapon (never the last one). Switches away first if it is held.
func take(id: String) -> bool:
	if not owned.has(id) or owned.size() <= 1:
		return false
	if id == current_id:
		cycle(1)
	owned.erase(id)
	inventory_changed.emit()
	return true

func _sync_current() -> void:
	if weapon != null and owned.has(current_id):
		owned[current_id] = {"ammo": weapon.ammo, "reserve": weapon.reserve}

## Holsters the held weapon (its rounds are kept) and draws `id`.
func select(id: String) -> bool:
	if weapon == null or not owned.has(id) or id == current_id:
		return false
	var wd := data_for(id)
	if wd == null:
		return false
	_sync_current()
	weapon.data = wd  # rebuilds the model, refills the magazine ...
	if not WeaponData.arsenal_sabotage():
		weapon.set_ammo(int(owned[id]["ammo"]), int(owned[id]["reserve"]))  # ... so restore the real rounds
	current_id = id
	switch_left = SWITCH_TIME
	weapon_switched.emit(wd)
	return true

func cycle(step: int) -> bool:
	var ids := order()
	if ids.size() < 2:
		return false
	var i := ids.find(current_id)
	return select(String(ids[posmod(i + step, ids.size())]))

## Number key: the first owned weapon in that slot, or the next one if a weapon of the slot is held.
func select_slot(slot: int) -> bool:
	var in_slot := order().filter(func(id): return data_for(id) != null and data_for(id).slot() == slot)
	if in_slot.is_empty():
		return false
	var i := in_slot.find(current_id)
	return select(String(in_slot[(i + 1) % in_slot.size()] if i >= 0 else in_slot[0]))

func can_fire() -> bool:
	return switch_left <= 0.0

func _switch_input() -> void:
	if Input.is_action_just_pressed("weapon_next"):
		cycle(1)
	elif Input.is_action_just_pressed("weapon_prev"):
		cycle(-1)
	else:
		for i in SLOT_ACTIONS.size():
			if InputMap.has_action(SLOT_ACTIONS[i]) and Input.is_action_just_pressed(SLOT_ACTIONS[i]):
				select_slot(i + 1)
				break

## Save data: {"owned": {id: {ammo, reserve}}, "current": id}.
func to_save() -> Dictionary:
	_sync_current()
	return {"owned": owned.duplicate(true), "current": current_id}

func from_save(d: Dictionary) -> void:
	var o: Dictionary = d.get("owned", {})
	if o.is_empty():
		return
	var keep := {}
	for id in o:
		if data_for(String(id)) != null:
			keep[String(id)] = {"ammo": int(o[id].get("ammo", 0)), "reserve": int(o[id].get("reserve", 0))}
	if keep.is_empty():
		return
	var want := String(d.get("current", current_id))
	if not keep.has(want):
		want = String(keep.keys()[0])
	owned = keep
	current_id = ""  # the held weapon's live rounds must not overwrite the saved ones
	select(want)
	switch_left = 0.0
	inventory_changed.emit()
