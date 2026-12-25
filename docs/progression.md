# World Tour

## Starting a career

Open **World Tour → New career** and choose one of five slots. Choose a discipline, then a country or **Show all countries**. Browse with the page selector or mouse wheel. Select **Search** to type a name or country, then press Enter to finish or Esc to clear. Inspect the athlete, review the choice and select **Save & start**. This saves your selection immediately and locks it for that career. To try another discipline, start another slot. Replacing a career requires explicit confirmation.

Use **Continue career** to resume a slot or delete it after confirmation. Older saves appear in slot one. **Player database** works without a career. During a season, open **My career** for your profile, career statistics, trophies and the player database. Open **Tournament centre** for the draw, season calendar, rankings and circuit Finals race. Database entries in the active field show ranking points. Each career tracks its own division.

## Celebrating a title

After you win a final and save the result, the championship screen shows your trophy, final score and career title count. Both partners share the cup in doubles. Choose **Match report** or press Esc to continue to the usual result screen.

Open **Trophy cabinet** from **My career** or the celebration. Highlight a title to see its season, tournament and champion. Select it to replay the celebration. The cabinet lists the latest wins first, six per page. It reads championship finishes from this career’s current season and archived seasons, including the classic three-event schedule. Replaying a celebration leaves points and records unchanged. The final score is only shown on the original celebration because archived seasons do not retain individual scores.

## Reading the tour screens

Scroll Rankings using the mouse wheel, Left and Right on a player, or the touch footer. Highlight an entry in Rankings, Finals race or the player database to see the player or pair alongside the list. Highlight a calendar event to check your status, the champion or the upcoming draw size. Select it to open the draw or future entry rules.

The match preview and report put your figures on the left and the opponent’s on the right. The report lists your score first in each game. In the tournament draw, the gold edge marks the selected match and the score lists the winner first.

## Planning a season

The fictional [52-week calendar](../data/players/calendar.gd) starts in Auckland and ends with the World Tour Finals in week 50. Open **Season calendar** to check upcoming entry rules, dates and title points. Review earlier draws through **Tournament centre**. **Career statistics** shows totals and season summaries.

Choose **Enter event** to scout your opponent and play, or skip before your first match. A win unlocks **Next match**. A loss ends your run and the simulator finishes the draw. If you miss the cutoff, choose **Simulate event** to advance. Skipping or missing qualification earns zero points and adds no loss. **Save & exit** returns home.

- Six open events guarantee you a place. Other entrants are drawn from the division.
- Ranked tournaments admit the top 32. The World Championships take the top 64.
- The Finals admit eight entries in season race order with at most two per association. A withdrawal opens a place for the next eligible entry. A full 64-pair draw with no reserve gives one pair a bye.

## Rankings and Finals race

**Rankings** counts your best ten event results over 52 weeks. When an event's first round is scored, its previous edition drops out. The dashboard shows points to defend at returning events. The net change may differ from your tournament award.

The champion earns the listed points. The runner-up earns 60%, semifinalists 35%, quarterfinalists 20%, and players eliminated in rounds of 16, 32 and 64 earn 12%, 7% and 3% respectively. Only the furthest round reached counts at each event.

**Finals race** adds all 17 pre-Finals results and resets at the start of each season. The Finals themselves count toward world rankings only.

## International singles

Each division has 128 fictional athletes from 34 associations. [Name lists](../data/players/international.gd) preserve local spelling and name order. The [generator](../src/players/international.gd) uses a stable seed per player. Playing style influences the eight match ratings. Potential is an estimated overall ceiling on a 100-point scale. Age and potential stay fixed until career development is implemented.

All 128 singles players appear in the division standings.

