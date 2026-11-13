class_name Structures
extends RefCounted
## Hand-built landmark structures: the castle, the arched stone bridge and the
## village houses. Real-world proportions, CC0 PBR materials, roofs with
## slope-following UVs. All meshes have their pivot at ground level.

static var _m: Dictionary = {}


static func mats() -> Dictionary:
	if _m.is_empty():
		_m = {
			"castle": MeshKit.pbr("castle", 0.42, Color(1.0, 0.98, 0.95)),
			"castle_dark": MeshKit.pbr("castle", 0.42, Color(0.72, 0.72, 0.74)),
			"dressed": MeshKit.pbr("wall", 0.55, Color(0.9, 0.89, 0.86)),
			"rubble": MeshKit.pbr("rubble", 0.4, Color(1.0, 0.97, 0.92)),
			"plaster": MeshKit.pbr("plaster", 0.3, Color(1.28, 1.2, 1.02)),
			"cobble": MeshKit.pbr("road", 0.3, Color(0.85, 0.83, 0.8)),
			"wood": MeshKit.pbr("wood", 0.8, Color(0.6, 0.48, 0.37)),
			"beam": MeshKit.pbr("wood", 0.8, Color(0.33, 0.24, 0.17)),
			"slate": MeshKit.pbr_uv("roof", 1.4, Color(0.74, 0.74, 0.78)),
			"tiles": MeshKit.pbr_uv("tiles", 1.8, Color(0.92, 0.85, 0.8)),
			"thatch": MeshKit.pbr_uv("thatch", 1.6, Color(1.05, 0.98, 0.72)),
			"iron": MeshKit.plain(Color(0.13, 0.13, 0.14), 0.5, 0.85),
			"glass": MeshKit.plain(Color(0.07, 0.07, 0.08), 0.7),
			"red": MeshKit.plain(Color(0.55, 0.09, 0.08), 0.9),
			"gold": MeshKit.plain(Color(0.9, 0.7, 0.3), 0.35, 1.0),
		}
	return _m


# ======================================================================= roofs

## Gable roof with overhang. Ridge along X, `span` across Z, eaves at `y`.
static func gable_roof(a: MeshKit.Assembly, length: float, span: float, pitch_h: float, overhang: float, thick: float, y: float, roof: Material, gable: Material, x0 := 0.0, z0 := 0.0) -> void:
	var half := span * 0.5
	var ang := atan2(pitch_h, half)
	var run := (half + overhang) / cos(ang)
	var slab := MeshKit.slab(length + overhang * 2.0, run, thick)
	var ridge := Vector3(x0, y + pitch_h + thick * 0.6, z0)
	for side in [0.0, PI]:
		a.add(slab, Transform3D(Basis(Vector3.UP, side) * Basis(Vector3.RIGHT, ang), ridge), roof)
	var ridge_cap := MeshKit.box(Vector3(length + overhang * 2.0 + 0.1, 0.18, 0.3))
	a.add(ridge_cap, MeshKit.at(ridge + Vector3(0, 0.02, 0)), roof)
	a.add(MeshKit.prism(Vector3(span, pitch_h, length)), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x0, y + pitch_h * 0.5, z0)), gable)


## Conical slate roof for round towers, with flared eaves and a finial.
static func cone_roof(a: MeshKit.Assembly, r: float, h: float, y: float, pos: Vector3, roof: Material) -> void:
	var prof := PackedVector2Array([Vector2(r + 0.45, y), Vector2(r + 0.2, y + 0.35), Vector2(0.08, y + h), Vector2(0.0, y + h + 0.05)])
	a.add(MeshKit.lathe(prof, 20, 0.0, true, true), MeshKit.at(pos), roof)


# ======================================================================= castle

