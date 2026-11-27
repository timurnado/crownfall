class_name TowerKit
extends RefCounted
## Hand-built tower models, modelled after art/concepts/towers_lineup.jpg with
## the same PBR stone, slate, wood and metal used by the rest of the world.
## Every tower: footprint <= ~3.2 m, 7-8.5 m tall, pivot at ground centre.
## `Head` (ballista, cannon) is a separate child that BattleView turns to aim.

## Height per tier (also where shots leave from) and the smaller widening: each
## upgrade makes the tower visibly taller without crowding its neighbours.
const TIER_SCALE := [1.0, 1.16, 1.32]
const TIER_XZ := [1.0, 1.05, 1.1]


static func tier_scale(level: int) -> Vector3:
	var i := clampi(level, 0, 2)
	return Vector3(TIER_XZ[i], TIER_SCALE[i], TIER_XZ[i])

static var _m: Dictionary = {}


static func _mats() -> Dictionary:
	if _m.is_empty():
		_m = {
			"stone": MeshKit.pbr("wall", 0.55, Color(0.84, 0.84, 0.86)),
			"stone_light": MeshKit.pbr("wall", 0.55, Color(0.98, 0.97, 0.95)),
			"stone_dark": MeshKit.pbr("wall", 0.55, Color(0.5, 0.5, 0.56)),
			"stone_ice": MeshKit.pbr("wall", 0.55, Color(0.62, 0.82, 1.15)),
			"stone_warm": MeshKit.pbr("wall", 0.7, Color(0.95, 0.86, 0.72)),
			"slate": MeshKit.pbr("roof", 0.9, Color(0.58, 0.6, 0.66)),
			"wood": MeshKit.pbr("wood", 0.8, Color(0.66, 0.52, 0.4)),
			"beam": MeshKit.pbr("wood", 0.8, Color(0.36, 0.26, 0.19)),
			"iron": MeshKit.plain(Color(0.16, 0.16, 0.18), 0.45, 0.85),
			"copper": MeshKit.plain(Color(0.72, 0.42, 0.25), 0.35, 1.0),
			"slit": MeshKit.plain(Color(0.05, 0.05, 0.06), 1.0),
			"rope": MeshKit.plain(Color(0.78, 0.7, 0.55), 0.9),
			"ice": MeshKit.plain(Color(0.62, 0.86, 1.0), 0.12, 0.0, 1.1),
			"ice_glow": MeshKit.plain(Color(0.55, 0.85, 1.0), 0.2, 0.0, 2.0),
			"arcane": MeshKit.plain(Color(0.55, 0.28, 1.0), 0.2, 0.0, 2.4),
			"venom": MeshKit.plain(Color(0.3, 0.75, 0.15), 0.1, 0.0, 0.9),
			"bronze": MeshKit.plain(Color(0.55, 0.36, 0.2), 0.4, 0.9),
			"ember": MeshKit.plain(Color(1.0, 0.32, 0.04), 0.5, 0.0, 1.8),
		}
	return _m


## Banner colour of each tier-3 branch (the base tower's accent otherwise).
const BRANCH_ACCENT := {"marksman": Color(0.2, 0.38, 0.22), "volley": Color(0.62, 0.16, 0.14),
	"mortar": Color(0.62, 0.48, 0.18), "firebomb": Color(0.86, 0.36, 0.1),
	"siege": Color(0.3, 0.3, 0.34), "repeater": Color(0.72, 0.56, 0.2),
	"glacier": Color(0.2, 0.36, 0.7), "blizzard": Color(0.86, 0.92, 0.98),
	"prism": Color(0.3, 0.7, 0.86), "sunlance": Color(0.92, 0.7, 0.2),
	"plague": Color(0.36, 0.42, 0.16), "acid": Color(0.78, 0.82, 0.12)}
const MARKSMAN_LIFT := 1.5


static func muzzle_height(type_id: String, level: int, branch := "") -> float:
	var k: float = TIER_SCALE[clampi(level, 0, 2)]
	match branch:
		"marksman": return (4.6 + MARKSMAN_LIFT + 1.2) * k
		"mortar": return 4.2 * k
	match type_id:
		"archer": return 5.3 * k
		"ballista": return 3.4 * k
		"cannon": return 3.6 * k
		"frost": return 7.6 * k
		"arcane": return 7.2 * k
		_: return 6.6 * k


## `branch` is the chosen tier-3 specialisation ("" for none); it changes the
## silhouette so a Marksman, a Volley tower, a Mortar and a Fire Bomb read apart.
## Baked meshes per look ("type|level|branch"): building a look in code takes
## ~20 ms on a desktop CPU (several times that on a phone), so it is done once,
## during the battle's warm-up, and later builds only make the nodes.
static var _baked: Dictionary = {}


static func build(type_id: String, level: int, branch := "") -> Node3D:
	var key := "%s|%d|%s" % [type_id, level, branch]
	if not _baked.has(key):
		var made := _make(type_id, level, branch)
		var h := made.get_node_or_null("Head") as MeshInstance3D
		_baked[key] = {"body": (made.get_node("Body") as MeshInstance3D).mesh, "head": h.mesh if h else null,
			"head_y": h.position.y if h else 0.0}
		made.free()
	var d: Dictionary = _baked[key]
	var k := tier_scale(level)
	var root := Node3D.new()
	root.add_child(_mesh_node("Body", d.body, 0.0, k))
	if d.head:
		root.add_child(_mesh_node("Head", d.head, d.head_y, k))
	return root


static func _mesh_node(node_name: String, mesh: Mesh, y: float, k: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position.y = y
	mi.scale = k
	return mi


static func _make(type_id: String, level: int, branch := "") -> Node3D:
	var k: float = TIER_SCALE[clampi(level, 0, 2)]
	var body := MeshKit.Assembly.new()
	var head := MeshKit.Assembly.new()
	var head_y := 0.0
	match type_id:
		"archer":
			if branch == "marksman":
				head_y = _archer(body, level, MARKSMAN_LIFT, false)
				_marksman_head(head)
			else:
				_archer(body, level)
				if branch == "volley":
					_volley_bays(body)
		"ballista":
			head_y = _ballista_base(body, level)
			match branch:
				"siege": _ballista_head(head, 3)  # a longer, heavier bow with an iron mantlet
				"repeater":
					_ballista_head(head, level)
					_repeater_magazine(head)
				_: _ballista_head(head, level)
		"cannon":
			head_y = _cannon_base(body, level)
			match branch:
				"mortar": _mortar_head(head)
				"firebomb":
					_cannon_head(head, level, true)
					_braziers(body)
				_: _cannon_head(head, level)
		"frost":
			_frost(body, level)
			match branch:
				"glacier": _glacier_crown(body)
				"blizzard": _blizzard_ring(body)
		"arcane":
			_arcane(body, level)
			match branch:
				"prism": _prism_orbs(body)
				"sunlance": _sunlance_spire(body)
		"venom":
			_venom(body, level)
			match branch:
				"plague": _plague_vents(body)
				"acid": _acid_tanks(body)
	_banners(body, type_id, level, branch)
	_tier_band(body, level)
	var root := Node3D.new()
	var bi := body.instance()
	bi.name = "Body"
	bi.scale = tier_scale(level)
	root.add_child(bi)
	if head._order.size() > 0:
		var hi := head.instance()
		hi.name = "Head"
		hi.position.y = head_y * k
		hi.scale = tier_scale(level)
		root.add_child(hi)
	return root


# --------------------------------------------------------------- helpers

static func _sq(half: float, y: float) -> Vector2:
	return Vector2(MeshKit.poly_r(half, 4), y)


static func _square(a: MeshKit.Assembly, pts: Array, mat: Material, y0 := 0.0) -> void:
	var prof := PackedVector2Array()
	for p in pts:
		prof.append(_sq(p.x, p.y))
	a.add(MeshKit.lathe(prof, 4, 45.0), MeshKit.at(Vector3(0, y0, 0)), mat)


static func _ring(a: MeshKit.Assembly, r: float, y: float, h: float, mat: Material, segs := 20) -> void:
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(r, y), Vector2(r, y + h)]), segs), Transform3D.IDENTITY, mat)


