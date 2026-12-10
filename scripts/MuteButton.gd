extends Button
class_name MuteButton
## The always-visible MUTE (ticket 60), on the title and in the battle's top bar.
##
## It mutes everything (`Audio.set_muted`, the Master bus), for the visitor's
## session: the idle reset (`Audio.reset_to_defaults()`) turns the sound back on
## for the next child. The state is unmistakable from across a hall, because
## the icon, the word and the pill change together:
##   sound on — navy `MenuPill`, a white speaker with waves, "เสียง"
##   muted    — gold `GoldPill`, a dark speaker crossed out, "ปิดเสียง"
## Every copy (this one, the other screen's, the SETTINGS pop-up's toggle)
## follows `Audio.muted_changed`, so they can never disagree.

const ON_TEXT := "เสียง"
const MUTED_TEXT := "ปิดเสียง"
const ON_ICON := preload("res://assets/ui/icons/speaker.svg")
const MUTED_ICON := preload("res://assets/ui/icons/speaker_off.svg")


func _ready() -> void:
	toggle_mode = true
	toggled.connect(_on_toggled)
	Audio.muted_changed.connect(_show)
	_show(Audio.is_muted())


func _on_toggled(pressed: bool) -> void:
	Audio.set_muted(pressed)


## Draw the state, without re-sending it.
func _show(muted: bool) -> void:
	set_pressed_no_signal(muted)
	text = MUTED_TEXT if muted else ON_TEXT
	icon = MUTED_ICON if muted else ON_ICON
	theme_type_variation = &"GoldPill" if muted else &"MenuPill"


func is_showing_muted() -> bool:
	return button_pressed and text == MUTED_TEXT
