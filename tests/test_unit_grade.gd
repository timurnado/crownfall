extends TestBase
## The colour grade on generated enemy models: more colour and contrast, steel
## lifted, alpha (glow / held-part marks) kept; and every enemy of the game has
## a grade, so none is left soft and grey.


static func _sat(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))


func test_grade_adds_colour_and_contrast_and_keeps_alpha() -> void:
	var skin := Color(0.42, 0.46, 0.36, 1.0)    # greyish goblin green
	var leather := Color(0.25, 0.21, 0.18, 0.5)  # dark, a held part
	var steel := Color(0.62, 0.62, 0.64, 0.86)   # bright grey, glow mark kept
	var out := UnitModels.grade_colours(PackedColorArray([skin, leather, steel]), {"sat": 2.0, "con": 1.5, "metal": 1.3})
	check(_sat(out[0]) > _sat(skin) * 1.5, "skin gets more colour (%s)" % out[0])
	check(out[1].get_luminance() < leather.get_luminance(), "dark leather gets darker (%s)" % out[1])
	check(out[2].get_luminance() > steel.get_luminance() * 1.2, "bright steel stands out (%s)" % out[2])
	for i in 3:
		near(out[i].a, [1.0, 0.5, 0.86][i], "alpha %d kept" % i)
		check(out[i].r <= 1.0 and out[i].g <= 1.0 and out[i].b <= 1.0 and out[i].r >= 0.0, "colour %d in range" % i)


func test_every_enemy_has_a_grade() -> void:
	for id in db().enemies:
		check(UnitModels.GRADE.has(id), "%s has a colour grade" % id)


func test_cursed_beast_is_not_lighter_than_its_concept() -> void:
	# It read almost white on grass and ash: it sits below the others now.
	check(UnitModels.brightness("cursed_beast") < UnitModels.brightness("goblin_runner"), "the beast is drawn darker than a goblin")
