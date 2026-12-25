class_name RemnantPart
extends StaticBody3D
## One building of a Remnant outpost. Unlike your own, your weapons hurt it.

signal struck
signal wrecked(part: RemnantPart)

enum Kind { CORE, SHED, GENERATOR }

const GROUP: StringName = &"remnant_parts"
const FOOTING: float = 1.4
const PLATE := Color(0.34, 0.33, 0.38)
const DARK := Color(0.13, 0.12, 0.16)
const MARK := Color(0.72, 0.10, 0.12)
const GLOW := Color(1.0, 0.16, 0.12)
## The mast stands well above the trees, so you can find the place from far off.
const MAST: float = 26.0
const RADIUS: Dictionary[Kind, float] = {Kind.CORE: 2.4, Kind.SHED: 2.3, Kind.GENERATOR: 1.6}

var kind: Kind
var health: float
var max_health: float
var body_radius: float


func setup(new_kind: Kind, toughness: float) -> void:
	kind = new_kind
	health = toughness
	max_health = toughness
	body_radius = RADIUS[kind]
	collision_layer = VerathPatch.LAYER_SOLID
	collision_mask = 0
	add_to_group(GROUP)
	add_child(MeshKit.instance(_build_model()))
	var size := {Kind.CORE: Vector3(3.6, 5.0, 3.6), Kind.SHED: Vector3(4.0, 2.6, 3.0), Kind.GENERATOR: Vector3(2.4, 2.0, 2.4)}[kind] as Vector3
	var box := BoxShape3D.new()
	box.size = size + Vector3(0, FOOTING, 0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = (size.y - FOOTING) * 0.5
	add_child(shape)


## Returns what the hit did, the same way a raider does.
func take_hit(amount: float) -> Raider.Result:
	if health <= 0.0:
		return Raider.Result.HIT
	struck.emit()
	health -= amount
	if health > 0.0:
		return Raider.Result.HIT
	collision_layer = 0
	wrecked.emit(self)
	return Raider.Result.WRECKED


func _build_model() -> ArrayMesh:
	var kit := MeshKit.new()
	match kind:
		Kind.CORE:
			kit.box(Vector3(0, (0.4 - FOOTING) * 0.5, 0), Vector3(4.2, 0.4 + FOOTING, 4.2), DARK)
			kit.post(Vector3(0, 2.4, 0), 2.1, 1.3, 4.4, PLATE)
			kit.box(Vector3(0, 3.0, 0), Vector3(3.3, 0.35, 3.3), MARK, 0.2)
			kit.box(Vector3(0, 4.7, 0), Vector3(2.4, 0.5, 2.4), DARK)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(side * 1.65, 1.5, 0), Vector3(0.5, 2.6, 1.2), DARK, 0.0, Basis(Vector3.BACK, side * 0.2))
			kit.box(Vector3(0, 1.5, 1.75), Vector3(0.9, 1.7, 0.4), GLOW, 0.8, Basis(Vector3.RIGHT, -0.18))
			kit.post(Vector3(0, 4.9 + MAST * 0.5, 0), 0.22, 0.10, MAST, DARK)
			kit.ball(Vector3(0, 5.2 + MAST, 0), Vector3.ONE * 1.5, GLOW, 1.0, 10)
		Kind.SHED:
			kit.box(Vector3(0, (0.3 - FOOTING) * 0.5, 0), Vector3(4.4, 0.3 + FOOTING, 3.4), DARK)
			kit.box(Vector3(0, 1.3, 0), Vector3(3.9, 2.2, 2.9), PLATE)
			kit.box(Vector3(0, 2.5, 0), Vector3(4.2, 0.35, 3.2), DARK)
			kit.box(Vector3(0, 1.1, 1.46), Vector3(2.2, 1.6, 0.1), DARK)
			kit.box(Vector3(0, 2.1, 1.5), Vector3(2.2, 0.14, 0.12), GLOW, 0.8)
		Kind.GENERATOR:
			kit.box(Vector3(0, (0.3 - FOOTING) * 0.5, 0), Vector3(2.8, 0.3 + FOOTING, 2.8), DARK)
			kit.ball(Vector3(0, 1.1, 0), Vector3(2.0, 1.8, 2.0), Color(1.0, 0.42, 0.18), 0.6, 10)
			for i: int in 4:
				var turn := Basis(Vector3.UP, i * PI * 0.5)
				kit.box(turn * Vector3(0, 1.0, 1.1), Vector3(0.4, 1.9, 0.3), PLATE, 0.0, turn)
	return kit.finish()
