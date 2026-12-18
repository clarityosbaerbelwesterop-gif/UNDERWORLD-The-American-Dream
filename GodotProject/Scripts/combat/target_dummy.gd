# UNDERWORLD - PT_ shooting-range dummy (T-GP-02). Falls over when killed, reset() restores it.
extends StaticBody3D

@onready var receiver: DamageReceiver = $DamageReceiver
@onready var visual: Node3D = $Visual

func _ready() -> void:
	receiver.died.connect(_on_died)

func _on_died(_info: DamageInfo) -> void:
	# Death collapse is driven by RagdollLite (T-GP-02b) via the died signal.
	for c in get_children():
		if c is Hitbox:
			(c as Hitbox).set_deferred("monitorable", false)
			for s in c.get_children():
				if s is CollisionShape3D:
					s.set_deferred("disabled", true)

func reset() -> void:
	receiver.reset()
	# RagdollLite collapse is cleared on reset (T-GP-02b).
	var ragdoll = get_node_or_null("RagdollLite")
	if ragdoll != null:
		ragdoll.reset()
	for c in get_children():
		if c is Hitbox:
			c.monitorable = true
			for s in c.get_children():
				if s is CollisionShape3D:
					s.disabled = false