## A metal band round the tower's foot: bronze at tier 2, glowing gold at
## tier 3 (with four gold studs), read at a glance from the strategy camera.
static func _tier_band(a: MeshKit.Assembly, level: int) -> void:
	if level < 1:
		return
	var gold := level >= 2
	# Checked from the game camera on an RTX 4060: the first gold (emission 0.45)
	# read as a flat yellow plate, the first bronze vanished on the brown plot.
	var mat := MeshKit.plain(Color(0.95, 0.7, 0.26), 0.3, 1.0, 0.2) if gold else MeshKit.plain(Color(0.86, 0.56, 0.3), 0.35, 0.6, 0.08)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(2.25, 0.0), Vector2(2.25, 0.3), Vector2(1.9, 0.38), Vector2(1.75, 0.3)]), 28, 0.0, false), Transform3D.IDENTITY, mat)
	if gold:
		for i in 4:
			var ang := TAU * (i + 0.5) / 4.0
			a.add(MeshKit.sphere(0.2, 8), MeshKit.at(Vector3(cos(ang) * 2.15, 0.42, sin(ang) * 2.15)), mat)


## Arrow slit / window on a wall face. `face` is the outward direction angle in degrees.
static func _slit(a: MeshKit.Assembly, face_deg: float, dist: float, y: float, w: float, h: float, mat: Material) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(face_deg))
	a.add(MeshKit.box(Vector3(w, h, 0.12)), Transform3D(b, b * Vector3(0, y, dist)), mat)


static func _banners(a: MeshKit.Assembly, type_id: String, level: int, branch := "") -> void:
	if level < 1:
		return
	var m := _mats()
	var cloth := MeshKit.plain(Color(BRANCH_ACCENT.get(branch, TowerModels.ACCENT[type_id])).darkened(0.15), 0.9)
	var poles := [Vector2(-1.85, 1.1)] if level == 1 else [Vector2(-1.85, 1.1), Vector2(1.85, 1.1)]
	for p in poles:
		a.add(MeshKit.cyl(0.06, 0.06, 3.4, 6), MeshKit.at(Vector3(p.x, 1.7, p.y)), m.beam)
		a.add(MeshKit.box(Vector3(0.05, 1.4, 0.75)), MeshKit.at(Vector3(p.x, 2.65, p.y + 0.4)), cloth)
		if level >= 2:
			a.add(MeshKit.sphere(0.13, 8), MeshKit.at(Vector3(p.x, 3.45, p.y)), MeshKit.plain(Color(0.95, 0.75, 0.3), 0.3, 1.0))


# --------------------------------------------------------------- archer

## `lift` makes the shaft taller (Marksman); without a roof the hoarding becomes
## an open fighting deck. Returns the deck height (where a head sits).
static func _archer(a: MeshKit.Assembly, level: int, lift := 0.0, roof := true) -> float:
	var m := _mats()
	var top := 4.4 + lift
	# battered plinth, tapering shaft, string course
	_square(a, [Vector2(1.45, 0.0), Vector2(1.3, 0.7), Vector2(1.12, 0.7), Vector2(1.0, top)], m.stone)
	_square(a, [Vector2(1.12, top - 0.15), Vector2(1.12, top + 0.05)], m.stone_light)
	# corner quoins (lighter stones up the edges)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			for i in 6 + int(lift / 0.58):
				var y := 0.9 + i * 0.58
				var half := lerpf(1.1, 1.0, y / top)
				var big := i % 2 == 0
				a.add(MeshKit.box(Vector3(0.42 if big else 0.26, 0.26, 0.26 if big else 0.42)), MeshKit.at(Vector3(cx * (half - 0.08), y, cz * (half - 0.08))), m.stone_light)
	# slits, door
	for f in [0.0, 90.0, 180.0, 270.0]:
		_slit(a, f, 1.03, 2.5, 0.16, 0.75, m.slit)
	_slit(a, 0.0, 1.06, 3.7, 0.16, 0.6, m.slit)
	if lift > 0.0:
		for f in [90.0, 270.0]:
			_slit(a, f, 1.0, 3.7 + lift * 0.6, 0.16, 0.6, m.slit)
	_slit(a, 0.0, 1.32, 0.95, 0.75, 1.3, m.beam)
	a.add(MeshKit.box(Vector3(0.95, 0.18, 0.2)), MeshKit.at(Vector3(0, 1.66, 1.3)), m.stone_light)
	var hy := top + 0.05
	if not roof:
		# open deck: corbelled stone platform with a crenellated parapet
		_square(a, [Vector2(1.0, hy - 0.4), Vector2(1.4, hy), Vector2(1.4, hy + 0.55)], m.stone_light)
		_square(a, [Vector2(1.22, hy + 0.55), Vector2(1.22, hy + 0.15)], m.stone)
		_square(a, [Vector2(1.22, hy + 0.15), Vector2(0.01, hy + 0.15)], m.beam)
		for f in [0.0, 90.0, 180.0, 270.0]:
			var b := Basis(Vector3.UP, deg_to_rad(f))
			for sx in [-0.9, 0.0, 0.9]:
				a.add(MeshKit.box(Vector3(0.48, 0.5, 0.26)), Transform3D(b, b * Vector3(sx, hy + 0.8, 1.27)), m.stone_light)
		# lookout pole with a pennant
		a.add(MeshKit.cyl(0.05, 0.05, 2.4, 6), MeshKit.at(Vector3(-1.1, hy + 1.7, -1.1)), m.beam)
		a.add(MeshKit.box(Vector3(0.04, 0.5, 0.9)), MeshKit.at(Vector3(-1.1, hy + 2.6, -0.62)), MeshKit.plain(Color(BRANCH_ACCENT.marksman), 0.9))
		return hy + 0.15
	# timber hoarding: floor, posts, plank skirt, rails
	var hh := 1.35
	_square(a, [Vector2(1.42, hy), Vector2(1.42, hy + 0.14)], m.beam)
	_square(a, [Vector2(1.36, hy + 0.14), Vector2(1.36, hy + 0.7)], m.wood)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			a.add(MeshKit.box(Vector3(0.2, hh, 0.2)), MeshKit.at(Vector3(cx * 1.33, hy + hh * 0.5, cz * 1.33)), m.beam)
	for f in [0.0, 90.0, 180.0, 270.0]:
		var b := Basis(Vector3.UP, deg_to_rad(f))
		a.add(MeshKit.box(Vector3(0.14, hh - 0.6, 0.14)), Transform3D(b, b * Vector3(0, hy + 0.7 + (hh - 0.6) * 0.5, 1.33)), m.beam)
		a.add(MeshKit.box(Vector3(2.8, 0.12, 0.14)), Transform3D(b, b * Vector3(0, hy + hh, 1.36)), m.beam)
		# diagonal struts under the hoarding
		for sx in [-0.7, 0.7]:
			a.add(MeshKit.box(Vector3(0.12, 0.85, 0.12)), Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(35)), b * Vector3(sx, hy - 0.32, 1.2)), m.beam)
	# slate pyramid roof with eaves and finial
	var ry := hy + hh
	_square(a, [Vector2(1.72, ry - 0.05), Vector2(1.6, ry + 0.25), Vector2(0.05, ry + 2.3 + level * 0.25)], m.slate)
	a.add(MeshKit.cyl(0.03, 0.07, 0.8, 6), MeshKit.at(Vector3(0, ry + 2.6 + level * 0.25, 0)), m.iron)
	# ridge caps down the hips of the roof
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var foot := Vector3(cx * 1.62, ry + 0.22, cz * 1.62)
			var peak := Vector3(0, ry + 2.3 + level * 0.25, 0)
			a.add(MeshKit.tube(PackedVector3Array([foot, peak]), PackedFloat32Array([0.07, 0.05]), 4), Transform3D.IDENTITY, m.beam)
	# the archers themselves, one more per tier, bows up over the plank skirt
	_archer_figures(a, 1 + level, hy + 0.14, 1.2)
	if level >= 1:  # painted shields hung on the skirt
		var shield := MeshKit.plain(Color(TowerModels.ACCENT.archer), 0.7)
		var faces := [90.0, 270.0] if level == 1 else [0.0, 90.0, 180.0, 270.0]
		for f in faces:
			var b := Basis(Vector3.UP, deg_to_rad(f))
			for sx in [-0.75, 0.75]:
				a.add(MeshKit.cyl(0.26, 0.26, 0.06, 10), Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), b * Vector3(sx, hy + 0.42, 1.42)), shield)
				a.add(MeshKit.sphere(0.07, 6), MeshKit.at(b * Vector3(sx, hy + 0.42, 1.46)), m.iron)
	if level >= 2:
		a.add(MeshKit.sphere(0.2, 10), MeshKit.at(Vector3(0, ry + 2.62 + level * 0.25, 0)), m.bronze)
	return hy


