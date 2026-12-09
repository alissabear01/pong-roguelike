extends SceneTree
## Draws the boss art and saves it into assets/sprites. Run from the project folder:
##   Godot_console.exe --headless --path . -s tools/make_boss_art.gd
## Colours come from the existing sheets: the slime's greens, Alissa's mossy
## platform and vine greens, the mushroom's pinks, so the bosses and their
## rooms sit with the rest of the art.

# slime (spritesheet_base.png frame 1): soft self-coloured outline, no black
const S_OUT := Color("42855c")
const S_BODY := Color("62aa67")
const S_HI := Color("c3ddb3")
const S_DEEP := Color("356b4d")
const S_EYE := Color("313638")


## slime paddle widths, biggest first: whole, half, quarter
const SLIME_WIDTHS := [48, 32, 24]
const SLIME_H := 12
const SLIME_FRAMES := 2

const SUMMONER_W := 48
const SUMMONER_H := 12
const CIRCLE := 16
const CIRCLE_FRAMES := 4
const BARRIER := Vector2i(16, 6)


func _init() -> void:
	_save(_slime_sheet(), "res://assets/sprites/slime_boss-Sheet.png")
	_save(_summoner_sheet(), "res://assets/sprites/summoner_boss-Sheet.png")
	_save(_circle_sheet(), "res://assets/sprites/summon_circle-Sheet.png")
	_save(_barrier_sheet(), "res://assets/sprites/barrier-Sheet.png")
	_save(_decor_sheet(), "res://assets/sprites/boss_decor-Sheet.png")
	quit()


func _save(img: Image, path: String) -> void:
	var err := img.save_png(ProjectSettings.globalize_path(path))
	print("%s %s" % [path, "ok" if err == OK else "FAILED %d" % err])


# ---------------------------------------------------------------- slime ----

## one row per size, SLIME_FRAMES frames across, each cell 48 x SLIME_H with
## the art from the cell's left edge
func _slime_sheet() -> Image:
	var img := Image.create(48 * SLIME_FRAMES, SLIME_H * SLIME_WIDTHS.size(), false, Image.FORMAT_RGBA8)
	for row in SLIME_WIDTHS.size():
		for frame in SLIME_FRAMES:
			_slime(img, Vector2i(frame * 48, row * SLIME_H), SLIME_WIDTHS[row], frame)
	return img


# A pill of slime with goo bumps on top, drips underneath and a cross face in
# the middle. The body is rows 2-7, the same 6px as the hitbox.
func _slime(img: Image, at: Vector2i, w: int, frame: int) -> void:
	var px := func(x: int, y: int, c: Color) -> void:
		if x >= 0 and x < w and y >= 0 and y < SLIME_H:
			img.set_pixel(at.x + x, at.y + y, c)

	# body fill, rounded at the ends
	for y in range(2, 8):
		var inset := 0
		if y == 2 or y == 7:
			inset = 2
		elif y == 3 or y == 6:
			inset = 1
		for x in range(inset, w - inset):
			px.call(x, y, S_BODY)

	# goo bumps on top, a different spread each frame so it wobbles. body
	# pixels poking up a row; the outline pass below wraps them
	var bumps := _slime_bumps(w, frame)
	for bx: int in bumps:
		for x in range(bx, bx + 3):
			px.call(x, 1, S_BODY)

	# outline: top and sides the soft green, the bottom and lower left darker
	for y in range(0, SLIME_H):
		for x in w:
			if _slime_filled(img, at, w, x, y):
				continue
			# an empty pixel touching the body becomes outline
			for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if _slime_filled(img, at, w, x + d.x, y + d.y, true):
					px.call(x, y, S_DEEP if y >= 6 or (x < w / 4 and y >= 5) else S_OUT)
					break
	# corners of the body read better outlined too
	for y in range(2, 8):
		for x in w:
			if img.get_pixel(at.x + x, at.y + y) == S_BODY:
				var edge := x == 0 or x == w - 1 or img.get_pixel(at.x + x, at.y + y - 1).a == 0.0 \
					or img.get_pixel(at.x + x, at.y + y + 1).a == 0.0
				if edge and (x == 0 or x == w - 1):
					px.call(x, y, S_DEEP if y >= 5 else S_OUT)

	# darker band along the bottom inside, and a shine streak top left
	for x in range(2, w - 2):
		if img.get_pixel(at.x + x, at.y + 6) == S_BODY:
			px.call(x, 6, S_OUT)
	var shine_len := maxi(w / 6, 2)
	for x in range(2, 2 + shine_len):
		px.call(x, 3, S_HI)
	px.call(2 + shine_len + 1, 3, S_HI)
	px.call(w - 3, 3, S_HI)

	# drips hanging under it, toward the player
	# a 2px bead under the body, with a 1px tail on the longer ones
	for d: Array in _slime_drips(w, frame):
		var dx: int = d[0]
		var length: int = d[1]
		px.call(dx, 9, S_OUT)
		px.call(dx + 1, 9, S_DEEP)
		if length > 1:
			px.call(dx, 10, S_DEEP)

	_slime_face(px, w)


