# gdUnit4 test suite for the Thai build's two silent failure modes.
#
# Neither of these announces itself at runtime. A `gui/theme/custom_font` that
# stops resolving is not an error — Godot falls back to its built-in font, which
# has no Thai glyphs, and every screen in the game quietly fills with tofu boxes
# while the kiosk runs on perfectly happily. A fact added to the campaign table
# in English is not an error either; it is simply one child, one run, taught in a
# language they may not read.
#
# The same reasoning as `audio_test.gd`: the things this project makes deliberately
# silent are the things that need a test.
extends GdUnitTestSuite

## The Thai block. Any codepoint in it is proof a string is not still English.
const THAI_START: int = 0x0E00
const THAI_END: int = 0x0E7F

## Every consonant modern Thai actually writes with. ฃ, ฅ and ฦ are left out:
## they are obsolete and appear in no living name (the keyboard still has them,
## because the standard Kedmanee layout does). The keyboard's own checks, which
## read these two lists, are in tests/sign_in_keyboard_test.gd.
const CONSONANTS: String = "กขคฆงจฉชซฌญฎฏฐฑฒณดตถทธนบปผฝพฟภมยรลวศษสหฬอฮ"
## Every vowel, tone mark and modifier a name can be spelled with.
const MARKS: String = "ะัาำิีึืุูเแโใไ่้๊๋็์ํๆฤ"



func _ui_font() -> Font:
	var path: String = ProjectSettings.get_setting("gui/theme/custom_font", "")
	assert_str(path).override_failure_message(
		"gui/theme/custom_font is unset. The engine's built-in font has no Thai "
		+ "glyphs, so every screen would draw tofu boxes without erroring."
	).is_not_empty()
	assert_bool(ResourceLoader.exists(path)).override_failure_message(
		"gui/theme/custom_font points at nothing: %s" % path
	).is_true()
	return load(path) as Font


func _has_thai(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= THAI_START and c <= THAI_END:
			return true
	return false


func test_the_ui_font_can_draw_every_letter_thai_is_written_with() -> void:
	var font := _ui_font()
	assert_object(font).is_not_null()
	for c in CONSONANTS + MARKS:
		assert_bool(font.has_char(c.unicode_at(0))).override_failure_message(
			"the UI font has no glyph for %s — it would draw as a tofu box" % c
		).is_true()


func test_the_ui_font_still_draws_the_latin_the_screens_kept() -> void:
	# The wordmark, the score digits, the clock and "ISS" are all still Latin, and
	# a Thai-only font would tofu every one of them.
	var font := _ui_font()
	for c in "DARKSECTOabcdefghijklmnopqrstuvwxyz0123456789:/.":
		assert_bool(font.has_char(c.unicode_at(0))).override_failure_message(
			"the UI font has no glyph for the Latin character '%s'" % c
		).is_true()


func test_every_line_the_campaign_teaches_is_in_thai() -> void:
	for i in range(1, CampaignData.count() + 1):
		var entry := CampaignData.scene(i)
		assert_bool(_has_thai(entry["title"])).override_failure_message(
			"scene %d's title is still English: %s" % [i, entry["title"]]
		).is_true()
		assert_bool(_has_thai(entry["story"])).override_failure_message(
			"scene %d's story is still English: %s" % [i, entry["story"]]
		).is_true()
		assert_bool(_has_thai(entry["tip"])).override_failure_message(
			"scene %d's tip is still English: %s" % [i, entry["tip"]]
		).is_true()
		for objective in entry["objectives"]:
			assert_bool(_has_thai(objective)).override_failure_message(
				"scene %d has an English objective: %s" % [i, objective]
			).is_true()

		for variant in CampaignData.quiz_count(i):
			var quiz := CampaignData.quiz(i, variant)
			assert_bool(_has_thai(quiz["fact"])).override_failure_message(
				"scene %d variant %d's fact is still English: %s" % [i, variant, quiz["fact"]]
			).is_true()
			assert_bool(_has_thai(quiz["question"])).override_failure_message(
				"scene %d variant %d's question is still English: %s"
				% [i, variant, quiz["question"]]
			).is_true()
			for answer in quiz["answers"]:
				assert_bool(_has_thai(answer)).override_failure_message(
					"scene %d variant %d has an English answer: %s" % [i, variant, answer]
				).is_true()
