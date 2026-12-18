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
starting on the start line, so every `startOffset` is 0. The old start and
sector positions came from the coggs telemetry, so they match the real
timing lines. Fits agreed to 1.5–5 m on average, except where the circuit
has since changed (Singapore, Barcelona, Madrid) or the old outline was
stylised (Baku).

Stretches closer than 44 game units to another part of the lap are pushed
apart so the road does not draw on top of itself: Baku's old town against
the main straight (up to 19 m), Jeddah (16 m), Canada (8 m), Monaco and
Miami (4 m). Suzuka's crossover is left alone.

Istanbul and Madrid had no earlier sector data, so their sectors are still
equal thirds by distance.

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