func _slime_filled(img: Image, at: Vector2i, w: int, x: int, y: int, body_only := false) -> bool:
	if x < 0 or x >= w or y < 0 or y >= SLIME_H:
		return false
	var c := img.get_pixel(at.x + x, at.y + y)
	if body_only:
		return c == S_BODY
	return c.a > 0.0


func _slime_bumps(w: int, frame: int) -> Array:
	match w:
		48: return [6, 30] if frame == 0 else [9, 33]
		32: return [5, 21] if frame == 0 else [8, 24]
		24: return [4] if frame == 0 else [15]
		_: return [] if frame == 0 else [4]


# [x, length] for each drip
func _slime_drips(w: int, frame: int) -> Array:
	match w:
		48: return [[8, 1], [15, 2], [37, 1], [41, 2]] if frame == 0 else [[8, 2], [15, 1], [37, 2], [41, 1]]
		32: return [[6, 1], [14, 2], [25, 1]] if frame == 0 else [[6, 2], [14, 1], [25, 2]]
		24: return [[5, 1], [18, 2]] if frame == 0 else [[5, 2], [18, 1]]
		_: return [[3, 1]] if frame == 0 else [[8, 1]]


# angry eyes looking down at the player. smaller slimes get simpler faces
func _slime_face(px: Callable, w: int) -> void:
	var c := w / 2
	match w:
		48:
			for side: int in [-1, 1]:
				var eye := c - 6 if side < 0 else c + 4
				# 2x2 eye with a glint in its top corner
				for dy in 2:
					for dx in 2:
						px.call(eye + dx, 4 + dy, S_EYE)
				px.call(eye if side < 0 else eye + 1, 4, S_HI)
				# brow slanting down toward the middle: high at the outside
				# edge (row 2), low over the inner half of the eye (row 3)
				var outer := eye - 1 if side < 0 else eye + 2
				var inner := eye + 1 if side < 0 else eye
				px.call(outer, 2, S_EYE)
				px.call(eye if side < 0 else eye + 1, 3, S_EYE)
				px.call(inner, 3, S_EYE)
				px.call(inner - side, 3, S_EYE)
			# little frown
			px.call(c - 1, 6, S_EYE)
			px.call(c, 6, S_EYE)
		32, 24:
			# 1x2 eyes, each with a two-pixel brow: high outside, low inside
			var apart := 5 if w == 32 else 4
			for side: int in [-1, 1]:
				var x := c - apart if side < 0 else c + apart - 1
				px.call(x, 4, S_EYE)
				px.call(x, 5, S_EYE)
				px.call(x + side, 2, S_EYE)
				px.call(x, 3, S_EYE)
		_:
			px.call(c - 2, 4, S_EYE)
			px.call(c - 2, 5, S_EYE)
			px.call(c + 1, 4, S_EYE)
			px.call(c + 1, 5, S_EYE)



