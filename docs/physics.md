# Shuttle flight

A hard smash loses most of its speed before it lands. A high clear climbs quickly and then falls almost vertically. Both trajectories come from the same free-flight model.

## Coordinates and calibration

The origin is on the floor below the centre of the net. Positive Y is up, positive X is screen right and positive Z points toward the human. Distances use metres and time uses seconds. The simulated point tracks the cork. The visible shuttle is enlarged for readability.

[The physics of badminton, Cohen et al. (2015), §2.1](https://doi.org/10.1088/1367-2630/17/6/063001) gives a useful still-air model with an aerodynamic length L of 4.6 m. With gravity g of 9.81 m/s² the acceleration is

```text
a(v) = (0, -g, 0) - |v| v / L
```

All three components share the same speed factor. The terminal fall speed √(g L) is about 6.72 m/s, inside the 6.51–6.87 m/s range reported by [Chen, Pan and Chen (2009)](https://pmc.ncbi.nlm.nih.gov/articles/PMC3761540/). A smaller L produces more drag. The model omits wind, lift, spin, skirt deformation and drag changes during the flip. The cork turns toward the velocity in the view only.

## From shot choice to motion

1. The shot profile provides a floor target and duration. For a drop, the duration falls with contact height, especially near the net. A smash projects a line from the contact through a margin above the centre tape. The resulting depth is bounded. A steep putaway can land well inside the service line.
2. With no gravity, travelling distance d in time T requires speed L (exp(d/L) − 1) / T. The launch solver uses that inverse as a starting point, estimates a vertical correction, integrates with gravity, and adds the endpoint error back to the displacement estimate. It stops within 0.1 mm or after 16 iterations. Invalid durations outside 0.01–4 seconds and failed solves produce zero initial velocity.
3. The base launch speed is capped at 90 m/s. A full charge on a balanced grounded attack can raise that cap to 97.2 m/s. A jump smash gains up to 16% after this cap (104.4 m/s maximum). The bonus ramps up over the top 20% of jump height and scales with contact quality. A trial flight checks up to 3° of extra downward angle, reducing it as needed to leave half the usual smash margin above the tape. The horizontal heading stays fixed. A capped shot may fall short. There is no correction after launch. The cap, shot targets and timings are gameplay choices.
4. Fourth-order Runge–Kutta advances position and velocity together. The integrator limits steps to 1/30 second and limits initial speed times step to 12% of L. The live match checks contacts at least every 1/120 second and consumes the unused time after each event.

A grounded forecourt kill projects through a 5.5 cm margin, with a minimum target depth of 85 cm and a minimum flight time of 130 ms before pace adjustments. Between 1.95 m and 1.70 m, the margin falls progressively by up to 11.5 cm. The flight model determines whether the cork clears, clips or hits the tape.

The singles CPU can also play three variations. The attacking clear targets 6.2 m in 1.4 s. A fast drop starts at 2.4 m and 1.1 s before the usual contact-height adjustment. A half smash uses a longer flight time and may shorten long diagonals to preserve a downward launch. These [shot tests](../tests/singles_variations.gd) check the resulting trajectories.

Change settings in [match.tres](../data/match.tres) in the Inspector. The defaults and units live in [config.gd](../src/simulation/config.gd). Tune one parameter at a time. Changing drag may change the launch speed needed to reach the same target.

## Contact order

- The first crossing of the net plane or floor bounds the incoming segment. Bisection refines that time. A player may still intercept before the surface.
- Racket contact intersects a moving 1.35 m reach cylinder with a 1.72 m sphere around a point 0.95 m above the player’s feet. Horizontal and combined reach, height and court side must all overlap during the swing. A player can meet a high shuttle directly overhead or reach out wide at shoulder height. Both players can intercept rising or falling shots. This is a proxy for hand and racket motion. The rendered racket has no collision authority.
- Tape height rises from 1.524 m at the centre to 1.55 m over the doubles sidelines. The visual and collision models use the same parabolic approximation. Dimensions and a 13 mm cork radius follow [BWF Laws, §§1–2](https://www.badminton.no/contentassets/c0b5fd676d9a4a10bd7a14c673a7bad0/section-4.1---laws-of-badminton---26-april-2025-v5.0-1--1.pdf).
- The cork centre below the tape loses the point. The dead shuttle falls back during the announcement. A centre from tape level up to one cork radius above it can clip the cord and continue. A closer clip removes more speed and more downward velocity. The retention factors are tunable approximations. A low shot beyond a post does not strike an invisible net.
- Touchdown is measured at Y = 0. A landing on the hitter's side loses the point. The simulation holds the decisive position in `point_contact` until reset. See [singles service and line calls](rules.md).
- After the point, [shuttle landing](../src/simulation/shuttle_landing.gd) applies a damped cork rebound to the incoming normal speed and reduces tangential speed. The flight integrator handles each hop. Below the bounce threshold, constant braking stops the skid. The skirt tips toward its trailing side and rocks briefly on its rim. The coefficients in `data/match.tres` are visual approximations. No secondary contact can score or trigger a return. Replay marks the first touchdown.

## Reference flights

These are numerical checks for the default settings. They are calculated trajectories, not measurements of a specific player. A separate double-precision integration with steps of 0.2 ms or less supplied the reference values. The serve starts at (1.16, 1.03, 3.78) and aims at (−0.90, 0, −5.60). The other three start at (0, 2.50, 5.50) and aim straight ahead. The defender is out of reach.

| Shot | Launch speed (m/s) | Peak Y (m) | Y at net (m) | Depth (m) | Airtime (s) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Serve | 31.28 | 4.693 | 3.872 | 5.60 | 1.850 |
| Clear | 43.79 | 6.105 | 5.583 | 6.25 | 2.050 |
| Drop | 17.99 | 2.579 | 1.718 | 1.65 | 1.000 |
| Smash | 87.73 | 2.500 | 1.714 | 5.90 | 0.595 |

[Flight tests](../tests/flight.gd) check each shot at 60 and 120 Hz. Sampled peak and crossing heights must be within 2 mm, landing within 1 mm and airtime within a tick. Two additional free-flight fixtures use the initial conditions in Cohen et al., figure 10. Independent analytic checks cover vertical fall and drag-only deceleration.

Run `godot --headless --script test.gd` for regressions and `godot --headless --script tools/flight_report.gd` for the placement sweep. Each shot uses three lateral origins, five contact heights, four depths and three aim directions. The defender starts in the centre. Each case is evaluated at both rates. The table records the Phase 1 baseline at `b33ea3b`. These counts describe the fixed sample, not win probabilities.

| Shot | Too low | Net | Fell short | CPU return | Winner |
| --- | ---: | ---: | ---: | ---: | ---: |
| Clear | 0 | 0 | 0 | 180 | 0 |
| Drop | 0 | 0 | 0 | 166 | 14 |
| Smash | 72 | 27 | 0 | 55 | 26 |
