# 3D-to-Pixel Anti-Shimmer: 3 Pipeline Switches at Full 60 FPS

![Preview](preview.jpg)

**Live Interactive WebGL2 3D Demo:** https://dominonotesexpert.github.io/3d-to-pixel-anti-shimmer-3-switches/

Downscaling 3D models directly into a low-res pixel viewport (`384x216`) causes severe texture boiling and flickering outlines. Naive tutorials hide the noise by quantizing rotation into choppy ~8 FPS angle steps. This project keeps **full 60 FPS continuous 360-degree barrel rolls** with zero shimmer using three pipeline switches:

1. **Switch 1 · Sub-Pixel Compensated Texel-Snap Camera**: Snaps the orthographic 3D camera onto world texel increments (`ortho_size / 216.0`) and passes the discarded fractional remainder (`subpixel_shift_uv`) to the high-res composite pass for smooth 60 FPS panning.
2. **Switch 2 · 4-Tap RGSS + 4x MSAA + Soft-Stepped Cel Ramp**: Uses mipmapped textures with `dFdx/dFdy` 4-tap Rotated Grid Supersampling, 4x MSAA on the low-res SubViewport, 24-level arcade color quantization, and a 4-band cel ramp with `0.06` soft transitions.
3. **Switch 3 · Temporally Stable 1px Depth/Normal Outlines**: Encodes view-space normal XY + linear depth in an opaque pass (`ALPHA = 1.0`) and uses narrow `smoothstep` windows to prevent 1px contour popping during continuous roll.

## Quick Start

### Browser (Zero Setup)
Open the [Live 3D Demo](https://dominonotesexpert.github.io/3d-to-pixel-anti-shimmer-3-switches/) or double-click `demo/pixel3d_3switches_lab.html` locally.
- Toggle **Switches 1-3** independently, press **Space** for a 360° barrel roll, and click **Compare Bad 8FPS Angle-Snap** to feel why angle-stepping tutorials look choppy.

### Godot 4.x
1. Open `godot_project/project.godot` in Godot 4.
2. Run `main.tscn` (`F5`).
3. Controls: `1` / `2` / `3` toggle each switch, `Space` triggers a 360° barrel roll.

## Key Files
- `godot_project/shaders/starfighter_triplanar.gdshader` — 4-tap RGSS + cel ramp surface shader
- `godot_project/shaders/normal_depth_encode.gdshader` — opaque normal/depth buffer encoder
- `godot_project/shaders/pixel_post_composite.gdshader` — subpixel remainder shift + stable 1px outlines
- `godot_project/assets/starfighter_sculpted.glb` — 3D starfighter model
- `demo/pixel3d_3switches_lab.html` — self-contained WebGL2 dual-FBO 3D lab (also served at `index.html`)

## License
MIT License