## Castle with the gate at the origin facing +Z; the bailey extends to -Z.
static func castle() -> MeshInstance3D:
	var m := mats()
	var a := MeshKit.Assembly.new()
	var half_w := 15.0
	var front_z := -1.0
	var back_z := -25.0
	# courtyard paving
	a.add(MeshKit.box(Vector3(half_w * 2.0 - 2.0, 0.3, back_z - front_z + 2.0)), MeshKit.at(Vector3(0, -0.1, (front_z + back_z) * 0.5)), m.cobble)
	# curtain walls (outer side given by the normal)
	_curtain(a, Vector2(-half_w, front_z), Vector2(-3.4, front_z), Vector2(0, 1))
	_curtain(a, Vector2(3.4, front_z), Vector2(half_w, front_z), Vector2(0, 1))
	_curtain(a, Vector2(-half_w, back_z), Vector2(half_w, back_z), Vector2(0, -1))
	_curtain(a, Vector2(-half_w, front_z), Vector2(-half_w, back_z), Vector2(-1, 0))
	_curtain(a, Vector2(half_w, front_z), Vector2(half_w, back_z), Vector2(1, 0))
	# corner towers with conical roofs, gate towers crenellated
	for side in [-1.0, 1.0]:
		for cz in [front_z, back_z]:
			_round_tower(a, Vector3(side * half_w, 0, cz), 2.7, 9.5, true)
		_round_tower(a, Vector3(side * 4.6, 0, front_z + 0.3), 2.5, 10.5, false)
	_gatehouse(a)
	_keep(a, Vector3(0, 0, -15.5))
	# inner buildings and a well
	var hall := house_assembly(1)
	var stable := house_assembly(2)
	a.append(hall, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10.2, 0, -12.0)))
	a.append(stable, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(10.3, 0, -10.5)))
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.0, 0.0), Vector2(1.0, 0.8), Vector2(0.75, 0.8), Vector2(0.75, 0.3)]), 16), MeshKit.at(Vector3(6.0, 0, -21.0)), m.dressed)
	for sx in [-0.85, 0.85]:
		a.add(MeshKit.box(Vector3(0.14, 1.9, 0.14)), MeshKit.at(Vector3(6.0 + sx, 1.5, -21.0)), m.beam)
	gable_roof(a, 2.1, 2.1, 0.7, 0.15, 0.08, 2.4, m.slate, m.beam, 6.0, -21.0)
	var mi := a.instance()
	mi.name = "Castle"
	return mi


static func _curtain(a: MeshKit.Assembly, p0: Vector2, p1: Vector2, outward: Vector2) -> void:
	var m := mats()
	var h := 6.2
	var t := 2.0
	var dir := (p1 - p0).normalized()
	var length := p0.distance_to(p1)
	var mid := (p0 + p1) * 0.5
	# frame: X = outward, Y = up, Z = along the wall
	var basis := Basis(Vector3(outward.x, 0, outward.y), Vector3.UP, Vector3(dir.x, 0, dir.y))
	var at := func(local: Vector3) -> Vector3: return basis * local + Vector3(mid.x, 0, mid.y)
	var body := PackedVector2Array([Vector2(-t * 0.5 - 0.5, -2.5), Vector2(t * 0.5 + 0.7, -2.5), Vector2(t * 0.5 + 0.15, 0.9), Vector2(t * 0.5, h),
		Vector2(-t * 0.5, h), Vector2(-t * 0.5, 0.9)])
	a.add(MeshKit.extrude(body, length), Transform3D(basis, at.call(Vector3.ZERO)), m.castle)
	# string course, parapets and merlons
	a.add(MeshKit.box(Vector3(0.25, 0.22, length)), Transform3D(basis, at.call(Vector3(t * 0.5 + 0.08, h - 1.1, 0))), m.dressed)
	a.add(MeshKit.box(Vector3(0.5, 0.75, length)), Transform3D(basis, at.call(Vector3(t * 0.5 - 0.25, h + 0.37, 0))), m.castle)
	a.add(MeshKit.box(Vector3(0.35, 0.45, length)), Transform3D(basis, at.call(Vector3(-t * 0.5 + 0.17, h + 0.22, 0))), m.castle)
	var n := int(length / 1.6)
	for i in n:
		var z := -length * 0.5 + (i + 0.5) * length / n
		a.add(MeshKit.box(Vector3(0.55, 0.85, 0.85)), Transform3D(basis, at.call(Vector3(t * 0.5 - 0.27, h + 1.17, z))), m.castle)
		a.add(MeshKit.box(Vector3(0.62, 0.08, 0.95)), Transform3D(basis, at.call(Vector3(t * 0.5 - 0.27, h + 1.62, z))), m.dressed)
	# arrow slits on the outer face
	var slits := int(length / 4.5)
	for i in slits:
		var z := -length * 0.5 + (i + 0.5) * length / slits
		a.add(MeshKit.box(Vector3(0.1, 1.0, 0.16)), Transform3D(basis, at.call(Vector3(t * 0.5 + 0.03, 3.3, z))), m.glass)


