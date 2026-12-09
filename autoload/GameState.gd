extends Node
## Campaign-wide game state: score, energy, quiz tally and the run timer.
##
## Registered as an autoload so it outlives any single screen. Score, quiz tally
## and elapsed time carry across the whole 4-scene campaign; energy does not —
## from Phase 7 each scene's pre-battle quiz charges it fresh via `set_energy()`.
##
## Everything here is plain data plus signals. Nothing reaches into the scene
## tree, so the HUD, the spawner and (later) the router can all react to the same
## state without knowing about each other.

signal score_changed(score: int)
signal energy_changed(energy: float, max_energy: float)
## A leak: an alien got through. Carries the damage so feedback can scale to it.
signal damage_taken(amount: float)
signal game_over
signal scene_started(index: int)
## The scene's wave is over. `timed_out` is true when the scene's time limit
## ran out rather than the wave being flown out — see CampaignData's `time_limit`.
signal scene_cleared(index: int, timed_out: bool)

const MAX_ENERGY: float = 100.0
## Energy lost per alien that gets through — five leaks end a full bar.
const LEAK_DAMAGE: float = 20.0
## Fraction of the bar a wrong quiz answer starts a scene with (storyboard: a
## handicap, not a knockout). Used from Phase 7; defined here with the rest of
## the energy rules.
const PARTIAL_ENERGY: float = 0.7
## Score for getting a scene's quiz right — knowing the fact is worth about five
## aliens, so the educational layer pays without outweighing the shooting.
const QUIZ_BONUS: int = 500

var score: int = 0
var energy: float = MAX_ENERGY
var quiz_correct_count: int = 0
var quiz_total_count: int = 0
## Total time across the campaign, in seconds. Only advances while a scene is
## actually being played.
var elapsed_time: float = 0.0
## Seconds left in the current scene, counted down from the scene's `time_limit`.
## This is the timer the HUD shows; `elapsed_time` is the campaign total behind it.
var scene_time_left: float = 0.0
var scene_index: int = 1
## Which of the current scene's quiz variants this run drew — see `CampaignData`'s
## `quiz` pool. Rolled once when the scene's briefing opens, because the briefing's
## fact card and the quiz both have to be showing the same one: the question is
## about the fact the card taught.
var quiz_variant: int = 0
## The order this scene's answers are shown in, as indices into the authored
## `answers` (ticket 17): dealt with the variant, so a returning child doesn't find
## the right answer in the same slot. Empty means the authored order.
var quiz_answer_order: PackedInt32Array = []
var player_name: String = ""

enum Difficulty { EASY, MEDIUM, HARD }
## Chosen in the title's settings panel. **Nothing reads this yet** — the modes'
## actual effect on waves, speed and timing is a later ticket; the menu exists
## now so the choice and its plumbing are in place when it lands. Like
## `player_name` it belongs to the kiosk session, not the run, so
## `reset_campaign()` leaves it alone and `IdleWatch` puts it back to MEDIUM.
var difficulty: Difficulty = Difficulty.MEDIUM
## True between `start_scene()` and the scene or the run ending. Gates both timers.
var scene_running: bool = false

## The variant each scene handed out last time it was played, keyed by scene
## index. Deliberately *not* cleared by `reset_campaign()` — like `player_name`,
## it belongs to the kiosk rather than to the run, and its whole job is to stop
## the next run repeating the fact this one just showed.
var _last_quiz_variant: Dictionary = {}
## Each scene's deck: the variants still to deal before any repeats (ticket 17),
## keyed by scene index. Kiosk memory, like `_last_quiz_variant`: five runs in a
## row see five different facts in every scene.
var _quiz_decks: Dictionary = {}
## The one random source every quiz draw uses — variants and answer orders — so a
## single seed (`seed_quiz_draw()`) reproduces a whole session in tests.
var _quiz_rng := RandomNumberGenerator.new()


func _init() -> void:
	_quiz_rng.randomize()


func _ready() -> void:
	# The timer must not tick while the game-over overlay has the tree paused.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var seed_value := dev_quiz_seed(Config.get_int("testing", "quiz_seed"), OS.is_debug_build())
	if seed_value != 0:
		seed_quiz_draw(seed_value)


func _process(delta: float) -> void:
	tick(delta)


## Advance both clocks. Split out of `_process` so the timing rules can be
## driven from a test without putting this node in a tree.
func tick(delta: float) -> void:
	if not scene_running:
		return
	elapsed_time += delta
	scene_time_left = maxf(0.0, scene_time_left - delta)
	if scene_time_left <= 0.0:
		complete_scene(true)


## Wipe everything for a fresh run (new player, or Retry after a game over).
func reset_campaign() -> void:
	score = 0
	energy = MAX_ENERGY
	quiz_correct_count = 0
	quiz_total_count = 0
	elapsed_time = 0.0
	scene_time_left = 0.0
	scene_index = 1
	quiz_variant = 0
	quiz_answer_order = []
	scene_running = false
	score_changed.emit(score)
	energy_changed.emit(energy, MAX_ENERGY)


func start_scene(index: int) -> void:
	scene_index = clampi(index, 1, CampaignData.count())
	scene_time_left = CampaignData.wave(scene_index)["time_limit"]
	scene_running = true
	scene_started.emit(scene_index)
	# Re-announce so a HUD that was built after the state changed shows the
	# current values rather than its placeholder ones.
	score_changed.emit(score)
	energy_changed.emit(energy, MAX_ENERGY)


## The scene's wave is over. Called by the spawner once every alien in the wave
## has been resolved, and by the timer when the scene's limit runs out.
func complete_scene(timed_out: bool = false) -> void:
	if not scene_running:
		return
	scene_running = false
	scene_cleared.emit(scene_index, timed_out)


