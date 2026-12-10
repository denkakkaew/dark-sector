extends Node
## Every screen transition in the game.
##
## Registered as an autoload so any screen can hand off to the next one without
## knowing what that is. Keeping the whole flow in one file is the point: the
## shape of a session — title → sign-in → (briefing → quiz → battle → cleared)
## ×4 → results — is readable here rather than scattered across buttons
## and cards. Off the title also hang the board (view-only) and the space-facts
## browser, both of which only ever lead back to it.
##
## `GameState` holds *what* the run is; this holds *where* the player is.

const TITLE := "res://scenes/Title.tscn"
const SIGN_IN := "res://scenes/SignIn.tscn"
const BRIEFING := "res://scenes/Briefing.tscn"
const QUIZ := "res://scenes/Quiz.tscn"
const GAME := "res://scenes/Game.tscn"
const RESULTS := "res://scenes/Results.tscn"
const SPACE_FACTS := "res://scenes/SpaceFacts.tscn"
## Staff only (ticket 13): reached by holding the title's version stamp.
const DISPLAY_CALIBRATION := "res://scenes/DisplayCalibration.tscn"
## Staff only (ticket 52): review and delete board rows. Reached from the
## staff screen's data tab, never from a visitor screen.
const LEADERBOARD_ADMIN := "res://scenes/LeaderboardAdmin.tscn"

## The tab the staff screen opens on next ("" = its first). Set by the board
## admin screen's BACK, so staff land back on the data tab; read once.
var calibration_tab: String = ""

## True when Results was opened from the title rather than at the end of a run.
## The same screen serves both — a board is a board — but there is no run to
## highlight and nothing to play again, so it reads this and drops those parts.
var ranking_only: bool = false

## Which destination the space-facts browser opens on: whichever the title's
## attract cycle was showing when it was tapped, so the screen continues what the
## child was already looking at.
var space_facts_start: int = 1

## Guards `finish_run()`. Scene changes are deferred, so a card's button is still
## live for a frame or two after it is pressed, and a second press would post the
## same run to the board twice.
var _run_finished: bool = false


func show_title() -> void:
	Leaderboard.forget_last_run()
	# Back on the title with a run still going: it was left (EXIT, the
	# briefing's ✕). A finished run was already logged by finish_run.
	SessionLog.end_run("exited")
	_go_to(TITLE)


func show_sign_in() -> void:
	SessionLog.begin_run()
	_go_to(SIGN_IN)


## Start a fresh run at scene 1's briefing. The entry point for Play and for
## Play Again; the player's name is already in `GameState` by this point and
## `reset_campaign()` deliberately leaves it there.
func start_campaign() -> void:
	GameState.reset_campaign()
	Leaderboard.forget_last_run()
	_run_finished = false
	# Play Again from the board starts a fresh run; the last one was logged.
	SessionLog.end_run("exited")
	SessionLog.begin_run()
	show_briefing()


## Every route into a scene comes through here — a new run and the next scene —
## which makes it the one place the scene's quiz variant can be drawn. Doing it here rather than in a screen's `_ready()` keeps both
## screens that touch it, the briefing and the quiz, reading the same pick: the
## question is about the fact the briefing's card showed, so they cannot roll
## independently.
func show_briefing() -> void:
	GameState.roll_quiz_variant()
	_go_to(BRIEFING)


func show_quiz() -> void:
	_go_to(QUIZ)


## Into the battle. The quiz has already charged the energy bar by this point;
## `Game.tscn` starts the scene itself once it is loaded.
func start_battle() -> void:
	_go_to(GAME)


## A scene's wave is done: on to the next briefing, or — when that was the last
## scene — the campaign is won and the run goes on the board.
func finish_scene() -> void:
	if GameState.advance_scene():
		show_briefing()
	else:
		finish_run(true)


## The run is over, either way. Records it and shows the board.
##
## `won` distinguishes clearing scene 4 from dying on it; both leave
## `scene_index` at 4, so nothing downstream could work it out for itself.
func finish_run(won: bool) -> void:
	if _run_finished:
		return
	_run_finished = true
	ranking_only = false
	Leaderboard.record_run(won)
	_go_to(RESULTS)
	# The board is part of the visit: the run's line is written when the visitor
	# leaves it, so its time is in there too (see show_title/start_campaign).
	SessionLog.set_outcome("won" if won else "lost")


## The board on its own, from the title. Nothing is recorded and nothing is
## highlighted — it is the attract screen's "who's winning" shortcut.
func show_ranking() -> void:
	ranking_only = true
	_go_to(RESULTS)


## The title's LEARN SPACE FACTS: every fact the campaign teaches, browsable by
## destination. Read-only — it never draws a quiz variant, so browsing cannot
## change which fact the next run teaches.
func show_space_facts(start_index: int = 1) -> void:
	space_facts_start = clampi(start_index, 1, CampaignData.count())
	_go_to(SPACE_FACTS)


## The staff screen that tunes Config's display section at the kiosk. Not on any
## button: the title opens it after a long hold on its version stamp.
func show_display_calibration(tab: String = "") -> void:
	calibration_tab = tab
	_go_to(DISPLAY_CALIBRATION)


func show_leaderboard_admin() -> void:
	_go_to(LEADERBOARD_ADMIN)


func _go_to(scene_path: String) -> void:
	# Two things every transition has to do, which is most of why they all come
	# through here.
	#
	# The outcome cards pause the tree to freeze the battle behind them. A new
	# screen loading into a still-paused tree is a dead screen: nothing
	# processes, no button responds, and it looks like a hang rather than a bug.
	get_tree().paused = false
	# Music is a function of where the player is, and this is the file that knows
	# that. `play_music` ignores a request for the bed already playing, so the
	# menu loop runs unbroken across briefing → quiz → cleared → briefing and
	# only cross-fades on the way into and out of a battle.
	Audio.play_music(Audio.bed_for_scene(scene_path))
	SessionLog.enter(scene_path)
	# Deferred because callers are typically button handlers or signal callbacks,
	# and changing scene from inside one frees the node that is mid-emit.
	get_tree().call_deferred("change_scene_to_file", scene_path)
