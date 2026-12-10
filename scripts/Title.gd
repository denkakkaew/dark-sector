extends Control
## Storyboard screen 1: the attract screen the kiosk idles on between players,
## and the main menu (client requirement 2).
##
## Every button here has somewhere to go — no dead buttons:
##   START     → straight into a run if someone is signed in, else sign-in
##   SIGN IN   → the name screen, to set or change who is playing
##   SETTINGS  → the sound/difficulty pop-up (not a screen change)
##   LEARN     → the space-facts browser
##   board     → the leaderboard, view-only
## And one that is not for visitors: holding the version stamp for Config's
## timing.staff_hold_seconds opens the staff display calibration (ticket 13).
## No PIN, by the client's choice; the hold is long enough that a child
## brushing the corner never gets there.
## Still deliberately light on logic: each of those is one call into
## `SceneRouter`, which owns where the session goes next.

enum StartTarget { SIGN_IN, CAMPAIGN }

const SIGN_IN_TEXT := "🧑‍🚀 ลงชื่อ / ใส่ชื่อ"
## When someone is signed in the button says who — so a child walking up can
## see they would be playing as somebody else, and change it.
const SIGNED_IN_TEXT := "🧑‍🚀 %s · เปลี่ยนชื่อ"

@onready var _start_button: Button = $Layout/Column/Menu/StartButton
@onready var _sign_in_button: Button = $Layout/Column/Menu/SignInButton
@onready var _settings_button: Button = $Layout/Column/Menu/SettingsButton
@onready var _learn_button: Button = $Tiles/LearnButton
@onready var _rank_button: Button = $Tiles/RankButton
@onready var _logo: TextureRect = $Layout/Column/Lockup/Logo
@onready var _attract: Control = $Attract
@onready var _settings: Control = $SettingsPanel
@onready var _version: Label = $Version
@onready var _storage_warning: TextureRect = $StorageWarning

## Where a completed hold on the version stamp goes. A Callable so a test can
## see it fire without leaving the title.
var calibration_target: Callable = SceneRouter.show_display_calibration
## Seconds the version stamp has been held, or -1 while it isn't.
var _hold_time: float = -1.0
## The finger holding it, or -1.
var _hold_finger: int = -1

## Guards the handoff: the router's scene change is deferred, so a button can be
## pressed again in the frames before this screen actually goes away.
var _leaving: bool = false


func _ready() -> void:
	_start_button.pressed.connect(_on_start_pressed)
	_sign_in_button.pressed.connect(_on_sign_in_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_learn_button.pressed.connect(_on_learn_pressed)
	_rank_button.pressed.connect(_on_rank_pressed)
	_settings.closed.connect(_on_settings_closed)
	_version.gui_input.connect(_on_version_input)
	_version.mouse_exited.connect(release_version)
	_version.text = version_text()
	Leaderboard.storage_changed.connect(_refresh_storage_warning)
	Kiosk.attention_changed.connect(_refresh_storage_warning)
	_refresh_storage_warning()
	_refresh_sign_in()
	# Focused in development, and for keys or a pad (ticket 62). Not on a touch
	# kiosk: the ring would sit on START forever as a second, meaningless
	# highlight. Controls hands it over the moment someone uses a key or a pad.
	Controls.offer_focus(_start_button)
	_breathe_logo()


func _process(delta: float) -> void:
	if _hold_time < 0.0:
		return
	_hold_time += delta
	if _hold_time >= Config.get_float("timing", "staff_hold_seconds") and not _leaving:
		_hold_time = -1.0
		_leaving = true
		calibration_target.call()


## "v" and the project's `application/config/version`.
static func version_text() -> String:
	return "v" + str(ProjectSettings.get_setting("application/config/version", "1.0.0"))


## True while staff should open the data tab: a save failing or a board that
## loading had to recover. The ⚠ beside the version stamp shows it.
static func storage_needs_attention() -> bool:
	return Leaderboard.needs_attention() or not SessionLog.storage_problem.is_empty()


## True while anything wants staff (ticket 61): storage, or the kiosk having
## restarted the game by itself (a freeze or a crash) since staff last looked.
static func needs_attention() -> bool:
	return storage_needs_attention() or Kiosk.has_recovery()


func _refresh_storage_warning() -> void:
	_storage_warning.visible = needs_attention()


## A finger (or the mouse) goes down on the version stamp.
func press_version() -> void:
	if _hold_time < 0.0:
		_hold_time = 0.0


## It lifts, or slides off: the hold starts again from nothing next time.
func release_version() -> void:
	_hold_time = -1.0
	_hold_finger = -1


func _on_version_input(event: InputEvent) -> void:
	# One finger (or the mouse) holds it; Godot's made-up mouse events from that
	# same touch are ignored, and another finger can't end the hold (ticket 37).
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _hold_finger < 0:
				_hold_finger = event.index
				press_version()
		elif event.index == _hold_finger:
			_hold_finger = -1
			release_version()
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_version()
		else:
			release_version()


## Where START goes. Its own function so the choice can be tested without
## changing scene: a name already in `GameState` (the last player pressed Title
## on the board, say) means the run can start at once; no name means asking.
func start_target() -> StartTarget:
	if GameState.player_name.strip_edges().is_empty():
		return StartTarget.SIGN_IN
	return StartTarget.CAMPAIGN


## IdleWatch's quiet reset on an unattended title (ticket 50): it has already
## cleared the name and put the volume and difficulty back; the screen closes
## the settings pop-up and stops showing the last visitor's name.
func on_idle_reset() -> void:
	_settings.close()
	_refresh_sign_in()


func _refresh_sign_in() -> void:
	var player := GameState.player_name.strip_edges()
	_sign_in_button.text = SIGN_IN_TEXT if player.is_empty() else SIGNED_IN_TEXT % player


## A slow breath on the logo, so an idle kiosk doesn't look like a frozen one.
## The backdrop's drifting ships say the same thing, but they are faint by design
## and from across a room this is what carries. Scale, not alpha: fading a
## full-colour logo reads as the screen dimming, where a breath reads as alive.
func _breathe_logo() -> void:
	# Grow from the middle. The container sets the size after _ready, and again
	# whenever the window changes, so the pivot follows it.
	_logo.resized.connect(func() -> void: _logo.pivot_offset = _logo.size / 2.0)
	_logo.pivot_offset = _logo.size / 2.0
	var tween := create_tween().set_loops()
	tween.tween_property(_logo, "scale", Vector2.ONE * 1.025, 2.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_logo, "scale", Vector2.ONE, 2.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_start_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	if start_target() == StartTarget.CAMPAIGN:
		SceneRouter.start_campaign()
	else:
		SceneRouter.show_sign_in()


func _on_sign_in_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.show_sign_in()


func _on_settings_pressed() -> void:
	if _leaving:
		return
	_settings.open()


func _on_settings_closed() -> void:
	Controls.offer_focus(_settings_button)


func _on_learn_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.show_space_facts(_attract.current_destination())


func _on_rank_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.show_ranking()
