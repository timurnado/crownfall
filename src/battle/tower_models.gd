class_name TowerModels
extends RefCounted
## Blockout tower models, one per type and upgrade tier, built from primitives
## with real stone/wood/slate materials. Scale is deliberately modest (a tower
## is ~2.6 m wide, 5-8 m tall) so towers sit in the landscape instead of
## dominating it. `Head` (optional child) is rotated toward the current target.

const ACCENT := {
	"archer": Color(0.62, 0.16, 0.14), "ballista": Color(0.5, 0.36, 0.2), "cannon": Color(0.16, 0.16, 0.18),
	"frost": Color(0.55, 0.85, 1.0), "arcane": Color(0.72, 0.42, 1.0), "venom": Color(0.45, 0.9, 0.3),
}


static func muzzle_height(type_id: String, level: int) -> float:
	match type_id:
		"archer": return 5.2 + level * 0.8
		"ballista": return 3.4 + level * 0.5
		"cannon": return 3.3 + level * 0.4
		"frost": return 6.6 + level * 0.7
		"arcane": return 7.2 + level * 0.7
		_: return 4.6 + level * 0.5


static func build(type_id: String, level: int) -> Node3D:
	var root := Node3D.new()
	var wall := MeshKit.pbr("wall", 0.42, Color(0.95, 0.92, 0.88))
	var wood := MeshKit.pbr("wood", 0.6, Color(0.62, 0.5, 0.4))
	var slate := MeshKit.pbr("roof", 0.6, Color(0.5, 0.5, 0.55))
	var iron := MeshKit.plain(Color(0.14, 0.14, 0.16), 0.45, 0.8)
	var accent: Color = ACCENT[type_id]
	var body := MeshKit.Assembly.new()
	var head := MeshKit.Assembly.new()
	var head_y := 0.0
	var glow: Material = null
	match type_id:
		"archer":
			var h := 4.4 + level * 0.8
			body.add(MeshKit.box(Vector3(2.5, h, 2.5)), MeshKit.at(Vector3(0, h * 0.5, 0)), wall)
			body.add(MeshKit.box(Vector3(3.1, 0.9, 3.1)), MeshKit.at(Vector3(0, h + 0.2, 0)), wood)
			for cx in [-1.4, 1.4]:
				for cz in [-1.4, 1.4]:
					body.add(MeshKit.box(Vector3(0.22, 1.5, 0.22)), MeshKit.at(Vector3(cx, h + 1.2, cz)), wood)
			body.add(MeshKit.cyl(2.45, 0.05, 2.2 + level * 0.3, 4), MeshKit.at(Vector3(0, h + 3.0 + level * 0.15, 0), Vector3(0, 45, 0)), slate)
			if level >= 1:
				body.add(MeshKit.box(Vector3(0.08, 1.6, 0.9)), MeshKit.at(Vector3(1.3, h - 1.2, 0)), MeshKit.plain(accent, 0.9))
			if level >= 2:
				body.add(MeshKit.box(Vector3(0.9, 1.6, 0.08)), MeshKit.at(Vector3(0, h - 1.2, 1.3)), MeshKit.plain(accent, 0.9))
				body.add(MeshKit.cyl(0.05, 0.05, 1.6, 5), MeshKit.at(Vector3(0, h + 4.9, 0)), iron)
		"ballista":
			var h := 2.2 + level * 0.5
			body.add(MeshKit.cyl(2.0, 1.85, h, 12), MeshKit.at(Vector3(0, h * 0.5, 0)), wall)
			body.add(MeshKit.cyl(2.15, 2.15, 0.3, 12), MeshKit.at(Vector3(0, h + 0.1, 0)), wood)
			head_y = h + 0.3
			var s := 1.0 + level * 0.15
			head.add(MeshKit.box(Vector3(0.7, 0.9, 0.7)), MeshKit.at(Vector3(0, 0.45, 0)), wood)
			head.add(MeshKit.box(Vector3(0.32 * s, 0.3, 3.0 * s)), MeshKit.at(Vector3(0, 1.05, 0.2)), wood)
			for side in [-1.0, 1.0]:
				head.add(MeshKit.box(Vector3(1.5 * s, 0.14, 0.18)), MeshKit.at(Vector3(side * 0.7 * s, 1.1, 1.25 * s), Vector3(0, side * -22, 0)), wood)
			head.add(MeshKit.box(Vector3(0.08, 0.08, 2.4 * s)), MeshKit.at(Vector3(0, 1.26, 0.5)), iron)
			if level >= 2:
				head.add(MeshKit.box(Vector3(1.2, 0.9, 0.1)), MeshKit.at(Vector3(0, 1.2, 1.9)), iron)
		"cannon":
			var h := 2.3 + level * 0.4
			body.add(MeshKit.cyl(2.1, 2.0, h, 14), MeshKit.at(Vector3(0, h * 0.5, 0)), wall)
			for i in 10:
				var ang := i * TAU / 10.0
				body.add(MeshKit.box(Vector3(0.6, 0.6, 0.4)), MeshKit.at(Vector3(cos(ang) * 1.85, h + 0.3, sin(ang) * 1.85), Vector3(0, -rad_to_deg(ang) + 90, 0)), wall)
			head_y = h
			var s := 1.0 + level * 0.18
			head.add(MeshKit.box(Vector3(1.0 * s, 0.5, 1.6 * s)), MeshKit.at(Vector3(0, 0.3, 0)), wood)
			head.add(MeshKit.cyl(0.34 * s, 0.26 * s, 2.3 * s, 10), MeshKit.at(Vector3(0, 0.8, 0.5 * s), Vector3(90, 0, 0)), iron)
			for side in [-1.0, 1.0]:
				head.add(MeshKit.cyl(0.42, 0.42, 0.14, 10), MeshKit.at(Vector3(side * 0.6 * s, 0.42, -0.2), Vector3(0, 0, 90)), wood)
		"frost":
			var h := 5.0 + level * 0.7
			body.add(MeshKit.cyl(1.35, 1.0, h, 10), MeshKit.at(Vector3(0, h * 0.5, 0)), MeshKit.pbr("wall", 0.42, Color(0.82, 0.9, 1.0)))
			body.add(MeshKit.cyl(1.45, 1.45, 0.3, 10), MeshKit.at(Vector3(0, h, 0)), wall)
			glow = MeshKit.plain(accent, 0.2, 0.0, 1.6)
			body.add(MeshKit.cyl(0.02, 0.5 + level * 0.1, 1.0, 5), MeshKit.at(Vector3(0, h + 0.8, 0)), glow)
			body.add(MeshKit.cyl(0.5 + level * 0.1, 0.02, 1.4, 5), MeshKit.at(Vector3(0, h + 2.0, 0)), glow)
			for i in level * 2:
				var ang := i * TAU / (level * 2.0)
				body.add(MeshKit.cyl(0.18, 0.02, 0.9, 4), MeshKit.at(Vector3(cos(ang) * 1.2, h + 0.7, sin(ang) * 1.2)), glow)
		"arcane":
			var h := 5.4 + level * 0.7
			body.add(MeshKit.cyl(1.4, 1.1, h, 8), MeshKit.at(Vector3(0, h * 0.5, 0)), MeshKit.pbr("wall", 0.42, Color(0.72, 0.68, 0.78)))
			body.add(MeshKit.cyl(1.6, 1.3, 0.5, 8), MeshKit.at(Vector3(0, h + 0.1, 0)), slate)
			for i in 4:
				var ang := i * TAU / 4.0 + PI / 4.0
				body.add(MeshKit.box(Vector3(0.2, 1.8 + level * 0.2, 0.2)), MeshKit.at(Vector3(cos(ang) * 1.1, h + 1.2, sin(ang) * 1.1), Vector3(sin(ang) * 14, 0, -cos(ang) * 14)), slate)
			glow = MeshKit.plain(accent, 0.2, 0.0, 2.2)
			body.add(MeshKit.sphere(0.5 + level * 0.1, 12), MeshKit.at(Vector3(0, h + 1.7, 0)), glow)
		"venom":
			var h := 3.2 + level * 0.5
			body.add(MeshKit.box(Vector3(2.4, h, 2.4)), MeshKit.at(Vector3(0, h * 0.5, 0)), wood)
			body.add(MeshKit.box(Vector3(2.7, 0.8, 2.7)), MeshKit.at(Vector3(0, 0.4, 0)), wall)
			body.add(MeshKit.box(Vector3(2.9, 0.25, 2.9)), MeshKit.at(Vector3(0, h + 0.1, 0)), wood)
			body.add(MeshKit.cyl(1.0, 0.7, 0.9, 10), MeshKit.at(Vector3(0, h + 0.7, 0)), iron)
			glow = MeshKit.plain(accent, 0.3, 0.0, 1.4)
			body.add(MeshKit.cyl(0.88, 0.88, 0.06, 10), MeshKit.at(Vector3(0, h + 1.13, 0)), glow)
			for i in 1 + level:
				var ang := i * TAU / 3.0
				body.add(MeshKit.cyl(0.12, 0.12, h, 6), MeshKit.at(Vector3(cos(ang) * 1.35, h * 0.5 + 0.2, sin(ang) * 1.35)), iron)
	root.add_child(body.instance())
	if head_y > 0.0:
		var hn := head.instance()
		hn.name = "Head"
		hn.position.y = head_y
		root.add_child(hn)
	return root