static func _round_tower(a: MeshKit.Assembly, pos: Vector3, r: float, h: float, roofed: bool) -> void:
	var m := mats()
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(r + 0.7, -2.5), Vector2(r + 0.3, 0.9), Vector2(r, 1.4), Vector2(r, h)]), 22), MeshKit.at(pos), m.castle)
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(r, 2.9), Vector2(r + 0.08, 3.0), Vector2(r + 0.08, 3.2), Vector2(r, 3.25)]), 22, 0.0, false), MeshKit.at(pos), m.dressed)
	# corbelled parapet
	a.add(MeshKit.lathe(PackedVector2Array([Vector2(r, h), Vector2(r + 0.4, h + 0.55), Vector2(r + 0.4, h + 1.0)]), 22, 0.0, false), MeshKit.at(pos), m.dressed)
	for i in 14:
		var ang := i * TAU / 14.0
		var d := Vector3(cos(ang), 0, sin(ang))
		a.add(MeshKit.box(Vector3(0.22, 0.45, 0.3)), Transform3D(Basis(Vector3.UP, -ang), pos + d * (r + 0.1) + Vector3(0, h + 0.2, 0)), m.dressed)
	a.add(MeshKit.cyl(r + 0.05, r + 0.05, 0.2, 22), MeshKit.at(pos + Vector3(0, h + 0.9, 0)), m.castle_dark)
	for i in 8:
		var ang := (i + 0.5) * TAU / 8.0
		a.add(MeshKit.box(Vector3(0.95, 0.85, 0.42)), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), pos + Vector3(cos(ang), 0, sin(ang)) * (r + 0.2) + Vector3(0, h + 1.42, 0)), m.castle)
	if roofed:
		cone_roof(a, r, 4.6, h + 1.15, pos, m.slate)
		var top := pos + Vector3(0, h + 5.8, 0)
		a.add(MeshKit.cyl(0.04, 0.05, 2.0, 6), MeshKit.at(top + Vector3(0, 0.95, 0)), m.iron)
		a.add(MeshKit.box(Vector3(0.04, 0.55, 1.2)), MeshKit.at(top + Vector3(0, 1.6, 0.62)), m.red)
	for i in 4:
		var ang := i * TAU / 4.0 + 0.4
		var d := Vector3(cos(ang), 0, sin(ang))
		a.add(MeshKit.box(Vector3(0.18, 1.0, 0.12)), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), pos + d * (r + 0.02) + Vector3(0, h * 0.55, 0)), m.glass)


