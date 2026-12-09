class_name ButtonStyle
extends RefCounted
## The game's button look, from Alissa's 9slice-button2 art: orange buttons,
## and a dark purple one for the quieter choice (Quit, Main Menu). The art is
## drawn BUTTON_SCALE times its size, pixel for pixel, so the rim and corner
## details are chunky. apply_to_project_theme() puts it on every Button in
## the game (the pause menu calls it at startup, since it's an autoload).

const BUTTON := preload("res://assets/sprites/9slice-button2.png")
const BUTTON_HOVER := preload("res://assets/sprites/9slice-button2hover.png")
const BUTTON_PRESS := preload("res://assets/sprites/9slice-button2press.png")
const BUTTON_QUIT := preload("res://assets/sprites/9slice-button2quit.png")
## how many times bigger the button art is drawn than the sprite
const BUTTON_SCALE := 2
## the rim and corners of the art, in sprite px
const RIM := 7
## the font draws its letters a little high in their line, so push them down
## this many px to look centred
const TEXT_NUDGE_Y := 7

const TEXT := Color(0.98, 0.94, 0.86)
const OUTLINE := Color(0.4, 0.18, 0.06)
const QUIET_OUTLINE := Color(0.08, 0.05, 0.12)
const QUIET_HOVER := Color(1.3, 1.25, 1.35)

static var _done := false


## makes the orange button every Button's default look
static func apply_to_project_theme() -> void:
	if _done:
		return
	_done = true
	var theme := ThemeDB.get_project_theme()
	if theme == null:
		return
	var styles := {"normal": BUTTON, "hover": BUTTON_HOVER, "pressed": BUTTON_PRESS,
		"focus": BUTTON_HOVER, "disabled": BUTTON}
	for state: String in styles:
		var box := box(styles[state], Color(0.55, 0.55, 0.55) if state == "disabled" else Color.WHITE)
		theme.set_stylebox(state, "Button", box)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(c, "Button", TEXT)
	theme.set_color("font_disabled_color", "Button", TEXT.darkened(0.35))
	theme.set_color("font_outline_color", "Button", OUTLINE)
	theme.set_constant("outline_size", "Button", 6)


## gives one button the dark purple look, for the quieter choice
static func make_quiet(button: Button) -> void:
	var shades := {"normal": Color.WHITE, "hover": QUIET_HOVER, "pressed": Color(0.8, 0.8, 0.8), "focus": QUIET_HOVER}
	for state: String in shades:
		button.add_theme_stylebox_override(state, box(BUTTON_QUIT, shades[state]))
	button.add_theme_color_override("font_outline_color", QUIET_OUTLINE)


## one state of the button: the art scaled up, text kept inside the rim
static func box(tex: Texture2D, shade := Color.WHITE) -> StyleBoxTexture:
	var img := tex.get_image()
	img.resize(img.get_width() * BUTTON_SCALE, img.get_height() * BUTTON_SCALE, Image.INTERPOLATE_NEAREST)
	var b := StyleBoxTexture.new()
	b.texture = ImageTexture.create_from_image(img)
	var margin := RIM * BUTTON_SCALE
	b.texture_margin_left = margin
	b.texture_margin_top = margin
	b.texture_margin_right = margin
	b.texture_margin_bottom = margin
	b.content_margin_left = margin
	b.content_margin_right = margin
	b.content_margin_top = TEXT_NUDGE_Y
	b.content_margin_bottom = 0
	b.modulate_color = shade
	return b


## the button under the mouse becomes the picked one, so the hover look (and
## anything waiting on focus, like the sparkles) follows the mouse instead of
## staying on whichever button had the keyboard
static func focus_on_hover(button: Button) -> void:
	button.mouse_entered.connect(button.grab_focus)
