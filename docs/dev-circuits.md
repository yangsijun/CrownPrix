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
starting on the start line, so `startOffset` is mostly 0 (see
Timing and sector lines). Fits agreed to 1.5–5 m on average, except where the circuit
has since changed (Singapore, Barcelona, Madrid) or the old outline was
stylised (Baku).

Each outline is then turned to the orientation of the official circuit map,
which the previous layouts followed: `ROTATION` in the script holds the angle
(degrees anticlockwise from north up) measured against the previous game
track. Monaco, Miami, Imola and Sepang were already north up. Istanbul stays
north up: the previous Istanbul was a mirror image, so its angle says
nothing.

## Scale

The SVGs are in metres and every circuit is scaled by the same
`GameConfig.unitsPerMetre` (1.65), so a lap is as long in the game as its
real lap relative to the others: Spa is about twice Monaco. Before 3.0.0
each circuit was stretched until its longest side was 2000 units, which
made Monaco as long as Spa. The car speeds were raised 1.27 times with the
scale, so the average lap takes about as long as it did then; short
circuits now take less time and long ones more.

Stretches closer than 44 game units to another part of the lap are pushed
apart so the road does not draw on top of itself: Baku's old town against
the main straight (up to 19 m), Jeddah (16 m), Canada (8 m), Monaco and
Miami (4 m). Suzuka's crossover is left alone. At the real-length scale
Monaco was pushed apart another 2.7 m, and its Loews hairpin arms 3.8 m, so
its inner barriers stay off the road.

## Timing and sector lines

Every circuit but Sepang takes its timing line and both sector lines from
real qualifying data: OpenF1 location and lap data for the latest
qualifying held (2026 for most, 2025 for Bahrain, Jeddah and Imola) and
FastF1 for Istanbul and Portimão (2021); 2026 timing in FastF1 needs an F1
account. For each lap, the car's position at the lap start and at each
sector time marks the line, and the median over 24–123 laps is taken (lap
to lap within about 5 m; Austria's 2026 laps scatter about 35 m). The lap
traces are fitted onto the game track at a scale fixed by lap length
(4–9 m mean distance, the racing line included) to place the lines.

Where the SVG's first point lies within about 50 m of the timing line,
`startOffset` stays 0 and the sector fractions are measured from the timing
line. Miami, Monaco, Losail, Istanbul and Madrid start 140–240 m away, so
they take the measured `startOffset`.

The previous sector lines came from F1 2022 game telemetry and were up to
300 m off. Values from 2021 and 2026 agree to within about 25 m where both
were checked (Monza, Silverstone, Austria, Hungary). Sepang has had no race
since 2017 and keeps the game's lines.

## Verification and regeneration

`TrackPipelineTests` checks registry visibility, Pro and championship
membership, the Dev Circuit's offline mocks, and exact agreement between
each of these bundled JSON files and the current SVG preprocessing output.
Existing geometry and runtime-loading tests also cover the three circuits.

Use the existing `testGeneratePreprocessedJSON` test with `GENERATE_TRACKS=1`
to regenerate data after changing an SVG. That test rewrites **all** tracks:
put Monaco's authored `innerBarriers` back (carry the previous ones across
with the outline, or compute new ones with
`scripts/validate_barrier.py <track.json> --regen`) and check them with
`scripts/validate_barrier.py` and `scripts/find_shortcuts.py`, which is the
authoritative check. At the current scale no other circuit needs inner
barriers.
