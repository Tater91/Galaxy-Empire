class_name StylePieces
extends RefCounted
## The pieces that set the style. All are original and keep the sizes the game already uses.

const HULL := Color(0.60, 0.60, 0.64)
const PALE := Color(0.72, 0.71, 0.73)
const DARK := Color(0.20, 0.20, 0.24)
const TRIM := Color(0.85, 0.42, 0.14)
const LAMP := Color(1.0, 0.78, 0.42)
const CYAN := Color(0.35, 0.95, 0.85)
const ENEMY := Color(0.17, 0.16, 0.19)
const BLOOD := Color(0.62, 0.07, 0.08)
const EYE := Color(1.0, 0.14, 0.08)
const DEEP: float = 1.4


static func along_x() -> Basis:
	return Basis(Vector3.BACK, PI * 0.5)


static func along_z() -> Basis:
	return Basis(Vector3.RIGHT, PI * 0.5)


## Two meters of wall, 1.5 m high.
static func wall() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.block(Vector3(0, (0.28 - DEEP) * 0.5, 0), Vector3(2.0, 0.28 + DEEP, 0.66), DARK)
	kit.block(Vector3(0, 0.78, 0), Vector3(2.0, 1.1, 0.46), HULL, 0.0, Basis.IDENTITY, Vector2(1, 0.72))
	for face: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.RIGHT, -face * 0.058)
		kit.block(Vector3(0, 0.66, face * 0.215), Vector3(1.25, 0.56, 0.06), DARK, 0.0, tilt)
		for i: int in 4:
			kit.block(Vector3(0, 0.48 + i * 0.12, face * 0.243), Vector3(1.1, 0.05, 0.04), HULL, 0.0, tilt * Basis(Vector3.RIGHT, face * 0.5))
		kit.block(Vector3(0, 1.10, face * 0.195), Vector3(1.25, 0.07, 0.04), LAMP, 0.7, tilt)
		for end: float in [-1.0, 1.0]:
			kit.block(Vector3(end * 0.86, 0.72, face * 0.22), Vector3(0.28, 1.16, 0.18), PALE, 0.0, Basis.IDENTITY, Vector2(1, 0.45), Vector2(0, -face * 0.05))
	kit.block(Vector3(0, 1.41, 0), Vector3(2.0, 0.17, 0.52), TRIM, 0.0, Basis.IDENTITY, Vector2(1, 0.7))
	return kit.finish()


## Posts of a gate, on the same 2 m of wall line.
static func gate_posts() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.block(Vector3(0, (0.06 - DEEP) * 0.5, 0), Vector3(2.0, 0.06 + DEEP, 0.70), DARK, 0.0, Basis.IDENTITY, Vector2.ONE, Vector2.ZERO, MeshKit.DECK)
	for end: float in [-1.0, 1.0]:
		kit.block(Vector3(end * 0.84, 0.86, 0), Vector3(0.32, 1.72, 0.66), PALE, 0.0, Basis.IDENTITY, Vector2(0.85, 0.72), Vector2(end * 0.02, 0))
		kit.block(Vector3(end * 0.84, 1.77, 0), Vector3(0.34, 0.14, 0.56), TRIM, 0.0, Basis.IDENTITY, Vector2(0.8, 0.8))
		kit.tube(Vector3(end * 0.84, 1.90, 0), 0.07, 0.05, 0.14, CYAN, 1.0)
		for face: float in [-1.0, 1.0]:
			kit.block(Vector3(end * 0.84, 0.95, face * 0.29), Vector3(0.18, 0.9, 0.06), DARK, 0.0, Basis(Vector3.RIGHT, -face * 0.05))
			kit.block(Vector3(end * 0.84, 0.95, face * 0.318), Vector3(0.05, 0.7, 0.03), CYAN, 0.8, Basis(Vector3.RIGHT, -face * 0.05))
	return kit.finish()


## The gate's sliding door.
static func gate_door() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.block(Vector3(0, 0.72, 0), Vector3(1.38, 1.36, 0.16), HULL)
	for face: float in [-1.0, 1.0]:
		kit.block(Vector3(0, 1.26, face * 0.09), Vector3(1.30, 0.16, 0.05), TRIM, 0.0, Basis.IDENTITY, Vector2.ONE, Vector2.ZERO, MeshKit.HAZARD)
		kit.block(Vector3(0, 0.20, face * 0.09), Vector3(1.30, 0.16, 0.05), DARK)
		for side: float in [-1.0, 1.0]:
			kit.block(Vector3(side * 0.34, 0.72, face * 0.10), Vector3(0.56, 0.72, 0.07), PALE)
			kit.block(Vector3(side * 0.34, 0.72, face * 0.14), Vector3(0.34, 0.10, 0.04), DARK)
	return kit.finish()


