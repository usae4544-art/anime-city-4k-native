extends Node
class_name SfxSynth

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _cursor: int = 0

func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)
	_build_all_clips()

func _make_wav(samples: PackedByteArray, rate: int = 22050) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = samples
	return w

func _gen_tone(dur: float, f0: float, f1: float, noise_mix: float = 0.0, decay: float = 1.6, rate: int = 22050) -> AudioStreamWAV:
	var count := int(dur * rate)
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(max(count, 1))
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var env := pow(1.0 - t, decay)
		var sig := sin(phase) * (1.0 - noise_mix) + (randf() * 2.0 - 1.0) * noise_mix
		var val := clampi(int(sig * env * 22000.0), -32767, 32767)
		buf.encode_s16(i * 2, val)
	return _make_wav(buf, rate)

func _build_all_clips() -> void:
	_streams["punch"] = _gen_tone(0.11, 210.0, 68.0, 0.45, 1.8)
	_streams["glock"] = _gen_tone(0.12, 460.0, 105.0, 0.62, 2.2)
	_streams["ak47"] = _gen_tone(0.10, 310.0, 82.0, 0.72, 2.0)
	_streams["mp40"] = _gen_tone(0.08, 380.0, 95.0, 0.68, 2.3)
	_streams["cannon"] = _gen_tone(0.45, 130.0, 28.0, 0.60, 1.3)
	_streams["explosion"] = _gen_tone(0.55, 95.0, 24.0, 0.80, 1.2)
	_streams["jump"] = _gen_tone(0.15, 250.0, 540.0, 0.0, 1.1)
	_streams["horn"] = _gen_tone(0.22, 420.0, 415.0, 0.04, 0.5)
	_streams["enter"] = _gen_tone(0.16, 190.0, 330.0, 0.1, 1.2)
	_streams["coin"] = _gen_tone(0.14, 720.0, 1080.0, 0.0, 1.4)

func play(clip_name: String) -> void:
	if muted or not _streams.has(clip_name) or _players.is_empty():
		return
	var p := _players[_cursor % _players.size()]
	_cursor += 1
	p.stream = _streams[clip_name]
	p.play()
