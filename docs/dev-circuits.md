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

Every circuit, Dev Circuit aside, comes from
[bacinger/f1-circuits](https://github.com/bacinger/f1-circuits) (MIT),
credited in the iPhone app's About screen. Before 3.0.0 most layouts came
from coggs/f1_svg, which has no licence, Baku and Monaco from
julesr0y/f1-circuits-svg (CC BY 4.0), and Sepang and Madrid from unrecorded
sources; all of them were replaced.

`scripts/import_bacinger_tracks.py` built the SVGs. For each circuit it
projects the GeoJSON to metres, north up (SVG y points south; the pipeline
flips it so the game shows north up), fits the previous game track onto it
and carries the start line and both sector boundaries across, takes the
racing direction from the previous lap order, and writes the outline
starting on the start line, so `startOffset` is 0 except for Istanbul and
Madrid (below). Fits agreed to 1.5–5 m on average, except where the circuit
has since changed (Singapore, Barcelona, Madrid) or the old outline was
stylised (Baku).

Stretches closer than 44 game units to another part of the lap are pushed
apart so the road does not draw on top of itself: Baku's old town against
the main straight (up to 19 m), Jeddah (16 m), Canada (8 m), Monaco and
Miami (4 m). Suzuka's crossover is left alone.

The carried-over start lines match real timing data to within about 35 m
(checked against 2021 qualifying for Monza, Silverstone, Austria and
Hungary). The carried-over sector lines came from F1 2022 game telemetry and
do not always match the real FIA sector lines: Hungary's are about 290 and
320 m off, Austria's first about 240 m, Monza's 150 and 210 m.

Istanbul and Madrid had no earlier sector data. Their timing line and both
sector lines come from real qualifying position data: Istanbul 2021 via
FastF1, Madrid 2026 via the OpenF1 API (2026 timing in FastF1 needs an F1
account). For each lap, the car's position at the lap start and at each
sector time marks the line; the median over 123 and 28 laps lies within
5 m of every lap. Fitting the lap traces onto the track (2.5–3 m mean)
places the timing line 183 m (Istanbul) and 212 m (Madrid) before the SVG's
first point, hence `startOffset` 0.965 and 0.96.

## Verification and regeneration

`TrackPipelineTests` checks registry visibility, Pro and championship
membership, the Dev Circuit's offline mocks, and exact agreement between
each of these bundled JSON files and the current SVG preprocessing output.
Existing geometry and runtime-loading tests also cover the three circuits.

Use the existing `testGeneratePreprocessedJSON` test with `GENERATE_TRACKS=1`
to regenerate data after changing an SVG. That test rewrites **all** tracks:
regenerate the authored `innerBarriers` in Monaco and Canada with
`scripts/validate_barrier.py <track.json> --regen` and add them back to the
JSON. Run `scripts/find_shortcuts.py` after geometry changes; with the
bacinger geometry no other circuit needs inner barriers at the current road
width and collision settings.