## A gun turret on a 1.4 m base, about 2.6 m tall.
static func turret_base() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.block(Vector3(0, (0.12 - DEEP) * 0.5, 0), Vector3(1.4, 0.12 + DEEP, 1.4), DARK)
	kit.turned(Vector3.ZERO, [Vector2(0.66, 0.12), Vector2(0.66, 0.30), Vector2(0.62, 0.34), Vector2(0.40, 0.62), Vector2(0.34, 1.42), Vector2(0.46, 1.52), Vector2(0.46, 1.64), Vector2(0.42, 1.68), Vector2(0.0, 1.68)], HULL, 0.0, Basis.IDENTITY, 8, MeshKit.HULL, false)
	kit.tube(Vector3(0, 1.58, 0), 0.48, 0.48, 0.07, TRIM)
	for i: int in 4:
		var turn := Basis(Vector3.UP, i * TAU / 4.0 + PI / 4.0)
		kit.block(turn * Vector3(0, 0.58, 0.44), Vector3(0.16, 0.9, 0.34), PALE, 0.0, turn, Vector2(0.8, 0.35), Vector2(0, -0.10))
		kit.tube(turn * Vector3(0, 0.17, 0.80), 0.05, 0.05, 0.10, DARK, 0.0, Basis.IDENTITY, 6)
	kit.block(Vector3(0, 0.95, 0.36), Vector3(0.22, 0.32, 0.10), DARK)
	kit.block(Vector3(0, 0.99, 0.415), Vector3(0.14, 0.06, 0.02), CYAN, 1.0)
	return kit.finish()


static func turret_top() -> ArrayMesh:
	var kit := MeshKit.new()
	var flat := along_z()
	kit.tube(Vector3(0, -0.28, 0), 0.30, 0.26, 0.18, DARK)
	kit.block(Vector3(0, 0.05, 0.08), Vector3(0.50, 0.50, 0.95), HULL, 0.0, Basis.IDENTITY, Vector2(0.72, 0.80))
	kit.block(Vector3(0, 0.33, 0.12), Vector3(0.26, 0.09, 0.66), TRIM, 0.0, Basis.IDENTITY, Vector2(0.8, 0.85))
	kit.block(Vector3(0, 0.06, -0.42), Vector3(0.24, 0.26, 0.14), DARK)
	kit.tube(Vector3(0, 0.08, -0.51), 0.075, 0.06, 0.08, CYAN, 1.0, flat)
	for side: float in [-1.0, 1.0]:
		kit.block(Vector3(side * 0.40, 0.0, 0.10), Vector3(0.26, 0.38, 0.78), PALE, 0.0, Basis.IDENTITY, Vector2(0.75, 0.88), Vector2(-side * 0.03, 0))
		kit.block(Vector3(side * 0.535, -0.05, 0.14), Vector3(0.04, 0.12, 0.42), TRIM)
		kit.tube(Vector3(side * 0.40, -0.02, -0.38), 0.10, 0.10, 0.26, DARK, 0.0, flat)
		kit.tube(Vector3(side * 0.40, -0.02, -0.80), 0.05, 0.045, 0.66, DARK, 0.0, flat, 16)
		for ring: int in 3:
			kit.tube(Vector3(side * 0.40, -0.02, -0.62 - ring * 0.09), 0.068, 0.068, 0.03, HULL, 0.0, flat, 16)
		kit.tube(Vector3(side * 0.40, -0.02, -1.13), 0.072, 0.072, 0.16, DARK, 0.0, flat, 8)
	kit.tube(Vector3(0.14, 0.62, 0.42), 0.012, 0.008, 0.5, DARK, 0.0, Basis.IDENTITY, 8)
	return kit.finish()


