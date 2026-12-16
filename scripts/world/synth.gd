class_name Synth
extends RefCounted
## Tiny procedural sounds (no audio files in the project): footsteps per surface, a wind bed, and a
## calm / combat music loop. Everything is plain 16-bit mono PCM built in code.

const RATE := 22050


static func _stream(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Surface -> {length s, lowpass 0..1 (1 = bright), gain}.
const SURFACES := {
	"grass": {"len": 0.09, "lp": 0.18, "gain": 0.5},
	"dirt": {"len": 0.07, "lp": 0.35, "gain": 0.6},
	"flower": {"len": 0.09, "lp": 0.16, "gain": 0.45},
}


static func footstep(surface: String) -> AudioStreamWAV:
	var s: Dictionary = SURFACES.get(surface, SURFACES.grass)
	var n := int(RATE * float(s.len))
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(surface)
	var y := 0.0
	for i in n:
		var t := float(i) / n
		y += (rng.randf_range(-1.0, 1.0) - y) * float(s.lp)
		out[i] = y * pow(1.0 - t, 2.5) * float(s.gain) * 1.6
	return _stream(out)


## A few seconds of gently moving filtered noise that loops without a click.
static func wind(seconds := 4.0) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y := 0.0
	for i in n:
		var t := float(i) / n
		y += (rng.randf_range(-1.0, 1.0) - y) * 0.03
		out[i] = y * (0.5 + 0.5 * sin(TAU * t * 2.0)) * 0.5
	return _stream(out, true)


## A pad loop: calm (slow A minor chords) or combat (faster pulse, tenser chord). `seconds` is the loop length.
static func music(combat: bool, seconds := 8.0) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var chords := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [196.0, 246.94, 293.66], [164.81, 207.65, 246.94]] if combat else [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 196.0, 261.63], [196.0, 246.94, 293.66]]
	var steps := 16 if combat else 4
	for i in n:
		var t := float(i) / RATE
		var step := int(float(i) / n * steps)
		var chord: Array = chords[step % chords.size()]
		var local := fposmod(float(i) / n * steps, 1.0)
		var env := (1.0 - local) * 0.6 + 0.4 if combat else sin(PI * local) * 0.8 + 0.2
		var v := 0.0
		for f: float in chord:
			v += sin(TAU * f * t) * 0.11
		if combat:
			v += sin(TAU * chord[0] * 0.5 * t) * 0.12 * (1.0 if int(t * 4.0) % 2 == 0 else 0.4)
		out[i] = v * env * 0.6
	return _stream(out, true)
