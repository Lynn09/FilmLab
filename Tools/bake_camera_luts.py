#!/usr/bin/env python3
"""Bake sRGB camera LUTs using an independently installed spektrafilm source tree.
Run with the Python 3.13 reference environment; pass --source /path/to/spektrafilm.
"""
import argparse
from pathlib import Path
import shutil
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--source', required=True, type=Path)
parser.add_argument('--film', action='append', choices=['kodak_portra_400', 'fujifilm_pro_400h', 'kodak_gold_200', 'kodak_ektar_100', 'fujifilm_c200', 'kodak_vision3_500t'], help='Bake only the selected profile; repeat for multiple profiles.')
parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parents[1] / 'iOS/FilmLabCamera/Resources')
args = parser.parse_args()
sys.path.insert(0, str(args.source.resolve() / 'src'))
from spektrafilm_lut_creator.builders import BundleBuilder
from spektrafilm_lut_creator.bundles import BundleSpec

args.output.mkdir(parents=True, exist_ok=True)
reference = Path(__file__).resolve().parents[1] / 'Docs/LUTReference'
for profile, name, paper in [
    ('kodak_portra_400', 'Portra 400', 'kodak_portra_endura'),
    ('fujifilm_pro_400h', 'Pro 400H', 'kodak_portra_endura'),
    ('kodak_gold_200', 'Gold 200', 'kodak_portra_endura'),
    ('kodak_ektar_100', 'Ektar 100', 'kodak_portra_endura'),
    ('fujifilm_c200', 'C200', 'fujifilm_crystal_archive_typeii'),
    ('kodak_vision3_500t', 'Vision3 500T', 'kodak_2383'),
]:
    if args.film and profile not in args.film:
        continue
    for print_ev in [-1.0, -0.5, 0.0, 0.5, 1.0]:
        class PrintBuilder(BundleBuilder):
            def _make_pipeline(self, spec, in_entry, out_entry, print_stock):
                from spektrafilm.runtime.params_builder import digest_params, init_params
                from spektrafilm.runtime.pipeline import SimulationPipeline
                params = init_params(film_profile=spec.film_profile, print_profile=print_stock)
                params.debug.lut_mode = True
                params.io.input_color_space = in_entry.primaries
                params.io.output_color_space = out_entry.primaries
                params.io.input_cctf_decoding = False
                params.io.output_cctf_encoding = False
                params.io.input_gamut_compress = spec.input_gamut_compress
                params.io.output_gamut_compress = spec.output_gamut_compress
                params = digest_params(params)
                # Set after digestion: upstream LUT mode resets this to 1.
                params.enlarger.print_exposure = 2.0 ** print_ev
                return SimulationPipeline(params)
        spec = BundleSpec(film_profile=profile, print_profiles=(paper,),
                          input_color_space='sRGB', output_color_space='sRGB',
                          stops_above_midgray=None,
                          topology='1lut', resolution=33, qa=False)
        builder = PrintBuilder(spec)
        bundle = builder.build()
        suffix = f'__print_{print_ev:+.1f}' if print_ev else ''
        destination = reference / profile / ('native_print_' + str(print_ev))
        builder.write(bundle, destination)
        cubes = list(destination.rglob('*.cube'))
        if len(cubes) != 1:
            raise RuntimeError(f'Expected one standalone LUT, found {cubes}')
        shutil.copyfile(cubes[0], args.output / f'{name}{suffix}.cube')
        import json
        (destination / 'camera_recipe.json').write_text(json.dumps({
            'input_exposure_gain': 1.0, 'print_exposure_ev': print_ev,
            'print_exposure_multiplier': 2.0 ** print_ev,
            'set_after_digest': True, 'film': profile, 'paper': paper,
            'qa': 'Not run for custom print exposure pipeline; prior reports describe old bakes.'
        }, indent=2))
        print(f'Baked {name} / print {print_ev:+.1f} EV / input gain 1', flush=True)
shutil.copyfile(args.source / 'SPEKTRAFILM_LICENSE.txt', args.output / 'SPEKTRAFILM_LICENSE.txt')