# ------------------------------------------------------------- summoner ----
# The summoner lives in the mossy caves (zone 2), so it's a moss-grown stone
# slab with glowing spore-green runes, and a mossy hood with a little pink
# cave mushroom growing out of it. Greens from Alissa's mossy platform and
# the vine tile, pink from the mushroom tile.

const MOSS := {
	"k": Color("2b3f24"),  # outline (darkest vine green)
	"f": Color("141013"),  # the dark under the hood
	"s": Color("524d40"),  # stone dark
	"t": Color("636542"),  # stone
	"u": Color("717546"),  # stone light / old moss
	"n": Color("4b6328"),  # moss dark
	"m": Color("68843f"),  # moss
	"h": Color("8f9b51"),  # moss light
	"g": Color("c8f08a"),  # spore glow
	"w": Color("f4ffe0"),  # glow core
	"p": Color("f29cab"),  # mushroom cap
	"q": Color("c5516b"),  # mushroom cap shade
	"r": Color("f0e8d2"),  # mushroom stem
	# glow mushrooms and crystals: cave teal
	"c": Color("5fd3c0"),
	"C": Color("a6f5e4"),
	"D": Color("e8fffa"),
	"d": Color("2f7f78"),
	"e": Color("1f3b3f"),
	# dungeon bones
	"B": Color("ffffff"),
	"G": Color("9babb2"),
	"K": Color("2e222f"),
	# slime goo (same as the slime boss)
	"o": Color("42855c"),
	"b": Color("62aa67"),
	"i": Color("c3ddb3"),
	"x": Color("356b4d"),
}

const HOOD := [
	"...qppq.....",
	"...kkkkkk...",
	"..khhmmmhk..",
	".kmmffffmmk.",
	".knfgffgfnk.",
	"knmffffffmnk",
]


## draws rows of key letters at (x, y); "." is left clear
func _ascii(img: Image, at: Vector2i, rows: Array, swap := {}) -> void:
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var ch := line[x]
			if ch == ".":
				continue
			ch = swap.get(ch, ch)
			img.set_pixel(at.x + x, at.y + y, MOSS[ch])


## two frames side by side: runes and eyes lit, then blazing
func _summoner_sheet() -> Image:
	var img := Image.create(SUMMONER_W * 2, SUMMONER_H, false, Image.FORMAT_RGBA8)
	for frame in 2:
		_summoner(img, frame * SUMMONER_W, frame)
	return img


# A mossy stone slab (rows 6-11, the hitbox) with the summoner's hood rising
# out of the middle of it (rows 0-5)
func _summoner(img: Image, ox: int, frame: int) -> void:
	var w := SUMMONER_W
	var px := func(x: int, y: int, key: String) -> void:
		img.set_pixel(ox + x, y, MOSS[key])
	for x in w:
		var end := x == 0 or x == w - 1
		if not end:
			px.call(x, 6, "k")
			px.call(x, 11, "k")
		px.call(x, 7, "k" if end else ("h" if (x * 7) % 5 != 0 else "m"))
		px.call(x, 8, "k" if end else ("m" if (x * 3) % 7 == 0 else "u"))
		px.call(x, 9, "k" if end else "t")
		px.call(x, 10, "k" if end else "s")
	# cracks between the stones, and a glowing rune in each
	for block in range(0, w, 8):
		if block > 0:
			px.call(block, 9, "s")
			px.call(block, 10, "k")
		var rune := block + 4
		if rune > 20 and rune < 28:
			continue
		var lit := "w" if frame == 1 and (block / 8) % 2 == 0 else "g"
		px.call(rune, 9, lit)
		px.call(rune - 1, 10, "g")
		px.call(rune + 1, 10, "g")
	# moss tufts poking up along the top, clear of the hood
	for x: int in [4, 5, 11, 15, 16, 31, 35, 36, 42]:
		px.call(x, 5, "h")
	# the hood; its eyes blaze white on the second frame
	_ascii(img, Vector2i(ox + w / 2 - 6, 0), HOOD, {"g": "w"} if frame == 1 else {})