## An ore drill on a 3 m footprint.
static func drill_frame() -> ArrayMesh:
	var kit := MeshKit.new()
	for i: int in 4:
		var turn := Basis(Vector3.UP, i * TAU / 4.0 + PI / 4.0)
		var lean := turn * Basis(Vector3.RIGHT, -0.24)
		kit.block(turn * Vector3(0, 0.10, 1.72), Vector3(0.62, 0.22, 0.62), DARK, 0.0, turn, Vector2(0.8, 0.8))
		kit.block(turn * Vector3(0, (0.0 - DEEP) * 0.5, 1.72), Vector3(0.34, DEEP, 0.34), DARK, 0.0, turn)
		kit.block(turn * Vector3(0, 1.35, 1.40), Vector3(0.26, 2.5, 0.32), HULL, 0.0, lean, Vector2(0.85, 0.8))
		kit.block(turn * Vector3(0, 0.95, 1.67), Vector3(0.18, 0.9, 0.10), TRIM, 0.0, lean, Vector2.ONE, Vector2.ZERO, MeshKit.HAZARD)
		# The piston behind each leg.
		kit.tube(turn * Vector3(0, 1.35, 1.10), 0.075, 0.075, 1.1, DARK, 0.0, turn * Basis(Vector3.RIGHT, -0.42), 12)
		kit.tube(turn * Vector3(0, 0.80, 1.36), 0.04, 0.04, 1.2, PALE, 0.0, turn * Basis(Vector3.RIGHT, -0.42), 12)
	kit.turned(Vector3(0, 2.62, 0), [Vector2(0.55, -0.16), Vector2(1.18, -0.16), Vector2(1.22, -0.12), Vector2(1.22, 0.12), Vector2(1.18, 0.16), Vector2(0.0, 0.16)], PALE, 0.0, Basis(Vector3.UP, PI / 8.0), 8, MeshKit.HULL, false)
	kit.turned(Vector3(0, 2.62, 0), [Vector2(1.225, -0.05), Vector2(1.245, -0.05), Vector2(1.245, 0.05), Vector2(1.225, 0.05)], TRIM, 0.0, Basis(Vector3.UP, PI / 8.0), 8, MeshKit.HULL, false)
	kit.tube(Vector3(0, 3.10, 0), 0.62, 0.50, 0.74, HULL)
	kit.tube(Vector3(0, 3.10, 0), 0.60, 0.60, 0.10, TRIM)
	kit.tube(Vector3(0, 3.54, 0), 0.34, 0.26, 0.18, DARK)
	for i: int in 6:
		var turn := Basis(Vector3.UP, i * TAU / 6.0)
		kit.block(turn * Vector3(0, 3.10, 0.60), Vector3(0.10, 0.58, 0.12), DARK, 0.0, turn, Vector2(1, 0.7), Vector2(0, -0.06))
	# The control box and its hose.
	kit.block(Vector3(0, 2.98, 1.0), Vector3(0.62, 0.52, 0.34), HULL, 0.0, Basis.IDENTITY, Vector2(1, 0.6), Vector2(0, -0.04))
	kit.block(Vector3(0, 3.02, 1.128), Vector3(0.40, 0.22, 0.03), CYAN, 0.8, Basis(Vector3.RIGHT, -0.20))
	kit.tube(Vector3(-0.78, 2.98, 0.30), 0.13, 0.13, 0.62, TRIM)
	kit.tube(Vector3(-0.78, 2.98, -0.06), 0.13, 0.13, 0.62, PALE)
	return kit.finish()


## The turning part of the drill.
static func drill_bit() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.tube(Vector3(0, 1.55, 0), 0.16, 0.20, 2.2, DARK)
	kit.tube(Vector3(0, 0.30, 0), 0.02, 0.18, 0.5, PALE)
	for i: int in 64:
		var turn := Basis(Vector3.UP, i * 0.30)
		var wide := lerpf(0.20, 0.52, minf(1.0, i / 24.0))
		kit.block(Vector3(0, 0.26 + i * 0.030, 0) + turn * Vector3(0, 0, wide * 0.55), Vector3(0.22, 0.04, wide), HULL, 0.0, turn * Basis(Vector3.BACK, 0.20))
	return kit.finish()