static func _gatehouse(a: MeshKit.Assembly) -> void:
	var m := mats()
	var hw := 3.4
	var top := 8.6
	var gate_hw := 1.6
	var spring := 2.6
	var front := PackedVector2Array([Vector2(-hw, -2.5), Vector2(-gate_hw, -2.5), Vector2(-gate_hw, spring)])
	front.append_array(MeshKit.arch_points(0.0, spring, gate_hw, gate_hw, 12).slice(1, 12))
	front.append_array(PackedVector2Array([Vector2(gate_hw, spring), Vector2(gate_hw, -2.5), Vector2(hw, -2.5), Vector2(hw, top), Vector2(-hw, top)]))
	a.add(MeshKit.extrude(front, 5.6), MeshKit.at(Vector3(0, 0, -1.2)), m.castle)
	# voussoir ring and keystone on the outer face
	var ring := MeshKit.arch_points(0.0, spring, gate_hw + 0.55, gate_hw + 0.55, 14)
	var inner := MeshKit.arch_points(0.0, spring, gate_hw, gate_hw, 14)
	inner.reverse()
	ring.append_array(inner)
	a.add(MeshKit.extrude(ring, 0.25), MeshKit.at(Vector3(0, 0, 1.6)), m.dressed)
	a.add(MeshKit.box(Vector3(0.6, 0.75, 0.3)), MeshKit.at(Vector3(0, spring + gate_hw + 0.3, 1.65)), m.dressed)
	# half-raised portcullis and the doors behind it
	var bottom := 1.9
	var x := -gate_hw + 0.2
	while x < gate_hw - 0.1:
		var y_top := spring + sqrt(maxf(gate_hw * gate_hw - x * x, 0.0)) - 0.05
		a.add(MeshKit.box(Vector3(0.09, y_top - bottom, 0.09)), MeshKit.at(Vector3(x, (y_top + bottom) * 0.5, 0.9)), m.iron)
		a.add(MeshKit.cyl(0.0, 0.06, 0.25, 4), MeshKit.at(Vector3(x, bottom - 0.12, 0.9), Vector3(180, 0, 0)), m.iron)
		x += 0.4
	var yb := bottom + 0.3
	while yb < spring + 1.1:
		var w := 2.0 * sqrt(maxf(gate_hw * gate_hw - maxf(yb - spring, 0.0) ** 2, 0.0)) - 0.1
		a.add(MeshKit.box(Vector3(w, 0.08, 0.08)), MeshKit.at(Vector3(0, yb, 0.9)), m.iron)
		yb += 0.55
	for side in [-1.0, 1.0]:
		# doors swung open against the passage walls
		a.add(MeshKit.box(Vector3(0.12, 3.4, gate_hw)), MeshKit.at(Vector3(side * (gate_hw - 0.08), 1.7, -0.6 - gate_hw * 0.5)), m.wood)
	# machicolated parapet over the gate
	a.add(MeshKit.box(Vector3(hw * 2.0 + 0.4, 0.5, 0.9)), MeshKit.at(Vector3(0, top - 0.2, 1.85)), m.dressed)
	for i in 9:
		var cx := -hw + 0.2 + i * (hw * 2.0 - 0.4) / 8.0
		a.add(MeshKit.box(Vector3(0.3, 0.7, 0.6)), MeshKit.at(Vector3(cx, top - 0.8, 1.7)), m.dressed)
	a.add(MeshKit.box(Vector3(hw * 2.0 + 0.4, 0.8, 0.45)), MeshKit.at(Vector3(0, top + 0.45, 2.1)), m.castle)
	for i in 5:
		var cx := -hw + 0.7 + i * (hw * 2.0 - 1.4) / 4.0
		a.add(MeshKit.box(Vector3(0.9, 0.85, 0.45)), MeshKit.at(Vector3(cx, top + 1.27, 2.1)), m.castle)
	# heraldic banner
	a.add(MeshKit.box(Vector3(1.5, 2.6, 0.06)), MeshKit.at(Vector3(0, spring + gate_hw + 2.6, 1.6)), m.red)
	a.add(MeshKit.box(Vector3(0.5, 0.5, 0.08)), MeshKit.at(Vector3(0, spring + gate_hw + 2.9, 1.62), Vector3(0, 0, 45)), m.gold)
	a.add(MeshKit.cyl(0.05, 0.05, 1.9, 6), MeshKit.at(Vector3(0, spring + gate_hw + 3.92, 1.62), Vector3(0, 0, 90)), m.iron)


