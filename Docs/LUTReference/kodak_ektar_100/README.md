# spektrafilm LUT bundle

This folder contains exported LUT files plus the machine-readable metadata and license for this bundle.

## What this is

A physically based simulation of kodak_ektar_100 on kodak_portra_endura, calibrated against published spectral dye response and characteristic curves. The cube is the *neutral developed and printed* render — the technical transform a perfectly exposed negative would walk through to land on the print.

## What this is not

This is **not** a stylistic look-up grade. There is no creative color decision baked in beyond the film's own physics — no extra contrast, no shifted hue, no taste layer. Aesthetic grading happens *before* (input side) or *after* (output side) this LUT, not inside it.

## Quality

2 pass · 2 fail · 12 info — full report at `qa/<print-folder>/report.md`.

| Test | Status | Headline |
|------|--------|----------|
| `off_grid_identity` | ✓ PASS | trilinear_dE2000_max=0.8026  trilinear_dE2000_p99=0.2617  trilinear_dE2000_p50=0.02966  tetrahedral_dE2000_max=0.8167  tetrahedral_dE2000_p99=0.2173  tetrahedral_dE2000_p50=0.02916  trilinear_dITP_max=1.114  trilinear_dITP_p99=0.2871 |
| `monotonicity` | ✗ FAIL | violations=14  worst_negative_diff=-0.0002064  centerline_pin_encoded=0.2773  centerline_violations=0 |
| `jacobian_condition` | · INFO | max_log10_cond=5.05  p99_log10_cond=3.039  p50_log10_cond=1.164 |
| `total_variation` | · INFO | tv=0.0282  tv_r=0.007077  tv_g=0.01011  tv_b=0.01101  axial_highband_ratio_r=0.06212  axial_highband_ratio_g=0.05552  axial_highband_ratio_b=0.04086  axial_highband_ratio_mean=0.05284 |
| `output_gamut_compression` | ✗ FAIL | fold_triangles=1006  fold_fraction=0.1637  input_hull_volume=0.06071  output_hull_volume=0.0252  compression_ratio=0.415  compression_algorithm=cam16ucs  rim_oog_fraction=0.4126  rim_oog_samples=453  rim_max_displacement=0.2445  rim_mean_displacement=0.1101 |
| `characteristic_curve` | · INFO | system_gamma_at_mid=0.4394  max_channel_density_spread=0.05903 |
| `dynamic_range_usage` | · INFO | encoded_range_stops=10.46  active_range_stops=5.699  toe_collapsed_stops=2.871  shoulder_collapsed_stops=1.843  midgray_output_y=0.4969  midgray_offset_stops=1.465 |
| `planckian_sweep` | ✓ PASS | max_bend_angle_deg=19.8  cct_range_k=2700-10000 |
| `hue_twist_oklab` | · INFO | max_rotation_chroma_0.20_0.35=48.89  max_rotation_chroma_0.35_0.50=50.94  max_rotation_chroma_0.50_0.70=53.76  max_rotation_chroma_0.70_1.00=53.89  max_hue_rotation_deg=53.89  samples_in_locus=35937  samples_filtered_out_of_locus=0 |
| `spectral_locus_envelope` | · INFO | cube_resolution=33  cube_cells=35937  valid_cells=35937  inside_output_gamut_fraction=1  near_locus_fraction=0 |
| `input_gamut_compression_preview` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  oog_fraction=0  n_oog_samples=0  n_oog_bright=0  reference_illuminant=D55 |
| `input_gamut_compression_smoothness` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  probe_radius=0.3  probe_samples=720  worst_step=0.002614  median_step=0.002409  worst_over_median_step=1.085  reference_illuminant=D55 |
| `noise_sensitivity` | · INFO | L_slice=0.5646  sigma_in_encoded=0.005  n_input_samples=32  max_sigma1=1.558  p99_sigma1=1.538  p50_sigma1=1.152  max_anisotropy=82.13  p99_anisotropy=78.67  max_hue_rotation_deg=32.12  worst_hue_deg=-90  ellipse_display_scale=1.5 |
| `noise_gradient` | · INFO | image_side=512  sigma_in_encoded=0.02  mid_L=0.5646  rim_scale=0.96  input_in_gamut_fraction=0.998  mean_abs_output_delta=0.01343  p99_abs_output_delta=0.07827 |
| `output_gamut_edge_stress` | · INFO | Rec.709_oog_fraction_saturated_row=0.4238  DCI-P3_oog_fraction_saturated_row=0.9956  Rec.2020_oog_fraction_saturated_row=1 |
| `rg_plane_slices` | · INFO | n_slices=9  cube_resolution=33 |

## Quick info
- Name: spektrafilm_v0_ektar100_portraendura_1lut_srgb_srgb
- Topology: 1lut
- Resolution: 33^3
- Delivery target: generic Adobe .cube
- Created: 2026-11-04T05:53:34Z
- spektrafilm version: 0+unknown
- Film stock: kodak_ektar_100
- Print stocks: kodak_portra_endura
- Input color space: sRGB (cctf on)
- Input exposure: source white at +4 stops above 0.18 (linear gain 2.88)
- Output color space: sRGB (cctf on)

## Files
- README.md: this summary
- bundle.json: full metadata payload
- SPEKTRAFILM_LICENSE.txt: LUT license text
- lut_v0_ektar100_portraendura.cube: full chain for kodak_portra_endura

## Input exposure

This bundle was baked with `stops_above_midgray = 4` — the source's encoded 1.0 is placed at +4 stops above 0.18 linear in the film's frame via a simple linear gain of 2.88. No log shaping: every input linear value gets the same multiplier, so middle gray drifts with the gain. For a source whose native mid-gray is 0.18 linear, the film sees mid-gray at 0.5184 linear — above the photographic 0.18 reference. This is the simple-multiplication trade-off (recovering both fixed mid-gray and configurable headroom would require log shaping, which this design deliberately avoids).

**Disclosure.** With `stops_above_midgray` set, the LUT is no longer a strict colorimetric `sRGB → sRGB` transform — it bakes in the exposure gain so the source walks more (or less) of the film's latitude. See spektrafilm-research n150 for the rationale.

## Notes
- Generated by the spektrafilm LUT bundle builder. Apply with trilinear or tetrahedral interpolation in your host (DaVinci Resolve, Nuke, OCIO-aware DCC). The input and output color spaces are declared in bundle.json; do NOT apply this LUT to a signal in a different color space.
- See bundle.json for the complete structured metadata.
