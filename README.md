# Smash Hits

A 3D badminton game for singles and doubles. Play against the computer, invite friends to a private match, or compete on the international World Tour.

**[Play Smash Hits](https://smash-hits.fly.dev/)** · [Release notes](CHANGELOG.md) · [Multiplayer guide](docs/network.md)

| Doubles on Court 01 | Singles replay at half speed |
| :---: | :---: |
| [![Four players in a doubles rally on Court 01](docs/screenshots/doubles.png)](docs/screenshots/doubles.png) | [![A 324 km/h smash crossing the net in the tracking camera view](docs/screenshots/replay.png)](docs/screenshots/replay.png) |

## Getting Started

Step onto Court 01 and experience the speed, precision, and intensity of badminton. Master delicate net shots, unleash powerful jump smashes, and dive across the court to keep the rally alive.

In Single Player, highlight **Court** after Format to preview one venue at a time. Use left and right or tap the preview arrows to choose a court for Singles or Doubles. Press **F6** during a match to cycle through Court 01, Harbor Open and Summit Masters. Free rallies and drills take place in Smash Academy.

Every shot is a decision. Draw your opponent forward with a deceptive drop, push them into the backcourt with a deep clear, or wait for the perfect opportunity to attack.

Whether you're picking up a racket for the first time or chasing a World Tour championship, Smash Hits offers a court for every skill level.

## Game modes

- **[Singles](docs/opponents.md#singles)** — Choose from five opponent styles, three difficulty levels and three [scoring formats](docs/rules.md). On Normal and Hard, opponents adapt to your shot patterns during the match.
- **[Doubles](docs/doubles.md)** — Play in the Men’s, Women’s, Mixed or Open division. Computer partners cover the net when you attack from the back and move alongside you to defend.
- **[World Tour](docs/progression.md)** — Plan an 18-event season, defend ranking points and qualify for the World Tour Finals. Choose one of five disciplines, scout opponents and track results across seasons in five independent save slots.
- **[Practice](docs/training.md)** — Rally freely or work on clears, drops, smashes, footwork and dives. Each drill includes eight feeds at your choice of full, 75% or half speed.

## Playing with friends

**Local multiplayer** supports two players on a shared keyboard. Play against each other or team up in doubles. The Mac app also supports [two separate keyboards](docs/network.md#two-keyboards-on-mac).

**Online multiplayer** supports private rooms for two to four players. Choose **Quick Match → Online multiplayer**, select singles or doubles, then create a room and select **Copy invite link**. Friends can open the link to join directly. In doubles, computer players fill any open seats.

## Project documentation

Smash Hits uses Godot 4.8, typed GDScript and original 3D models created in Blender.

- [Gameplay](docs/game-design.md) · [Footwork](docs/movement.md) · [Shuttle physics](docs/physics.md) · [Player profiles](docs/players.md)
- [Replay cameras](docs/replay.md) · [Audio](docs/audio.md) · [Art direction](docs/art-direction.md) · [Athlete models](docs/athletes.md)
- [Architecture](docs/architecture.md) · [Browser guide](docs/web.md) · [Performance](docs/performance.md) · [Roadmap](docs/roadmap.md)
