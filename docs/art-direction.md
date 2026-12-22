# Art direction

An elevated end-court camera frames [Court 01](arena.md), mint and gold [rigged athletes](athletes.md) and a bright shuttle. The editable sources are in Blender. Godot draws the playing surface, net and lines from the same dimensions used for officiating. A light wash shows the diagonal receiving court. The optional [return guide](game-design.md#learning-the-timing) draws an outlined patch where the receiver can stand. White arcs fill toward contact. The solid ring and key label show the predicted shot in green for attack, yellow for a soft net reply and orange for defense. Practice uses the drill timing bar and team colour.

The procedural shuttle has a rounded cork and 16 vanes. The cork follows the simulated point and turns toward flight after impact. Its size is exaggerated and the material draws through the player silhouette so the shuttle remains trackable. The camera reserves headroom for a clear above six metres.

## Blender pipeline

- Keep editable sources under `art/blender/`. Keep `art/.gdignore` in place. Export GLB files into `assets/models/` and assemble reusable Godot scenes around the imported assets.
- Use metres. Check a known dimension, ground alignment and facing direction after import. Court markings must agree with simulation geometry.
- Share a humanoid skeleton and racket attachment across athletes. Test a ready stance, lunge and overhead swing before expanding the animation library.
- Align poses to simulation contact time. Use foot placement and hand adjustments within plausible reach. A visual correction must never extend gameplay reach.
- Record creator, source, license and attribution requirements alongside third-party assets.

Review both near and far players at gameplay scale. The shuttle should remain visible against the floor, net and crowd throughout a high clear. Keep lighting, spectator motion and effects subordinate to that test.


The [keyboard regression](../tests/scene.gd) samples the seven-stroke rally on the real skeleton. The racket centre must come within 5 cm of the authoritative point on each hit. At the Phase 7 handoff the maximum error was 3.6 cm. The physical contact window remains independent of mesh detail.

The [model loader](../src/presentation/models.gd) uses the engine's imported PackedScene when present. Godot can read the raw GLB directly before the first editor scan. Exported games use the packed imports.
