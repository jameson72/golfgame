# Career mode

You are the club's manager **and** its golfer. Work your way up a ladder of 14
pieces of land, from a 3-hole meadow to an 18-hole championship course. Each
site has a deadline and three goals. The last goal is always the site's big
moment: a tournament your pro plays in, a celebrity visit, or a race against a
rival club. Meet all three in time to unlock the next site.

Sandbox play stays separate: **New course** on the title screen is free play
(with the "Sandbox (free building)" box for building without money).

All numbers below are first guesses, kept in `scripts/career/sites.gd`.

## The 14 sites

| # | Site | Terrain | Holes | Days | Start bank | Goals besides holes | Big moment |
|---|------|---------|------:|-----:|-----------:|---------------------|------------|
| 1 | Thistle Hollow | Meadow, gentle | 3 | 28 | $25,000 | 1.5 stars | Tournament: Hollow Cup, day 14 |
| 2 | Copperbrook Farm | Farmland and a creek | 4 | 35 | $30,000 | $40,000 in the bank | Celebrity: Dale Fenwick, TV weatherman, day 18 |
| 3 | Pinecrest Glen | Pine forest | 5 | 40 | $35,000 | 2 stars | Rival: Fernwood Golf Club |
| 4 | Saltmarsh Flats | Marsh with many pools | 6 | 45 | $40,000 | 10 members | Tournament: Marsh Classic, day 28 |
| 5 | Redrock Mesa | Desert, sand and rock | 7 | 50 | $45,000 | 2.5 stars | Celebrity: Vera Lux, pop singer, day 30 |
| 6 | Lantern Lakes | Three big lakes | 8 | 55 | $50,000 | $80,000 in the bank | Rival: Bluewater Links |
| 7 | Harrow Downs | Big rolling hills | 9 | 60 | $55,000 | 3 stars | Tournament: Downs Open, day 40 |
| 8 | Gullwing Point | Seaside cliffs | 10 | 65 | $60,000 | 25 members | Celebrity: Marco Tellini, film star, day 40 |
| 9 | Old Quarry | Sunken quarry floor | 11 | 70 | $65,000 | 3.25 stars | Rival: Stonegate Country Club |
| 10 | Frostpeak Pass | Mountains and streams | 12 | 75 | $70,000 | $150,000 in the bank | Tournament: Alpine Invitational, day 50 |
| 11 | Cypress Bayou | Bayou, water and woods | 13 | 80 | $80,000 | 3.5 stars | Celebrity: Senator Ruth Calloway, day 50 |
| 12 | Sunreach Dunes | Coastal dunes | 14 | 85 | $90,000 | 40 members | Rival: The Palms Resort |
| 13 | Ironwood Highlands | Moor, forest, lochs | 16 | 90 | $100,000 | 4 stars | Tournament: Highland Masters, day 60 |
| 14 | Crown Ridge | A bit of everything | 18 | 100 | $120,000 | 4.5 stars | Tournament: Crown Ridge Championship, day 70 |

Every site also needs its full hole count playable (that is the first goal),
and you can't build more holes than the site allows.

**Unlocks:** finishing a site unlocks the next one, pays your pro experience,
and carries 10% of your final bank (up to $20,000) into the next site's start.
Finishing Crown Ridge completes the career. Finished sites can be replayed.

## Winning and failing

- **Deadline:** each site gives you a number of days. If the last day ends
  with any goal unmet, the site is failed.
- **Bankruptcy:** if the bank ends 3 days in a row below $0, the bank takes the
  land and the site is failed.
- **Retry:** a failed site starts over from fresh land. Your pro keeps every
  level they earned, so a retry is never wasted.

## Your pro

At the start of a career you choose your golfer (one of the three pro styles:
power, accuracy or putting) and give them a name. They start as a rookie,
weaker than the free-play pros, and grow:

- **Experience:** every hole you play yourself (P) earns XP: 10 for finishing,
  more for par (20), birdie (40), eagle or better (80). Tournaments pay more:
  60 for playing, 150 for a top 3, 300 for a win. Finishing a site pays
  200 + 50 per site number.
- **Levels:** each level gives a skill point to put into power, accuracy or
  putting (+4 points out of 100 each) on the **Pro** screen. Max level 20.

## Big moments

- **Tournaments:** on the event day the course closes to the public and hosts a
  field of 11 touring pros plus yours. You either play your round yourself (all
  holes, from hole 1) or let it play out. You get the gate money, a reputation
  bump if the course is in good condition, and prize money if your pro places
  (50% of the purse for a win, 25% second, 15% third). If the course isn't
  ready (fewer playable holes than the site needs) the event is put back a week
  and your reputation takes a knock.
- **Celebrity visits:** the celebrity plays on their day with the public. If the
  day's golfers average the needed happiness, the celebrity raves (+0.4 stars
  and a goal). If not, the visit costs 0.2 stars and they come back in a week.
- **Rival clubs:** a nearby club has its own star rating, which climbs each day
  up to a cap. While they rate higher than you, they draw away some of your
  visitors. Rate higher than them for the set number of days in a row to win
  their customers over (the goal).

## How it works in code

- `scripts/career/sites.gd`: the 14 sites (data above).
- `scripts/career/site_gen.gd`: builds each site's starting land from its terrain
  settings (noise hills, tree and sand patches, ponds, a river, a coast, a pit).
- `scripts/career/career.gd`: career state (pro, unlocked sites, the site in
  progress), goal checks, deadline and bankruptcy, events, XP and levels.
- `scripts/career/tournament.gd`: the touring field, scores and leaderboard.
- `scripts/career/career_ui.gd`: career map, site details, the Pro screen, the
  event dialogs and the career panel.
- Saves: the career is saved with the course in save slots (top-level `career`
  key) and to an autosave at each day's end, which **Continue career** loads.
