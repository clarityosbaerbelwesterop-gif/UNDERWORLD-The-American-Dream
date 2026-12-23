# UNDERWORLD - how a person holds a gun that needs two hands (T-ANIM-03).
#
# HandIK calls pose() after the animation: the clips of the library only know a pistol. Four holds, mixed by what he does:
#   aim    - stock in the shoulder, cheek on it, left hand under the fore-end, the left foot side of the body in front
#   ready  - walking or standing: across the body, muzzle down
#   port   - running: in front of the chest, muzzle up
#   reload - gun drawn in, the left hand goes to the magazine, to the belt and back
# Everything is in skeleton space: +Z front, +X his left, +Y up.
class_name LongGunHold
extends RefCounted

## Measured on the models (metres from the pistol grip = weapon origin): where the left hand goes under the fore-end
## (nearest and farthest), how far back the stock ends, height of the stock's middle, where the magazine is.
const GUNS := {
	"WPN_Rifle_01": {"fore": Vector3(0, 0.040, 0.36), "near": 0.20, "butt": 0.315, "stock": 0.045, "mag": Vector3(0, -0.12, 0.11), "kick": 0.7},
	"WPN_SMG_01": {"fore": Vector3(0, 0.046, 0.21), "near": 0.15, "butt": 0.242, "stock": 0.055, "mag": Vector3(0, -0.12, 0.07), "kick": 0.45},
	"WPN_Shotgun_01": {"fore": Vector3(0, 0.026, 0.42), "near": 0.22, "butt": 0.380, "stock": 0.000, "mag": Vector3(0, -0.01, 0.12), "kick": 1.6, "blade": -0.50},
	"WPN_Sniper_01": {"fore": Vector3(0, 0.020, 0.38), "near": 0.18, "butt": 0.320, "stock": 0.030, "mag": Vector3(0, -0.02, 0.07), "kick": 1.8},
}
## Off the right shoulder: [grip, muzzle direction].
const READY := [Vector3(0.075, -0.33, 0.20), Vector3(0.62, -0.60, 0.50)]
const PORT := [Vector3(0.060, -0.27, 0.24), Vector3(0.60, 0.68, 0.34)]
const RELOAD := [Vector3(0.045, -0.15, 0.27), Vector3(0.16, 0.22, 0.95)]
const BLADE := -0.32                 ## the body turns its left side to the target (radians); more for a long stock and a far pump
const PALM := Vector3(0.0, 0.085, 0.0)
const PALM_DEPTH := 0.028            ## from the bones of the hand to what lies in it

static func knows(id: String) -> bool:
	return GUNS.has(id)

static func frame_of(dir: Vector3, up := Vector3.UP) -> Basis:
	var z := dir.normalized()
	if absf(z.dot(up)) > 0.98:
		up = Vector3.BACK
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x), z)

## The gun in skeleton space. `aim`, `run` and `reload` are weights 0..1, `dir` is where he looks, `kick` the last shot.
static func gun(id: String, shoulder: Vector3, dir: Vector3, aim: float, run: float, reload: float, kick: float) -> Transform3D:
	var g: Dictionary = GUNS[id]
	var calm_at := (READY[0] as Vector3).lerp(PORT[0], run)
	var calm := Quaternion(frame_of(READY[1])).slerp(Quaternion(frame_of(PORT[1])), run)
	var up_dir := frame_of(dir.normalized())
	var pocket := shoulder + Vector3(0.062, 0.045, 0.0) + up_dir.z * 0.045
	var held := Transform3D(up_dir, pocket + up_dir.z * float(g.butt) - up_dir.y * float(g.stock))
	var in_hand := Transform3D(frame_of(Basis(Quaternion(Vector3.BACK, dir.normalized())) * (RELOAD[1] as Vector3)), shoulder + (RELOAD[0] as Vector3))
	var at := (shoulder + calm_at).lerp(held.origin, aim).lerp(in_hand.origin, reload)
	var turn := calm.slerp(Quaternion(up_dir), aim).slerp(Quaternion(in_hand.basis), reload)
	var out := Transform3D(Basis(turn), at)
	if kick > 0.001:
		var k := kick * float(g.kick)
		out.basis = Basis(out.basis.x, -0.030 * k) * out.basis
		out.origin -= out.basis.z * 0.026 * k
	return out

## Where the left hand is while a magazine changes, 0..1 through the reload: [how far to the magazine, how far to the belt].
static func reload_hand(p: float) -> Vector2:
	var at_mag := smoothstep(0.02, 0.16, p) * (1.0 - smoothstep(0.80, 0.95, p))
	var at_belt := smoothstep(0.20, 0.36, p) * (1.0 - smoothstep(0.46, 0.64, p))
	return Vector2(at_mag, at_belt)
