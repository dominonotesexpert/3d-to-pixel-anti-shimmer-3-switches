# Razor-Sharp 3D-to-Pixel Rendering at Full 60 FPS (3 Switches, Zero Blur)

![Preview](preview.jpg)

**Live Interactive WebGL2 3D Demo:** https://dominonotesexpert.github.io/3d-to-pixel-anti-shimmer-3-switches/

Trying to hide 3D-to-pixel shimmer with MSAA, linear mipmaps, or multisampling blurs cockpit highlights, hazard stripes, and rivets into muddy patches — while quantizing rotation to ~8 FPS angle steps ruins the arcade feel. This project keeps **full 60 FPS continuous 360-degree barrel rolls** with **100% razor-sharp pixel art** using three hard pipeline switches:

1. **Switch 1 · 1:1 Texel-Matched Integer Grid (`640x360 -> 3x 1080p`) + Sub-Pixel Camera Snap**: Renders at exact `640x360` so every pixel maps to a crisp `3x3` square at 1080p, snaps the orthographic camera to world texel steps (`ortho_size / 360.0`), and shifts the discarded fractional remainder (`subpixel_shift_uv`) at 1080p for zero-crawl 60 FPS panning.
2. **Switch 2 · Pure `NEAREST` (Zero MSAA / Zero Mipmap Blur) + Crisp 3-Band Arcade Light**: Disables MSAA and mipmaps completely so pixel textures never smear, preserving every rivet, cyan glass reflection, and crimson wing stripe.
3. **Switch 3 · Binary 1px Hull-Only Contour + Supersonic Blue Afterburner & Surrounding Plasma Particles**: Draws a solid binary 1px dark-indigo outline strictly around the metal hull mask (zero fuzzy gray halo), and projects the 3D engine nozzles into `640x360` pixel space to render a dual-buffer (`color + light`) fighter-jet afterburner — cobalt-rimmed de Laval electric-blue plasma sheath, 4 breathing cyan-white Mach shock diamonds, 16 surrounding 2-tone cyan/azure plasma droplets with individual micro-glows, 18 razor-thin 1px velocity-streaking ion sparks, 12 outer cobalt plasma embers (zero dirty smoke), and a soft electric-blue additive light halo illuminating the titanium engine bells (adapted from `patch-gg/pixelfx` `PAL.electric` + `jetpack` / `plasma-shot` recipes).

## Quick Start

### Browser (Zero Setup)
Open the [Live 3D Demo](https://dominonotesexpert.github.io/3d-to-pixel-anti-shimmer-3-switches/) or double-click `demo/pixel3d_3switches_lab.html` locally.
- Toggle **Switch 2 OFF** to see how mipmap blur smears pixel art into mush, or click **Compare Bad 8FPS Angle-Snap** to feel why angle-stepping tutorials stutter.

### Godot 4.x
1. Open `godot_project/project.godot` in Godot 4.
2. Run `main.tscn` (`F5`).
3. Controls: `1` / `2` / `3` toggle each switch, `4` compares choppy 8 FPS angle stepping, `Space` triggers a 360° barrel roll.

## Key Files
- `godot_project/shaders/starfighter_triplanar.gdshader` — pure `filter_nearest` triplanar shader + 3-band arcade light
- `godot_project/shaders/normal_depth_encode.gdshader` — hull-only opaque mask (excludes flames)
- `godot_project/shaders/pixel_post_composite.gdshader` — exact `640x360` integer grid + binary 1px hull contour + supersonic blue afterburner & surrounding plasma particle system
- `godot_project/assets/starfighter_sculpted.glb` — sculpted 3D starfighter model
- `demo/pixel3d_3switches_lab.html` — self-contained WebGL2 3D lab with identical blue fighter-jet afterburner & plasma particles (also served at `index.html`)

## License
MIT License