# ---------------------------------------------------------- summoning circle ----

## a round circle of spore light drawing itself on the back wall, 4 frames:
## a few sparks, a dotted ring, the full ring, then the ring with a glowing core
func _circle_sheet() -> Image:
	var img := Image.create(CIRCLE * CIRCLE_FRAMES, CIRCLE, false, Image.FORMAT_RGBA8)
	var c := Vector2(7.5, 7.5)
	for f in CIRCLE_FRAMES:
		var ox := f * CIRCLE
		for y in CIRCLE:
			for x in CIRCLE:
				var d := Vector2(x, y).distance_to(c)
				# soft moss-green haze inside, brighter as it grows
				if f >= 2 and d < 5.0:
					img.set_pixel(ox + x, y, Color(MOSS.g, 0.15 + 0.12 * (f - 1) * (1.0 - d / 5.0)))
				# the ring itself (whole from frame 2)
				if f >= 2 and absf(d - 6.5) < 0.55:
					img.set_pixel(ox + x, y, MOSS.g if y < 8 else MOSS.h)
		# runes round the ring: sparks first, then bright knots on the ring
		var count := 4 if f == 0 else 8
		for i in count:
			var a := TAU * i / count + PI / 8.0
			var p := Vector2i((c + Vector2(cos(a), sin(a)) * (4.0 if f == 0 else 6.5)).round())
			img.set_pixel(ox + p.x, p.y, MOSS.w if f == 3 else MOSS.g)
		if f == 3:
			for p: Vector2i in [Vector2i(7, 7), Vector2i(8, 7), Vector2i(7, 8), Vector2i(8, 8)]:
				img.set_pixel(ox + p.x, p.y, MOSS.w if p == Vector2i(7, 7) else MOSS.g)
	return img


# --------------------------------------------------------------- the ward ----

## a wall of knotted roots across the boss's goal, sparkling with spores. 2 frames
func _barrier_sheet() -> Image:
	var img := Image.create(BARRIER.x * 2, BARRIER.y, false, Image.FORMAT_RGBA8)
	for f in 2:
		for y in BARRIER.y:
			for x in BARRIER.x:
				var key: String
				if y == 0:
					key = "h" if (x + 1) % 4 else "m"
				elif y == BARRIER.y - 1:
					key = "k"
				elif (x + y * 3) % 7 < 2:
					key = "k"
				elif (x - y * 2 + 16) % 5 == 0:
					key = "h"
				else:
					key = "n" if (x + y) % 3 else "m"
				img.set_pixel(f * BARRIER.x + x, y, MOSS[key])
		for s: Vector2i in ([Vector2i(3, 2), Vector2i(11, 3)] if f == 0 else [Vector2i(7, 2), Vector2i(14, 3)]):
			img.set_pixel(f * BARRIER.x + s.x, s.y, MOSS.g)
	return img


# ------------------------------------------------------------- arena props ----
# The background is the back wall of the room seen from the front, so every
# prop is something on a wall: splattered, carved, growing out of it or
# hanging from it. Nothing that needs a floor to stand on.

