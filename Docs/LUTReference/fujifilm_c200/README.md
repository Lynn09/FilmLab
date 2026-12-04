# spektrafilm LUT bundle

This folder contains exported LUT files plus the machine-readable metadata and license for this bundle.

## What this is

A physically based simulation of fujifilm_c200 on fujifilm_crystal_archive_typeii, calibrated against published spectral dye response and characteristic curves. The cube is the *neutral developed and printed* render — the technical transform a perfectly exposed negative would walk through to land on the print.

## What this is not

This is **not** a stylistic look-up grade. There is no creative color decision baked in beyond the film's own physics — no extra contrast, no shifted hue, no taste layer. Aesthetic grading happens *before* (input side) or *after* (output side) this LUT, not inside it.

## Quality

2 pass · 2 fail · 12 info — full report at `qa/<print-folder>/report.md`.

| Test | Status | Headline |
|------|--------|----------|
| `off_grid_identity` | ✓ PASS | trilinear_dE2000_max=1.053  trilinear_dE2000_p99=0.3177  trilinear_dE2000_p50=0.03401  tetrahedral_dE2000_max=0.8566  tetrahedral_dE2000_p99=0.2643  tetrahedral_dE2000_p50=0.03389  trilinear_dITP_max=1.094  trilinear_dITP_p99=0.3448 |
| `monotonicity` | ✗ FAIL | violations=2035  worst_negative_diff=-0.005067  centerline_pin_encoded=0.2773  centerline_violations=2 |
| `jacobian_condition` | · INFO | max_log10_cond=5.894  p99_log10_cond=3.402  p50_log10_cond=1.513 |
| `total_variation` | · INFO | tv=0.0291  tv_r=0.006881  tv_g=0.01284  tv_b=0.00938  axial_highband_ratio_r=0.05374  axial_highband_ratio_g=0.06705  axial_highband_ratio_b=0.04038  axial_highband_ratio_mean=0.05372 |
| `output_gamut_compression` | ✗ FAIL | fold_triangles=1521  fold_fraction=0.2476  input_hull_volume=0.06071  output_hull_volume=0.02816  compression_ratio=0.4637  compression_algorithm=cam16ucs  rim_oog_fraction=0.5895  rim_oog_samples=642  rim_max_displacement=0.2394  rim_mean_displacement=0.101 |
| `characteristic_curve` | · INFO | system_gamma_at_mid=0.4134  max_channel_density_spread=0.4221 |
| `dynamic_range_usage` | · INFO | encoded_range_stops=10.46  active_range_stops=5.614  toe_collapsed_stops=2.871  shoulder_collapsed_stops=1.843  midgray_output_y=0.5369  midgray_offset_stops=1.577 |
| `planckian_sweep` | ✓ PASS | max_bend_angle_deg=19.61  cct_range_k=2700-10000 |
| `hue_twist_oklab` | · INFO | max_rotation_chroma_0.20_0.35=82.38  max_rotation_chroma_0.35_0.50=48.63  max_rotation_chroma_0.50_0.70=44.93  max_rotation_chroma_0.70_1.00=42.52  max_hue_rotation_deg=82.38  samples_in_locus=35937  samples_filtered_out_of_locus=0 |
| `spectral_locus_envelope` | · INFO | cube_resolution=33  cube_cells=35937  valid_cells=35937  inside_output_gamut_fraction=1  near_locus_fraction=0 |
| `input_gamut_compression_preview` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  oog_fraction=0  n_oog_samples=0  n_oog_bright=0  reference_illuminant=D55 |
| `input_gamut_compression_smoothness` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  probe_radius=0.3  probe_samples=720  worst_step=0.002614  median_step=0.002409  worst_over_median_step=1.085  reference_illuminant=D55 |
| `noise_sensitivity` | · INFO | L_slice=0.5646  sigma_in_encoded=0.005  n_input_samples=32  max_sigma1=2.292  p99_sigma1=2.208  p50_sigma1=1.635  max_anisotropy=155  p99_anisotropy=139.4  max_hue_rotation_deg=14.19  worst_hue_deg=-90  ellipse_display_scale=1.5 |
| `noise_gradient` | · INFO | image_side=512  sigma_in_encoded=0.02  mid_L=0.5646  rim_scale=0.96  input_in_gamut_fraction=0.998  mean_abs_output_delta=0.01418  p99_abs_output_delta=0.08727 |
| `output_gamut_edge_stress` | · INFO | Rec.709_oog_fraction_saturated_row=0.4238  DCI-P3_oog_fraction_saturated_row=0.9956  Rec.2020_oog_fraction_saturated_row=1 |
| `rg_plane_slices` | · INFO | n_slices=9  cube_resolution=33 |

## Quick info
- Name: spektrafilm_v0_c200_crystalarchive_1lut_srgb_srgb
- Topology: 1lut
- Resolution: 33^3
- Delivery target: generic Adobe .cube
- Created: 2026-11-04T05:53:41Z
- spektrafilm version: 0+unknown
- Film stock: fujifilm_c200
- Print stocks: fujifilm_crystal_archive_typeii
- Input color space: sRGB (cctf on)
- Input exposure: source white at +4 stops above 0.18 (linear gain 2.88)
- Output color space: sRGB (cctf on)

## Files
- README.md: this summary
- bundle.json: full metadata payload
- SPEKTRAFILM_LICENSE.txt: LUT license text
- lut_v0_c200_crystalarchive.cube: full chain for fujifilm_crystal_archive_typeii

## Input exposure

This bundle was baked with `stops_above_midgray = 4` — the source's encoded 1.0 is placed at +4 stops above 0.18 linear in the film's frame via a simple linear gain of 2.88. No log shaping: every input linear value gets the same multiplier, so middle gray drifts with the gain. For a source whose native mid-gray is 0.18 linear, the film sees mid-gray at 0.5184 linear — above the photographic 0.18 reference. This is the simple-multiplication trade-off (recovering both fixed mid-gray and configurable headroom would require log shaping, which this design deliberately avoids).

**Disclosure.** With `stops_above_midgray` set, the LUT is no longer a strict colorimetric `sRGB → sRGB` transform — it bakes in the exposure gain so the source walks more (or less) of the film's latitude. See spektrafilm-research n150 for the rationale.

## Notes
- Generated by the spektrafilm LUT bundle builder. Apply with trilinear or tetrahedral interpolation in your host (DaVinci Resolve, Nuke, OCIO-aware DCC). The input and output color spaces are declared in bundle.json; do NOT apply this LUT to a signal in a different color space.
- See bundle.json for the complete structured metadata.
