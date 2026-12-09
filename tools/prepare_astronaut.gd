extends SceneTree
## Turns the generated astronaut into the picture the sign-in screen shows.
##
##   godot --headless --path . -s tools/prepare_astronaut.gd [-- <astronaut.png>]
##
## The art is generated outside the project from the prompt in
## tools/character_prompts.md and kept under the gitignored `planning/characters/`.
## This trims it to its silhouette and caps its size (tools/art_prep.gd).
## Replacing the astronaut is: drop a new PNG over the source, run this, let Godot
## reimport. Neither needs a code or scene change.
##
## Not part of the game; it lives in tools/ with the other dev rigs.

const ArtPrep := preload("res://tools/art_prep.gd")

const SRC := "res://planning/characters/astronaut_2k.png"
const OUT := "res://assets/ui/characters/astronaut.png"

## The astronaut is drawn ~214 of the 648 canvas pixels tall: ~360 real pixels on
## a 1080p panel and ~720 on 4K. 1280 covers 4K with room to spare, and stays
## above the 1024 the test asks for; the import's mipmaps do the shrinking.
const MAX_HEIGHT := 1280


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := args[0] if args.size() > 0 else SRC
	quit(0 if ArtPrep.prepare(src, OUT, Vector2i(0, MAX_HEIGHT)) else 1)