## A Remnant Scout, about 2.3 m across, facing away down -Z like everything in the game.
static func scout() -> ArrayMesh:
	var kit := MeshKit.new()
	var flat := along_z()
	kit.block(Vector3(0, 0.0, -0.10), Vector3(0.62, 0.34, 0.92), ENEMY, 0.0, Basis.IDENTITY, Vector2(0.66, 0.74), Vector2(0, 0.06))
	kit.block(Vector3(0, -0.20, 0.0), Vector3(0.44, 0.18, 0.72), ENEMY.darkened(0.3), 0.0, Basis(Vector3.RIGHT, PI), Vector2(0.6, 0.6))
	kit.block(Vector3(0, 0.02, -0.62), Vector3(0.40, 0.24, 0.26), ENEMY.lightened(0.12), 0.0, Basis.IDENTITY, Vector2(0.7, 0.5), Vector2(0, 0.05))
	kit.block(Vector3(0, 0.20, 0.05), Vector3(0.16, 0.10, 0.62), BLOOD, 0.0, Basis.IDENTITY, Vector2(0.6, 0.8))
	kit.tube(Vector3(0, 0.02, -0.74), 0.115, 0.10, 0.10, ENEMY.darkened(0.4), 0.0, flat)
	kit.tube(Vector3(0, 0.02, -0.79), 0.075, 0.06, 0.05, EYE, 1.6, flat)
	for side: float in [-1.0, 1.0]:
		var sweep := Basis(Vector3.BACK, side * 0.30) * Basis(Vector3.UP, -side * 0.42)
		kit.tube(Vector3(side * 0.34, 0.06, 0.05), 0.13, 0.13, 0.20, ENEMY.lightened(0.2), 0.0, along_x())
		kit.block(Vector3(side * 0.66, 0.15, 0.14), Vector3(0.74, 0.09, 0.46), ENEMY.lightened(0.10), 0.0, sweep, Vector2(1, 0.75))
		kit.block(Vector3(side * 0.70, 0.215, 0.16), Vector3(0.46, 0.04, 0.12), BLOOD, 0.0, sweep)
		kit.block(Vector3(side * 1.04, 0.24, 0.32), Vector3(0.11, 0.52, 0.64), ENEMY, 0.0, Basis(Vector3.BACK, -side * 0.18), Vector2(0.6, 0.45), Vector2(0, 0.16))
		kit.block(Vector3(side * 1.095, 0.20, 0.30), Vector3(0.03, 0.10, 0.44), BLOOD, 0.0, Basis(Vector3.BACK, -side * 0.18))
		kit.block(Vector3(side * 1.04, -0.02, -0.02), Vector3(0.05, 0.05, 0.10), EYE, 1.2)
		kit.tube(Vector3(side * 0.30, -0.20, -0.34), 0.075, 0.075, 0.34, ENEMY.lightened(0.15), 0.0, flat, 12)
		kit.tube(Vector3(side * 0.30, -0.20, -0.70), 0.034, 0.030, 0.44, ENEMY.darkened(0.3), 0.0, flat, 12)
		kit.tube(Vector3(side * 0.30, -0.20, -0.93), 0.048, 0.048, 0.08, ENEMY, 0.0, flat, 8)
		kit.tube(Vector3(side * 0.17, 0.02, 0.46), 0.12, 0.15, 0.20, ENEMY.lightened(0.2), 0.0, flat)
		kit.tube(Vector3(side * 0.17, 0.02, 0.555), 0.10, 0.10, 0.02, Color(1.0, 0.36, 0.10), 1.3, flat)
	return kit.finish()