## Arrow Volley: three timber archer bays cantilevered out of the shaft, each
## with its own little slate roof and a rack of arrows.
static func _volley_bays(a: MeshKit.Assembly) -> void:
	var m := _mats()
	var hy := 2.9  # below the hoarding, so they read as separate balconies
	for f in [0.0, 120.0, 240.0]:
		var b := Basis(Vector3.UP, deg_to_rad(f + 45.0))
		var c := b * Vector3(0, 0, 1.55)
		a.add(MeshKit.box(Vector3(1.0, 0.12, 0.9)), Transform3D(b, c + Vector3(0, hy, 0)), m.beam)
		a.add(MeshKit.box(Vector3(1.0, 0.6, 0.08)), Transform3D(b, c + b * Vector3(0, 0, 0.42) + Vector3(0, hy + 0.36, 0)), m.wood)
		for sx in [-0.45, 0.45]:
			a.add(MeshKit.box(Vector3(0.1, 1.2, 0.1)), Transform3D(b, c + b * Vector3(sx, 0, 0.4) + Vector3(0, hy + 0.6, 0)), m.beam)
		a.add(MeshKit.box(Vector3(0.1, 0.9, 0.1)), Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(-40)), c + b * Vector3(0, 0, -0.1) + Vector3(0, hy - 0.4, 0)), m.beam)
		a.add(MeshKit.cyl(0.85, 0.05, 0.7, 4), Transform3D(b * Basis(Vector3.UP, PI * 0.25), c + Vector3(0, hy + 1.55, 0)), m.slate)
		for i in 4:  # arrow rack
			a.add(MeshKit.cyl(0.02, 0.02, 0.7, 4), Transform3D(b * Basis(Vector3.FORWARD, deg_to_rad(8 * (i - 1.5))), c + b * Vector3(-0.2 + i * 0.12, 0, 0.3) + Vector3(0, hy + 0.55, 0)), m.rope)


## Marksman: a long-armed arbalest on a turntable (turned toward the target).
static func _marksman_head(a: MeshKit.Assembly) -> void:
	var m := _mats()
	a.add(MeshKit.cyl(0.55, 0.6, 0.18, 14), MeshKit.at(Vector3(0, 0.09, 0)), m.beam)
	a.add(MeshKit.box(Vector3(0.22, 0.9, 0.22)), MeshKit.at(Vector3(0, 0.6, -0.1)), m.wood)
	var y := 1.1
	a.add(MeshKit.box(Vector3(0.18, 0.16, 2.6)), MeshKit.at(Vector3(0, y, 0.3), Vector3(-5, 0, 0)), m.wood)
	var front := Vector3(0, y + 0.1, 1.5)
	var tips: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		var pts := PackedVector3Array([front, front + Vector3(side * 0.7, 0.04, -0.15), front + Vector3(side * 1.3, 0.08, -0.55)])
		a.add(MeshKit.tube(pts, PackedFloat32Array([0.08, 0.065, 0.045]), 6), Transform3D.IDENTITY, m.beam)
		tips.append(pts[2])
	var nock := front + Vector3(0, 0.04, -1.0)
	for tp in tips:
		a.add(MeshKit.tube(PackedVector3Array([tp, nock]), PackedFloat32Array([0.018, 0.018]), 4), Transform3D.IDENTITY, m.rope)
	a.add(MeshKit.cyl(0.035, 0.035, 1.9, 5), MeshKit.at(nock + Vector3(0, 0.03, 0.95), Vector3(90, 0, 0)), m.wood)
	a.add(MeshKit.cyl(0.0, 0.07, 0.22, 5), MeshKit.at(nock + Vector3(0, 0.03, 1.95), Vector3(90, 0, 0)), m.iron)


# --------------------------------------------------------------- ballista

static func _ballista_base(a: MeshKit.Assembly, level := 0) -> float:
	var m := _mats()
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.62, 0.0), Vector2(1.5, 0.5), Vector2(1.45, 1.75)]), 22), Transform3D.IDENTITY, m.stone)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.45, 1.75), Vector2(1.6, 1.9), Vector2(1.6, 2.05)]), 22), Transform3D.IDENTITY, m.stone_light)
	a.add(MeshKit.cyl(1.52, 1.52, 0.14, 22), MeshKit.at(Vector3(0, 2.1, 0)), m.wood)
	for i in 6:
		a.add(MeshKit.box(Vector3(0.12, 0.05, 2.9)), Transform3D(Basis(Vector3.UP, i * PI / 6.0), Vector3(0, 2.18, 0)), m.beam)
	_slit(a, 0.0, 1.5, 0.95, 0.75, 1.25, m.beam)
	_door_studs(a, 0.0, 1.53, 0.95)
	# sloped buttresses at the foot
	for i in 4:
		var ang := (i + 0.5) * TAU / 4.0
		var b := Basis(Vector3.UP, -ang + PI * 0.5)
		a.add(MeshKit.box(Vector3(0.45, 1.3, 0.5)), Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(-12)), Vector3(cos(ang), 0, sin(ang)) * 1.62 + Vector3(0, 0.6, 0)), m.stone_light)
	if level == 0:  # a timber breastwork round the deck
		for i in 14:
			var ang := (i + 0.5) * TAU / 14.0
			a.add(MeshKit.cyl(0.07, 0.08, 0.6, 5), MeshKit.at(Vector3(cos(ang) * 1.5, 2.45, sin(ang) * 1.5)), m.beam)
		_ring(a, 1.5, 2.6, 0.1, m.wood, 14)
	else:  # stone merlons on corbels; the bolts fly over them
		_corbels(a, 1.62, 1.68, 12, m.stone)
		_merlons(a, 1.55, 2.2, 6 + level * 2, 0.42, 0.45, m.stone_light)
	return 2.2


