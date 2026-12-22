# Patch notes

Newest first. The version (shown on the main menu) only changes when the owner says
"new version"; smaller changes are added to the current version's entry. Builds are tested on the phone (Godot Android
editor); "untested" means it passed static checks only.

## v19 (2026-12-21)
- Same game as the last v18 build (Puck Clicker, title screen, loading screen, bell-curve players,
  7 p.m. tournament night), under a new version number so it can't be mixed up with older v18
  copies on the phone. Includes the fix for "Cannot infer the type of turn" (puck_economy.gd line 122).
- **Scrolling fixed.** Lists (store, squad, team, world, news, menu, nation picker, main menu pages,
  player cards) now scroll by swiping anywhere on them: before, buttons and panels swallowed the
  swipe so only the scrollbar worked. No scrollbar is shown any more. A swipe that scrolls the
  list doesn't count as a tap, so you won't buy a building or start a nation by accident.
- **Squad tab, EA NHL style.** A U16 / U18 / U20 / Senior bar across the top, each with its own
  lineup from your collected players who are young enough. Lines are square player boxes, LW - C - RW
  with the next line below, then the three D pairs and two goalies: each box shows the player's
  pixel portrait, "Z. HYMAN"-style name and position | rating in that slot (orange when he's out of
  position, + for an empty slot). Tap a box to pick or swap; Auto-fill and Clear work per lineup.
  The senior lineup gives its full income bonus, U20 a quarter, U18 15%, U16 10%.
- Recruit pop-ups now include 15-year-olds (for the U16s), and unlocked prospects join your
  collection and drop into an open lineup spot too.
- Fixed: loading a clicker career crashed ("Invalid access to key 'list'") because the save stores
  the unused coach and federation data as empty. Found with the new load-and-play test.
- **Badge pixel art, two sizes.** Every badge (20 of them) has its own pixel icon: a symbol
  (crosshair for Sniper, net for Net Driver, eye for Puck Reader...) on a tile coloured by kind
  (red scoring, blue defence, green playmaking, orange fighting, purple goaltending), with a bronze
  rim at level 1 and gold at level 2. Small (13x13) on condensed cards, large (26x26, bevelled ring,
  drop-shadowed symbol) on the full player card's badge slots.
- **Condensed player cards** (new): face, name, position · age · rating, team, badge icons and a
  short badge read ("Gap Control II · Anchor · +2 more"). Tap to choose; press and hold to open the
  full card.
- **Lineup slot picker:** shows only your players who play that position, can play for that lineup
  and aren't already in it, as condensed cards, with whoever is in the spot now at the top.
- **Badges now have three levels: bronze, silver, gold.** Gold is rare (in a 12-year test about 1 in
  10 badges got there): camps and the yearly badge roll can push silver to gold, much less often than
  bronze to silver. Strength in games is 1x / 1.6x / 2.2x; a gold badge also counts more toward
  ability. Cards show "Level 3 · Gold (max)"; shorthand marks levels with + and ++.
- **Badge art redone:** silver rims for level 2 and gold for level 3 (the large icons get 2 or 3
  studs). New symbols: Burner wings, Creator a brain, Heavyweight a fist, Big Save a brick wall,
  Board Battler the glass and boards, Quick Hands a fast puck, Bulldozer a bulldozer.
- **Power Driver is now Bulldozer** (too close to Net Driver); saves keep it.
- **Slot picker never comes up empty:** free players of that position first, then OUT OF POSITION
  (other forwards for a forward spot, the other D side for a D spot, rated lower) and IN ANOTHER
  SPOT (players already in this lineup: tap to swap). All as condensed cards with faces and badges.
- **Collection list on the Squad tab** is now condensed cards too (face, badges, "in L1 LW"); tap or
  hold for the full card.
- **Auto-fill fixed:** fills each spot with the best player of exactly that position first, then open
  spots out of position; never puts a skater in goal or a goalie out.

## v18 (2026-12-19)
**Puck Clicker.** The game is now a clicker built on the same world: the management screens are gone.
- **The puck.** Tap the big puck for money and talent. Light rays, ice chips, money popping up,
  little pucks falling behind it as your income grows and rink ice rising as your nation grows.
  A news ticker runs along the top.