static func _keep(a: MeshKit.Assembly, pos: Vector3) -> void:
	var m := mats()
	var hx := 5.4
	var hz := 4.6
	var h := 14.0
	var sc := Vector3(1.0, 1.0, hz / hx)
	var sq := func(half: float, y: float) -> Vector2: return Vector2(MeshKit.poly_r(half, 4), y)
	a.add(MeshKit.lathe(PackedVector2Array([sq.call(hx + 0.8, -2.5), sq.call(hx + 0.25, 1.2), sq.call(hx, 1.6), sq.call(hx, h)]), 4, 45.0), MeshKit.at(pos, Vector3.ZERO, sc), m.castle)
	a.add(MeshKit.lathe(PackedVector2Array([sq.call(hx, h), sq.call(hx + 0.4, h + 0.5), sq.call(hx + 0.4, h + 1.0)]), 4, 45.0, false), MeshKit.at(pos, Vector3.ZERO, sc), m.dressed)
	# pilaster buttresses and string courses
	for f in 4:
		var b := Basis(Vector3.UP, f * PI * 0.5)
		var d: float = hz if f % 2 == 0 else hx
		var w: float = hx if f % 2 == 0 else hz
		for k in [-0.5, 0.5]:
			a.add(MeshKit.box(Vector3(0.7, h - 1.0, 0.35)), Transform3D(b, pos + b * Vector3(k * w, (h - 1.0) * 0.5 + 0.5, d + 0.15)), m.castle)
		a.add(MeshKit.box(Vector3(w * 2.0 + 0.1, 0.2, 0.2)), Transform3D(b, pos + b * Vector3(0, 8.4, d + 0.08)), m.dressed)
		# arched windows with light surrounds, a door on the courtyard side
		for wx in [-0.25, 0.25]:
			for wy in [5.4, 10.6]:
				var c := pos + b * Vector3(wx * w * 1.2, wy, d + 0.04)
				a.add(MeshKit.box(Vector3(0.75, 1.5, 0.12)), Transform3D(b, c), m.glass)
				a.add(MeshKit.box(Vector3(0.95, 0.18, 0.18)), Transform3D(b, c + b * Vector3(0, 0.85, 0.02)), m.dressed)
				a.add(MeshKit.box(Vector3(0.95, 0.12, 0.22)), Transform3D(b, c + b * Vector3(0, -0.8, 0.04)), m.dressed)
	a.add(MeshKit.box(Vector3(1.6, 2.6, 0.2)), MeshKit.at(pos + Vector3(0, 1.3, hz + 0.08)), m.wood)
	a.add(MeshKit.box(Vector3(2.0, 0.3, 0.3)), MeshKit.at(pos + Vector3(0, 2.75, hz + 0.1)), m.dressed)
	# merlons along the parapet
	for f in 4:
		var b := Basis(Vector3.UP, f * PI * 0.5)
		var d: float = (hz if f % 2 == 0 else hx) + 0.3
		var w: float = hx if f % 2 == 0 else hz
		var n := int(w * 2.0 / 1.5)
		for i in n:
			a.add(MeshKit.box(Vector3(0.85, 0.85, 0.45)), Transform3D(b, pos + b * Vector3(-w + (i + 0.5) * w * 2.0 / n, h + 1.42, d)), m.castle)
	# corner bartizans with slate cones, hipped slate roof
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var c := pos + Vector3(cx * (hx + 0.1), 0, cz * (hz + 0.1))
			a.add(MeshKit.lathe(PackedVector2Array([Vector2(0.15, h - 2.0), Vector2(1.15, h - 0.6), Vector2(1.15, h + 2.0)]), 14), MeshKit.at(c), m.castle)
			cone_roof(a, 1.15, 3.0, h + 2.0, c, m.slate)
	a.add(MeshKit.lathe(PackedVector2Array([sq.call(hx - 0.4, h + 0.9), sq.call(0.15, h + 5.2)]), 4, 45.0, true, true), MeshKit.at(pos, Vector3.ZERO, sc), m.slate)
	a.add(MeshKit.cyl(0.05, 0.06, 3.0, 6), MeshKit.at(pos + Vector3(0, h + 6.4, 0)), m.iron)
	a.add(MeshKit.box(Vector3(0.05, 1.0, 2.0)), MeshKit.at(pos + Vector3(0, h + 7.3, 1.02)), m.red)


# ======================================================================= bridge