static func _ballista_head(a: MeshKit.Assembly, level: int) -> void:
	var m := _mats()
	var s := 1.0 + level * 0.12
	# turntable and A-frame mount
	a.add(MeshKit.cyl(0.75, 0.8, 0.22, 16), MeshKit.at(Vector3(0, 0.11, 0)), m.beam)
	for sx in [-0.35, 0.35]:
		a.add(MeshKit.box(Vector3(0.14, 1.1, 0.16)), MeshKit.at(Vector3(sx, 0.7, 0.0), Vector3(0, 0, -sx * 40)), m.wood)
	a.add(MeshKit.box(Vector3(0.9, 0.14, 0.16)), MeshKit.at(Vector3(0, 1.2, 0)), m.beam)
	# stock (rail) tilted slightly up
	var stock := Basis(Vector3.RIGHT, deg_to_rad(-6))
	a.add(MeshKit.box(Vector3(0.3, 0.22, 3.1 * s)), Transform3D(stock, Vector3(0, 1.35, 0.35)), m.wood)
	a.add(MeshKit.box(Vector3(0.34, 0.06, 0.25)), Transform3D(stock, stock * Vector3(0, 0.0, 1.5 * s) + Vector3(0, 1.35, 0.35)), m.iron)
	# bow frame at the front and curved arms
	var front := Vector3(0, 1.35 + 0.16 * s, 0.35 + 1.45 * s)
	a.add(MeshKit.box(Vector3(0.6, 0.5, 0.3)), MeshKit.at(front), m.beam)
	var tips: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		var pts := PackedVector3Array([front + Vector3(side * 0.25, 0, 0), front + Vector3(side * 0.8 * s, 0.05, -0.12),
			front + Vector3(side * 1.35 * s, 0.1, -0.45), front + Vector3(side * 1.7 * s, 0.12, -0.9)])
		a.add(MeshKit.tube(pts, PackedFloat32Array([0.11, 0.1, 0.08, 0.06]), 7), Transform3D.IDENTITY, m.wood)
		a.add(MeshKit.cyl(0.075, 0.075, 0.12, 8), MeshKit.at(pts[1], Vector3(0, 0, 90)), m.iron)
		tips.append(pts[3])
	# bowstring drawn back to the trigger, bolt loaded
	var nock := Vector3(0, front.y + 0.12, front.z - 1.25 * s)
	for t in tips:
		a.add(MeshKit.tube(PackedVector3Array([t, nock]), PackedFloat32Array([0.022, 0.022]), 4), Transform3D.IDENTITY, m.rope)
	a.add(MeshKit.cyl(0.05, 0.05, 2.3 * s, 6), MeshKit.at(Vector3(0, nock.y + 0.02, nock.z + 1.1 * s), Vector3(90, 0, 0)), m.wood)
	a.add(MeshKit.cyl(0.0, 0.1, 0.3, 6), MeshKit.at(Vector3(0, nock.y + 0.02, nock.z + 2.35 * s), Vector3(90, 0, 0)), m.iron)
	# winch at the back
	a.add(MeshKit.cyl(0.14, 0.14, 0.55, 10), MeshKit.at(Vector3(0, 1.2, -0.9 * s), Vector3(0, 0, 90)), m.beam)
	if level >= 2:
		a.add(MeshKit.box(Vector3(1.1, 0.75, 0.08)), MeshKit.at(Vector3(0, 1.75, 0.3 + 1.75 * s)), m.iron)


# --------------------------------------------------------------- cannon

static func _cannon_base(a: MeshKit.Assembly, level: int) -> float:
	var m := _mats()
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.7, 0.0), Vector2(1.52, 0.8), Vector2(1.5, 2.55)]), 24), Transform3D.IDENTITY, m.stone)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.5, 0.75), Vector2(1.56, 0.8), Vector2(1.56, 0.95), Vector2(1.52, 0.98)]), 24, 0.0, false), Transform3D.IDENTITY, m.stone_light)
	# corbelled parapet
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.5, 2.55), Vector2(1.68, 2.75), Vector2(1.68, 3.25)]), 24, 0.0, false), Transform3D.IDENTITY, m.stone_light)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.42, 3.25), Vector2(1.42, 2.75)]), 24, 0.0, false), Transform3D.IDENTITY, m.stone)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.42, 3.25), Vector2(1.68, 3.25)]), 24, 0.0, false), Transform3D.IDENTITY, m.stone_light)
	a.add(MeshKit.cyl(1.44, 1.44, 0.1, 24), MeshKit.at(Vector3(0, 2.75, 0)), m.stone_dark)
	for i in 8:
		var ang := (i + 0.5) * TAU / 8.0
		a.add(MeshKit.box(Vector3(0.62, 0.55, 0.3)), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), Vector3(cos(ang) * 1.55, 3.52, sin(ang) * 1.55)), m.stone_light)
	for f in [45.0, 135.0, 225.0, 315.0]:
		_slit(a, f, 1.52, 1.6, 0.15, 0.6, m.slit)
	_slit(a, 0.0, 1.53, 0.95, 0.75, 1.25, m.beam)
	_door_studs(a, 0.0, 1.56, 0.95)
	_corbels(a, 1.6, 2.45, 16, m.stone)
	for side in [-1.0, 1.0]:  # dressed stones round the door
		for i in 4:
			a.add(MeshKit.box(Vector3(0.22 if i % 2 == 0 else 0.16, 0.3, 0.16)), MeshKit.at(Vector3(side * 0.5, 0.35 + i * 0.4, 1.5)), m.stone_light)
	if level >= 1:  # powder barrels by the door
		for p in [Vector3(1.0, 0.0, 1.35), Vector3(1.32, 0.0, 0.95)]:
			a.add(MeshKit.lathe(PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.3, 0.3), Vector2(0.24, 0.6)]), 10), MeshKit.at(p), m.wood)
			for y in [0.12, 0.48]:
				a.add(MeshKit.cyl(0.27, 0.27, 0.05, 10), MeshKit.at(p + Vector3(0, y, 0)), m.iron)
	if level >= 2:  # gilded caps on the merlons and a bronze band round the parapet
		_ring(a, 1.69, 2.95, 0.12, m.bronze, 24)
		for i in [0, 2, 4, 6]:
			var ang: float = (i + 0.5) * TAU / 8.0
			a.add(MeshKit.sphere(0.13, 8), MeshKit.at(Vector3(cos(ang) * 1.55, 3.88, sin(ang) * 1.55)), m.bronze)
	return 2.82