## An outpost command building on the 2 m grid: 10 by 8 m, two floors. The door faces +Z.
static func command_post() -> ArrayMesh:
	var kit := MeshKit.new()
	var plain := Basis.IDENTITY
	kit.block(Vector3(0, (0.2 - DEEP) * 0.5, 0.5), Vector3(12.4, 0.2 + DEEP, 11.4), DARK, 0.0, plain, Vector2.ONE, Vector2.ZERO, MeshKit.DECK)
	kit.block(Vector3(0, 0.75, 0), Vector3(10.4, 1.1, 8.4), DARK, 0.0, plain, Vector2(0.965, 0.955))
	kit.block(Vector3(0, 2.45, 0), Vector3(9.9, 2.4, 7.9), HULL, 0.0, plain, Vector2(0.95, 0.94))
	kit.block(Vector3(0, 3.78, 0), Vector3(10.0, 0.36, 8.0), PALE, 0.0, plain, Vector2(0.98, 0.98))
	# Buttresses, windows and light strips along every side.
	for face: float in [-1.0, 1.0]:
		for i: int in 6:
			var x := -5.0 + i * 2.0
			if face > 0.0 and absf(x) < 1.5:
				continue
			kit.block(Vector3(x, 2.05, face * 4.1), Vector3(0.44, 3.7, 0.62), PALE, 0.0, plain, Vector2(0.8, 0.45), Vector2(0, -face * 0.18))
			kit.block(Vector3(x, 1.75, face * 4.37), Vector3(0.12, 0.9, 0.08), LAMP, 0.9, Basis(Vector3.RIGHT, -face * 0.09))
		for i: int in 5:
			var x := -4.0 + i * 2.0
			if face > 0.0 and absf(x) < 0.5:
				continue
			kit.block(Vector3(x, 2.60, face * 3.88), Vector3(1.36, 0.74, 0.14), DARK, 0.0, Basis(Vector3.RIGHT, -face * 0.09))
			kit.block(Vector3(x, 2.60, face * 3.95), Vector3(1.18, 0.56, 0.05), CYAN, 0.0, Basis(Vector3.RIGHT, -face * 0.09), Vector2.ONE, Vector2.ZERO, MeshKit.GLASS)
			kit.block(Vector3(x, 1.72, face * 3.98), Vector3(1.36, 0.22, 0.10), TRIM, 0.0, Basis(Vector3.RIGHT, -face * 0.09))
	for face: float in [-1.0, 1.0]:
		for i: int in 5:
			var z := -4.0 + i * 2.0
			kit.block(Vector3(face * 5.1, 2.05, z), Vector3(0.62, 3.7, 0.44), PALE, 0.0, plain, Vector2(0.45, 0.8), Vector2(-face * 0.18, 0))
			if i < 4:
				kit.block(Vector3(face * 4.90, 2.55, z + 1.0), Vector3(0.14, 1.0, 1.36), DARK, 0.0, Basis(Vector3.BACK, face * 0.09))
				kit.block(Vector3(face * 4.99, 1.72, z + 1.0), Vector3(0.10, 0.22, 1.36), TRIM, 0.0, Basis(Vector3.BACK, face * 0.09))
	# The entrance: a hood, a lit door and a ramp.
	kit.block(Vector3(0, 1.75, 4.25), Vector3(3.5, 3.1, 1.3), PALE, 0.0, plain, Vector2(0.86, 0.72), Vector2(0, -0.12))
	kit.block(Vector3(0, 1.42, 4.88), Vector3(2.1, 2.45, 0.24), DARK, 0.0, Basis(Vector3.RIGHT, -0.06))
	for side: float in [-1.0, 1.0]:
		kit.block(Vector3(side * 0.45, 1.36, 4.98), Vector3(0.86, 2.20, 0.12), HULL, 0.0, Basis(Vector3.RIGHT, -0.06))
		kit.block(Vector3(side * 0.45, 1.95, 5.02), Vector3(0.50, 0.34, 0.06), CYAN, 0.0, Basis(Vector3.RIGHT, -0.06), Vector2.ONE, Vector2.ZERO, MeshKit.GLASS)
		kit.block(Vector3(side * 1.14, 1.42, 5.02), Vector3(0.10, 2.2, 0.08), CYAN, 1.0, Basis(Vector3.RIGHT, -0.06))
		kit.block(Vector3(side * 1.55, 0.42, 5.75), Vector3(0.22, 0.5, 1.7), TRIM, 0.0, plain, Vector2(0.8, 0.9), Vector2.ZERO, MeshKit.HAZARD)
	kit.block(Vector3(0, 2.76, 5.0), Vector3(2.5, 0.22, 0.40), TRIM, 0.0, plain, Vector2(0.95, 0.7), Vector2.ZERO, MeshKit.HAZARD)
	kit.block(Vector3(0, 0.24, 5.9), Vector3(2.9, 0.14, 2.0), DARK, 0.0, Basis(Vector3.RIGHT, 0.05), Vector2.ONE, Vector2.ZERO, MeshKit.DECK)
	# The command room, with a band of slanted windows.
	kit.block(Vector3(-1.0, 4.35, -0.8), Vector3(6.2, 0.9, 5.2), DARK, 0.0, plain, Vector2(0.97, 0.97))
	kit.block(Vector3(-1.0, 5.25, -0.8), Vector3(5.9, 1.05, 4.9), CYAN, 0.0, plain, Vector2(1.07, 1.08), Vector2.ZERO, MeshKit.GLASS)
	for x: float in [-3.95, -2.45, -1.0, 0.45, 1.95]:
		for face: float in [-1.0, 1.0]:
			kit.block(Vector3(x, 5.25, -0.8 + face * 2.50), Vector3(0.16, 1.1, 0.16), HULL, 0.0, Basis(Vector3.RIGHT, face * 0.18))
	for z: float in [-1.6, 0.0, 1.6]:
		for face: float in [-1.0, 1.0]:
			kit.block(Vector3(-1.0 + face * 3.0, 5.25, -0.8 + z), Vector3(0.16, 1.1, 0.16), HULL, 0.0, Basis(Vector3.BACK, -face * 0.18))
	kit.block(Vector3(-1.0, 5.98, -0.8), Vector3(7.0, 0.46, 6.0), TRIM, 0.0, plain, Vector2(0.88, 0.86))
	kit.block(Vector3(-1.0, 6.26, -0.8), Vector3(4.6, 0.20, 3.6), PALE, 0.0, plain, Vector2(0.92, 0.92))
	# Roof gear.
	kit.tube(Vector3(-2.2, 7.0, -1.4), 0.34, 0.26, 1.3, HULL)
	kit.tube(Vector3(-2.2, 9.0, -1.4), 0.09, 0.05, 3.0, DARK)
	for i: int in 3:
		kit.block(Vector3(-2.2, 8.0 + i * 0.75, -1.4), Vector3(1.1 - i * 0.25, 0.06, 0.06), TRIM, 0.0, Basis(Vector3.UP, i * 0.9))
	kit.tube(Vector3(-2.2, 10.55, -1.4), 0.07, 0.05, 0.14, EYE, 1.2)
	kit.turned(Vector3(0.6, 6.95, -0.6), [Vector2(0.0, -0.05), Vector2(0.30, 0.0), Vector2(0.62, 0.16), Vector2(0.86, 0.40), Vector2(0.82, 0.42), Vector2(0.58, 0.20), Vector2(0.0, 0.03)], PALE, 0.0, Basis(Vector3.RIGHT, 0.7))
	kit.tube(Vector3(0.6, 6.6, -0.8), 0.14, 0.10, 0.6, DARK)
	for i: int in 2:
		kit.block(Vector3(3.55, 4.25, -2.2 + i * 2.6), Vector3(1.7, 0.6, 1.9), HULL, 0.0, plain, Vector2(0.9, 0.9))
		kit.tube(Vector3(3.55, 4.60, -2.2 + i * 2.6), 0.66, 0.60, 0.16, DARK)
		for blade: int in 5:
			kit.block(Vector3(3.55, 4.68, -2.2 + i * 2.6), Vector3(1.05, 0.03, 0.12), HULL, 0.0, Basis(Vector3.UP, blade * TAU / 10.0))
	for i: int in 3:
		kit.tube(Vector3(5.62, 2.2, -1.1 - i * 0.42), 0.15, 0.15, 4.2, TRIM if i == 1 else DARK)
	# Two tanks on the left, strapped to a frame.
	for i: int in 2:
		var z := -1.7 + i * 2.4
		kit.turned(Vector3(-6.0, 1.9, z), [Vector2(0.0, -1.5), Vector2(0.5, -1.42), Vector2(0.82, -1.1), Vector2(0.88, -0.8), Vector2(0.88, 0.8), Vector2(0.82, 1.1), Vector2(0.5, 1.42), Vector2(0.0, 1.5)], PALE)
		for ring: float in [-0.7, 0.7]:
			kit.tube(Vector3(-6.0, 1.9 + ring, z), 0.92, 0.92, 0.14, TRIM)
	kit.block(Vector3(-6.0, 0.30, -0.5), Vector3(2.0, 0.4, 4.6), DARK)
	return kit.finish()