## Three-arch stone bridge, deck top at y = 0, running along +Z.
## `water_y` is the water level relative to the deck.
static func bridge(length: float, width: float, water_y: float) -> MeshInstance3D:
	var m := mats()
	var a := MeshKit.Assembly.new()
	var spans := 3
	var pier := 1.6
	var span := (length - 2.6 - pier * (spans - 1)) / spans
	var spring := water_y - 0.4
	var rise := clampf(-1.05 - spring, 1.2, span * 0.5)
	var bottom := water_y - 4.0
	var ext := 2.2  # abutments run into the banks
	# side profile (z along the bridge, y up), arches cut from below
	var poly := PackedVector2Array([Vector2(-length * 0.5 - ext, bottom), Vector2(-length * 0.5 - ext, 0.0), Vector2(length * 0.5 + ext, 0.0), Vector2(length * 0.5 + ext, bottom)])
	var x := length * 0.5 - 1.3
	var arch_centres: Array[float] = []
	for i in spans:
		var c := x - span * 0.5
		arch_centres.append(c)
		poly.append(Vector2(x, bottom))
		var arc := MeshKit.arch_points(c, spring, span * 0.5, rise, 14)
		arc.reverse()
		for p in arc:
			poly.append(p)
		poly.append(Vector2(x - span, bottom))
		x -= span + pier
	# extrude across the width (X), turned so the profile runs along Z
	var turn := Basis(Vector3.UP, PI * 0.5)
	a.add(MeshKit.extrude(poly, width), Transform3D(turn, Vector3.ZERO), m.rubble)
	# arch rings in dressed stone on both faces, and cutwaters at the piers
	for c in arch_centres:
		var ring := MeshKit.arch_points(c, spring, span * 0.5 + 0.5, rise + 0.5, 16)
		var inner := MeshKit.arch_points(c, spring, span * 0.5, rise, 16)
		inner.reverse()
		ring.append_array(inner)
		for side in [-1.0, 1.0]:
			a.add(MeshKit.extrude(ring, 0.2), Transform3D(turn, Vector3(side * (width * 0.5 + 0.06), 0, 0)), m.dressed)
	for i in spans - 1:
		var pz := (arch_centres[i] + arch_centres[i + 1]) * 0.5
		var diamond := Basis.from_scale(Vector3(width * 0.5 + 1.4, 1.0, pier * 0.5)) * Basis(Vector3.UP, PI * 0.25)
		var h := spring + 1.1 - bottom
		a.add(MeshKit.box(Vector3(1.4142, h, 1.4142)), Transform3D(diamond, Vector3(0, bottom + h * 0.5, pz)), m.rubble)
		a.add(MeshKit.lathe(PackedVector2Array([Vector2(1.0, 0.0), Vector2(0.0, 0.9)]), 4, 0.0, false), Transform3D(Basis.from_scale(Vector3(width * 0.5 + 1.4, 1.0, pier * 0.5)), Vector3(0, spring + 1.1, pz)), m.dressed)
	# road surface, kerbs, parapets with coping, splayed wing walls at the ends
	a.add(MeshKit.box(Vector3(width - 0.9, 0.12, length + ext * 2.0)), MeshKit.at(Vector3(0, 0.04, 0)), m.cobble)
	for side in [-1.0, 1.0]:
		var px: float = side * (width * 0.5 - 0.22)
		a.add(MeshKit.box(Vector3(0.44, 0.95, length + 0.6)), MeshKit.at(Vector3(px, 0.47, 0)), m.rubble)
		a.add(MeshKit.box(Vector3(0.56, 0.14, length + 0.7)), MeshKit.at(Vector3(px, 1.0, 0)), m.dressed)
		a.add(MeshKit.box(Vector3(0.2, 0.2, length + ext * 2.0)), MeshKit.at(Vector3(side * (width * 0.5 + 0.02), -0.12, 0)), m.dressed)
		for end in [-1.0, 1.0]:
			var wing := Transform3D(Basis(Vector3.UP, side * end * deg_to_rad(18)), Vector3(px + side * 0.45, 0.4, end * (length * 0.5 + 1.6)))
			a.add(MeshKit.box(Vector3(0.44, 0.8, 2.6)), wing, m.rubble)
			a.add(MeshKit.box(Vector3(0.56, 0.12, 2.7)), wing * MeshKit.at(Vector3(0, 0.46, 0)), m.dressed)
			a.add(MeshKit.box(Vector3(0.6, 1.25, 0.6)), MeshKit.at(Vector3(px, 0.62, end * (length * 0.5 + 0.2))), m.dressed)
	var mi := a.instance()
	mi.name = "Bridge"
	return mi


# ======================================================================= houses