static func _cannon_head(a: MeshKit.Assembly, level: int, fire := false) -> void:
	var m := _mats()
	var metal: Material = m.bronze if fire else m.iron
	var s := 1.0 + level * 0.14
	# carriage: two cheeks, axle, spoked wheels
	for sx in [-0.38, 0.38]:
		a.add(MeshKit.box(Vector3(0.12, 0.45, 1.3)), MeshKit.at(Vector3(sx * s, 0.35, -0.05), Vector3(8, 0, 0)), m.wood)
		a.add(MeshKit.cyl(0.36, 0.36, 0.1, 14), MeshKit.at(Vector3(sx * s * 1.35, 0.36, 0.25), Vector3(0, 0, 90)), m.beam)
		a.add(MeshKit.cyl(0.38, 0.38, 0.06, 14), MeshKit.at(Vector3(sx * s * 1.42, 0.36, 0.25), Vector3(0, 0, 90)), m.iron)
	a.add(MeshKit.cyl(0.06, 0.06, 1.25 * s, 6), MeshKit.at(Vector3(0, 0.36, 0.25), Vector3(0, 0, 90)), m.iron)
	# barrel: lathe along +Y, then laid forward with a slight elevation
	var prof := PackedVector2Array([Vector2(0.0, -0.75), Vector2(0.2, -0.72), Vector2(0.3, -0.6), Vector2(0.3, -0.45),
		Vector2(0.34, -0.42), Vector2(0.34, -0.3), Vector2(0.27, -0.25), Vector2(0.22, 1.15), Vector2(0.27, 1.2), Vector2(0.27, 1.35), Vector2(0.18, 1.35)])
	var barrel := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(80)).scaled(Vector3.ONE * s), Vector3(0, 0.72, 0.15))
	a.add(MeshKit.lathe(prof, 14), barrel, metal)
	if fire:  # embers glowing in the muzzle, fire pots on the carriage
		a.add(MeshKit.cyl(0.17, 0.17, 0.05, 12), Transform3D(barrel.basis, barrel * Vector3(0, 1.33, 0)), m.ember)
		for p in [Vector3(0.8, 0.2, -0.7), Vector3(0.62, 0.2, -0.85)]:
			a.add(MeshKit.sphere(0.15, 8), MeshKit.at(p), m.copper)
			a.add(MeshKit.sphere(0.05, 6), MeshKit.at(p + Vector3(0, 0.15, 0)), m.ember)
	a.add(MeshKit.sphere(0.12, 8), Transform3D(Basis(), barrel * Vector3(0, -0.85, 0)), m.iron)
	a.add(MeshKit.cyl(0.07, 0.07, 0.95 * s, 8), MeshKit.at(Vector3(0, 0.62, 0.15), Vector3(0, 0, 90)), m.iron)
	# shot pile
	for p in [Vector3(-0.85, 0.12, -0.75), Vector3(-0.62, 0.12, -0.8), Vector3(-0.74, 0.3, -0.76)]:
		a.add(MeshKit.sphere(0.13, 8), MeshKit.at(p), m.iron)


## Mortar: a squat, wide-mouthed iron tube on a heavy timber bed, aimed high.
static func _mortar_head(a: MeshKit.Assembly) -> void:
	var m := _mats()
	a.add(MeshKit.box(Vector3(1.5, 0.35, 1.7)), MeshKit.at(Vector3(0, 0.18, 0)), m.beam)
	for sx in [-0.62, 0.62]:
		a.add(MeshKit.box(Vector3(0.18, 0.75, 1.3)), MeshKit.at(Vector3(sx, 0.7, 0)), m.wood)
	a.add(MeshKit.cyl(0.09, 0.09, 1.5, 8), MeshKit.at(Vector3(0, 0.85, -0.1), Vector3(0, 0, 90)), m.iron)
	var prof := PackedVector2Array([Vector2(0.0, -0.55), Vector2(0.42, -0.5), Vector2(0.5, -0.3), Vector2(0.5, -0.1),
		Vector2(0.44, 0.0), Vector2(0.44, 0.75), Vector2(0.56, 0.82), Vector2(0.56, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 0.4)])
	var tube := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(38)), Vector3(0, 0.95, -0.1))
	a.add(MeshKit.lathe(prof, 16, 0.0, false), tube, m.iron)
	for y in [0.15, 0.5]:
		a.add(MeshKit.cyl(0.47, 0.47, 0.08, 16), Transform3D(tube.basis, tube * Vector3(0, y, 0)), m.stone_dark)
	for p in [Vector3(-0.55, 0.5, 0.75), Vector3(-0.2, 0.5, 0.82), Vector3(-0.38, 0.72, 0.78)]:
		a.add(MeshKit.sphere(0.2, 8), MeshKit.at(p), m.iron)


## Fire Bomb: braziers burning on the parapet.
static func _braziers(a: MeshKit.Assembly) -> void:
	var m := _mats()
	for i in [1, 4, 6]:
		var ang: float = (i + 0.5) * TAU / 8.0
		var p := Vector3(cos(ang) * 1.55, 3.8, sin(ang) * 1.55)
		a.add(MeshKit.cyl(0.12, 0.2, 0.18, 8), MeshKit.at(p), m.iron)
		a.add(MeshKit.blob(0.17, 0.3, float(i), 6, 1.3), MeshKit.at(p + Vector3(0, 0.15, 0)), m.ember)


# --------------------------------------------------------------- frost

