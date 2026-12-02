class_name BattleAudio
extends Node2D
## Quiet procedural placeholder cues; shared pool avoids a burst of 80 overlapping voices.
var voices: Array[AudioStreamPlayer2D] = []
var clips: Dictionary[StringName, AudioStreamWAV] = {}
var next_voice: int = 0
var last_hit_ms: int = 0

func _ready() -> void:
    for i: int in range(8):
        var voice: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
        voice.volume_db = -19.0
        voice.max_distance = 1800.0
        add_child(voice)
        voices.append(voice)
    for cue: StringName in [&"order",&"steel",&"hit",&"arrow",&"horn",&"spell"]:
        clips[cue] = _make_clip(cue)

func cue(kind: StringName, point: Vector2 = Vector2.ZERO) -> void:
    if voices.is_empty():return
    if kind in [&"steel",&"hit",&"arrow"]:
        if Time.get_ticks_msec()-last_hit_ms<65:return
        last_hit_ms = Time.get_ticks_msec()
    var voice: AudioStreamPlayer2D = voices[next_voice]
    next_voice = (next_voice+1)%voices.size()
    voice.position = point
    voice.stream = clips[kind]
    voice.play()

func _make_clip(kind: StringName) -> AudioStreamWAV:
    var duration: float = 0.12
    if kind == &"horn":duration = 0.85
    if kind == &"spell":duration = 0.55
    var rate: int = 22050
    var samples: int = int(duration*rate)
    var bytes: PackedByteArray = PackedByteArray()
    bytes.resize(samples*2)
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 813
    for i: int in samples:
        var t: float = float(i)/float(rate)
        var envelope: float = minf(1.0,t*180.0)*pow(1.0-t/duration,2.0)
        var wave: float = 0.0
        match kind:
            &"steel":wave = sin(t*TAU*1350.0)*0.4+sin(t*TAU*2170.0)*0.18+rng.randf_range(-0.2,0.2)
            &"hit":wave = sin(t*TAU*(140.0-t*500.0))*0.55+rng.randf_range(-0.3,0.3)
            &"arrow":wave = rng.randf_range(-0.5,0.5)*sin(t*TAU*950.0)
            &"horn":wave = sin(t*TAU*196.0)*0.45+sin(t*TAU*392.0)*0.18
            &"spell":wave = sin(t*TAU*(310.0-t*250.0))*0.4+rng.randf_range(-0.3,0.3)
            _:wave = sin(t*TAU*660.0)*0.3+sin(t*TAU*990.0)*0.15
        bytes.encode_s16(i*2,int(clampf(wave*envelope,-1.0,1.0)*23000.0))
    var clip: AudioStreamWAV = AudioStreamWAV.new()
    clip.format = AudioStreamWAV.FORMAT_16_BITS
    clip.mix_rate = rate
    clip.data = bytes
    return clip