## 0: stone cottage with thatch, 1: timber-framed house with tiles, 2: long barn.
static func house_assembly(variant: int) -> MeshKit.Assembly:
	var m := mats()
	var a := MeshKit.Assembly.new()
	match variant:
		0:
			var L := 6.6
			var W := 4.6
			var h := 2.7
			a.add(MeshKit.box(Vector3(L, h + 0.6, W)), MeshKit.at(Vector3(0, (h - 0.6) * 0.5, 0)), m.rubble)
			_quoins(a, L, W, h, m.dressed)
			gable_roof(a, L, W, 2.6, 0.55, 0.38, h, m.thatch, m.rubble)
			_door(a, Vector3(-1.2, 0, W * 0.5), m)
			for wx in [0.9, 2.3]:
				_window(a, Vector3(wx, 1.45, W * 0.5), m)
			_window(a, Vector3(-1.0, 1.45, -W * 0.5), m, PI)
			_chimney(a, Vector3(L * 0.5 - 0.55, 0, 0), h + 3.3, m.rubble)
			# woodpile under the eaves
			for i in 6:
				a.add(MeshKit.cyl(0.11, 0.11, 1.0, 6), MeshKit.at(Vector3(-L * 0.5 - 0.35, 0.12 + (i % 3) * 0.2, -0.8 + (i / 3) * 0.24), Vector3(90, 0, 0)), m.wood)
		1:
			var L := 7.2
			var W := 5.0
			a.add(MeshKit.box(Vector3(L, 3.1, W)), MeshKit.at(Vector3(0, 1.0, 0)), m.rubble)
			# jettied upper floor: plaster panels in a dark timber frame
			var y0 := 2.55
			var y1 := 4.9
			a.add(MeshKit.box(Vector3(L + 0.5, y1 - y0, W + 0.5)), MeshKit.at(Vector3(0, (y0 + y1) * 0.5, 0)), m.plaster)
			_timber_frame(a, L + 0.5, W + 0.5, y0, y1, m.beam)
			for i in 6:
				a.add(MeshKit.box(Vector3(0.18, 0.18, 0.5)), MeshKit.at(Vector3(-L * 0.5 + 0.4 + i * (L - 0.8) / 5.0, y0 - 0.05, W * 0.5 + 0.1)), m.beam)
			gable_roof(a, L + 0.5, W + 0.5, 3.0, 0.45, 0.2, y1, m.tiles, m.plaster)
			_door(a, Vector3(0.0, 0, W * 0.5), m)
			for wx in [-2.2, 2.2]:
				_window(a, Vector3(wx, 1.5, W * 0.5), m)
			for wx in [-1.6, 1.6]:
				_window(a, Vector3(wx, 3.75, W * 0.5 + 0.25), m)
				_window(a, Vector3(wx, 3.75, -W * 0.5 - 0.25), m, PI)
			_chimney(a, Vector3(-L * 0.5 + 0.9, 0, -0.6), y1 + 3.6, m.rubble)
		2:
			var L := 9.0
			var W := 5.2
			var h := 2.4
			a.add(MeshKit.box(Vector3(L, 0.8, W)), MeshKit.at(Vector3(0, 0.0, 0)), m.rubble)
			a.add(MeshKit.box(Vector3(L - 0.1, h - 0.4, W - 0.1)), MeshKit.at(Vector3(0, 0.4 + (h - 0.4) * 0.5, 0)), m.wood)
			for i in 7:
				var px := -L * 0.5 + i * L / 6.0
				for side in [-1.0, 1.0]:
					a.add(MeshKit.box(Vector3(0.22, h, 0.22)), MeshKit.at(Vector3(px, h * 0.5, side * W * 0.5)), m.beam)
			gable_roof(a, L, W, 2.9, 0.6, 0.4, h, m.thatch, m.wood)
			for side in [-1.0, 1.0]:
				a.add(MeshKit.box(Vector3(1.25, 2.1, 0.12)), MeshKit.at(Vector3(side * 0.66, 1.05, W * 0.5 + 0.08), Vector3(0, side * -12, 0)), m.beam)
			a.add(MeshKit.box(Vector3(2.8, 0.2, 0.2)), MeshKit.at(Vector3(0, 2.2, W * 0.5 + 0.1)), m.beam)
			# hay cart
			a.add(MeshKit.box(Vector3(1.4, 0.5, 2.2)), MeshKit.at(Vector3(L * 0.5 + 1.3, 0.7, 1.0)), m.wood)
			for s2 in [-1.0, 1.0]:
				a.add(MeshKit.cyl(0.42, 0.42, 0.1, 12), MeshKit.at(Vector3(L * 0.5 + 1.3 + s2 * 0.78, 0.42, 1.0), Vector3(0, 0, 90)), m.beam)
	return a


