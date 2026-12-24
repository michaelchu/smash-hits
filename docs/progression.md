# Singles tour

A season takes three to nine matches. Enter the Harbor Open, Orchard Cup and Summit Masters in order. Each event is an eight-player knockout. A win advances you one round. A loss ends your run in that event, and the remaining rivals finish their draw before the next event opens.

Choose a [player profile](players.md) before recording the first result of a season. The next season allows a new choice. If you take a rival’s place, Maya Cruz fills that seed with her own playing style. The slot keeps its original difficulty.

With the Default roster, the first opponent is either Rin Vale, a defender, or Teo Park, an all-rounder. Both play on Easy. The other five [rivals](opponents.md) use Normal or Hard. Every match uses [Quick scoring](rules.md) except the Summit Masters final, which is best of three games to 15.

## Ranking

Quarterfinal wins earn 10 points, semifinal wins add 20 and a final win adds 40. A title is worth 70 points in total. The table updates after each round. Ties follow preseason seed order, with the newcomer starting eighth.

The two highest-ranked players enter opposite halves of each draw. A seeded shuffle places the others, with the opening pairing reserved for a local rival. Winners of adjacent matches meet in the next round. When two rivals meet off court, their odds start even. Each tier of advantage adds 14 percentage points to the stronger rival's chance of winning.

After the last event, the final bracket, ranking and record stay available until you start the next season. A new season resets points and records and changes the seeds.

## Saving and resuming

[Tour](../src/progression/tour.gd) runs between matches. Create `Tour.new(27, Tour.SAVE_PATH)` and call `restore()` once. A missing file returns `ERR_FILE_NOT_FOUND` and leaves a fresh tour ready to play. Other errors preserve the file and current tour. Omitting the path keeps a tour in memory.

1. Read `bracket_lines()` and `standings()` for display. Use `next_match()` for the opponent's name, style, difficulty, scoring mode and match seed. A completed season returns `null`.
2. When the match has a winner, call `record_result(fixture.seed_value, board.winner)` once. Side 0 is the player. In the Summit Masters final, wait until one player has won two games. Leaving an unfinished match returns you to the start of the same fixture.
3. Advance the menu only on `OK`. A failed save leaves the result available for retry. Space, Esc and returning to the main menu from pause show **Retry** and **Leave without saving** when the game cannot save the result. Duplicate results and unfinished matches return `ERR_INVALID_PARAMETER`. After the final event, `next_season()` saves a fresh season.

[TourStore](../src/progression/tour_store.gd) writes a temporary file beside `user://tour.json`, then renames it into place. It validates outgoing saves with the reader’s schema. On a shared filesystem, atomic creation of a sibling `tour.json.lock` directory gives one writer exclusive access from the revision check through replacement. The writer releases it on success or error. It refuses to replace an unread or changed file. A stale session returns `ERR_BUSY` and can reload the newer progress.

If a process crashes while writing, the empty lock directory can remain. Close every instance using that save before removing the empty directory. Leave `tour.json` intact. Separate browser tabs may use isolated virtual filesystems, so this lock cannot coordinate those copies.

Version 3 saves the selected athlete and racket hand together. Version 2 restores the athlete with their natural hand. Version 1 files load as Default. The next successful save writes version 3. Back up your progress before returning to an older build.

Version 1 stores the seed, season number and up to nine wins or losses. Loading validates the schema and result sequence, then replays the draw to reconstruct standings and the next opponent. Changes to the roster, draw algorithm or random stream must preserve version 1 replay or provide a migration. [Progression tests](../tests/progression.gd) cover all 64 season paths, a fixed version 1 fixture and save failures in isolated temporary directories.