- **Store.** Twelve buildings from Backyard Rink ($15) to World Cup Host, each making money every
  second. No limit on how many: each one costs 15% more. Buy 1, 10, 100 or Max.
- **Upgrades** (no limit): every building's next tier doubles it (at 1, 5, 25, 50, then every 50
  owned); stick upgrades power up clicks (later ones add 1% of your income per click); coaching
  upgrades double talent per click.
- **Golden puck** every few minutes: Power play (income x7), Hat trick (clicks x777), Scouts in
  the stands (talent x10) or Bar down (a lump of money).
- **Real time, tournament night at 7 p.m.** 2 real hours are a game month and a real day is a game
  year. The year always turns at 7 p.m. local: U18 Worlds, World Juniors, Worlds (and the Olympics
  every 4th year) all play at once and your new class arrives. The header counts down to it. A new
  career's first year runs to the first 7 p.m. at least 3 hours away. The world keeps playing while
  the app is closed and catches up when you come back, with full store income for the time away.
  Menu has a testing clock (a month a minute); turning it off puts you back on the 7 p.m. schedule.
- **Your classes: numbers and quality.** Money and buildings stay; talent is daily.
  - **More kids: prospects.** While you play, kids from your own nation pop up over the puck in a
    rarity frame: Common (70%), Good (22%), Top (7%), Elite (1%). Tap one before he skates off and he
    joins your nation right away as a 15-year-old (Top and Elite kids get a full card reveal). About
    20 an hour to start, up to 4x more as your nation grows and you build Minor Hockey Clubs and
    Academies. Rarity sets his base roll; then he's scaled and boosted like the 7 p.m. class, gets a
    hometown and the puck of the day's ideal. The normal class (sized by population, a bit bigger as
    your store grows) still arrives at 7 p.m.
  - **Better kids: talent.** Buildings make talent every second (Backyard Rink 0.2/s up to World Cup
    Host 3,000/s, even while the app is closed; building upgrades double it) and clicks add more
    (their base, doubled by coaching upgrades, plus half a second of store talent). The day's talent
    lifts the quality of that day's prospects and the 7 p.m. class: +0.8 per x10 past 1,000, up to +8
    (a nudge, not a transformation). It also makes Good, Top and Elite prospects likelier (at the
    cap: about 18% Top, 3% Elite). Talent resets at 7 p.m. Your nation's size adds a little quality.
  - Under the puck: today's quality bonus, talent and talent per second, and prospects unlocked today.
- **Towns: you choose where to build.** The Store shows "Building in: [town]" with its rating; every
  building you buy goes into that town (tap Change to pick another from your nation's cities: size,
  rating, share of top prospects, your buildings there). Each kind of building raises the town's
  rating (points x log2(1 + how many), up to +60 from the store); the first Hockey Academy in a town
  opens its academy (+15) and the first Training Centre its training centre (+8). Higher-rated towns
  produce more of your top prospects (in the 7 p.m. class and the pop-ups) and give their kids +0.15
  quality per rating point; town camps get better too. Buildings from before go into your biggest city.
- **Recruits.** While you're on the screen, one of your own nation's players (16 and up) pops up on the puck now and then (portrait,
  name, position, age, rating) for 9 seconds in an orange RECRUIT frame: tap him to recruit him for your squad. Mostly ordinary players,
  sometimes good ones, now and then one of your nation's top 25. He drops straight into an open lineup spot in his position.
- **Squad tab: lineup builder.** Recruits and your lineup stay (they age up with the world). Build 4 forward lines, 3 defence pairs and 2 goalies from the players
  you've collected: tap a slot and pick (players out of position count for less; picking someone
  already in the lineup swaps them), or Auto-fill best. The lineup multiplies your income: +2% per
  point of lineup rating (a full 70-rated lineup is about x2.4), plus up to 20% more for chemistry
  between linemates who've played together.
- **Puck of the day.** A new pixel-art puck every real day, the same for everyone: Skating,
  Shooting, Playmaking, Truculence, Defense or Goaltending. The class born that day gets that
  ideal's buff (stats and a chance at its badges).
- **Streamlined nation.** No camps to plan, invites, squads, lines, coach hiring or federation books:
  your program, coach, rinks and national teams run themselves like every AI nation's. Players
  develop, games sim and seasons run exactly as before.
