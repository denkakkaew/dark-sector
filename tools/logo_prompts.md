# Title logo — image prompts

The title-screen logo (requirements tracker item 1) is generated art, matched to
the approved splash reference `planning/1. Title Splash screen.png`. Two pictures,
both **transparent PNG**:

| File (in the gitignored `planning/logo/`) | Size to ask for | Becomes |
|---|---|---|
| `logo_lockup_2k.png` | ≥ 2400 px wide | `assets/ui/logo/dark_sector_logo.png` |
| `logo_ribbon_2k.png` | ~2000 × 260 px or larger | `assets/ui/logo/logo_ribbon.png` |

The `_2k` files are the upscaled versions the shipped art is made from. The
plain-named first generations beside them came out 1344 px wide — sharp on 1080p
but soft on 4K, which is why the test asks for 2048.

Then run `tools/prepare_logo.gd` (see its header), let Godot reimport, and run
`tests/title_logo_test.gd`.

## A. Lockup

> Game title logo for a kids' sci-fi arcade game, transparent background, no other
> scenery. Two stacked lines of chunky, rounded, heavily bevelled cartoon letters:
> top line "DARK" in glossy yellow-to-orange gradient, bottom line "SECTOR" in
> glossy white-to-ice-cyan gradient, both with a thick dark-navy outline and a blue
> outer rim so it reads on any background. Behind the letters, a dark-navy
> shield-shaped badge with angular blue metallic wings sticking out left and right.
> On top of the badge, a cute purple alien head with two antennae and big glossy
> cyan eyes, peeking over the word DARK. Polished mobile-game style, crisp clean
> edges, no tagline, no ribbon, no extra text, spelled exactly D-A-R-K S-E-C-T-O-R.

## B. Ribbon

> A blank horizontal banner ribbon for a game title screen, transparent background:
> dark navy fill with a bright blue bevelled border, slightly angled folded ends,
> one small gold star at each end. The middle is plain and empty — absolutely no
> text. Same glossy cartoon mobile-game style as a yellow/cyan arcade logo.

## What to check before it ships

- Spelled right, nothing cropped at the edges.
- Really transparent: the corners must be alpha 0 (the test checks), and no white
  fringe/halo around the outline — look at it over all four attract stills with
  `tools/ShootScreen.tscn`.
- The ribbon's middle is empty. The tagline is a Thai `Label` drawn on top of it
  (`Title.tscn` → `Ribbon/Tagline`), never baked into the art: this is the Thai
  build and only the wordmark stays Latin.
- If the ribbon's ends come out wider than ~15 % of its width each, re-measure and
  update `RIBBON_END_FRACTION` in `tests/title_logo_test.gd`.
