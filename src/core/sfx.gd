class_name Sfx
extends Node
## Plays named one-shot sounds from res://assets/audio/sfx/<name>.{ogg,wav}.
## A missing file is silently skipped, so gameplay never depends on audio assets.

const VOICES := 10
const MIN_GAP_MS := 70

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _last: Dictionary = {}
var _next := 0


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func play(sound: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound, -1000)) < MIN_GAP_MS:
		return
	_last[sound] = now
	if not _streams.has(sound):
		_streams[sound] = null
		for ext in ["ogg", "wav", "mp3"]:
			var path := "res://assets/audio/sfx/%s.%s" % [sound, ext]
			if ResourceLoader.exists(path):
				_streams[sound] = load(path)
				break
	var stream: AudioStream = _streams[sound]
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = stream
	p.volume_db = volume_db + linear_to_db(maxf(float(Game.save.data.settings.sfx), 0.0001))
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
