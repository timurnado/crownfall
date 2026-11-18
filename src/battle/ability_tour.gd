class_name AbilityTour
extends RefCounted
## Text of the first meadow's ability tour (see Tutorial): no autoloads, so the
## headless tests can check every locale.


## The tour text `template` (locale "tour.<id>") filled with ability `d`'s numbers.
static func fill(id: String, template: String, d: Dictionary) -> String:
	match id:
		"frost_nova":
			return template % [float(d.freeze), int(d.cooldown)]
		"barrier":
			return template % [int(d.duration), int(d.absorb), int(d.cooldown)]
	return template % int(d.get("cooldown", 0))
