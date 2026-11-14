extends "res://tools/perf.gd"
## Load test: 150 extra enemies of every type spread along the roads of a full
## level (towers on every slot, a wave running), measured at every zoom.
##   godot --path . --resolution 1920x1080 res://tools/crowd.tscn [-- level=greenvale_06 qualities=low,medium crowd=150]
## Same report as tools/perf.tscn; "(N drawn)" is the enemies inside the view.
## Budget (docs/TECH.md): under 700k triangles and 120 draw calls on medium and low.


func _init() -> void:
	defaults = {"level": "greenvale_06", "qualities": "low,medium", "crowd": "150"}
