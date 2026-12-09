# Sign-in astronaut — image prompt

The sign-in screen's astronaut (requirements tracker item 8) is generated art,
matched to the approved reference `planning/2. Sign-In screen.png`. One picture,
**transparent PNG**:

| File (in the gitignored `planning/characters/`) | Size to ask for | Becomes |
|---|---|---|
| `astronaut_2k.png` | ≥ 1400 px tall, portrait | `assets/ui/characters/astronaut.png` |

Then run `godot --headless --path . -s tools/prepare_astronaut.gd` (it trims the
empty canvas and caps the height at 1280), let Godot reimport (keep
`mipmaps/generate=true` in the `.import`), and run `tests/sign_in_keyboard_test.gd`.

**Where it goes:** the bottom-left corner of the screen, about 145 × 214 of the
1152 × 648 canvas. It stands in the left margin and over the corner of the
keyboard's frame. It faces right, toward the keys. A wide pose (an arm stretched
far out, a flag) gets shrunk to fit that box, so keep the silhouette compact and
upright: roughly 2 : 3, width to height.

## Prompt

> Full-body character illustration for a kids' sci-fi arcade game, transparent
> background, nothing else in the picture: a cute chibi astronaut kid, standing,
> turned three-quarters to the right, waving with the right hand raised beside the
> helmet. Big round glass helmet with the visor up, showing a happy, friendly face
> with big shiny brown eyes, rosy cheeks and short brown hair. Chunky white space
> suit with royal-blue trim at the collar, cuffs and boots, a blue chest panel with
> a gold star badge, a grey utility belt, and white gloves and boots. Polished
> mobile-game style matching a glossy cartoon logo: clean dark-navy outlines, soft
> cel shading, a light rim light in cyan on the left edge. Compact upright pose,
> about 2:3 tall, whole figure in frame with no cropping, no shadow on the ground,
> no text.

If the first attempt comes back with a background, ask again for a
"transparent background PNG, cut-out, no backdrop". The test fails an astronaut
with opaque corners, because it would draw as a rectangle of another sky.
