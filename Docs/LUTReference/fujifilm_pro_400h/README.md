# spektrafilm LUT bundle

This folder contains exported LUT files plus the machine-readable metadata and license for this bundle.

## What this is

A physically based simulation of fujifilm_pro_400h on kodak_portra_endura, calibrated against published spectral dye response and characteristic curves. The cube is the *neutral developed and printed* render — the technical transform a perfectly exposed negative would walk through to land on the print.

## What this is not

This is **not** a stylistic look-up grade. There is no creative color decision baked in beyond the film's own physics — no extra contrast, no shifted hue, no taste layer. Aesthetic grading happens *before* (input side) or *after* (output side) this LUT, not inside it.

## Quality

2 pass · 2 fail · 12 info — full report at `qa/<print-folder>/report.md`.

| Test | Status | Headline |
|------|--------|----------|
| `off_grid_identity` | ✓ PASS | trilinear_dE2000_max=0.8357  trilinear_dE2000_p99=0.2385  trilinear_dE2000_p50=0.02864  tetrahedral_dE2000_max=0.7196  tetrahedral_dE2000_p99=0.1985  tetrahedral_dE2000_p50=0.02838  trilinear_dITP_max=0.6205  trilinear_dITP_p99=0.2487 |
| `monotonicity` | ✗ FAIL | violations=11  worst_negative_diff=-0.0006782  centerline_pin_encoded=0.2773  centerline_violations=0 |
| `jacobian_condition` | · INFO | max_log10_cond=4.763  p99_log10_cond=2.713  p50_log10_cond=1.113 |
| `total_variation` | · INFO | tv=0.0278  tv_r=0.006592  tv_g=0.01125  tv_b=0.009962  axial_highband_ratio_r=0.05784  axial_highband_ratio_g=0.06166  axial_highband_ratio_b=0.04047  axial_highband_ratio_mean=0.05332 |
| `output_gamut_compression` | ✗ FAIL | fold_triangles=1260  fold_fraction=0.2051  input_hull_volume=0.06071  output_hull_volume=0.02499  compression_ratio=0.4115  compression_algorithm=cam16ucs  rim_oog_fraction=0.3831  rim_oog_samples=421  rim_max_displacement=0.2181  rim_mean_displacement=0.09775 |
| `characteristic_curve` | · INFO | system_gamma_at_mid=0.4581  max_channel_density_spread=0.1604 |
| `dynamic_range_usage` | · INFO | encoded_range_stops=10.46  active_range_stops=6.599  toe_collapsed_stops=2.014  shoulder_collapsed_stops=1.843  midgray_output_y=0.4883  midgray_offset_stops=1.44 |
| `planckian_sweep` | ✓ PASS | max_bend_angle_deg=14.3  cct_range_k=2700-10000 |
| `hue_twist_oklab` | · INFO | max_rotation_chroma_0.20_0.35=43.43  max_rotation_chroma_0.35_0.50=37.06  max_rotation_chroma_0.50_0.70=38.67  max_rotation_chroma_0.70_1.00=37.56  max_hue_rotation_deg=43.43  samples_in_locus=35937  samples_filtered_out_of_locus=0 |
| `spectral_locus_envelope` | · INFO | cube_resolution=33  cube_cells=35937  valid_cells=35937  inside_output_gamut_fraction=1  near_locus_fraction=0 |
| `input_gamut_compression_preview` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  oog_fraction=0  n_oog_samples=0  n_oog_bright=0  reference_illuminant=D55 |
| `input_gamut_compression_smoothness` | · INFO | active=1  algorithm=xy  knee_threshold=0  knee_limit=1  knee_power=6  probe_radius=0.3  probe_samples=720  worst_step=0.002614  median_step=0.002409  worst_over_median_step=1.085  reference_illuminant=D55 |
| `noise_sensitivity` | · INFO | L_slice=0.5646  sigma_in_encoded=0.005  n_input_samples=32  max_sigma1=1.545  p99_sigma1=1.535  p50_sigma1=1.271  max_anisotropy=59.47  p99_anisotropy=57.21  max_hue_rotation_deg=20.72  worst_hue_deg=112.5  ellipse_display_scale=1.5 |
| `noise_gradient` | · INFO | image_side=512  sigma_in_encoded=0.02  mid_L=0.5646  rim_scale=0.96  input_in_gamut_fraction=0.998  mean_abs_output_delta=0.0136  p99_abs_output_delta=0.07374 |
| `output_gamut_edge_stress` | · INFO | Rec.709_oog_fraction_saturated_row=0.4238  DCI-P3_oog_fraction_saturated_row=0.9956  Rec.2020_oog_fraction_saturated_row=1 |
| `rg_plane_slices` | · INFO | n_slices=9  cube_resolution=33 |

## Quick info
- Name: spektrafilm_v0_pro400h_portraendura_1lut_srgb_srgb
- Topology: 1lut
- Resolution: 33^3
- Delivery target: generic Adobe .cube
- Created: 2026-11-04T04:10:33Z
- spektrafilm version: 0+unknown
- Film stock: fujifilm_pro_400h
- Print stocks: kodak_portra_endura
- Input color space: sRGB (cctf on)
- Input exposure: source white at +4 stops above 0.18 (linear gain 2.88)
- Output color space: sRGB (cctf on)

## Files
- README.md: this summary
- bundle.json: full metadata payload
- SPEKTRAFILM_LICENSE.txt: LUT license text
- lut_v0_pro400h_portraendura.cube: full chain for kodak_portra_endura

## Input exposure

This bundle was baked with `stops_above_midgray = 4` — the source's encoded 1.0 is placed at +4 stops above 0.18 linear in the film's frame via a simple linear gain of 2.88. No log shaping: every input linear value gets the same multiplier, so middle gray drifts with the gain. For a source whose native mid-gray is 0.18 linear, the film sees mid-gray at 0.5184 linear — above the photographic 0.18 reference. This is the simple-multiplication trade-off (recovering both fixed mid-gray and configurable headroom would require log shaping, which this design deliberately avoids).

**Disclosure.** With `stops_above_midgray` set, the LUT is no longer a strict colorimetric `sRGB → sRGB` transform — it bakes in the exposure gain so the source walks more (or less) of the film's latitude. See spektrafilm-research n150 for the rationale.

## Notes
- Generated by the spektrafilm LUT bundle builder. Apply with trilinear or tetrahedral interpolation in your host (DaVinci Resolve, Nuke, OCIO-aware DCC). The input and output color spaces are declared in bundle.json; do NOT apply this LUT to a signal in a different color space.
- See bundle.json for the complete structured metadata.
