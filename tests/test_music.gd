## Pruebas del lector MIDI de la música (MusicPlayer.parse_midi), con una canción mínima hecha a mano.
## godot --headless --path . -s tests/test_music.gd
extends SceneTree

var fails := 0

func _initialize() -> void:
	# formato 0, 96 ticks por negra, tempo 500000 µs (120 ppm): una negra = 0,5 s = 70 tics de 140 Hz
	var trk := PackedByteArray([
		0x00, 0xFF, 0x51, 0x03, 0x07, 0xA1, 0x20,   # tempo
		0x00, 0xC0, 0x1D,                           # canal 1: programa 29 (guitarra saturada)
		0x00, 0x90, 0x3C, 0x64,                     # nota 60 (vel 100)
		0x60, 0x80, 0x3C, 0x40,                     # una negra después: la suelta
		0x00, 0x99, 0x24, 0x7F,                     # bombo en el canal 10 de percusión
		0x00, 0xB0, 0x07, 0x50,                     # volumen 80
		0x00, 0xE0, 0x00, 0x40,                     # inflexión centrada (8192)
		0x00, 0xFF, 0x2F, 0x00])                    # fin de pista
	var d := PackedByteArray([0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 0, 0, 1, 0, 96, 0x4D, 0x54, 0x72, 0x6B, 0, 0, 0, trk.size()])
	d.append_array(trk)
	var ev := MusicPlayer.parse_midi(d)
	_check(ev.size() == 7, "7 eventos (programa, nota, suelta, bombo, volumen, inflexión, fin): %d" % ev.size())
	if ev.size() == 7:
		_check(ev[0].slice(0, 4) == [4, 0, 0, 29], "cambio de programa → control 0 de MUS")
		_check(ev[1].slice(0, 4) == [1, 0, 60, 100] and is_equal_approx(ev[1][4], 70.0), "nota con retraso de una negra = 70 tics")
		_check(ev[2].slice(0, 3) == [0, 0, 60], "note off → soltar nota")
		_check(ev[3][1] == MusicPlayer.PERC_CH, "el canal 10 del MIDI pasa a la percusión de MUS (15)")
		_check(ev[4].slice(0, 4) == [4, 0, 3, 80], "CC 7 → volumen de MUS (control 3)")
		_check(ev[5].slice(0, 3) == [2, 0, 128], "inflexión centrada → 128")
		_check(ev[6][0] == 6, "termina con fin de partitura")
	_check(MusicPlayer.parse_midi(PackedByteArray([0x4D, 0x55, 0x53, 0x1A])).is_empty(), "un MUS no se toma por MIDI")
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(fails)

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "FALLO ") + what)
	if not ok: fails += 1
