class_name Deposit
extends StaticBody3D
## A rock full of ore. The orange crystals shrink as you dig them out.

const ORE_COLOR := Color(1.0, 0.52, 0.12)
const RICH_COLOR := Color(1.0, 0.86, 0.25)
const ROCK_RADIUS: float = 1.35

var index: int
var rich: bool = false

var _crystals: MeshInstance3D


func setup(new_index: int, is_rich: bool = false) -> void:
	index = new_index
	rich = is_rich
	add_to_group(VerathPatch.LOOPS)
	collision_layer = VerathPatch.LAYER_SOLID
	collision_mask = 0
	var ball := SphereShape3D.new()
	ball.radius = ROCK_RADIUS
	var shape := CollisionShape3D.new()
	shape.shape = ball
	shape.position.y = 0.2
	add_child(shape)
	var stone := Color(0.24, 0.20, 0.27)
	var rock := MeshKit.new()
	rock.ball(Vector3(0, 0.15, 0), Vector3(2.9, 1.9, 2.6), stone, 0.0, 7)
	rock.ball(Vector3(0.9, 0.0, 0.7), Vector3(1.4, 1.1, 1.4), stone.darkened(0.2), 0.0, 6)
	rock.ball(Vector3(-0.9, 0.0, -0.6), Vector3(1.5, 1.2, 1.3), stone.lightened(0.06), 0.0, 6)
	add_child(MeshKit.instance(rock.finish()))
	var crystals := MeshKit.new()
	for i: int in 14 if rich else 9:
		var around := i * TAU / (14.0 if rich else 9.0) + 0.3 * (i % 2)
		var lean := 0.35 + 0.28 * (i % 3)
		var turn := Basis(Vector3.UP, around) * Basis(Vector3.RIGHT, lean)
		crystals.post(turn * Vector3(0, 0.95, 0), 0.3 if rich else 0.24, 0.02, (1.6 if rich else 1.1) + 0.25 * (i % 3), RICH_COLOR if rich else ORE_COLOR, 0.8 if rich else 0.45, turn)
	_crystals = MeshKit.instance(crystals.finish())
	add_child(_crystals)


func show_left(share: float) -> void:
	_crystals.visible = share > 0.0
	_crystals.scale = Vector3.ONE * lerpf(0.72, 1.0, share)