Flag artwork comes from [flag-icons 7.3.2](https://github.com/lipis/flag-icons/tree/v7.3.2/flags/4x3), © Panayiotis Lipiridis, under the [MIT license](../assets/flags/LICENSE). Filenames use sporting association codes. England uses the English flag and Chinese Taipei uses the Taiwan flag.

## International doubles

Choose a pair, then use **Control** to select the athlete you want to play. The other athlete is your AI partner. The standings cover all 64 pairs in your division. Both names appear in the rankings.

Each [association group](../data/players/partnerships.gd) contains two men and two women. All 256 specialists enter one same-gender partnership. One man and one woman from each group also form a mixed pair using the same profiles. A save tracks one active season.

The five roles correspond to playing styles. Front-court specialists take priority at the net and rear-court specialists favor the back. When preferences match, the game compares net play and agility against power and jump. Defensive, counter and all-round players retain their respective shot tendencies. See [doubles controls and rotations](doubles.md).

[Chemistry](../src/players/partnerships.gd) is a fixed pair rating from 60 to 97. It combines age as a proxy for experience, contrasting strengths and complementary styles. It affects seeding, simulated matches and both partners’ shot placement. Each point above 80 reduces placement error by 0.4%, and each point below increases it by the same amount. Partnerships and chemistry do not change with results.

## International draws and simulation

Draws have 64, 32 or eight entries. World rankings determine seeding except at the Finals, which use race order. The top eight start in separate eighths of the bracket, and the top two can meet only in the final. Ties follow preseason order by singles overall or pair strength with the newcomer last.

Open **Draw** to see your current matchup. Move between matches with Up/Down or the wheel. Left/Right follows a branch through rounds. Q/E changes events. Tab switches players and Enter opens a profile. Click or tap a player directly, or use the controls along the bottom. M returns to your path. Mint traces your route, gold outlines the focused match and a gold marker identifies the selected player. Select an entry to inspect its profile. **Rankings** opens on your page and shows up to five entries. Draw scores list the winner first. The post-match report lists your score first and shows winners, errors, ranking points, event finishes and the next matchup.

The [off-court simulator](../src/progression/tour_match.gd) samples individual rallies using overall ratings and increasing stamina influence as the match lengthens. Doubles uses both players’ averages and a partnership chemistry adjustment. Rally win probabilities stay between 30% and 70%. The live scoreboard applies deuce, caps and game transitions. Quick games go to 11, capped at 15. The World Tour Finals title match is best of three to 15, capped at 21. Eliminated players can review every remaining result once the draw finishes. The season seed and your results reproduce those scores on reload.

## Older saves

Older saves retain their three-event calendar and scoring until the next season. International selections carry over. Original roster players move to the first international athlete in the same singles division, and Default moves to men’s singles. The first season on the new calendar starts with zero points.

After the last event, the final bracket, ranking and record stay available until you start the next season. Confirm **Start next season** to archive the finishing positions, record, opponent history, rank and points. Subsequent seasons carry forward the previous calendar’s results. Detailed brackets and game scores are available for the current season only.

## Saving and resuming

[Tour](../src/progression/tour.gd) runs between matches. Create `Tour.new(27, Tour.SAVE_PATH)` and call `restore()` once. A missing file returns `ERR_FILE_NOT_FOUND` and leaves a fresh tour ready to play. Other errors preserve the file and current tour. Omitting the path keeps a tour in memory.

1. Read `bracket_lines()` and `standings()` for display. Use `next_match()` for the opponent's name, style, difficulty, scoring mode and match seed. It returns `null` after completion or when unqualified. Call `skip_event()` to simulate a missed or declined event.
2. When the match has a winner, call `record_result(fixture.seed_value, board.winner)` once. Side 0 is the player. In the World Tour Finals title match, wait until one player has won two games. Leaving an unfinished match returns you to the start of the same fixture.
3. Advance the menu only on `OK`. A failed save leaves the result available for retry. Space, Esc and returning to the main menu from pause show **Retry** and **Leave without saving** when the game cannot save the result. Duplicate results and unfinished matches return `ERR_INVALID_PARAMETER`. After the final event, `next_season()` saves a fresh season.

[TourStore](../src/progression/tour_store.gd) writes a temporary file beside `user://tour.json`, then renames it into place. It validates outgoing saves with the reader’s schema. On a shared filesystem, atomic creation of a sibling `tour.json.lock` directory gives one writer exclusive access from the revision check through replacement. The writer releases it on success or error. It refuses to replace an unread or changed file. A stale session returns `ERR_BUSY` and can reload the newer progress.

If a process crashes while writing, the empty lock directory can remain. Close every instance using that save before removing the empty directory. Leave `tour.json` intact. Separate browser tabs may use isolated virtual filesystems, so this lock cannot coordinate those copies.

Version 3 saves the selected athlete and racket hand together. Version 2 restores the athlete with their natural hand. Version 1 files load as Default. Version 4 also accepts international athlete IDs, kept separate from the original network and settings IDs. Version 5 adds doubles choices that encode the division, pair and controlled member. Version 6 supports up to 18 matches in international seasons. Older seasons with results keep the original draw and scoring through the last event, then switch to the current format at the next season. Version 7 adds season summaries and game scores. Version 8 records simulated events with S and stores the prior season’s event awards for the full division. Slots two through five use the same path with suffixes .slot2 through .slot5. The store rejects files larger than 4 MiB. Preserve name order, generation seeds and opponent selection for save replay. Back up your progress before returning to an older build.

Version 1 stores the seed, season number and up to nine wins or losses. Loading validates the schema and result sequence, then replays the draw to reconstruct standings and the next opponent. Changes to the roster, draw algorithm or random stream must preserve version 1 replay or provide a migration. [Progression tests](../tests/progression.gd) cover international disciplines, legacy upgrades, ranking rollover, Finals qualification, all 343 legacy international season paths, a fixed version 1 fixture and save failures in isolated temporary directories.
