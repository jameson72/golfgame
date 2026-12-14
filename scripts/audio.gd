## Game sound: one-shot effects, the ambience bed and the music loop.
## Placeholder sounds from design/audio (see assets/audio/README.md).
extends Node

const ROOT := "res://assets/audio/"
## Effect name -> volume in dB (SFX 0, UI -6, as the audio README suggests).
const SFX := {
	"swing_driver": 0.0, "swing_iron": 0.0, "putt_tap": 0.0, "ball_in_cup": 0.0,
	"ball_splash": -2.0, "bunker_thud": -2.0, "crowd_cheer": -3.0, "crowd_groan": -3.0,
	"cash_register": -4.0, "build_place": -6.0, "demolish": -4.0, "ui_click": -6.0,
}
const MUSIC_DB := -8.0
const AMBIENCE_DB := -12.0
## Repeated effects vary in pitch by this much so they don't sound mechanical.
const PITCH_SPREAD := 0.05
const VOICES := 8

var _streams := {}
var _voices: Array = []
var _next := 0
var music: AudioStreamPlayer
var ambience: AudioStreamPlayer
var music_on := true


func _ready() -> void:
	for b in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for n in SFX:
		var path: String = ROOT + n + ".wav"
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_voices.append(p)
	ambience = _loop("ambient_birds_loop.ogg", AMBIENCE_DB, "Ambience")
	music = _loop("calm_course_loop.ogg", MUSIC_DB, "Music")


func _loop(file: String, db: float, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = db
	p.bus = bus
	add_child(p)
	if ResourceLoader.exists(ROOT + file):
		var s = load(ROOT + file)
		if s is AudioStreamOggVorbis:
			s.loop = true
		p.stream = s
		p.play()
	return p


## Plays an effect by name (see SFX). Unknown names are ignored.
func play(n: String, db_offset: float = 0.0) -> void:
	if not _streams.has(n):
		return
	var p: AudioStreamPlayer = _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[n]
	p.volume_db = SFX[n] + db_offset
	p.pitch_scale = 1.0 + randf_range(-PITCH_SPREAD, PITCH_SPREAD)
	p.play()


func toggle_music() -> bool:
	music_on = not music_on
	music.stream_paused = not music_on
	return music_on


## Sets a bus ("Music", "SFX" or "Ambience") to a 0..1 volume (0 mutes it).
func set_volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
