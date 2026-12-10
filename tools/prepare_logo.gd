extends SceneTree
## Turns the title-logo art into the two files the title screen ships with.
##
##   godot --headless --path . -s tools/prepare_logo.gd [-- <lockup.png> <ribbon.png>]
##
## The art is generated outside the project (the prompts are in tools/logo_prompts.md)
## and kept, like every other design source, under the gitignored
## `planning/logo/`. This trims each picture to its own silhouette, so the
## TextureRect's box is the logo and not a margin of empty canvas, and caps its
## size. Replacing the logo is: drop new PNGs over the sources, run this, let
## Godot reimport. Neither output needs a code or scene change.
##
## Not part of the game; it lives in tools/ with the other dev rigs.

const ArtPrep := preload("res://tools/art_prep.gd")

const LOCKUP_SRC := "res://planning/logo/logo_lockup_2k.png"
const RIBBON_SRC := "res://planning/logo/logo_ribbon_2k.png"
const LOCKUP_OUT := "res://assets/ui/logo/dark_sector_logo.png"
const RIBBON_OUT := "res://assets/ui/logo/logo_ribbon.png"

## The logo is drawn ~440 of the 1152 canvas pixels wide (290 tall): ~730 real
## pixels on a 1080p panel and ~1470 on 4K. 2560 covers 4K with room to spare; past that is
## only download size, since the import's mipmaps do the shrinking either way.
const LOCKUP_MAX_WIDTH := 2560
## The ribbon is ~58 canvas pixels tall — ~190 on 4K.
const RIBBON_MAX_HEIGHT := 240


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lockup_src := args[0] if args.size() > 0 else LOCKUP_SRC
	var ribbon_src := args[1] if args.size() > 1 else RIBBON_SRC
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOCKUP_OUT.get_base_dir()))

	var ok := ArtPrep.prepare(lockup_src, LOCKUP_OUT, Vector2i(LOCKUP_MAX_WIDTH, 0))
	ok = ArtPrep.prepare(ribbon_src, RIBBON_OUT, Vector2i(0, RIBBON_MAX_HEIGHT)) and ok
	quit(0 if ok else 1)