## A leafy canopy to sit on the game's 7 m trees: flat clumps of leaves facing every way.
static func canopy() -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(Color.WHITE)
	var mounds: Array[Array] = [[Vector3(0, 6.7, 0), Vector3(3.1, 1.15, 3.1), 150], [Vector3(1.9, 5.7, 0.9), Vector3(1.7, 0.7, 1.7), 45], [Vector3(-1.8, 5.8, -1.1), Vector3(1.7, 0.7, 1.6), 45], [Vector3(-0.6, 5.5, 1.9), Vector3(1.4, 0.6, 1.4), 32], [Vector3(0.2, 7.7, -0.1), Vector3(1.7, 0.7, 1.7), 50]]
	for mound: Array in mounds:
		for i: int in mound[2]:
			var way := Vector3(random.randfn(), random.randfn() + 0.35, random.randfn()).normalized()
			var middle: Vector3 = mound[0] + way * (mound[1] as Vector3) * random.randf_range(0.7, 1.0)
			var tilt := Basis(Vector3(random.randfn(), random.randfn(), random.randfn()).normalized(), random.randf_range(0.0, 1.0)) * Basis(Quaternion(Vector3.BACK, (way + Vector3(0, 0.5, 0)).normalized()))
			var size := random.randf_range(0.75, 1.15)
			var shade := clampf(0.25 + 0.75 * (way.y * 0.5 + 0.5), 0.0, 1.0)
			var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]
			for pick: int in [0, 1, 2, 0, 2, 3]:
				var corner := corners[pick]
				tool.set_uv(corner * 0.5 + Vector2(0.5, 0.5))
				tool.set_uv2(Vector2(shade, 0.6 + random.randf() * 0.2))
				tool.set_normal((way + Vector3(0, 0.4, 0)).normalized())
				tool.add_vertex(middle + tilt * Vector3(corner.x, corner.y, 0) * size)
	return tool.commit()


