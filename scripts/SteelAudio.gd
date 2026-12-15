extends Node

const CUES := ["contact", "crush", "step", "land", "servo", "debris"]
const MAX_VOICES := 18

var voices: Array[AudioStreamPlayer3D] = []
var rng := RandomNumberGenerator.new()
var samples: Dictionary[String, AudioStream] = {}

func _ready() -> void:
	for cue in CUES:
		samples[cue] = load("res://audio/steel_%s.wav" % cue) as AudioStream
	if DisplayServer.get_name() == "headless":
		return
	var bed := AudioStreamPlayer.new()
	bed.stream = load("res://audio/foundry_loop.wav") as AudioStream
	bed.volume_db = -20.0
	add_child(bed)
	bed.play()

func play_at(cue: String, point: Vector3, level_db := 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if voices.size() >= MAX_VOICES:
		voices.pop_front().queue_free()
	var voice := AudioStreamPlayer3D.new()
	voice.stream = samples[cue]
	voice.volume_db = -7.0 + level_db
	voice.pitch_scale = rng.randf_range(0.91, 1.10)
	voice.unit_size = 3.2
	voice.max_distance = 19.0
	voice.panning_strength = 0.70
	voice.finished.connect(_release.bind(voice), CONNECT_ONE_SHOT)
	add_child(voice)
	voice.global_position = point
	voices.append(voice)
	voice.play()

func _release(voice: AudioStreamPlayer3D) -> void:
	voices.erase(voice)
	voice.queue_free()