## boss_decor-Sheet.png: 4x4 cells of 16px.
##  0 goo splattered on the wall   1 small goo splat   2 goo running down a wall stone
##  3 skull hanging on a chain     4 moss over a wall stone   5 moss growing on the back wall
##  6/7 glowing bracket fungus growing out of a left wall (dim/lit)
##  8 moss hanging off a ledge   9 glowing rune carved in the wall   10 hanging chain
##  11 crystals jutting out of a left wall
const DECOR := {
	0: [
		"................",
		"................",
		"................",
		"....oo..ooo.....",
		"...obbooobbo....",
		"..obbbbbbbibo...",
		"..obibbbbbbbo...",
		"...obbbbbbbo....",
		"....obxobbo.....",
		"....ob..obo.....",
		"....ox..obo.....",
		".....o...ob.....",
		"..........o.....",
		"..........x.....",
		"................",
		"................"],
	1: [
		"................", "................", "................", "................",
		"......ooo.......",
		".....obibo......",
		"....obbbbbo.....",
		".....obbxo......",
		".....ob.o.......",
		".....ox.........",
		"......o.........",
		"................", "................", "................", "................",
		"................"],
	2: [
		"...oooooooooo...",
		"...obbibbbbbbo..",
		"....obbibbbbo...",
		"....obbbbbxo....",
		".....obbbbo.....",
		".....obbxo......",
		"......obbo......",
		"......obxo......",
		"......obbo......",
		".......ox.......",
		"................",
		".......oo.......",
		"......obio......",
		"......obbo......",
		".......xx.......",
		"................"],
	3: [
		".......K........",
		"......KGK.......",
		".......G........",
		"......KGK.......",
		".......G........",
		"......KGK.......",
		".......G........",
		".....KKKKK......",
		"....KBBBBBK.....",
		"...KBBBBBBGK....",
		"...KBKKBKKGK....",
		"...KBKKBKKGK....",
		"....KBBKBBK.....",
		".....KBBBK......",
		".....KBKBK......",
		"......KKK......."],
	4: [
		"hhmhhhmhhhhmhhhh",
		"mhhmmhhmhhmmhmhm",
		"nmmnmmmnmmnmmnmn",
		"knmn.nmkn.nmk.nm",
		".kn...nk...nk..k",
		"..k....k....n...",
		"............k...",
		"................", "................", "................", "................",
		"................", "................", "................", "................",
		"................"],
	5: [
		"................",
		"................",
		"....hhmh........",
		"..hhmmhhmh......",
		".hmmnmmhmmh.....",
		".mnnmmnnmmh.....",
		"..nk.nmn.nk.....",
		"..k..nk..k......",
		".....k..........",
		"................", "................", "................", "................",
		"................", "................", "................"],
	6: [
		"................",
		"................",
		"eee.............",
		"cCCee...........",
		"ccCCCe..........",
		"dccccce.........",
		"edddde..........",
		"................",
		"eee.............",
		"cCCCee..........",
		"cccCCCe.........",
		"dcccccce........",
		"eddddde.........",
		"................",
		"................",
		"................"],
	8: [
		"hmmhhmmhhmmhhmmh",
		"mnnmmnnmmnnmmnnm",
		".n..m..n...m..n.",
		".n..m..k...n..k.",
		".k..n......n....",
		"....k......k....",
		"................", "................", "................", "................",
		"................", "................", "................", "................",
		"................", "................"],
	9: [
		"................",
		"................",
		"................",
		"......g.........",
		".....gwg........",
		"......g.........",
		"...g..g..g......",
		"....g.g.g.......",
		".....ggg........",
		"......g.........",
		".....g.g........",
		"....g...g.......",
		"................",
		"................",
		"................",
		"................"],
	10: [
		".......K........",
		".......G........",
		"......K.K.......",
		".......G........",
		"......K.K.......",
		".......G........",
		"......K.K.......",
		".......G........",
		"......K.K.......",
		".......G........",
		"......K.K.......",
		".......G........",
		"......KGK.......",
		".....K...K......",
		".....K..........",
		"......K........."],
	11: [
		"................",
		"................",
		"................",
		"................",
		"ee..............",
		"CCee............",
		"DCCCee..........",
		"CCCCCDe.........",
		"dddCCee.........",
		"ee.dee..........",
		"Cee.............",
		"DCCee...........",
		"ddCCDe..........",
		"eeeee...........",
		"................",
		"................"],
}


func _decor_sheet() -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for frame: int in DECOR:
		_ascii(img, Vector2i((frame % 4) * 16, (frame / 4) * 16), DECOR[frame])
	# 7: the bracket fungus again, lit up
	_ascii(img, Vector2i(3 * 16, 16), DECOR[6], {"c": "C", "C": "D"})
	return img