static func _frost(a: MeshKit.Assembly, level: int) -> void:
	var m := _mats()
	var hx := func(half: float, y: float) -> Vector2: return Vector2(MeshKit.poly_r(half, 6), y)
	a.add(MeshKit.lathe(PackedVector2Array([hx.call(1.4, 0.0), hx.call(1.25, 0.55), hx.call(1.05, 0.55), hx.call(0.95, 5.6)]), 6, 30.0), Transform3D.IDENTITY, m.stone_ice)
	# pilasters on every second face
	for i in 3:
		var ang := deg_to_rad(i * 120.0 + 30.0)
		var b := Basis(Vector3.UP, -ang + PI * 0.5)
		a.add(MeshKit.box(Vector3(0.36, 5.0, 0.24)), Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(-1.2)), Vector3(cos(ang), 0, sin(ang)) * 0.98 + Vector3(0, 3.0, 0)), m.stone_light)
	# crown with spikes
	a.add(MeshKit.lathe(PackedVector2Array([hx.call(0.95, 5.6), hx.call(1.2, 5.85), hx.call(1.2, 6.2), hx.call(0.9, 6.25)]), 6, 30.0), Transform3D.IDENTITY, m.stone_light)
	for i in 6:
		var ang := deg_to_rad(i * 60.0)
		a.add(MeshKit.cyl(0.14, 0.0, 0.55, 4), MeshKit.at(Vector3(cos(ang), 0, sin(ang)) * 1.1 + Vector3(0, 6.45, 0)), m.ice)
	# glowing slits
	for f in [30.0, 150.0, 270.0]:
		_slit(a, f, 0.99, 2.4, 0.14, 0.7, m.ice_glow)
		_slit(a, f + 60.0, 0.97, 4.0, 0.14, 0.6, m.ice_glow)
	_slit(a, 30.0, 1.06, 0.95, 0.7, 1.2, m.beam)
	_door_studs(a, 30.0, 1.09, 0.95)
	for i in 12:  # icicles under the crown, longer each tier
		var ang := deg_to_rad(i * 30.0 + 15.0)
		var ln := (0.35 + 0.25 * float(i % 3)) * (1.0 + level * 0.35)
		a.add(MeshKit.cyl(0.06, 0.0, ln, 4), MeshKit.at(Vector3(cos(ang), 0, sin(ang)) * 1.08 + Vector3(0, 5.75 - ln * 0.5, 0), Vector3(180, 0, 0)), m.ice)
	if level >= 1:  # frozen shards breaking out round the foot
		var shard := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.3), Vector2(0.18, 1.0), Vector2(0.0, 1.4)])
		for i in 3 + level * 2:
			var ang := i * TAU / (3 + level * 2) + 0.3
			var tilt := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(22.0))
			a.add(MeshKit.lathe(shard, 5, 0.0), Transform3D(tilt.scaled(Vector3.ONE * (0.8 + 0.25 * float(i % 2))), Vector3(sin(ang), 0, cos(ang)) * 1.15), m.ice)
	if level >= 2:
		_ring(a, 1.22, 5.9, 0.12, m.ice_glow, 6)
	# crystal cluster
	var crystal := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.42, 0.55), Vector2(0.34, 1.7), Vector2(0.0, 2.45)])
	a.add(MeshKit.lathe(crystal, 6, 0.0), MeshKit.at(Vector3(0, 6.05, 0), Vector3.ZERO, Vector3.ONE * (1.0 + level * 0.12)), m.ice)
	for i in 4 + level:
		var ang := i * TAU / (4 + level) + 0.4
		var tilt := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(24.0))
		a.add(MeshKit.lathe(crystal, 6, 0.0), Transform3D(tilt.scaled(Vector3.ONE * 0.5), Vector3(sin(ang), 0, cos(ang)) * 0.42 + Vector3(0, 6.15, 0)), m.ice)


# --------------------------------------------------------------- arcane

static func _arcane(a: MeshKit.Assembly, level: int) -> void:
	var m := _mats()
	var oc := func(half: float, y: float) -> Vector2: return Vector2(MeshKit.poly_r(half, 8), y)
	a.add(MeshKit.lathe(PackedVector2Array([oc.call(1.55, 0.0), oc.call(1.4, 0.5), oc.call(1.22, 0.5), oc.call(1.1, 5.0)]), 8, 22.5), Transform3D.IDENTITY, m.stone_dark)
	a.add(MeshKit.lathe(PackedVector2Array([oc.call(1.1, 5.0), oc.call(1.38, 5.3), oc.call(1.38, 5.65), oc.call(1.0, 5.7)]), 8, 22.5), Transform3D.IDENTITY, m.stone_dark)
	# ribs on the corners
	for i in 8:
		var ang := deg_to_rad(i * 45.0 + 22.5)
		var r := MeshKit.poly_r(1.16, 8)
		a.add(MeshKit.box(Vector3(0.14, 4.4, 0.14)), Transform3D(Basis(Vector3.UP, -ang), Vector3(cos(ang), 0, sin(ang)) * r + Vector3(0, 2.75, 0)), m.stone)
	# glowing gothic windows and door
	for f in [0.0, 90.0, 180.0, 270.0]:
		_slit(a, f, 1.12, 3.0, 0.24, 0.9, m.arcane)
		a.add(MeshKit.cyl(0.12, 0.12, 0.1, 8), Transform3D(Basis(Vector3.UP, deg_to_rad(f)) * Basis(Vector3.RIGHT, PI * 0.5), Basis(Vector3.UP, deg_to_rad(f)) * Vector3(0, 3.45, 1.12)), m.arcane)
	_slit(a, 45.0, 1.2, 0.95, 0.75, 1.3, m.slit)
	# four curved horns holding the orb
	for i in 4:
		var ang := i * TAU / 4.0 + PI * 0.25
		var d := Vector3(cos(ang), 0, sin(ang))
		var pts := PackedVector3Array([d * 1.05 + Vector3(0, 5.6, 0), d * 1.3 + Vector3(0, 6.5, 0), d * 1.18 + Vector3(0, 7.5, 0), d * 0.72 + Vector3(0, 8.3 + level * 0.15, 0)])
		a.add(MeshKit.tube(pts, PackedFloat32Array([0.24, 0.2, 0.14, 0.04]), 7), Transform3D.IDENTITY, m.stone_dark)
	a.add(MeshKit.sphere(0.55 + level * 0.08, 16), MeshKit.at(Vector3(0, 7.15, 0)), m.arcane)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 0.88
	a.add(torus, MeshKit.at(Vector3(0, 7.15, 0), Vector3(70, 0, 20)), m.arcane)
	a.add(MeshKit.cyl(0.5, 0.75, 0.25, 8), MeshKit.at(Vector3(0, 5.8, 0)), m.stone)
	_door_studs(a, 45.0, 1.23, 0.95)
	_corbels(a, 1.2, 4.88, 8, m.stone)
	if level >= 1:  # rune stones hanging in the air round the shaft
		for i in 2 + level:
			var ang := i * TAU / (2 + level) + 0.7
			var p := Vector3(cos(ang), 0, sin(ang)) * 1.95 + Vector3(0, 3.4 + 0.5 * float(i % 2), 0)
			var b := Basis(Vector3.UP, -ang + PI * 0.5) * Basis(Vector3.FORWARD, 0.15 * float(i % 3 - 1))
			a.add(MeshKit.box(Vector3(0.42, 0.75, 0.2)), Transform3D(b, p), m.stone_dark)
			a.add(MeshKit.box(Vector3(0.1, 0.4, 0.04)), Transform3D(b, p + b * Vector3(0, 0, 0.12)), m.arcane)
	if level >= 2:
		_ring(a, 1.4, 5.38, 0.14, m.bronze, 8)


# ---------------------------------------------------- tier-3 branch parts
# Each branch adds a part that reads from the default camera distance.

## Repeating Ballista: a box magazine of bolts over the rail.
static func _repeater_magazine(a: MeshKit.Assembly) -> void:
	var m := _mats()
	a.add(MeshKit.box(Vector3(0.62, 0.42, 0.9)), MeshKit.at(Vector3(0, 1.82, 0.2)), m.beam)
	for x in [-0.18, 0.0, 0.18]:
		a.add(MeshKit.cyl(0.04, 0.04, 1.2, 6), MeshKit.at(Vector3(x, 2.1, 0.25), Vector3(90, 0, 0)), m.wood)
		a.add(MeshKit.cyl(0.0, 0.07, 0.18, 6), MeshKit.at(Vector3(x, 2.1, 0.92), Vector3(90, 0, 0)), m.iron)
	a.add(MeshKit.box(Vector3(0.7, 0.06, 0.96)), MeshKit.at(Vector3(0, 2.04, 0.2)), m.iron)