- **Tabs:** Store, Squad, Team (best Senior / U20 / U18 players and your newest class, tap for the player
  card), World (next tournaments with real-time countdowns, your divisions, world ranking), News
  (results, medals, new classes) and Menu (save, testing clock, past classes).
- **A realistic hockey world at the start (new careers).** The world had about 6,200 players for
  9,150 league spots, so every player on Earth had a team and minnows like Bermuda started with AHL
  players. Now hockey countries are bigger (the world is about 14,500 players) and fill the leagues
  themselves. Nobody under 46 ability gets a league spot (at the start or in the July market), and
  junior teams only draft kids of 42+. Minnows' players mostly start with no team at all.
- **Bell curves everywhere, no caps (all numbers in `scripts/sim/player_tuning.gd`).**
  - **Birth:** each nation rolls starting quality from one bell curve: average 24 + 33 x hockey
    strength + 3 x interest, spread 5 + 7 x strength. Canada averages 60 (spread 12, about 1 in 60
    elite); a nation without a federation averages 24 (spread 5), so a league-level kid is a 1 in
    ~4,000 lucky roll. Starting badges: a bell curve around quality x slots.
  - **Rinks and leagues move the curve:** compared with where a nation started, each doubling of
    its rinks (outdoor + indoor + 4 per complex, plus your store's Backyard Rinks and Indoor Arenas)
    adds +5 to its average and +1 to its spread, and each extra league it has teams in adds +3 and
    +0.5 (fewer moves it back). This replaces the old flat grassroots quality bonus for new classes
    and prospects. The World tab shows your nation's curve: average, spread, and how much rinks and
    leagues have added.
  - **Growth:** yearly ageing keeps its age curves plus a bell-curved random amount. Monthly league
    growth uses a bell-curved "form" around the average each month (and per stat around that):
    the top end is a breakout, below zero a slump, instead of fixed 4% chances.
  - **Badges:** once a year each player gains a bell-curved number of badges: about 1.8 a year with
    none, 0.6 with four levels, 0.3 with eight (replaces the monthly badge chance).
- **Loading screen.** Starting, loading and catching up now show a pixel-art player skating down the
  ice (boards, lines and ads sliding past) while juggling a puck on his blade, with a status line
  ("Scouting players: Canada", "Seeding leagues and signing contracts"...), an overall bar, a bar
  for the current step and rotating tips. It appears the moment you tap Start: before, the screen
  froze on the menu while the world was built, so it looked like nothing was happening. (He pauses
  for a moment during the biggest steps, which can't be split up yet.)
- The random-nation card no longer shows the old camp budget and coaching numbers.
- **Opens straight to the puck.** Launching the game loads your most recent save right away. On a new
  install (no saves) the first screen is a mobile-game title screen: the rink scene playing behind
  (the skater juggling his puck), a big chunky HOCKEY NATION logo, a big yellow play button for a new
  game, and an icon bar along the bottom: Saves, Rosters, Home, Random nation, More (challenge,
  history, settings, patch notes, feedback). In-game, Menu lists every save
  (tap one to switch; this career is saved first) and "New game / main menu" goes to the logo screen.
  A save that won't load shows a message and goes to the menu instead of getting stuck.
- The version label now shows a build stamp (e.g. "v18 · Dec 21 14:15") so you can tell which copy
  of v18 is on the phone. In-game it's on Menu.
- Fixed: "Cannot infer the type of turn" (line 122 of puck_economy.gd) when picking a nation.
- Old saves load and carry on as clicker careers.

## v17 (2026-12-18)
- **Homeland coaches.** A coach always says yes to coaching his own nation: no extra salary, no
  compensation, and a salary the federation can afford (at most 15% of its budget). Once home, nobody
  can poach him and he always re-signs. AI nations bring their best own-national coach home in July
  if he's about as good as their current one (you get compensation if he was coaching you).
- Every nation now has at least one coach of its own nationality somewhere, so it can always ask.
- Staff page: a "From <your nation>" list at the top shows every coach from your country.
- **Town camps.** Every town with a rink, where a pro grew up, now coaches its own kids (19 and
  under) every month, with no input from you. The session is as good as the town's best pro
  (a 95 star teaches almost perfectly, a 55 journeyman barely helps), it teaches his speciality
  (his best stat), and the town's best goalie pro coaches its young goalies. One star from a small
  town can lift a whole generation there; nations with many good pros get it everywhere.
  Your towns' results show in the monthly news.
- **U18 and U20 rosters.** Each nation keeps a 25-man U18 and U20 roster all year, each with 50
  redshirts behind it (Program > Rosters). Empty spots fill with the best eligible players;
  players you mark "out" stay out.
- **Junior camps are invitationals:** each calendar camp is for the U18 or U20 group and invites
  its whole roster plus redshirts (no more invite lists). Juniors' tournament squads start from
  the matching roster.
- **Senior camp only before the Worlds and Olympics:** every nation's best 40 meet the month
  before. It builds chemistry (two national team games for every pair) and gives each invitee a
  camp form rating, shown on the squad page; your senior squad starts from the 25 best by form.
- **New main menu.** A crest header and a two-column grid of big tiles, each with its own page:
  - New Career: choose a roster pack, then Choose Your Nation, Random Nation, or Challenge (a random
    nation from the difficulty tier you pick). Random and Challenge show the rolled nation first
    (rank, division, tier, budget): roll again as often as you like, then start.
  - Load Career: every save (newest first) with Delete on each and Delete all (two taps).
  - History Mode: today's world, with past eras listed as coming later.
  - Roster: installed packs; Browse (search the community list, filter rosters/logos, tap to
    download), Paste a Pack (install from copied text), Share Mine (pack every player you created
    or edited in a save, install it and copy it to share).
  - Exhibition (the quick match), Patch Notes (this file, in game), Settings (text/button size,
    community list address) and Community (bug reports, ideas, shared rosters).
- Roster packs: players you create or edit are marked so they can be shared; a pack chosen for a
  new career adds its players (any age, with the pack's skills and faces) before the first month.
- Community list lives in the repo's `community/` folder (with an example pack). The game can only
  download from it while the repository is public.
- **Names true to each nation.** Every nation has its own names file (`data/names/name_<nation>.json`)
  with first names and surnames from its cultures: Karlsson and Lindqvist in Sweden, Lin and Wang
  in China, Tremblay and Gagnon for French Canadians, Tupou in Tonga. Nations with several cultures
  mix them by share (Canada 72% English / 28% French; Switzerland German, French and Italian), and
  first and last names always come from the same culture. New players and coaches use them; older
  saves keep their existing names.
- **Faces match each nation's people.** Skin tone, hair and eye colour and how often players wear
  facial hair now follow each nation's real mix (`data/faces/nation_looks.json`): Chinese players
  look East Asian 97% of the time, Nigerians West African, Swedes mostly Nordic with small shares
  of other backgrounds; diverse nations (USA, Canada, UK, France, Brazil, Trinidad, Singapore...) get
  their real mixes. 22 looks profiles in all. Coaches, your manager and created players use their
  nation too. Existing saves keep the faces they have.
- **Shot quality.** Every shot in national-team games is now low, medium or high danger. The
  attacking unit's chance creation (playmaking 40%, hands 35%, speed 25%, plus Creator, Quick Hands,
  Transition, Burner, Support badges) against the defending unit's suppression (awareness 45%,
  speed 30%, compete 25%, plus Gap Control, Disruptor, Two-Way, Shot Disruptor, Anchor badges)
  sets the mix. Base odds about 3% / 8% / 18%; shooter vs goalie counts more on the big chances.
  Saved outside shots can leave rebounds (more against weaker goalies). Play-by-play now says
  what kind of shot it was.
- **Pressure meter.** A bar under the score swings toward whichever team is out-chancing the
  other. Past the marks a team is pinned in: the pressing side gets more and better shots, the
  pinned side can't change lines (and tires, so it defends worse) and lives on counters.
- **Breakaways.** A loose skater can break in alone (about 0.4 per team a game, most of them off
  long spells of pressure), weighted toward the fastest finishers on the ice.
- Box score and scoreboard show high-danger chances and breakaways. Tuned to stay at about
  3.1 goals and 34 shots per team and a .908 save % between even teams.

## v16 (2026-12-18)
- **Head coaches.** Every federation has a national team head coach with a style (Two-way,
  Defensive, Run and gun, Grinder, Developer) and ratings for tactics, motivation and development.
  Tactics and style change every national team game (about -2.5% to +7% at one end); motivation
  matters in tournaments; development makes camps up to 12% better (Developer style +6% more).
  Without a coach an interim runs the bench, which is noticeably worse.
- **Staff page:** hire free agents or poach another nation's coach (15% more salary plus
  compensation), extend contracts, release (pay half of what's left). Contracts end in July; richer
  nations sometimes poach good coaches from smaller ones, and you get compensation.
- **Federation books:** income (government grant, sponsors, TV, registration fees, prize money)
  and spending (rinks fund, camps, coach salary, national team travel), with a bank balance and past years.
- **The board:** yearly goals for each pyramid set from where you start (medal, quarter-finals, stay up,
  win promotion, top half...) plus a money goal. Meeting them raises confidence (0-100), which sets
  next year's government grant (80% to 120%). Medals and promotions raise sponsor money, a higher
  division and the Olympics raise TV money. Nobody gets fired.
- **Your manager:** build your avatar with the pixel face creator when a career starts (and edit it
  from Home). Every part can be stepped through or re-rolled.
- **Player editor and creator:** "Edit" on any player card changes name, position (skaters),
  shot, hometown and face. "Create a player" on the Players page adds a 15-18-year-old to your
  program, with skills rolled like any prospect's.

## v15 (2026-12-15)
- Player chemistry: each player card shows his 5 best partners with a 0-100 bar. It comes from
  games played together (club this season, past seasons x0.7 per season since, national team x1.5),
  plus +25 for the same minor hockey club when born within a year of each other (+8 otherwise).
  It rises with games together and fades with time apart.
- National team games together are now counted per game (`player.intl_mates`, saved).
- Lines page chemistry uses the same score.

## v14 (2026-12-15)
- National team lines: pick 4 forward lines, 3 pairs, starter and backup goalie. Tap a spot, then
  a player; shows each candidate's fit. Lines with full chemistry play up to 5% better at both ends.
- Your nation plays its own lower-division round robin and Olympic qualification group, game by
  game; the result decides promotion, relegation and Olympic entry.
- Rivalries: every pair of nations goes from Amicable to Heated. Raised by meetings, close games,
  OT, knockout and medal games, upsets and fights; cooled by blowouts and 10% a year.
  About 30 real rivalries start hot. Heated games have up to 2x the fights.
- New World tab: your top rivalries, searchable world ranking, nation profiles with rivalry bar,
  head-to-head and moments. "Scout" button for your next tournament opponent.

## v13 (2026-12-15)
- Fix: `tournament_database.gd` line 69 type inference error that stopped the project loading.

## v12 (2026-12-15)
- Version number in the zip name, project name, main menu and nation picker.
- Static start: real 2026-27 IIHF placements for the Worlds, World Juniors and U18 Worlds
  (`data/tournament_seeds.json`); Russia reinstated to the Top Division, Belarus to Division I A.
- The starting ranking counts as the three previous Worlds, so it fades over 4 years.
- Nation picker: all 201 nations, search bar, sort by ranking (default) or difficulty tier
  (Contender, Established, Climber, Underdog, Fledgling, Blank Slate).

## Before v12 (unversioned builds, December 2026)
- Every country in the world (201 nations) with population, GDP, region, IIHF status;
  pyramids for every tournament down to the last nation (divisions of 6).
- World ranking from place points; Olympics: top 8 plus 4 qualification group winners (ranks 9-24).
- Pro, junior and regional leagues; Champions Cups; city team caps; real leagues never expand.
- History book: records, leaders, awards, all-stars, Hall of Fame (Legends tab).
- Persistent rosters and the July market: contracts, junior draft, free agency, imports.
- Nationality: heritage, naturalization after 4 seasons, national team choice and lock.
- Morale and team chemistry; fighter traits and badges; fights in the quick sim.
- Monthly trait (5%) and badge rolls; camps run on Continue.
- Hockey towns, rinks and arenas; height, weight, hometown, youth club.
- Phone UI: portrait layout, bottom nav, touch scrolling, condensed player cards.