## Step to the next scene, returning false when the campaign is already on its
## last one — i.e. false means "that was the win". The next scene isn't started
## here: `start_scene()` is called by the gameplay scene once it is loaded.
func advance_scene() -> bool:
	if campaign_complete():
		return false
	scene_index += 1
	return true


func campaign_complete() -> bool:
	return scene_index >= CampaignData.count()


func scene_name() -> String:
	return CampaignData.scene_name(scene_index)


## Draw this scene's fact and question out of its pool, and the order its answers
## will be shown in. Called once per scene, by the router on the way into the
## briefing — the briefing shows the fact and the quiz asks about it, so the pick
## has to be made before either screen loads and then held still until the next
## scene.
##
## Dealt from a shuffled deck per scene (ticket 17): every variant comes up once
## before any comes up twice, and a fresh deck never opens with the variant the
## last one ended on, so the same fact is never shown twice in a row.
func roll_quiz_variant() -> int:
	var deck: Array = _quiz_decks.get(scene_index, [])
	if deck.is_empty():
		deck = _new_deck(CampaignData.quiz_count(scene_index), _last_quiz_variant.get(scene_index, -1))
	quiz_variant = deck.pop_front()
	_quiz_decks[scene_index] = deck
	_last_quiz_variant[scene_index] = quiz_variant
	quiz_answer_order = PackedInt32Array(_shuffled(range(CampaignData.quiz(scene_index, quiz_variant)["answers"].size())))
	return quiz_variant


## Seed every quiz draw from here on, so a test or a dev run can replay a session.
func seed_quiz_draw(seed_value: int) -> void:
	_quiz_rng.seed = seed_value


## The dev seed to use, or 0 for normal random draws. `Config`'s
## `testing.quiz_seed` is honoured only in a debug build: a release kiosk always
## draws at random, whatever a staff file says.
static func dev_quiz_seed(configured: int, is_debug: bool) -> int:
	if configured == 0:
		return 0
	if not is_debug:
		push_warning("GameState: testing.quiz_seed is ignored in a release build")
		return 0
	return configured


## The fact/question/answers this scene drew — what the briefing's fact card and
## the quiz show, and the only way either of them should reach for it. The answers
## come in the dealt order, with `correct` pointing at the right one's new slot.
func quiz_entry() -> Dictionary:
	var entry := CampaignData.quiz(scene_index, quiz_variant)
	var answers: Array = entry["answers"]
	if quiz_answer_order.size() != answers.size():
		# Not dealt for this entry (a test that set the variant by hand): as authored.
		return entry
	var shown := entry.duplicate()
	shown["answers"] = Array(quiz_answer_order).map(func(i: int) -> String: return answers[i])
	shown["correct"] = Array(quiz_answer_order).find(int(entry["correct"]))
	return shown


## A deck of `size` variants in random order that doesn't open with `avoid`.
func _new_deck(size: int, avoid: int) -> Array:
	var deck := _shuffled(range(size))
	if deck.size() > 1 and deck[0] == avoid:
		var swap := 1 + _quiz_rng.randi_range(0, deck.size() - 2)
		deck[0] = deck[swap]
		deck[swap] = avoid
	return deck


## Fisher–Yates with `_quiz_rng`, not `Array.shuffle()`, which uses the global
## generator and so ignores the seed.
func _shuffled(items: Array) -> Array:
	var out := items.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := _quiz_rng.randi_range(0, i)
		var held = out[i]
		out[i] = out[j]
		out[j] = held
	return out


func add_score(points: int) -> void:
	if points == 0:
		return
	score = maxi(0, score + points)
	score_changed.emit(score)


## The pre-battle quiz has been answered: bank the tally and charge the bar the
## player is about to fight on.
##
## The whole rule lives here rather than in the quiz screen, so it is testable
## without a UI and so there is one place to change if the quiz should stop
## gating survival (grant a full bar either way and keep the reward score-only).
##
## Note there is no penalty beyond the smaller bar — a wrong answer costs no
## score. The storyboard is firm that kids can't lose on the quiz, only learn.
func record_quiz_answer(correct: bool) -> void:
	quiz_total_count += 1
	if correct:
		quiz_correct_count += 1
		add_score(QUIZ_BONUS)
		set_energy(1.0)
	else:
		set_energy(PARTIAL_ENERGY)


## Charge the bar to a fraction of full — how the quiz sets starting energy.
func set_energy(fraction: float) -> void:
	energy = clampf(fraction, 0.0, 1.0) * MAX_ENERGY
	energy_changed.emit(energy, MAX_ENERGY)


## An alien got through. Drains the bar and ends the run when it empties.
func take_damage(amount: float = LEAK_DAMAGE) -> void:
	if not scene_running:
		return
	energy = maxf(0.0, energy - amount)
	damage_taken.emit(amount)
	energy_changed.emit(energy, MAX_ENERGY)
	if energy <= 0.0:
		end_run()


func energy_fraction() -> float:
	return energy / MAX_ENERGY


func end_run() -> void:
	if not scene_running:
		return
	scene_running = false
	game_over.emit()


## Formats the campaign timer as M:SS — the total shown on end-of-run cards.
func time_text() -> String:
	return format_time(elapsed_time)


## Formats the scene countdown as M:SS for the HUD's clock. Rounded *up*, so the
## clock only shows 0:00 when the time really is gone.
func scene_time_text() -> String:
	return format_time(ceil(scene_time_left))


## M:SS for any number of seconds. Public and static-shaped because the results
## board formats times from the leaderboard file, which belong to runs that this
## `GameState` never played.
func format_time(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%d:%02d" % [total / 60, total % 60]