## Deep Freeze: a great dark-blue crystal and a frozen collar at the crown.
static func _glacier_crown(a: MeshKit.Assembly) -> void:
	var m := _mats()
	var shard := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.6, 0.7), Vector2(0.5, 2.4), Vector2(0.0, 3.5)])
	a.add(MeshKit.lathe(shard, 6, 0.0), MeshKit.at(Vector3(0, 6.2, 0)), m.ice_glow)
	for i in 6:
		var ang := i * TAU / 6.0
		a.add(MeshKit.cyl(0.22, 0.0, 1.1, 5), Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(35.0)), Vector3(sin(ang), 0, cos(ang)) * 1.0 + Vector3(0, 5.9, 0)), m.ice)


## Blizzard: a ring of crystals floating wide around the crown.
static func _blizzard_ring(a: MeshKit.Assembly) -> void:
	var m := _mats()
	var crystal := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.22, 0.3), Vector2(0.18, 0.9), Vector2(0.0, 1.3)])
	for i in 8:
		var ang := i * TAU / 8.0
		var p := Vector3(cos(ang), 0, sin(ang)) * 2.0 + Vector3(0, 6.6 + 0.35 * sin(ang * 3.0), 0)
		a.add(MeshKit.lathe(crystal, 5, 0.0), Transform3D(Basis(Vector3.UP, ang).rotated(Vector3(cos(ang), 0, sin(ang)), 0.5), p), m.ice)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.95
	torus.outer_radius = 2.02
	a.add(torus, MeshKit.at(Vector3(0, 6.6, 0)), m.ice_glow)


## Prism Spire: three small orbs circling the great one.
static func _prism_orbs(a: MeshKit.Assembly) -> void:
	var m := _mats()
	for i in 3:
		var ang := i * TAU / 3.0 + 0.5
		a.add(MeshKit.sphere(0.26, 12), MeshKit.at(Vector3(cos(ang), 0, sin(ang)) * 1.35 + Vector3(0, 7.5, 0)), m.arcane)
		a.add(MeshKit.cyl(0.04, 0.04, 1.0, 6), MeshKit.at(Vector3(cos(ang), 0, sin(ang)) * 0.85 + Vector3(0, 7.3, 0), Vector3(0, -rad_to_deg(ang), 60)), m.bronze)


## Sunlance: a tall gilded spike above the orb.
static func _sunlance_spire(a: MeshKit.Assembly) -> void:
	var m := _mats()
	a.add(MeshKit.cyl(0.2, 0.0, 2.6, 8), MeshKit.at(Vector3(0, 8.95, 0)), m.bronze)
	a.add(MeshKit.cyl(0.32, 0.32, 0.12, 8), MeshKit.at(Vector3(0, 7.75, 0)), m.bronze)
	for i in 4:
		var ang := i * TAU / 4.0
		a.add(MeshKit.box(Vector3(0.08, 0.7, 0.08)), MeshKit.at(Vector3(cos(ang), 0, sin(ang)) * 0.3 + Vector3(0, 8.1, 0), Vector3(0, 0, 0)), m.ember)


## Plague Cauldron: chimney vents breathing poison on the roof corners.
static func _plague_vents(a: MeshKit.Assembly) -> void:
	var m := _mats()
	for c in [Vector2(1.2, 1.2), Vector2(-1.2, -1.2), Vector2(1.2, -1.2)]:
		a.add(MeshKit.cyl(0.22, 0.26, 1.3, 8), MeshKit.at(Vector3(c.x, 6.4, c.y)), m.iron)
		a.add(MeshKit.cyl(0.2, 0.2, 0.05, 8), MeshKit.at(Vector3(c.x, 7.06, c.y)), m.venom)


## Acid Spitter: a big copper tank and a nozzle over the cauldron.
static func _acid_tanks(a: MeshKit.Assembly) -> void:
	var m := _mats()
	var tank := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.5, 0.06), Vector2(0.6, 0.4), Vector2(0.6, 1.6), Vector2(0.4, 1.9), Vector2(0.1, 2.0)])
	a.add(MeshKit.lathe(tank, 14), MeshKit.at(Vector3(-1.75, 3.6, 0.7)), m.copper)
	a.add(MeshKit.box(Vector3(0.6, 0.12, 0.7)), MeshKit.at(Vector3(-1.62, 3.58, 0.7)), m.beam)
	var pipe := PackedVector3Array([Vector3(-1.7, 5.5, 0.7), Vector3(-1.3, 7.4, 0.5), Vector3(-0.4, 7.7, 0.2), Vector3(0.1, 7.3, 0.0)])
	a.add(MeshKit.tube(pipe, PackedFloat32Array([0.09, 0.09, 0.08, 0.07]), 6), Transform3D.IDENTITY, m.copper)
	a.add(MeshKit.cyl(0.13, 0.06, 0.3, 8), MeshKit.at(Vector3(0.1, 7.15, 0.0)), m.bronze)


# --------------------------------------------------------------- venom

