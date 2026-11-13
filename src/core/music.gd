class_name Music
extends Node
## Background music with cross-fades. Tracks are res://assets/audio/music/<name>.ogg;
## a missing file is silent. Volume follows settings.music.

const FADE := 1.6

var _players: Array[AudioStreamPlayer] = []
var _active := 0
var current := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)


func target_db() -> float:
	return linear_to_db(maxf(float(Game.save.data.settings.music), 0.0001)) - 6.0


func play(track: String) -> void:
	if track == current:
		return
	current = track
	var path := "res://assets/audio/music/%s.ogg" % track
	var old := _players[_active]
	_active = 1 - _active
	var nxt := _players[_active]
	var tw := create_tween().set_parallel()
	tw.tween_property(old, "volume_db", -80.0, FADE)
	tw.chain().tween_callback(old.stop)
	if track.is_empty() or not ResourceLoader.exists(path):
		return
	var stream: AudioStream = load(path)
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	nxt.stream = stream
	nxt.volume_db = -60.0
	nxt.play()
	create_tween().tween_property(nxt, "volume_db", target_db(), FADE)


func stop() -> void:
	play("")


## Re-applies the volume after the setting changed.
func refresh_volume() -> void:
	if not current.is_empty():
		_players[_active].volume_db = target_db()
