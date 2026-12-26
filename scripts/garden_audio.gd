class_name GardenAudio
extends Node


const POUR := preload("res://assets/audio/pour.ogg")
const BELL := preload("res://assets/audio/bell.ogg")

var _ambient := AudioStreamPlayer.new()
var _effect := AudioStreamPlayer.new()
var _enabled := false
var _fade: Tween


func _ready() -> void:
	add_child(_ambient)
	add_child(_effect)
	_effect.volume_db = -4.0


func configure(environment: EnvironmentDefinition, enabled: bool) -> void:
	_enabled = enabled and DisplayServer.get_name() != "headless"
	if not _enabled or environment == null or environment.ambience == null:
		_ambient.stop()
		_effect.stop()
		return
	if _ambient.stream == environment.ambience and _ambient.playing:
		return
	if _fade != null and _fade.is_valid():
		_fade.kill()
	environment.ambience.loop = true
	_ambient.stream = environment.ambience
	_ambient.volume_db = -50.0
	_ambient.play()
	_fade = create_tween()
	_fade.tween_property(_ambient, "volume_db", -8.0, 1.25)


func cue(stream: AudioStream) -> void:
	if _enabled:
		_effect.stream = stream
		_effect.play()


func pause_ambience(paused: bool) -> void:
	_ambient.stream_paused = paused
	if paused:
		_effect.stop()