## A trunk with branches that reach up into the canopy.
static func trunk() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_limb(tool, [Vector3(0, -0.5, 0), Vector3(0.05, 0.4, 0), Vector3(0.16, 1.8, 0.05), Vector3(0.06, 3.4, 0.10), Vector3(0, 5.0, 0), Vector3(0, 6.6, 0)], [0.85, 0.50, 0.36, 0.30, 0.24, 0.10], 12)
	for i: int in 5:
		var turn := Basis(Vector3.UP, i * TAU / 5.0 + 0.5)
		_limb(tool, [turn * Vector3(0, 0.75, 0.12), turn * Vector3(0, 0.22, 0.62), turn * Vector3(0, -0.25, 1.15)], [0.22, 0.15, 0.05], 7)
		_limb(tool, [turn * Vector3(0, 3.6 + 0.2 * i, 0.05), turn * Vector3(0, 4.7, 0.9), turn * Vector3(0.2, 5.7, 1.9), turn * Vector3(0.2, 6.2, 2.4)], [0.17, 0.12, 0.08, 0.02], 7)
	tool.generate_tangents()
	return tool.commit()


static func _limb(tool: SurfaceTool, path: Array[Vector3], thick: Array[float], sides: int) -> void:
	var run := 0.0
	for i: int in path.size() - 1:
		var step := path[i].distance_to(path[i + 1])
		for side: int in sides:
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i]:
				var at := i + pick.x
				var along := (path[mini(at + 1, path.size() - 1)] - path[maxi(at - 1, 0)]).normalized()
				var turn := Basis(Quaternion(Vector3.UP, along))
				var angle := (side + pick.y) * TAU / sides
				var out := turn * Vector3(cos(angle), 0, sin(angle))
				tool.set_uv(Vector2(float(side + pick.y) / sides * 2.0, (run + step * pick.x) * 0.5))
				tool.set_normal(out)
				tool.add_vertex(path[at] + out * thick[at])
		run += step


## A plant of arching blades. Used small for grass and large for ferns.
static func blades(count: int, height: float, width: float, reach: float, parts: int, low: Color, high: Color, seed: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in count:
		var angle := i * 2.4 + random.randf() * 0.7
		var out := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-out.z, 0, out.x)
		var start := out * random.randf() * reach * 0.25
		var tall := height * random.randf_range(0.65, 1.1)
		var bend := reach * random.randf_range(0.6, 1.2)
		var color := high.lerp(low, random.randf() * 0.4)
		for part: int in parts:
			var spots: Array[Array] = []
			for end: int in 2:
				var t := float(part + end) / parts
				var middle := start + out * bend * t * t + Vector3(0, tall * sin(t * PI * 0.62), 0)
				var half := width * (1.0 - t * t) * 0.5 + 0.001
				spots.append([middle - side * half, middle + side * half, t])
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)] as Array[Vector2i]:
				var t: float = spots[pick.x][2]
				tool.set_color(low.lerp(color, t))
				tool.set_uv2(Vector2(0.35 + t, t * t * height))
				tool.set_normal((Vector3.UP + out * 0.35 + side * (pick.y - 0.5) * 0.8).normalized())
				tool.add_vertex(spots[pick.x][pick.y])
	return tool.commit()
