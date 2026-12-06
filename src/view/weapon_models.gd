## Proyecto Fobos — modelos 3D de las armas (arte propio). El origen es la empuñadura y el cañón
## apunta a -Z. Cada arma tiene un nodo "muzzle" (fogonazo) y, si procede, "pump" o "barrels".
## Para reemplazar un arma: mods/<mod>/models/PISG.glb (sprite del arma en DOOM). GPL-2.0-or-later.
class_name WeaponModels
extends RefCounted

const SPRITES := ["PUNG", "PISG", "SHTG", "CHGG", "MISG", "PLSG", "BFGG", "SAWG", "SHT2"]

## w = índice del arma de DOOM (0 puño … 8 superescopeta). hands = false para el objeto del suelo.
static func build(w: int, hands := true) -> Node3D:
	var r := Node3D.new()
	var steel := Models.mat(Color(0.22, 0.23, 0.25), Color(), 0.0, 0.3, 0.85)
	var dark := Models.mat(Color(0.1, 0.1, 0.11), Color(), 0.0, 0.35, 0.8)
	var wood := Models.mat(Color(0.38, 0.22, 0.12), Color(), 0.0, 0.7, 0.0)
	var skin := Models.mat(Color(0.75, 0.55, 0.42), Color(), 0.0, 0.8, 0.0)
	var glove := Models.mat(Color(0.16, 0.19, 0.13), Color(), 0.0, 0.8, 0.0)
	var glove_dark := Models.mat(Color(0.08, 0.09, 0.07), Color(), 0.0, 0.8, 0.0)
	var sleeve := Models.mat(Color(0.22, 0.3, 0.16), Color(), 0.0, 0.85, 0.0)
	var chrome := Models.mat(Color(0.5, 0.52, 0.56), Color(), 0.0, 0.15, 1.0)
	var grip := Models.mat(Color(0.14, 0.1, 0.08), Color(), 0.0, 0.9, 0.0)
	var wood_dark := Models.mat(Color(0.2, 0.11, 0.06), Color(), 0.0, 0.7, 0.0)
	var brass := Models.mat(Color(0.4, 0.33, 0.12), Color(), 0.0, 0.4, 0.7)
	var brass_light := Models.mat(Color(0.75, 0.6, 0.25), Color(), 0.0, 0.3, 0.9)
	var muzzle_z := -0.4
	match w:
		0:   # puño
			for side in [-1, 1]:
				var h := Models.joint(r, "hand_l" if side < 0 else "hand_r", Vector3(0.18 * side, 0, 0))
				Models.box(h, Vector3(0.12, 0.1, 0.16), glove, Vector3.ZERO)
				Models.cap(h, 0.05, 0.3, skin, Vector3(0, -0.02, 0.2), Vector3(PI / 2, 0, 0))
			muzzle_z = -0.1
		1:   # pistola: corredera con estrías, cañón, mira, guardamonte, cachas y mano enguantada
			var slide := Models.joint(r, "slide", Vector3(0, 0.045, -0.1))
			Models.rbox(slide, Vector3(0.05, 0.055, 0.3), 0.01, chrome, Vector3.ZERO)
			Models.box(slide, Vector3(0.052, 0.012, 0.3), steel, Vector3(0, 0.026, 0))          # canto superior
			for k in 6: Models.box(slide, Vector3(0.054, 0.04, 0.006), dark, Vector3(0, 0.0, 0.09 + k * 0.012))  # estrías
			Models.box(slide, Vector3(0.006, 0.02, 0.05), dark, Vector3(0.026, 0.01, -0.02))   # ventana de expulsión
			Models.box(slide, Vector3(0.012, 0.016, 0.012), dark, Vector3(0, 0.034, -0.14))    # mira delantera
			Models.box(slide, Vector3(0.04, 0.016, 0.012), dark, Vector3(0, 0.034, 0.135))     # mira trasera
			Models.cyl(r, 0.014, 0.014, 0.03, dark, Vector3(0, 0.035, -0.26), Vector3(PI / 2, 0, 0), 10)  # boca
			Models.rbox(r, Vector3(0.046, 0.03, 0.24), 0.008, steel, Vector3(0, 0.005, -0.08))          # armazón
			Models.box(r, Vector3(0.012, 0.045, 0.07), steel, Vector3(0, -0.03, -0.02))         # guardamonte
			Models.box(r, Vector3(0.006, 0.03, 0.006), chrome, Vector3(0, -0.015, -0.01))       # gatillo
			Models.rbox(r, Vector3(0.046, 0.15, 0.065), 0.014, dark, Vector3(0, -0.07, 0.07), Vector3(0.28, 0, 0))   # empuñadura
			Models.rbox(r, Vector3(0.05, 0.11, 0.045), 0.012, grip, Vector3(0, -0.07, 0.072), Vector3(0.28, 0, 0))   # cachas
			# mano: palma, dedos alrededor de la empuñadura, pulgar y antebrazo con manga
			Models.box(r, Vector3(0.075, 0.1, 0.08), glove, Vector3(0.008, -0.08, 0.085), Vector3(0.28, 0, 0))
			for k in 3: Models.cap(r, 0.016, 0.07, glove, Vector3(-0.005, -0.04 - k * 0.032, 0.035 + k * 0.01), Vector3(0, 0, PI / 2))
			Models.cap(r, 0.016, 0.07, glove, Vector3(-0.03, -0.02, 0.06), Vector3(PI / 2 - 0.3, 0, 0))   # pulgar
			Models.box(r, Vector3(0.08, 0.025, 0.06), glove_dark, Vector3(0.008, -0.12, 0.11), Vector3(0.28, 0, 0))   # puño del guante
			Models.cap(r, 0.05, 0.36, sleeve, Vector3(0.02, -0.16, 0.28), Vector3(PI / 2 - 0.45, 0, 0))
			muzzle_z = -0.28
		2, 8:   # escopeta / superescopeta
			var two := w == 8
			for i in (2 if two else 1):
				Models.cyl(r, 0.024, 0.024, 0.65, chrome, Vector3((i - 0.5) * 0.05 if two else 0.0, 0.055, -0.25), Vector3(PI / 2, 0, 0), 12)
				Models.cyl(r, 0.027, 0.027, 0.02, dark, Vector3((i - 0.5) * 0.05 if two else 0.0, 0.055, -0.57), Vector3(PI / 2, 0, 0), 12)
			if not two: Models.cyl(r, 0.02, 0.02, 0.5, steel, Vector3(0, 0.012, -0.2), Vector3(PI / 2, 0, 0), 10)   # tubo cargador
			Models.rbox(r, Vector3(0.09 if two else 0.065, 0.09, 0.24), 0.014, steel, Vector3(0, 0.025, 0.08))   # cajón
			Models.box(r, Vector3(0.067, 0.03, 0.08), chrome, Vector3(0, 0.04, 0.06))
			Models.box(r, Vector3(0.012, 0.015, 0.012), dark, Vector3(0, 0.085, -0.56))
			Models.rbox(r, Vector3(0.07, 0.12, 0.3), 0.025, wood, Vector3(0, -0.035, 0.3), Vector3(-0.15, 0, 0))
			Models.rbox(r, Vector3(0.074, 0.025, 0.06), 0.008, Models.mat(Color(0.08, 0.08, 0.08), Color(), 0.0, 0.9, 0.0), Vector3(0, -0.06, 0.45), Vector3(-0.15, 0, 0))
			var pump := Models.joint(r, "pump", Vector3(0, 0, 0))
			Models.cyl(pump, 0.038, 0.038, 0.2, wood, Vector3(0, 0.012, -0.22), Vector3(PI / 2, 0, 0), 12)
			for k in 4: Models.cyl(pump, 0.04, 0.04, 0.008, wood_dark, Vector3(0, 0.012, -0.29 + k * 0.045), Vector3(PI / 2, 0, 0), 12)
			if hands:
				Models.box(pump, Vector3(0.07, 0.05, 0.12), glove, Vector3(0, -0.03, -0.22))
				for k in 3: Models.cap(pump, 0.015, 0.07, glove, Vector3(-0.04, 0.0, -0.26 + k * 0.035), Vector3(0, 0, 0.3))
				Models.cap(pump, 0.05, 0.4, sleeve, Vector3(-0.08, -0.15, -0.08), Vector3(PI / 2 - 0.7, 0.4, 0))
				Models.box(r, Vector3(0.07, 0.09, 0.08), glove, Vector3(0, -0.06, 0.16), Vector3(0.3, 0, 0))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.17, 0.34), Vector3(PI / 2 - 0.5, 0, 0))
			muzzle_z = -0.6
		3:   # ametralladora rotativa: seis cañones con abrazaderas, cajón, asa, caja de cinta con munición
			var barrels := Models.joint(r, "barrels", Vector3(0, 0.035, -0.06))
			for i in 6:
				var a := i * TAU / 6
				Models.cyl(barrels, 0.015, 0.015, 0.5, chrome, Vector3(cos(a) * 0.042, sin(a) * 0.042, -0.22), Vector3(PI / 2, 0, 0), 10)
				Models.cyl(barrels, 0.008, 0.008, 0.012, dark, Vector3(cos(a) * 0.042, sin(a) * 0.042, -0.475), Vector3(PI / 2, 0, 0), 8)
			Models.cyl(barrels, 0.012, 0.012, 0.5, dark, Vector3(0, 0, -0.22), Vector3(PI / 2, 0, 0), 8)
			for z in [-0.43, -0.2]: Models.cyl(barrels, 0.066, 0.066, 0.03, steel, Vector3(0, 0, z), Vector3(PI / 2, 0, 0), 16)
			Models.cyl(barrels, 0.072, 0.072, 0.06, dark, Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0), 16)
			Models.rbox(r, Vector3(0.16, 0.16, 0.3), 0.03, steel, Vector3(0, 0.03, 0.18))
			Models.rbox(r, Vector3(0.165, 0.035, 0.22), 0.012, dark, Vector3(0, 0.1, 0.18))
			for k in 4: Models.box(r, Vector3(0.168, 0.012, 0.012), dark, Vector3(0, -0.01 + k * 0.025, 0.06))   # rejilla
			# asa de transporte
			for z in [0.06, 0.2]: Models.rbox(r, Vector3(0.025, 0.05, 0.025), 0.008, dark, Vector3(0, 0.135, z))
			Models.rbox(r, Vector3(0.03, 0.025, 0.18), 0.01, grip, Vector3(0, 0.165, 0.13))
			# caja de munición y cinta de cartuchos hasta el cajón
			Models.rbox(r, Vector3(0.11, 0.14, 0.17), 0.015, olive_mat(), Vector3(-0.15, -0.02, 0.17))
			Models.rbox(r, Vector3(0.112, 0.03, 0.06), 0.006, brass_light, Vector3(-0.15, 0.0, 0.085))
			for k in 6:
				var t := k / 5.0
				Models.cyl(r, 0.009, 0.009, 0.05, brass_light, Vector3(-0.15 + t * 0.07, 0.065 + sin(t * PI) * 0.025, 0.12), Vector3(PI / 2, 0, 0), 6)
			Models.rbox(r, Vector3(0.05, 0.13, 0.06), 0.012, dark, Vector3(0, -0.1, 0.27), Vector3(0.25, 0, 0))
			if hands:
				Models.box(r, Vector3(0.07, 0.09, 0.08), glove, Vector3(0, -0.12, 0.28), Vector3(0.3, 0, 0))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.2, 0.44), Vector3(PI / 2 - 0.5, 0, 0))
			muzzle_z = -0.5
		4:   # lanzacohetes: tubo con bandas, bocas acampanadas, cohete asomando, mira, empuñaduras
			var tube := Models.mat(Color(0.29, 0.32, 0.24), Color(), 0.0, 0.55, 0.35)
			Models.cyl(r, 0.072, 0.072, 0.74, tube, Vector3(0, 0.07, -0.08), Vector3(PI / 2, 0, 0), 20)
			var bell := PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.086, 0.05), Vector2(0.092, 0.09), Vector2(0.078, 0.09), Vector2(0.06, 0.02), Vector2(0.0, 0.02)])
			Models.lathe(r, "rl_bell", bell, dark, Vector3(0, 0.07, -0.44), Vector3(-PI / 2, 0, 0), 20)
			Models.lathe(r, "rl_bell", bell, dark, Vector3(0, 0.07, 0.28), Vector3(PI / 2, 0, 0), 20)
			for z in [-0.3, -0.05, 0.16]: Models.cyl(r, 0.077, 0.077, 0.035, dark, Vector3(0, 0.07, z), Vector3(PI / 2, 0, 0), 20)
			Models.box(r, Vector3(0.004, 0.04, 0.16), Models.mat(Color(0.85, 0.68, 0.1), Color(), 0.0, 0.5, 0.1), Vector3(0.073, 0.07, -0.175))
			# ojiva del cohete cargado, visible en la boca
			Models.lathe(r, "rl_nose", PackedVector2Array([Vector2(0, 0), Vector2(0.05, 0), Vector2(0.05, 0.03), Vector2(0.02, 0.08), Vector2(0, 0.09)]), Models.mat(Color(0.6, 0.08, 0.05), Color(), 0.0, 0.45, 0.2), Vector3(0, 0.07, -0.43), Vector3(-PI / 2, 0, 0), 14)
			# mira con lente roja
			Models.rbox(r, Vector3(0.04, 0.05, 0.12), 0.01, dark, Vector3(-0.07, 0.15, -0.02))
			Models.cyl(r, 0.011, 0.011, 0.01, Models.glow_mat(Color(1, 0.15, 0.08), 1.1), Vector3(-0.07, 0.15, -0.082), Vector3(PI / 2, 0, 0), 10)
			# empuñadura trasera con guardamonte y empuñadura delantera
			Models.rbox(r, Vector3(0.05, 0.14, 0.06), 0.012, dark, Vector3(0, -0.06, 0.05), Vector3(0.25, 0, 0))
			Models.box(r, Vector3(0.012, 0.04, 0.07), dark, Vector3(0, -0.01, -0.01))
			Models.rbox(r, Vector3(0.045, 0.12, 0.05), 0.012, dark, Vector3(0, -0.04, -0.26))
			if hands:
				Models.box(r, Vector3(0.07, 0.09, 0.08), glove, Vector3(0, -0.07, 0.07), Vector3(0.3, 0, 0))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.16, 0.24), Vector3(PI / 2 - 0.5, 0, 0))
				Models.box(r, Vector3(0.07, 0.08, 0.08), glove, Vector3(0, -0.06, -0.26))
				Models.cap(r, 0.048, 0.4, sleeve, Vector3(-0.12, -0.17, -0.12), Vector3(PI / 2 - 0.8, 0.5, 0))
			muzzle_z = -0.55
		5:   # rifle de plasma: cuerpo con carcasa superior, bobinas luminosas, emisor y célula a la vista
			var shell_m := Models.mat(Color(0.3, 0.33, 0.38), Color(), 0.0, 0.32, 0.7)
			var blue := Color(0.25, 0.6, 1.0)
			Models.rbox(r, Vector3(0.11, 0.12, 0.44), 0.03, dark, Vector3(0, 0.03, -0.04))
			Models.rbox(r, Vector3(0.125, 0.06, 0.36), 0.025, shell_m, Vector3(0, 0.1, -0.02))
			Models.rbox(r, Vector3(0.13, 0.025, 0.2), 0.01, steel, Vector3(0, 0.13, 0.04))
			# cañón emisor con tres bobinas
			Models.cyl(r, 0.032, 0.036, 0.2, steel, Vector3(0, 0.05, -0.34), Vector3(PI / 2, 0, 0), 14)
			for k in 3: Models.ring(r, 0.036, 0.05, Models.glow_mat(blue, 2.6), Vector3(0, 0.05, -0.28 - k * 0.055), Vector3(PI / 2, 0, 0))
			Models.cyl(r, 0.022, 0.022, 0.012, Models.glow_mat(Color(0.7, 0.9, 1.0), 4.0), Vector3(0, 0.05, -0.445), Vector3(PI / 2, 0, 0), 12)
			# rendijas laterales luminosas y célula en la ventana superior
			for side in [-1.0, 1.0]:
				for k in 3: Models.box(r, Vector3(0.004, 0.012, 0.06), Models.glow_mat(blue, 1.8), Vector3(side * 0.057, 0.04, -0.15 + k * 0.08))
			Models.cap(r, 0.022, 0.12, Models.glow_mat(blue, 2.0), Vector3(0, 0.14, 0.04), Vector3(PI / 2, 0, 0))
			Models.rbox(r, Vector3(0.05, 0.14, 0.06), 0.012, dark, Vector3(0, -0.07, 0.1), Vector3(0.25, 0, 0))
			if hands:
				Models.box(r, Vector3(0.07, 0.09, 0.08), glove, Vector3(0, -0.08, 0.11), Vector3(0.3, 0, 0))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.17, 0.28), Vector3(PI / 2 - 0.5, 0, 0))
				Models.box(r, Vector3(0.075, 0.06, 0.1), glove, Vector3(0, -0.035, -0.2))
				Models.cap(r, 0.048, 0.4, sleeve, Vector3(-0.12, -0.15, -0.06), Vector3(PI / 2 - 0.8, 0.5, 0))
			muzzle_z = -0.47
		6:   # BFG: cuerpo masivo, plato emisor con núcleo verde, tubos de energía laterales y asa
			var body := Models.mat(Color(0.2, 0.22, 0.24), Color(), 0.0, 0.35, 0.75)
			var green := Color(0.3, 1.0, 0.35)
			Models.rbox(r, Vector3(0.18, 0.17, 0.48), 0.045, body, Vector3(0, 0.04, -0.08))
			Models.rbox(r, Vector3(0.19, 0.05, 0.3), 0.022, steel, Vector3(0, 0.13, -0.08))
			var dish := PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.13, 0.06), Vector2(0.14, 0.1), Vector2(0.12, 0.1), Vector2(0.07, 0.03), Vector2(0.0, 0.03)])
			Models.lathe(r, "bfg_dish", dish, dark, Vector3(0, 0.05, -0.32), Vector3(-PI / 2, 0, 0), 22)
			Models.sph(r, 0.065, Models.glow_mat(green, 3.5), Vector3(0, 0.05, -0.37))
			for side in [-1.0, 1.0]:
				Models.cap(r, 0.026, 0.34, Models.glow_mat(green, 1.6), Vector3(side * 0.1, 0.04, -0.08), Vector3(PI / 2, 0, 0))
				for z in [-0.18, 0.08]: Models.rbox(r, Vector3(0.05, 0.07, 0.03), 0.01, dark, Vector3(side * 0.1, 0.04, z - 0.03))
			for z in [-0.2, -0.04]: Models.rbox(r, Vector3(0.03, 0.05, 0.03), 0.01, dark, Vector3(0, 0.175, z))
			Models.rbox(r, Vector3(0.035, 0.03, 0.22), 0.012, grip, Vector3(0, 0.2, -0.12))
			Models.rbox(r, Vector3(0.05, 0.14, 0.06), 0.012, dark, Vector3(0, -0.1, 0.12), Vector3(0.25, 0, 0))
			if hands:
				Models.box(r, Vector3(0.07, 0.09, 0.08), glove, Vector3(0, -0.11, 0.13), Vector3(0.3, 0, 0))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.2, 0.3), Vector3(PI / 2 - 0.5, 0, 0))
			muzzle_z = -0.42
		7:   # motosierra: motor naranja con aletas, asas, espada con cadena dentada (nodo "chain")
			var orange := Models.mat(Color(0.85, 0.42, 0.08), Color(), 0.0, 0.5, 0.1)
			Models.rbox(r, Vector3(0.14, 0.16, 0.26), 0.035, orange, Vector3(0, 0.0, 0.1))
			Models.rbox(r, Vector3(0.145, 0.07, 0.16), 0.02, dark, Vector3(0, 0.07, 0.08))
			for k in 5: Models.box(r, Vector3(0.15, 0.008, 0.12), steel, Vector3(0, 0.035 + k * 0.014, 0.08))   # aletas
			Models.cyl(r, 0.03, 0.03, 0.02, chrome, Vector3(0.075, -0.02, 0.14), Vector3(0, 0, PI / 2), 12)   # tapón
			# asa delantera en arco y asa trasera
			Models.rbox(r, Vector3(0.025, 0.2, 0.025), 0.01, dark, Vector3(-0.08, 0.06, -0.02), Vector3(0, 0, 0.3))
			Models.rbox(r, Vector3(0.18, 0.025, 0.025), 0.01, dark, Vector3(0.0, 0.155, -0.02))
			Models.rbox(r, Vector3(0.045, 0.1, 0.12), 0.015, dark, Vector3(0, -0.08, 0.24))
			# espada y cadena
			Models.rbox(r, Vector3(0.02, 0.08, 0.5), 0.01, steel, Vector3(0, -0.01, -0.26))
			Models.cyl(r, 0.04, 0.04, 0.02, steel, Vector3(0, -0.01, -0.51), Vector3(0, 0, PI / 2), 16)
			var chain := Models.joint(r, "chain", Vector3.ZERO)
			for k in 14:
				var z := -0.03 - k * 0.036
				Models.box(chain, Vector3(0.026, 0.014, 0.022), dark, Vector3(0, 0.035, z), Vector3(-0.3, 0, 0))
				Models.box(chain, Vector3(0.026, 0.014, 0.022), dark, Vector3(0, -0.055, z), Vector3(0.3, 0, 0))
			if hands:
				Models.box(r, Vector3(0.07, 0.09, 0.09), glove, Vector3(0, -0.08, 0.25))
				Models.cap(r, 0.05, 0.34, sleeve, Vector3(0.04, -0.17, 0.42), Vector3(PI / 2 - 0.5, 0, 0))
			muzzle_z = -0.55
	# fogonazo: núcleo + estrella de 4 puntas en el plano de la pantalla
	var fc := Color(1, 0.8, 0.4) if w != 5 else Color(0.3, 0.6, 1)
	var flash := Models.joint(r, "muzzle", Vector3(0, 0.05, muzzle_z))
	Models.sph(flash, 0.045, Models.glow_mat(Color(1, 0.95, 0.8), 6.0), Vector3.ZERO)
	Models.sph(flash, 0.08, Models.glow_mat(fc, 3.0), Vector3(0, 0, -0.03), Vector3(1, 1, 1.6))
	for k in 4:
		Models.box(flash, Vector3(0.018, 0.26 if k % 2 == 0 else 0.18, 0.004), Models.glow_mat(fc, 4.0), Vector3(0, 0, -0.02), Vector3(0, 0, k * PI / 4))
	flash.visible = false
	return r

static func olive_mat() -> ShaderMaterial: return Models.mat(Color(0.25, 0.29, 0.17), Color(), 0.0, 0.75, 0.15)