static func _venom(a: MeshKit.Assembly, level: int) -> void:
	var m := _mats()
	# stone ground floor, jettied half-timbered upper floors
	_square(a, [Vector2(1.45, 0.0), Vector2(1.35, 0.5), Vector2(1.3, 2.4)], m.stone)
	_square(a, [Vector2(1.38, 2.4), Vector2(1.38, 4.0)], m.stone_warm)
	_square(a, [Vector2(1.46, 4.0), Vector2(1.46, 5.6)], m.stone_warm)
	for f in [0.0, 90.0, 180.0, 270.0]:
		var b := Basis(Vector3.UP, deg_to_rad(f))
		for lvl in [[2.4, 4.0, 1.4], [4.0, 5.6, 1.48]]:
			var y0: float = lvl[0]
			var y1: float = lvl[1]
			var d: float = lvl[2]
			a.add(MeshKit.box(Vector3(2.9, 0.16, 0.12)), Transform3D(b, b * Vector3(0, y0 + 0.08, d)), m.beam)
			a.add(MeshKit.box(Vector3(2.9, 0.16, 0.12)), Transform3D(b, b * Vector3(0, y1 - 0.08, d)), m.beam)
			for x in [-1.32, 0.0, 1.32]:
				a.add(MeshKit.box(Vector3(0.14, y1 - y0, 0.12)), Transform3D(b, b * Vector3(x, (y0 + y1) * 0.5, d)), m.beam)
			for sx in [-1.0, 1.0]:
				var brace := b * Basis(Vector3.BACK, sx * deg_to_rad(40.0))
				a.add(MeshKit.box(Vector3(0.11, (y1 - y0) * 1.2, 0.1)), Transform3D(brace, b * Vector3(sx * 0.66, (y0 + y1) * 0.5, d + 0.01)), m.beam)
		_slit(a, f, 1.33, 1.4, 0.18, 0.6, m.slit)
	_slit(a, 0.0, 1.36, 0.95, 0.75, 1.3, m.beam)
	# roof deck and cauldron
	_square(a, [Vector2(1.55, 5.6), Vector2(1.55, 5.78)], m.wood)
	var bowl := PackedVector2Array([Vector2(0.0, 5.9), Vector2(0.55, 5.92), Vector2(0.95, 6.2), Vector2(1.05, 6.6), Vector2(0.98, 6.95), Vector2(0.9, 6.95), Vector2(0.92, 6.6)])
	var cauldron := Transform3D(Basis().scaled(Vector3(0.85, 1.0, 0.85)), Vector3(0, -0.05, 0))
	a.add(MeshKit.lathe(bowl, 18, 0.0, false), cauldron, m.iron)
	a.add(MeshKit.cyl(0.9, 0.9, 0.04, 18), cauldron * MeshKit.at(Vector3(0, 6.84, 0)), m.venom)
	for i in 3:
		var ang := i * TAU / 3.0
		a.add(MeshKit.box(Vector3(0.12, 0.35, 0.12)), MeshKit.at(Vector3(cos(ang) * 0.6, 5.88, sin(ang) * 0.6)), m.iron)
	# copper still: tank on the side, pipe from the cauldron rim
	var tank := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.38, 0.05), Vector2(0.45, 0.3), Vector2(0.45, 1.2), Vector2(0.3, 1.45), Vector2(0.08, 1.55)])
	a.add(MeshKit.lathe(tank, 14), MeshKit.at(Vector3(1.7, 3.0, 0.6)), m.copper)
	a.add(MeshKit.box(Vector3(0.5, 0.12, 0.6)), MeshKit.at(Vector3(1.6, 2.98, 0.6)), m.beam)
	var pipe := PackedVector3Array([Vector3(0.75, 6.8, 0.45), Vector3(1.3, 7.1, 0.55), Vector3(1.75, 6.6, 0.6), Vector3(1.75, 5.2, 0.6), Vector3(1.7, 4.6, 0.6)])
	a.add(MeshKit.tube(pipe, PackedFloat32Array([0.07, 0.07, 0.07, 0.07, 0.07]), 6), Transform3D.IDENTITY, m.copper)
	_door_studs(a, 0.0, 1.39, 0.95)
	for p in [Vector3(-0.85, 0.0, 1.62), Vector3(0.9, 0.0, 1.62)]:  # sealed barrels of the brew
		a.add(MeshKit.lathe(PackedVector2Array([Vector2(0.22, 0.0), Vector2(0.27, 0.28), Vector2(0.22, 0.56)]), 10), MeshKit.at(p), m.wood)
		a.add(MeshKit.cyl(0.2, 0.2, 0.03, 10), MeshKit.at(p + Vector3(0, 0.57, 0)), m.venom)
		for y in [0.1, 0.45]:
			a.add(MeshKit.cyl(0.25, 0.25, 0.05, 10), MeshKit.at(p + Vector3(0, y, 0)), m.iron)
	if level >= 1:
		a.add(MeshKit.lathe(tank, 14), MeshKit.at(Vector3(-1.62, 4.2, -0.7), Vector3.ZERO, Vector3.ONE * 0.7), m.copper)
		# slate pent roof over the stone floor
		_square(a, [Vector2(1.75, 2.35), Vector2(1.4, 2.75)], m.slate)
	if level >= 2:  # green lanterns on the deck corners
		for c in [Vector2(1.35, 1.35), Vector2(-1.35, 1.35), Vector2(1.35, -1.35), Vector2(-1.35, -1.35)]:
			a.add(MeshKit.cyl(0.05, 0.05, 0.7, 5), MeshKit.at(Vector3(c.x, 6.12, c.y)), m.iron)
			a.add(MeshKit.sphere(0.13, 8), MeshKit.at(Vector3(c.x, 6.55, c.y)), m.venom)
		a.add(MeshKit.tube(PackedVector3Array([Vector3(-0.7, 6.8, -0.5), Vector3(-1.4, 6.6, -0.65), Vector3(-1.62, 5.3, -0.7)]), PackedFloat32Array([0.06, 0.06, 0.06]), 6), Transform3D.IDENTITY, m.copper)


# ------------------------------------------------- shared details

## Machicolations: a ring of `n` stone corbels at radius `r`, height `y`.
static func _corbels(a: MeshKit.Assembly, r: float, y: float, n: int, mat: Material) -> void:
	for i in n:
		var ang := (i + 0.5) * TAU / n
		a.add(MeshKit.box(Vector3(0.2, 0.36, 0.3)), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), Vector3(cos(ang) * r, y, sin(ang) * r)), mat)


## Crenellations: `n` merlons `w` wide and `h` tall on a round wall top at `y`.
static func _merlons(a: MeshKit.Assembly, r: float, y: float, n: int, w: float, h: float, mat: Material) -> void:
	for i in n:
		var ang := (i + 0.5) * TAU / n
		a.add(MeshKit.box(Vector3(w, h, 0.28)), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), Vector3(cos(ang) * r, y + h * 0.5, sin(ang) * r)), mat)


## Iron straps and a ring pull on a door made by _slit(face, dist, 0.95, ...).
static func _door_studs(a: MeshKit.Assembly, face_deg: float, dist: float, y: float) -> void:
	var m := _mats()
	var b := Basis(Vector3.UP, deg_to_rad(face_deg))
	for dy in [-0.35, 0.3]:
		a.add(MeshKit.box(Vector3(0.6, 0.06, 0.05)), Transform3D(b, b * Vector3(0, y + dy, dist + 0.04)), m.iron)
	a.add(MeshKit.sphere(0.05, 6), MeshKit.at(b * Vector3(0.2, y, dist + 0.06)), m.iron)


## Archers standing at the hoarding, helmets on and bows up, facing out.
static func _archer_figures(a: MeshKit.Assembly, n: int, y: float, d: float) -> void:
	var m := _mats()
	var tunic := MeshKit.plain(Color(TowerModels.ACCENT.archer).darkened(0.1), 0.85)
	var skin := MeshKit.plain(Color(0.78, 0.58, 0.44), 0.8)
	var faces := [0.0, 180.0, 90.0, 270.0]
	for k in mini(n, faces.size()):
		var side := float(k % 2 * 2 - 1)
		var b := Basis(Vector3.UP, deg_to_rad(faces[k] + 20.0 * side))
		var p := b * Vector3(0.25 * side, y, d)
		a.add(MeshKit.cyl(0.17, 0.22, 0.75, 7), MeshKit.at(p + Vector3(0, 0.38, 0)), tunic)
		a.add(MeshKit.sphere(0.15, 7), MeshKit.at(p + Vector3(0, 0.88, 0)), skin)
		a.add(MeshKit.cyl(0.02, 0.19, 0.2, 7), MeshKit.at(p + Vector3(0, 1.02, 0)), m.iron)
		var bow := PackedVector3Array([p + b * Vector3(0.0, 0.25, 0.3), p + b * Vector3(0.0, 0.7, 0.45), p + b * Vector3(0.0, 1.15, 0.3)])
		a.add(MeshKit.tube(bow, PackedFloat32Array([0.035, 0.045, 0.035]), 5), Transform3D.IDENTITY, m.beam)
		a.add(MeshKit.tube(PackedVector3Array([bow[0], bow[2]]), PackedFloat32Array([0.012, 0.012]), 3), Transform3D.IDENTITY, m.rope)
		# an arrow on the string, pointing out past the eaves
		a.add(MeshKit.tube(PackedVector3Array([p + b * Vector3(0.0, 0.7, 0.05), p + b * Vector3(0.0, 0.72, 0.75)]), PackedFloat32Array([0.025, 0.025]), 3), Transform3D.IDENTITY, m.wood)
