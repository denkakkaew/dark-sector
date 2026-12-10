# Astronaut — image prompt

The astronaut who waves on the title and the sign-in screen (requirements tracker
item 8) started as generated art, matched to the approved reference
`planning/2. Sign-In screen.png`. That picture is now only the first step: it was
turned into a 3D model, which is what both screens show.

| Step | File | Made by |
|---|---|---|
| Picture, transparent PNG, ≥ 1400 px tall | `planning/characters/astronaut_2k.png` (gitignored) | the prompt below |
| 3D model | `planning/characters/astronaut_2k.glb` (gitignored) | an image-to-3D generator, from that picture |
| Rigged, waving model | `assets/object/astronaut/astronaut.glb` | `blender/export_astronaut.py` |

Replacing the astronaut means redoing all three steps. Re-measure the arm joints in
`export_astronaut.py` (its docstring says how) whenever the model changes.

**How it is used:** standing, compact and upright, roughly 2 : 3 width to height,
facing right with one hand raised. On the sign-in screen he floats in a narrow box in
the bottom-left corner (about 145 × 214 of the 1152 × 648 canvas), so a wide pose
(an arm stretched far out, a flag) would make him tiny there.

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
"transparent background PNG, cut-out, no backdrop": a backdrop gets modelled into
the 3D model as a slab behind him.
