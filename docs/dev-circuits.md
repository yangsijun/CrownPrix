# Development circuits

Sepang (`sepang`), Imola (`imola`), and Portimão (`portimao`) ship in
3.0.0 as regular circuits with generation-3 Game Center boards and sets.
Sepang and Imola are Pro circuits, like Catalunya and Zandvoort: anyone
can see their boards, only Pro players can race them, and they do not
score championship points (`TrackRegistry.championshipTracks`). Portimão
is free and counts for the championship.

Only the Bahrain-based Dev Circuit (`dev`) remains Debug-only. It uses the
offline Game Center mocks and is excluded from score uploads, Supabase sync
and the championship, including messages from a Debug watch to a Release
phone.

## Geometry sources

| Circuit | Source | Preparation |
| --- | --- | --- |
| Sepang | `RaceCircuitSepang.svg` from CrownPrix commit `0ab90d8` | Restore the historical SVG, sample its curve using SVGPath 1.3.0 at detail 20, reverse its point order, and write a closed polyline SVG. This bakes racing direction into the source. |
| Imola | [coggs/f1_svg/Imola.svg](https://github.com/coggs/f1_svg/blob/main/Imola.svg) | Keep the first, complete circuit path; remove the three colored sector overlays. |
| Portimão | [coggs/f1_svg/Portimao.svg](https://github.com/coggs/f1_svg/blob/main/Portimao.svg) | Keep the first, complete circuit path; remove the three colored sector overlays. |
| Istanbul | [bacinger/f1-circuits/tr-2005.geojson](https://github.com/bacinger/f1-circuits/blob/master/circuits/tr-2005.geojson) (MIT) | Project to metres (equirectangular at the first point) with y pointing north, as the game reads SVG y. The source order is already the anti-clockwise racing direction and starts on the main straight. |

The exact upstream URL of the historical Sepang SVG is not recorded in the
repository. The coggs SVGs are based on F1 game telemetry.

The existing `TrackPreprocessor` generates each bundled JSON: sample 800
equidistant points, apply three circular moving-average passes, and scale
the longest bounding-box dimension to 2,000 game units. Only these three
JSON files were generated; existing circuit JSON and authored inner barriers
were preserved. No new packages or alternate runtime pipeline are needed.

Istanbul (`istanbul`, free) was added the same way for 3.0.0. Its source has
no sector data, so its sectors are equal thirds by distance (`0.333 / 0.667`).

All four registry entries use `racingDirectionReversed: false`. Sepang keeps
the historical start offset of `0.70` and sector boundaries `0.352 / 0.689`.
Imola and Portimão start at the telemetry path origin; their sector fractions
come from locating the starts of source sector overlays 2 and 3 on the
800-point path (`0.3675 / 0.69125` and `0.31125 / 0.67125`, respectively).

## Verification and regeneration

`TrackPipelineTests` checks registry visibility, Pro and championship
membership, the Dev Circuit's offline mocks, and exact agreement between
each of these bundled JSON files and the current SVG preprocessing output.
Existing geometry and runtime-loading tests also cover the three circuits.

Use the existing `testGeneratePreprocessedJSON` test with `GENERATE_TRACKS=1`
to regenerate data after changing an SVG. That test rewrites **all** tracks:
preserve or regenerate authored `innerBarriers` in Monaco and Canada as its
source comment describes. Run `scripts/find_shortcuts.py` after geometry
changes; the three new circuits require no inner barriers at the current
road width and collision settings.