## Top of the chimney in house-local space, or null for houses without one.
static func chimney_top(variant: int) -> Variant:
	match variant:
		0: return Vector3(6.6 * 0.5 - 0.55, 2.7 + 3.3, 0)
		1: return Vector3(-7.2 * 0.5 + 0.9, 4.9 + 3.6, -0.6)
	return null


static func house(variant: int) -> ArrayMesh:
	return house_assembly(variant).bake()


static func _quoins(a: MeshKit.Assembly, L: float, W: float, h: float, mat: Material) -> void:
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			for i in int(h / 0.5):
				var big := i % 2 == 0
				a.add(MeshKit.box(Vector3(0.5 if big else 0.3, 0.26, 0.3 if big else 0.5)), MeshKit.at(Vector3(cx * (L * 0.5 - 0.12), 0.2 + i * 0.5, cz * (W * 0.5 - 0.12))), mat)


static func _timber_frame(a: MeshKit.Assembly, L: float, W: float, y0: float, y1: float, mat: Material) -> void:
	for f in 4:
		var b := Basis(Vector3.UP, f * PI * 0.5)
		var d: float = (W if f % 2 == 0 else L) * 0.5 + 0.04
		var w: float = L if f % 2 == 0 else W
		a.add(MeshKit.box(Vector3(w + 0.1, 0.2, 0.1)), Transform3D(b, b * Vector3(0, y0 + 0.1, d)), mat)
		a.add(MeshKit.box(Vector3(w + 0.1, 0.2, 0.1)), Transform3D(b, b * Vector3(0, y1 - 0.1, d)), mat)
		var n := int(w / 1.2)
		for i in n + 1:
			var x := -w * 0.5 + i * w / n
			a.add(MeshKit.box(Vector3(0.16, y1 - y0, 0.1)), Transform3D(b, b * Vector3(x, (y0 + y1) * 0.5, d)), mat)
			if i < n and i % 2 == 0:
				var diag := atan2(y1 - y0, w / n)
				var len := sqrt(pow(y1 - y0, 2) + pow(w / n, 2))
				a.add(MeshKit.box(Vector3(len, 0.13, 0.09)), Transform3D(b * Basis(Vector3.BACK, diag), b * Vector3(x + w / n * 0.5, (y0 + y1) * 0.5, d + 0.01)), mat)


static func _door(a: MeshKit.Assembly, at: Vector3, m: Dictionary) -> void:
	a.add(MeshKit.box(Vector3(1.0, 1.95, 0.12)), MeshKit.at(at + Vector3(0, 0.98, 0.03)), m.wood)
	a.add(MeshKit.box(Vector3(1.25, 0.22, 0.22)), MeshKit.at(at + Vector3(0, 2.05, 0.05)), m.beam)
	a.add(MeshKit.box(Vector3(1.3, 0.12, 0.5)), MeshKit.at(at + Vector3(0, 0.06, 0.25)), m.dressed)


static func _window(a: MeshKit.Assembly, at: Vector3, m: Dictionary, turn := 0.0) -> void:
	var b := Basis(Vector3.UP, turn)
	a.add(MeshKit.box(Vector3(0.7, 0.85, 0.08)), Transform3D(b, at + b * Vector3(0, 0, 0.03)), m.glass)
	a.add(MeshKit.box(Vector3(0.9, 0.14, 0.18)), Transform3D(b, at + b * Vector3(0, 0.5, 0.06)), m.beam)
	a.add(MeshKit.box(Vector3(0.9, 0.1, 0.22)), Transform3D(b, at + b * Vector3(0, -0.48, 0.08)), m.dressed)
	for s in [-1.0, 1.0]:
		a.add(MeshKit.box(Vector3(0.36, 0.85, 0.05)), Transform3D(b * Basis(Vector3.UP, s * 0.35), at + b * Vector3(s * 0.56, 0, 0.12)), m.wood)


static func _chimney(a: MeshKit.Assembly, at: Vector3, top: float, mat: Material) -> void:
	a.add(MeshKit.box(Vector3(0.8, top, 0.8)), MeshKit.at(at + Vector3(0, top * 0.5, 0)), mat)
	a.add(MeshKit.box(Vector3(0.95, 0.15, 0.95)), MeshKit.at(at + Vector3(0, top - 0.25, 0)), mats().dressed)
