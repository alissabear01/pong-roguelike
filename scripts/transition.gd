extends CanvasLayer
## Full-screen banner + fade that sits on top of everything.
## Autoloaded as `Transition`, and set to process while the tree is paused so
## the animation still plays when gameplay is frozen between levels.

## how long the banner sits on screen before the fade starts
@export var banner_hold: float = 0.9

## seconds for the banner to pop in
@export var banner_pop_time: float = 0.12

## how far (in pixels) the banner slides up as it pops in
@export var banner_pop_rise: float = 6.0

## seconds for the screen to go fully dark, and the same again coming back
@export var fade_time: float = 0.45

## how dark the strip behind the banner text gets (0 = invisible, 1 = solid),
## so the text stays readable over enemies and walls
@export var strip_alpha: float = 0.75

@onready var fade: ColorRect = $Fade
@onready var strip: ColorRect = $BannerStrip
@onready var banner: Label = $Banner

# smaller second line under the banner, like the run summary on game over.
# a child of the banner so it fades and slides with it
var _subtitle := Label.new()
# how far the strip reaches below the middle of the screen with no subtitle
var _strip_bottom: float


func _ready() -> void:
	# start clear: no dimming, no text
	fade.color.a = 0.0
	strip.color.a = 0.0
	banner.text = ""
	banner.modulate.a = 0.0

	_strip_bottom = strip.offset_bottom
	_subtitle.add_theme_font_size_override("font_size", 16)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_subtitle.offset_top = 28
	_subtitle.offset_bottom = 28
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.07))
	_subtitle.add_theme_constant_override("shadow_offset_x", 1)
	_subtitle.add_theme_constant_override("shadow_offset_y", 1)
	banner.add_child(_subtitle)


## Pops the banner in, holds it, then leaves it on screen for fade_out to clear.
## subtitle is an optional smaller line underneath. hold overrides banner_hold
func show_banner(text: String, subtitle: String = "", hold: float = -1.0) -> void:
	banner.text = text
	_subtitle.text = subtitle
	# the dark strip stretches down to fit the subtitle when there is one
	strip.offset_bottom = _strip_bottom + (20.0 if subtitle != "" else 0.0)
	_set_banner_drop(banner_pop_rise)

	var tween := create_tween().set_parallel()
	# starts overbright and settles to normal, so it reads as a flash
	banner.modulate = Color(2.0, 2.0, 2.0, 0.0)
	tween.tween_property(banner, "modulate", Color.WHITE, banner_pop_time)
	# the dark strip fades in behind it at the same time
	tween.tween_property(strip, "color:a", strip_alpha, banner_pop_time)
	tween.tween_method(_set_banner_drop, banner_pop_rise, 0.0, banner_pop_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished

	# create_timer keeps ticking while the tree is paused
	await get_tree().create_timer(hold if hold >= 0.0 else banner_hold).timeout


## Fades just the banner (and its strip) away, leaving the screen as it is.
func hide_banner() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(banner, "modulate:a", 0.0, fade_time)
	tween.tween_property(strip, "color:a", 0.0, fade_time)
	await tween.finished
	banner.text = ""


## Darkens the screen to solid, taking any visible banner with it.
func fade_out() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(fade, "color:a", 1.0, fade_time)
	tween.tween_property(banner, "modulate:a", 0.0, fade_time)
	tween.tween_property(strip, "color:a", 0.0, fade_time)
	await tween.finished
	banner.text = ""


## Brings the new scene back in from solid.
func fade_in() -> void:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 0.0, fade_time)
	await tween.finished


# The banner is anchored to the whole screen, so shifting both vertical offsets
# by the same amount slides it without fighting the anchors. Rounding keeps the
# pixel font landing on whole pixels instead of blurring across two.
func _set_banner_drop(dy: float) -> void:
	var snapped := roundf(dy)
	banner.offset_top = snapped
	banner.offset_bottom = snapped
