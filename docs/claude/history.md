# History and roadmap (moved from CLAUDE.md; read on demand)

## Totem killer (16 Nov 2026, modules/Totems.lua, NOT seen in game)
- User: "a small module that will help attack totems if in range ... select in the UI how close/far ... a
  button on screen ... in the menu choose what it will do. Wand/autoattack/autoshoot". Page "Totem killer"
  (Spy / Enemies), panel key "totems", binding OCTOBG_TOTEM, /obg totem, db.totems.
- No unit listing on this client: a totem is noticed when a GUID turns up (UNIT_CASTEVENT, nampower
  SPELL_GO / damage / heal / aura events, UNIT_AURA / FLAGS / MODEL_CHANGED_GUID, nameplates every 0.5 s via
  C_NamePlate.GetNamePlateGUIDs or WorldFrame children GetName(1), target, mouseover). Totem =
  UnitCreatureType(guid) == "Totem" (needs SuperWoW; enUS word). Player GUIDs (digits 3-6 "0000") skipped,
  others asked once (`TT.known`). Handlers are NOT bgOnly: it runs everywhere.
- `TT.KINDS` name -> importance, icon: icons read from Spell.dbc + SpellIcon.dbc (patch-O); the order is a
  judgement. Unknown totems: importance 30, a generic icon.
- Click: TargetUnit(guid) then AttackTarget / CastSpellByName("Shoot" | "Auto Shot" | "Shoot Bow"...);
  "spell" mode = SuperWoW CastSpellByName(spell, guid), target unchanged. AttackTarget and Shoot are toggles:
  PLAYER_ENTER/LEAVE_COMBAT and START/STOP_AUTOREPEAT_SPELL say whether one runs; after a target switch it is
  checked again 0.2 s later and restarted if the switch stopped it. Totem gone: `TT:Gone` (next one if
  db.chain, else TargetUnit(previous target) if you didn't pick another).
- Same day, user (in game: works, but "Go on to the next totem" stopped after 2 every time; wanted it to kill
  until none are left, new drops too, and an own order of every kind in drop downs): the old chain restarted
  the swing only once 0.2 s after a switch and trusted the ENTER/LEAVE_COMBAT / AUTOREPEAT flags, which lag
  when the last totem just died (screenshot: next totem targeted, green edge, no attack). Now `TT.want`
  re-checks every 0.6 s while you are on a totem (3 Go tries), `TT.hunt` keeps going (`TT:Next`, failed ones
  skipped 3 s) and waits `HUNT_WAIT` 1.5 s for new drops before `TT:EndHunt` gives the old target back;
  targeting a non-totem yourself ends it; `prev` kept from the hunt's start. Own order: `db.totems.mine[1..8]`
  (`TT.SLOTS`, `TT:SetMine` moves a kind, switches order to "mine"), rank = place or 100 + prio;
  `db.totems.onlyMine`. Cause not proven in game: the fix covers the flag-lag race.
- Second report same day (wand user, screenshot: "102 (Shoot)", next totem targeted + green, "Interrupted!", and
  "no matter which one i click it stops" = clicks dead too): the events' flags (TT.repeating / melee) got stuck on
  "running", so no click ever fired Shoot again. Now `TT:Running(kind, spell)` reads the real state off the action
  bars (`TT:ScanSlots`: hidden tooltip OctoBGTotemTip names each non-macro slot -> attackSlot (IsCurrentAction) /
  repeatSlot[Shoot|Auto Shot|Shoot Bow...] (IsAutoRepeatAction); rescanned on ACTIONBAR_SLOT_CHANGED /
  SPELLS_CHANGED); flags only when the button is not on a bar (3 tries then). `TT:KeepAttacking` re-checks every
  0.3 s while on a totem and restarts without end when "sure" (0.4 s, after 6 tries 1.5 s). GUIDs normalised
  (`TT.Norm`: 0x + 16 upper hex) everywhere TT compares them. `/obg totem debug` = chat trace (Trace) + the slots
  found. Still unverified in game.
- Third report (user's trace): Shoot slot 64 found; Windfury shot dead; switched to Mana Spring while
  IsAutoRepeatAction still said on ("already running"); then 18 CastSpellByName("Shoot") restarts in 20 s, none
  started the wand. So the game refuses that call after the cut-off shot (reason unknown). Now Go(kind, spell, try):
  odd tries press the bar button (UseAction(slot), = the user's click), even tries CastSpellByName; tries 3 and 5
  call SpellStopCasting first. UI_ERROR_MESSAGE / SPELLCAST_FAILED / INTERRUPTED while watching -> TT.lastError +
  trace. Hunting: after SKIP_AFTER (6) refused tries the totem gets failUntil +5 s and TT:Gone moves on; one click
  without a hunt stops at GIVE_UP (10). Restart trace lines show distance and "NOT in sight".
- Fourth report (trace, WSG): Windfury pressed once and dead 1.2 s later; Strength of Earth pressed, then
  re-pressed every 0.4 s (IsAutoRepeatAction(64) said "off" all along) and it only died once the presses
  stopped; after a switch mid-shot "Interrupted" x2, then presses every 0.4 s, none landed. So: pressing Shoot
  again restarts the aim (no shot lands) and IsAutoRepeatAction is not proof of "not shooting" here. Now a press
  is left alone for `ShotTime` = UnitRangedDamage speed + 0.6 s (melee 1.0); a refusal (UI_ERROR_MESSAGE,
  SPELLCAST_FAILED / INTERRUPTED) brings the next press to 0.3 s; START_AUTOREPEAT_SPELL after a press counts
  as running (w.started). Always the bar button; by name only on even tries after 2 refusals. SpellStopCasting
  dropped. SKIP_AFTER 4 presses, GIVE_UP 6.
- Fifth report (trace: after the switch "Interrupted", then button presses every 2.1 s silently did nothing):
  the wand stays stuck on the dead totem's cut-off shot. Now Attack calls SpellStopCasting BEFORE TargetUnit when
  the wand runs (Running or the flag), then presses fresh 0.3 s later (w.force); every later retry is clear
  (SpellStopCasting) + press 0.3 s after; odd tries button, even by name. START / STOP_AUTOREPEAT traced
  ("wand on/off"). Then the user: "it managed a full rotation then did 2 in a row now it stopped again" (no trace
  of that run; may have been the build before the stop-first change). Added: after a hunt ends it stays armed
  REARM 20 s (TT.armedUntil): a new totem in range starts the hunt again; targeting a non-totem yourself disarms.
- Sixth report (trace): stop before switch -> "wand off" -> press -> "Interrupted" 0.1 s later -> our "clear the
  wand" (SpellStopCasting) killed the new shot -> stalled. The Interrupted was the echo of our own stop (and moving
  also gives "Interrupted"). Now: w.quietUntil (stop + 0.8 s) ignores refusals; a refusal only brings the next
  press to 0.5 s and never stops the wand (unless "wand on" came after it); the wand is stopped only when a whole
  ShotTime after a press had nothing at all; skipping by time (SKIP_TIME 8 s per totem in a hunt, GIVE_UP_TIME 12 s
  for one click), not by presses.
- Seventh report (trace: stop -> "wand off" 0.6 s later -> press at that moment -> "Interrupted" 0.1 s later, no
  "wand on", stalled). Rewritten (25 Dec 2026: tests follow it; on + off in one frame counts as off now, was "on" for 5 s):
  `TT:KeepShooting` - "wand on" (START_AUTOREPEAT after the press) within 0.5 s = working, left alone; none = press
  again (Press, button / name alternating); looks on without "wand on" or on with no kill after 2 x ShotTime =
  StopFirst (SpellStopCasting, wait for "wand off" (w.offAt) max 0.8 s, + 0.3 s, press). Switch while running =
  stop before TargetUnit + the same wait. Refusals only noted for the wand. quietUntil no longer used.
- Not verified in game: which events name a totem first (a quiet totem with nameplates off may only show
  once it casts or is moused over); that enemy totems report UnitCanAttack; wand behaviour on a target
  switch; "Shoot Bow" / "Throw" names for warriors and rogues; distance from UnitXP to a totem GUID.

## Performance pass ported from a cloud session (12 Nov 2026)
- A cloud session worked on github bdot89/octowow-bg, which is the FIRST upload of OctoBG (v1.0, 9 Oct)
  and committed there as "1.1.0" (1e51569). This repo (bdot89/OctoBG) is the real one; what still
  applied was ported here by hand. Not ported: its RangeClue reorder (no such function here), its
  Python LuaCheck / tools/test (tests\run.ps1 covers it).
- HUD (20 Hz): a fresh UnitPosition only for enemies within range + 30 yd (Tracker:Scan keeps the
  rest), raid positions at 10 Hz (`FriendSpots`), texts written only when changed (`U.SetText`,
  `infoFor`, ghost `kindFor` / `secFor`).
- NOT kept: the cloud version's line-of-sight limit (inSight only within 120 yd). It removed the
  enemy list's sight dot for far enemies and the user said "i want it to work the same as before":
  performance changes here must not change what any panel shows.
- `U.Time` caches its strings per second (and no longer returns "-0"). Timers rows keep facts (pk,
  name, by, ends) and build the /bg line on click or hover (`TM:SayText`); `r.entry` replaced `r.say`.
- `/obg probe` adds: player GUID form, SPELL_GO_OTHER count + last target (`T.goCount`, `T.goSample`),
  and an addon-channel echo test (`Sync:EchoTest`, message "T~", answer after 3 s).
- Not verified in game: all of it; that this server echoes addon messages back to the sender.

## Map circles cut at the map edge (31 Oct 2026)
- User (WSG screenshot, zoomed map, the MID base circle drawn far over the game world): "stop this".
  Textures are not clipped by their frame here. `TM:PinRound(t, mx, my, size)` sizes and crops a
  round texture (SetTexCoord) to the view; used by base circles (DrawBases) and stealth
  "could be this far" circles (DrawStealth, Repin via `area.roundS`). Not seen in game yet.

## Score panel, exact AB prediction, scoreboard (6 Nov 2026)
- User: art frames round the time and score (WSG showed no score), "in AB the timers are not accurate
  they should update INSTANTLY", who wins and how long, customizable; own end-of-game scoreboard with
  damage and healing, sortable and reorderable, "highly accurate for both teams".
- Timers.lua: world states read on UPDATE_WORLD_STATES (bgOnly) as well as each second, in every
  zone (`TM.score`, other lines in `TM.extra`). The old prediction measured a rate for 8+ s after
  every base change. `TM:Predict` now plays the game forward from each side's last tick (`p.tickAt`):
  `TM.AB_TICKS` from vmangos (BG_AB_TickIntervals / TickPoints, NOT confirmed on OctoWoW), bases being
  captured flip at their `ends`; result `TM.pred = { winner, at, score, max }`, an absolute moment that
  panels count down to. Two equal ticks in a row unlike the table are saved to `db.abTicks[bases]`.
- modules/BGScore.lua: U.Panel "score"; `W.ArtFrame` (Widgets.lua; style list W.FRAMES), the BG's map
  as the picture (`S.MapArt`: the 12 world map tiles, cover + crop; the first version's loading screens
  were posters with logos, user: "THIS ARTWORK IS MESSY"), dimmer, plaque. Layout by the score itself: max <= 10
  = "flags" (WSG), else "bars". While it shows, Timers leaves out the resource and base rows
  (`BGScore:Shows`). Takes over from the game's frame once (`tookOver` sets tidy.scoreFrame).
- modules/Scoreboard.lua: the server sends no damage / healing (patch-4 WorldStateFrame.lua: only
  KB, HK, deaths, honor, GetBattlefieldStat*; its TW_BG "S2C_SCOREBOARD" adds only Thorn Gorge's flag
  caps). Counted from nampower events per name (`BS.totals`), pets via GetUnitField summonedBy /
  charmedBy / createdBy, unknown GUIDs held in `BS.pending`. SPELL_HEAL_BY_SELF + BY_OTHER only (ON_SELF
  would double). Healing is raw: 1.12's heal log has no overheal. Sync "D" name,damage,healing: highest
  count per player wins (`BS:Merge`). Honest limit: a fight out of range of every OctoBG user isn't seen.
  Window: click heading sorts, right-click moves (Shift: left), db.board.order / hide; last game in
  db.lastGame; hooks ToggleWorldStateScoreFrame; hides WorldStateScoreFrame at the end while ours is
  open, with Leave battleground and "The game's own" buttons (Safe UI switches rule).
- First test (user's screenshots): the board and counting work in a real AB; footer text overlapped; wanted
  it to show which BG with its own art and better fonts; a graveyard timer; "The game's own" had no way
  back. Now: window = BG picture on a child frame (THEMES: emblem = the BG's mark icon, accent colour),
  plaque "<BG> Scoreboard", band with result, time, score + flags, tabs; footer in three lines; fonts
  db.board.fontHead / fontName / fontNum (BigNoodle, PT Sans Narrow Bold, Expressway), class icons
  (character create sheet), rank badges, side stripe, column best in gold, bars behind damage / healing;
  Preview buttons per BG. `BD:GameButton` puts "OctoBG scoreboard" on WorldStateScoreFrame.
- Second test: window picture = the same `S.MapArt` map tiles (loading screens rejected) with the score on
  a dark plate; the X hid only the content child, fixed with its own OnClick.
- Resurrection wave (user: "after a few mins it still says GYs not seen i shouldnt need to see them it
  should just know"): Timers.lua `S:Global`. One log (Chronicle_<character>_backup_1791399863, AV, one guide):
  22012 heals are whole waves, 390.5 s / 13 = 30.04 s. 22011 channels restart after a heal, so an idle
  guide's channel phase is not the wave; that explains the different per-graveyard rows seen earlier.
  vmangos BattleGround::Update: one m_LastResurrectTime per BG. Hence one clock: waveAt from a heal /
  GetAreaSpiritHealerTime / team, else GetBattlefieldInstanceRunTime mod 30.04. Panel row always has a
  time (white = clock, gold = confirmed). Self-check: three heals > 2 s out of phase from different guides
  set `S.perGuide` = old per-guide timing. `/obg reswave` prints the source and `S.clockErr`.
  NOT verified: that the instance run time and the server's res timer share a start (one guide's log
  can't say); the first real heal seen in a game measures it.
- Third test (user: Flag carriers "UGLY and everything overlaps"; "Why does the board not show clearly who
  is horde and who is alliance"; "the BGs are xrealm so this needs to be ACCURATE BY TEAM"):
  `B:TeamOf(name)` (Core.lua): scoreboard row's side, a raid member's row overruled to our team (the raid
  IS the team), "Name-NZ" and "Name" matched only when one row has that short name (`scoreShort`), so
  same-named players on two realms never merge. Used by SideOf, Roster, Flags' ScoreClass / RaidUnit,
  BD:ReadGame, Tracker:FindByName. Sync's ValidName now takes "Name-NZ". Character-faction reads left
  alone: Cooldowns:516 (spell data), People (out-of-BG Spy layer), Options / Stats (display).
  Board: `db.board.group` team headings with totals ("HORDE - YOUR TEAM"), whole row tinted by team,
  5 px edge, team flag on every row; you = gold lines over the tint. `BD.shown` = rows on screen,
  `BD.list` = players. Flags.lua rebuilt: art / map / frame from db.bgscore (`F:Restyle`, keyed), one line
  per text cut to fit (`F.Fit`, no wrap width), EFC / FC tag, team tint, health along the bottom edge.
  Move-box labels sit above the box (Util.lua), all panels.
- Fourth round (user, screenshot of the two panels stacked): "Merge all this into 1 compact easy to see
  window", carriers' damage debuff stacks, hover on the scoreboard with "dispells cleanses purges all vital
  PvP data" "Fast No Lag INSTANT", no team flags on the board. One window: `F:Dock` reparents Flags' rows
  into the score panel (flags mode, db.bgscore.carriers), `S:RowsKey` re-lays when a flag is taken or
  returned (at base = 16 px row, carried = 30). `F:Undock` gives the old window back with that panel off.
  Move-mode sample is now a flag game.
  Focused Assault, from Spell.dbc (patch-O): 23333 / 23335 flag auras' effect 3 is a periodic trigger
  (aura 23, amplitude field 96 = 60000, trigger field 111 = 44094); 44094: aura 87 damage taken, base 9 + 1 =
  10 %, stack 99. `F:Stacks` = floor(held / 60) from the pickup message, corrected by DEBUFF_* events
  and a 1 s UnitDebuff scan in range. No Chronicle log holds 44094, so the rate is the table's, not seen.
  Also 56068 "Focused Assault" (50 % + slow, no stacks) exists, only pointed at by item spell 41714: unused.
  Hover: `BD:RowTip` one frame, 40 reused lines (`BD.tip`), `BS:Detail`. Counted in `BS.x`: SPELL_DISPEL_BY_*
  (cleanse same team / purge other, by B:SideOf), SPELL_GO_* with `BS:Kind` (interrupt names + target in
  `BS.casting`, both teams, from UNIT_CASTEVENT: Casts.lua keeps enemies only; DR_SPELLS = cc; hit 0 = not
  landed), taken, received, biggest, per-spell. Sync "X". Saved in db.lastGame rows as .detail. Not
  verified in game: SPELL_DISPEL's caster on this server, the order of a kick's SPELL_GO and the cast's FAIL
  (0.25 s grace), numTargetsHit on stuns.
- Not verified in game: all of it (mock only); whether OctoWoW uses vmangos' AB ticks; that
  GetBattlefieldInstanceRunTime counts as expected; how the map picture looks; whether
  scoreboard names and UnitName carry the same realm suffix (a "Name" fallback is in ReadGame).

## Cross-faction battlegrounds, height marks (29 Oct 2026)
- User: cross-faction BGs were just added - "paladins on the horde side look like enemies on the map",
  "it shows our flag carrier as the EFC"; and wanted the Y axis (roof / ground in WSG) shown neatly.
- Cause: B.faction came from UnitFactionGroup("player") = the character's faction, not the side played
  for; Tracker:Consider fell back to comparing UnitFactionGroup. Now (Core.lua "teams"): in a
  battleground B.faction / B.enemy come from the scoreboard row with our own name (GetBattlefieldScore
  faction 0 Horde / 1 Alliance; asked every 2 s up to 30 s after entering), `B.scoreSide[name]`,
  `B.raidGuid` (raid / party GUIDs); `B:SideOf(guid, name)` = raid -> friend, scoreboard side, else nil.
  Tracker in BGs: SideOf, then UnitCanAttack - never the faction. OBG_TEAM fires on side / roster
  changes: Tracker drops teammates and clears rejects, Flags re-judges carriers (EFC = carrier of
  carriers[B.faction]). B.home = the character's faction, restored outside BGs. db.flagTokens is learned
  once more (flagTokensV 2) in case a mixed game taught it backwards.
- Not verified in game: that this server's scoreboard faction is the side played for (assumed: it is
  what the scoreboard tabs sort by); UnitCanAttack on cross-faction teammates.
- Height marks, second version (same day, user: the blue arrow looked like a mage, triangles confuse,
  should work anywhere, start only past a safe height, show steps, stay tidy with many players):
  `M.HeightTier(z, pz, step)` relative to you, 0 within db.map.heightStep (10 yd), 1 / 2 / 3 from
  1x / 2x / 4x step, negative below. Up to three white bars with a black rim (ARTWORK rim under
  OVERLAY bar - a set draw order) stacked above the marker (higher) or below it (lower), anchored to
  the marker; db.map.height "on" | "off". Count line: "N above, M below".
- v2.3.2 (user, screenshots of crowds: bars too big, names over the bars below, "9 below" wanted on
  the map in its own box, choices for who / look / colour / place, map borders and art): marks are
  smaller (bars 0.45 x marker, 1.5 px) and can be bars / yards ("+15") / signs (+ ++ / - --);
  db.map.heightWho both | enemies | friends, heightPlace side (default: top right / bottom right, never
  under the marker where names go) | left | stack, heightUp / heightDown colours. `TM:SpreadNames`
  moves a name that would touch one above it down a line (up to 3), `o.nameDy` keeps it in MoveFoe.
  `TM:HeightBox`: a dark box in a map corner (heightBox, heightBoxAt) with the mark and "2 above / 7
  below" (counts every enemy in sight). `TM:Skin` (from Layout): db.map.border thin | none | tooltip |
  gold | stone | solid (an edge frame over the layers, outset by the art's width), borderColor, plaque
  (UI-DialogBox-Header with GetRealZoneText).
- Target / Kill On Sight marking: no circle over the neighbours any more - the marker's own shape (and
  turn) 45 % bigger in white / red BEHIND it (foeLayer BORDER), a rim.
- modules/BGTidy.lua ("Clean screen, AV mode" page): db.tidy.scoreFrame hides WorldStateAlwaysUpFrame
  in battlegrounds (its Show replaced while hidden, given back after); db.tidy.bigwigs wraps BigWigs'
  "Arathi Basin" / "Alterac Valley" modules' `Bar` (BigWigs:GetModule) to skip bars while our Timers
  panel is on in AB / AV. AV mode (db.avmode, /obg avmode, binding OCTOBG_AVMODE, a movable button
  panel "avbutton"): ShowNameplates + HideFriendNameplates; with pfUI's nameplates its hide keys
  enemynpc / neutralnpc / friendlynpc / friendlyplayer set to "1" (saved values restored after), else
  non-enemy-player plates (nampower GetName(1), UnitIsPlayer + UnitCanAttack) get alpha 0 and no mouse
  every 0.1 s. Not verified in game: NAMEPLATES_ON globals on this client, pfUI's reaction to live
  config changes (HidePlate reads C each update), the score frame staying hidden.

## Threat moved out to pfUI Octo (23 Oct 2026, v2.3.0)
- User (screenshot of pfUI's basic Threat page): "bring the threat section over here and add to it
  ... Remove anything to do with threat tracking from OBG". modules/Threat.lua and ThreatOptions.lua
  are GONE; the label, cap, looks, places, popups and TWThreat protocol live in
  pfUI\modules\meters-threat.lua (page "mtthreat", /pfthreat), which copies OctoBGDB.threat once
  (left in the saved file for that). Also removed: Features tick box, Layout INFO "threat" box,
  O.ALIAS ctthreat, B.SCT:Plate / PlateGuid (only the label used them). `/obg threat [args]` passes
  to /pfthreat or opens pfUI's page (SCTLink.lua). Sections below about threat describe pfUI's code now.
- Tests: 220 checks.

## Combat text moved out to pfUI Octo (19 Oct 2026, v2.2.0)
- User (screenshot of OctoBG's options): "the menu should be in PFUI totally moved over out of OBG".
  modules/SCT.lua, SCTEvents.lua, SCTOptions.lua are GONE from OctoBG; the engine lives on in
  pfUI\modules\sct-engine.lua / sct-events.lua / sct.lua (pfUI git, branch octo), its tests in
  pfUI\tests\sct.lua. The sections below about combat text describe that code, now in pfUI.
- What stayed: modules/SCTLink.lua = `B.SCT` with Notify (OctoBG's alerts -> pfUI.sct.CT:Notify when
  pfUI's combat text is on), Plate / PlateGuid (the threat label's nameplate lookup), PlaySound /
  SOUNDS / OUTLINES (pfUI's list when it runs, a few game sounds otherwise), /sct and /obg sct open
  pfUI's Combat Text pages. modules/ThreatOptions.lua = the threat label page, key "threat"
  (alias ctthreat), under Setup after General. Removed: Features tick box, minimap quick-menu entry,
  Layout INFO sct_* boxes. OctoBGDB.sct is left in the saved file: pfUI copies it once.
- Tests: 234 checks (the 94 combat text checks moved to pfUI).

Written 9 Oct 2026. Platform rules are the same as WhoDidIt's CLAUDE.md (Lua 5.0, 1.12 widget API,
no `#` / `%` / string methods / `select` / `...` expressions, 32 upvalues, 200 locals).

## Spy merge (14 Oct 2026, v2.0.0)
- User's request: OctoBG and Spy (me0wg4ming's Nampower edition 4.5.0, Ace3) "fully intwined", one
  addon, Spy's options kept, works in and out of battlegrounds, enemy cooldowns alongside, Spy tidied
  with a new look; the enemy map first in the Battleground options and tidied ("triangles what works").
- Rebuilt natively (no Ace3): settings in `db.spy` under Spy's own profile key names (import = key
  copy, AceDB saved only non-defaults so `People.lua SPY_DEF` holds Spy's defaults); window look in
  `db.list`; stealth alert = `db.stealth.alert/range` (one alert for BGs and world, Tracker ->
  `Nearby:StealthAlert`). Player data `db.people[realm][faction] = { players, kos, ignore }`, kos /
  ignore entries `{ t, by = char }` ("share between characters" off = only `by == me`).
- Import (`People.lua`, PLAYER_ENTERING_WORLD once): this character's SpyPerCharDB (players, KoS,
  ignore; wins/losses summed) once per character (`db.spyImportedChars`); SpyDB.kosData of every
  realm/faction/character, FriendsData; the character's Spy profile once (`db.spyImported`). While
  Spy is loaded `Nearby.standDown` (no world layer), popup `OCTOBG_OLD_SPY` offers DisableAddOn (per
  character in 1.12, so each character imports first). `/spy` alias only when Spy is not loaded.
- World activity: `B:WorldWanted()` (Nearby.lua) = detection on and zone allowed, stealth-only mode,
  or hud.world / map.world. Spy's zone rules in `Nearby:ZoneCheck` (sanctuary, FilteredZones, party /
  raid instances, BGs per EnabledInBattlegrounds, unflagged per DisableWhenPVPUnflagged).
- Nearby list by name: active while the tracker unit is visible / team-fresh (2 s), then greyed
  (`inactive`) for RemoveUndetectedTime min (dead >= 30 s), Last hour 60 min, 300 names max each.
  New name -> People:Saw, Alert (KoS / KoS guild / race / nearby sound), Announce, Share.
- Spy's channel: raw SendAddonMessage("[Spy]", "4.2.0,name,class,level,race,zone,sub,x,y,guild,guid")
  - AceComm sends single-part messages unframed (checked in Spy's AceComm-3.0.lua), so Spy users
  interoperate. Version "4.2.0" = Spy.Version in Spy.lua (newer would nag them to upgrade).
- Tracker additions from SpyNampower.lua: SPELL_MISS / ENERGIZE / AURA_CAST / DAMAGE_SHIELD /
  DISPEL / ENVIRONMENTAL / DEBUFF_ADDED events, Release Spirit 8326 (`T.released`), stealth aura scan
  (GetUnitField "aura", 48 slots) on Consider and UNIT_AURA_GUID for rogue/druid/night elf, health via
  GetUnitField, level/race/guild/PvP flag, NP_Enable* CVars (Spy used to set them; OctoBG never did).
- Heading (`T:Heading`): angle from position deltas >= 0.4 s apart, moving > 2.5 yd/s, valid 1.2 s;
  map/HUD draw `dart.tga` rotated by `u.head` (HUD turning: `u.head - facing`), else `tri.tga`.
- Enemy map zoom crops the 12 tiles with SetTexCoord (no ScrollFrame: its horizontal scroll sign in
  1.12 is unverified); `map.zoom` (BGs) / `map.zoomWorld`; off-view enemies clamp to the edge.
- Dropped on purpose: AceDB profiles, SoundChannel (PlaySoundFile has no channel in 1.12), Colors
  (no UI in Spy 4.5), Spy's debug slash commands, the target-frame KoS button (disabled in Spy) ->
  key bindings OCTOBG_KOS / OCTOBG_IGNORE. Spy's missing detected-race.wav -> kosguild sound + box.
- Verified from this install: 1.12 FrameXML (patch-4.mpq) has UIDropDownMenu info.notCheckable /
  keepShownOnClick / hasArrow / value + UIDROPDOWNMENU_MENU_VALUE, ToggleDropDownMenu "cursor",
  StaticPopup EditBoxOnEnterPressed (this = edit box), GameTooltip:IsOwned, GameTooltip_SetDefaultAnchor,
  FontString SetTextHeight / SetAlpha; WoW.exe has Slider SetOrientation, StartSizing, SetResizable.
- Not verified in game yet: UNIT_COMBAT firing with GUIDs (row damage numbers, ShaguScan's method);
  IsInInstance return values on this server's arenas; the minimap tooltip parse (Track Humanoids);
  Spy-channel delivery between OctoBG and Spy users; the map's mouse handling while dragging the camera.

## EnemyCooldowns merge (10 Oct 2026)
- User's request: EnemyCooldowns (Nivhalla, v2.0) fully inside OctoBG, no separate download.
  Settings live in `db.cd` under the SAME keys as `ECD_CONFIG` (import is a key copy); learned
  cooldowns `db.cdLearned[player][spell]` (+ `db.cdSeen` for eviction, 800 players, oldest 100 go),
  harvested base durations `db.cdCollected[spell]`.
- While the old addon is loaded (OptionalDeps puts it first, so its saved vars exist at our
  ADDON_LOADED): config + filter copied once (`db.cdImported`), learned / collected merged every
  login, OctoBG's bars and nameplate icons stand down (`CD.standDown`), and a popup offers
  DisableAddOn + ReloadUI. Its saved file is only read. Saved data is per account: each account
  needs one login with both enabled.
- Engine events: SuperWoW UNIT_CASTEVENT (caster, target, kind, spellID) as ECD did; nampower
  GetSpellIdCooldown; BUFF_REMOVED_OTHER ends immunity marks early. Immunity marks go on the cast's
  TARGET (Hand of Protection), only for `CD.IMMUNE_NAMES`.
- Shared with OctoBG: enemy list (`CD:Important`, row tooltip with all cooldowns + DR), flag rows
  (carrier cooldowns + immunity), HUD / map gold immunity rings, bars follow the EFC in WSG, EFC
  cooldown alert, every cast feeds `Tracker:Consider`. "Notable" = `CDData.ALERT_SPELLS` (this
  server's names: Hand of Protection, Hand of Freedom).
- Sample GUIDs (`CD.SAMPLES`) never write `db.cdCollected` (ECD's /ecd test used to poison it).
- 10 Oct 2026, from the user: "Unknown unit name: sample1" at Cooldowns.lua:200 - Unit* functions
  raise an error for strings that are not units. Sample IDs ("sample1", "0xSAMPLE") must never reach
  UnitName / UnitClass / GetUnitGUID: `U.IsGuid` (0x + hex) guards GuidExists, Tracker:Consider,
  CD:GetLearned / LearnCooldown / Subject / PrintDebug and the bars header.

## Options window look (15 Oct 2026)
- User (screenshot): topic list ran out of its box, uneven gaps, wanted it "ALOT neater using art work
  from ingame". Cause: pfUI replaces the game's font objects (bigger font), and Widgets.lua guessed
  line counts from GetStringWidth.
- Now: fonts set by path (`W.Font`, FRIZQT), flow layout (`W.Place` anchors each widget under the
  previous one; notes have a width and no height, so the client sizes them - pfUI measures wrapped
  text the same way, ui-widgets.lua; no GetStringHeight in 1.12), scroll height measured one frame
  after showing (`W.Measure`). Custom rows: `W.Row(p, h)`; menus `W.Menu`, dropdown art `W.DropBox` /
  `W.MiniDrop`, `W.Swatch`, `W.Bar` (AH bar 3-sliced, art = texcoords 0-0.53125 x 0-0.625), `W.Ornament`.
- Art used (all found in this client's MPQs, decoded to check): DialogBox-Gold-Border + Background
  (window), DialogBox-Header (title plaque), Tooltip-Border (panels, menus, alert box),
  AuctionFrame-FilterBg (topics, section bands), QuestTitleHighlight (ADD glow), HorizontalBreak
  (ornament, cropped 0.0898-0.9063 x 0.2188-0.7813), CharacterCreate-LabelFrame + ChatIcon-ScrollDown
  (dropdowns, Blizzard's texcoords), ChatFrameColorSwatch, Plus/MinusButton (folding sections).
- Topic list folds: one section open at a time (the selected page's); `O:LayoutNav`.
- Not verified in game: that wrapped FontStrings without a height size themselves in this client
  (if text overlaps, give notes an explicit height from GetStringWidth again).

## Easier setup (15 Oct 2026)
- User (screenshots): options at the top to toggle moving frames and a slider for the background,
  "more accesissble for easy setup", tests in combat text for nameplates and more; hovering a blue
  move box should offer lock / hide, resize and see-through, "more clear for new setup users".
- Quick bar under the window title (`O:BuildQuickBar`): Move frames tick box (U.SetLocked), Reset
  positions, Background slider (`db.optAlpha`, `O:ApplyAlpha` = window + panel backdrop alpha), Test
  combat text. `O:RefreshQuick` on open, refresh and OBG_LAYOUT.
- Move boxes (`U.Panel`) now live on UIParent, not inside the panel, so a hidden (switched off) panel
  still has a box to switch it back on. `core/Layout.lua`: `L.INFO[key]` = page, on / set, and the
  feature's own alpha / size setting where one exists (HUD, list, cooldown bars, combat text areas:
  size = text size, reset = default x / y); otherwise `db.panels[key] = { scale, alpha }` and
  `U.PanelScale` = db.scale x panel scale. Toolbar hides 0.35 s after the mouse leaves box and bar
  (`MouseIsOver`, 1.12 FrameXML).
- Combat text tests (SCTEvents.lua): `CT:TestMode` (60 s, a `CT:TestRound` every 0.8 s through the
  real message types, on up to 6 visible plates), `CT:TestPlates`, `/obg sct test | plates`. Every
  combat text page starts with the test row + status line (`Tests(p)` in SCTOptions.lua); Scroll
  areas has one tab per area (OctoBGCtTab1-5) instead of five copies of every control; "What the
  texts say" and "Less clutter" moved to their own page "Text and filters" (`ctfilters`).
- Verified: 1.12 UIPanelButtonTemplate has `<ButtonText name="$parentText"/>` (patch-4
  UIPanelTemplates.xml), so `getglobal(name .. "Text")` works on named buttons.
- Not verified in game: the toolbar position near the screen top, wheel on boxes (EnableMouseWheel
  on a plain frame), panel SetAlpha on panels whose module also sets alpha.

## Options overhaul: folding cards (17 Oct 2026)
- User: the window was "very messy", wanted it "ALOT tidier", "collapsable buttons should flow the
  layout should be solid", ideas from addon-radar.com's battleground category (OmniCD, BattleGroundEnemies,
  Capping, the Mini* addons). Approved mockup: folding cards, shorter topic list, one top bar,
  help in tooltips.
- `core/Widgets.lua` rewritten: a page = `W.Heading(p, title, { text, about, on = {get,set,tip},
  extra = {{label,get,set,tip}} })` + `W.Card(p, title, { folded, on, tip })` (W.Sub is an alias).
  Containers (page body / card inside) chain widgets; Check / Slider / Dropdown / Color are half-width
  cells paired two to a row (`PutHalf`, right column at COL2 = 260; a Check whose label is too long
  takes the row); Edit / KeyBind / Buttons / Note / Live / Row / Box take the row; `W.Space(p, 2)`
  starts a new line. Descriptions go into tooltips (`W.Tip`), never under the control. Cards fold
  (`W.SetOpen`, remembered in `db.optCards[pageKey:title]`); `W.Measure` sizes open cards one frame
  after drawing and the page the frame after, then runs `p.after` once.
- Every labelled widget is in `W.index`; the top bar's Find box (`O:Search`, builds every page once,
  `O:SearchPage` 22 rows) and `O:Reveal` (page, card open, scroll via `<scroll>ScrollBar`, `W.Flash`).
- Window 800 x 640, nav 168, body 540, card inside 508. Topics: Overview; Battlegrounds (map, flags,
  timers, inc, sync); Enemies (list, hud, stealth, focus = focus + keep target); World PvP (world =
  detection + alerts, kos, data); Cooldowns (cdbars = bars + nameplate icons, cdtrack = tracking +
  profile, dr, alerts, filter); Combat text (ctgeneral, ctareas, ctplates = plates + teammates,
  ctcrits = crits + sounds, ctevents, ctfilters = filters + formats + auras, ctthreat); Setup (general,
  interact). `O.ALIAS` maps the merged pages' old keys. Samples / Tests rows removed from pages: the
  top bar has Move frames, Reset positions, Background, Find. Test combat text (`TEST` in SCTOptions.lua)
  is a button on the Basics, Scroll areas, Nameplates and Crits pages (moved off the top bar at the
  user's request: it only tests combat text).
- Flat look (same day, user saw the first version in game and said it "looks the same"): no game art
  in the options window any more. `W.C` palette (dark panels, 1 px borders via `W.Flat` = WHITE
  bg + edge, OctoBG blue accent, green on); `W.Button` (SetFontString, so b:SetText works; `W.Pick`
  marks tabs), `W.CheckBox` (SetCheckedTexture + GetCheckedTexture tinted), `W.Toggle` (disc.tga caps
  + bar + knob) inside `W.Switch` with ON / OFF word, `W.SliderBar` (SetOrientation, disc thumb,
  track + blue fill, `W.SliderPaint`), `W.EditBox` (SetTextInsets, focus border, eb.OnFocus),
  flat DropBox / Menu / Swatch, tri.tga arrows (`W.Arrow`, `W.Turn` via U.Rotate) for chevrons.
  Font: Roboto (media\fonts) once SpyData.FontOK says it loads (`W.UIFont`), else Friz Quadrata.
  All those methods are in WoW.exe's strings (checked). W.Skin / W.Bar / W.Header kept for the
  statistics window, alert box and move toolbar.
- Seen in game 17 Oct (flat look works, Roboto loads). User then: group "Enemies" renamed "Spy /
  Enemies"; "clearer descriptions ... easier to understand": every card has `text` (one plain line at
  its top, `W.Card(p, t, { text = })`), every setting has an everyday-words tooltip, labels shortened
  to plain words. Search box hint is a child of the edit box (it was hidden behind it); scroll bars
  flattened by `W.FlatScroll` (arrow buttons hidden, thin track and thumb).
- Not verified in game: the measure timing (a card may show at bar height for one frame), Slider
  OnEnter overriding OptionsSliderTemplate's, label hover frames over check / slider labels,
  ScrollBar:SetValue jumping to a search result.

## Fonts, sounds, crits, threat looks, interact key (17 Oct 2026)
- User (screenshots of a plain "1183 (SMITE)" crit, the font / sound menus, the threat label over the
  plate name): more sounds ("gun shots ... FINISH HIM just fun sounds"), more fonts shown in their own
  face, an on / off switch at the top that gives back Blizzard's numbers, crits that stand out,
  "blizzard style numbers but on SCT rules", threat label placement / looks / popups / own cap
  ("stay behind tank by 70% ... first threat first two threat"), stand-out options everywhere, and an
  interact key ("returns flag instantly ... nearest interactable object or npc").
- Fonts: the client's archives hold only FRIZQT / ARIALN / SKURRI / MORPHEUS (+ a CJK one). OFL / Apache
  fonts copied from TWThreat / EPLTowers into media/fonts; pfUI's freeware ones (DieDieDie, Continuum,
  Hooge, Homespun) used from pfUI's folder. `SpyData.FontOK` loads each on a hidden font string and
  compares GetFont() (a failed SetFont keeps the old font); menus use `SpyData.Fonts()`, drawing uses
  `SpyData.Font(path, fallback)`. W.Menu: `font` per option (own face), `group` headings, 20 rows per
  column.
- Sounds (`CT.SOUNDS`): game files checked against the MPQ list files (all 297k names merged from
  every MPQ's "(listfile)" with MpqRead.ps1): Sound\Item\Weapons\Gun\GunFire01-03 / GunLoad01,
  Doodad\DarkIronKegShotgun, Spells\DynamiteExplode, boss slay lines (Ragnaros, Nefarian, Thaddius,
  Kel'Thuzad, Patchwerk, Razuvious), CrowdCheer*, PVPVictory*, gong, bells. BigWigs' clips are played
  from BigWigs' folder (its licence file covers only the counting voice, so not copied). Four of
  your own: `db.sct.mySounds`, bare names in media\sounds\custom\. No "Finish Him" clip (not in the game).
- Master switch `CT:SetEnabled` (Master row in every page's Tests, /obg sct on|off): off = Clear +
  CVars CombatDamage, PetMeleeDamage, HealingText (SuperWoW) to 1; on = 0. 1.12 has no other game
  combat text (WoW.exe strings).
- Crits (`db.sct.critLook`): font, outline ("same" = the text's), tint colour, flash (`burst.tga`,
  MakeTextures "burst", ADD-blended behind the text, sized from GetStringWidth), mark (CT.Mark, also
  re-applied when hits merge), hold, numberOnly. New crit styles "blizzard" (swell 1 -> 1.7 -> 1.2,
  keeps moving) and "zoom". Style "blizzard" (`db.sct.style`): DAMAGE_TEXT_FONT, bare numbers, white
  melee / yellow spells / red taken / green heals, plates vertical + blizzard crit. Per-message `big`
  (Messages grid column; killing blows by default): size x bigScale + flash.
- Threat.lua rework: look words | number | bar | none, where above | below | left | right | screen
  (U.Panel "threat", Layout INFO greys it unless used), x / y, size, outline; cap = `limit` % of the
  `ref`-th highest other player (sorted by raw threat; 1 = tank); green / yellow from 80 % / red past
  it; popups via U.Alert + sound once per crossing (re-armed under 85 %) and on pulling aggro;
  `/obg threat 70 2`.
- Interact key (modules/Interact.lua, binding OCTOBG_INTERACT, page "Interact key" + a W.KeyBind row
  on Flag carriers): nothing installed can use a game object from Lua (WoW.exe, its Bindings.xml,
  SuperWoW, nampower, ClassicAPI API.md - C_Loot only loots corpses -, UnitXP's command list in its
  source). WeirdUtils' interact.dll (public domain) adds `InteractNearest(1)` (5 yd); not installed
  here (dlls.txt), the page gives the install steps. `W.KeyBind`: SetBinding / SaveBindings(
  GetCurrentBindingSet()) like Blizzard_BindingUI (patch-4).
- Not verified in game: font previews in menus, the flash look and size, Blizzard style colours,
  PetMeleeDamage on this client, popups, InteractNearest (needs the DLL).

## From AnySCT (16 Oct 2026; modules/SCT.lua, SCTEvents.lua, Threat.lua)
- User: "https://octowow.st/git/ShempError/AnySCT Is there anything from this we can take ... anything
  we miss? we could add threat plates also on nameplates maybe just keep it tidy and user fridnly".
  AnySCT 0.3.1 (MIT, ShempError): floating text for OTHER units over their victims ("targetSCTs"),
  line tower, merge per source/victim, clamp to screen, GO/WAIT threat label.
- Taken: teammates' damage on the victim's plate (`db.sct.team`, `EV:Roster` party / raid + pets,
  `team.names` any player, `EV:TeamHit`; class colour, smaller, column at `team.x`, never on screen
  areas, misses / DoTs off by default); plate stacking (`Push` by lane: area:side or plate:you /
  plate:team), live merging on plates (`MergeInto`, mergeKey key:spell:victim[:c], window =
  `db.sct.mergeTime`), clamp (`CT:Clamped`, screen coords from plate centre / top and effective
  scales, EDGE 10 px); per-plate cap counts yours and teammates' apart.
- Threat.lua: TWThreat 1.3.0's protocol (read from its source here): SendAddonMessage("TWT_UDTSv4",
  "limit=10", RAID|PARTY) every 0.5 s in a group with a mob target in combat; CHAT_MSG_ADDON arg2
  "TWTv4=Name:tank:threat:perc:melee;..." (#TMTv1 tank-mode tail skipped); pull at 110 % melee /
  130 % ranged. Label under the target's plate. Skips asking for 0.45 s after any answer (TWThreat
  feeding). GIVE_UP 20 unanswered asks -> stops until OBG_ZONE.
- Left out: plate colours by aggro (pfUI does it: nameplates "combat state" colours, on by default and
  in the user's live pfUI config), main-tank import (CT_RA / oRA), chat-log fallback
  and combat-log range CVars (nampower events cover it), heals on listed units.
- Not verified: whether this server answers TWT_UDTSv4 at all (TWThreat is disabled on the user's
  characters and has never saved settings); nampower *_OTHER events for party members' hits (AnySCT
  marks its arg order unverified too); GetCenter / GetEffectiveScale of nameplates under pfUI.

## Combat text (14 Oct 2026, v2.1.0, modules/SCT.lua, SCTEvents.lua, SCTOptions.lua)
- User's request: SCT / SCT - Damage (Thaodan's 1.12 ports, codeberg Thaodan/sct, Thaodan/sctd)
  built in, "every option available in SCT TBC-Retail" over the years, and options for where text
  scrolls from (damage you deal from the enemy's nameplate). Rebuilt natively (no Ace2 / ParserLib).
- Researched: Thaodan SCT 5.61 sct.lua defaults + sct_animation.lua (8 movements, side types 1-5,
  sticky crit slots, flash crit), sctd.lua (SCTD_* options, Frame 3), MSBT (scroll areas, straight /
  parabola / angled / horizontal / static, pow crits, merging, throttling, triggers, cooldowns, loot),
  NameplateSCT source (fountain / rainfall / fireworks / vertical, target vs off-target size and
  alpha, personal), ClassicNumbers (sway, wave, zigzag, spiral, bounce, shockwave, comet, random,
  crit tiers), BlizzSCT (shake crit, kill sound), retail floatingCombatText* options.
- Settings `db.sct` (areas.inc/out/heal/note/extra, plates, events[key] = { on, r, g, b, area, crit,
  sound, fmt }); event list in SCTEvents.lua `LIST` (defaults built from it, so new types merge in).
- nampower argument layouts (EVENTS.md, gitea YourNameVanilla/nampower): AUTO_ATTACK_* (attacker,
  target, dmg, hitInfo 0x10 miss / 0x80 crit / 0x4000 glance / 0x8000 crush, victimState 2 dodge 3
  parry 5 block 6 evade 7 immune 8 deflect, parts, blocked, absorb, resist); SPELL_DAMAGE_EVENT_*
  (target, caster, spellId, amount, "absorb,block,resist", hitInfo bit 0x2 = crit, school 0-6,
  "eff1,eff2,eff3,auraType": aura 3 / 53 / 89 = periodic); SPELL_MISS_* (caster, target, spellId,
  missInfo 1-11); SPELL_HEAL_BY_SELF / ON_SELF (target, caster, spellId, amount, crit, periodic;
  needs NP_EnableSpellHealEvents); SPELL_ENERGIZE_ON_SELF (..., powerType, amount, periodic; needs
  NP_EnableSpellEnergizeEvents); BUFF / DEBUFF_*_SELF (guid, luaSlot 0 = hidden, spellId, stacks,
  level, rawSlot, state 0 add 1 remove 2 stacks). SELF = the player is the source (auras: check guid).
- Nameplates: ClassicAPI `C_NamePlate.GetNamePlateForGUID` (exported name verified), else WorldFrame
  children by nampower `GetName(1)`; texts anchored to the plate's TOP and dropped when the plate
  hides or shows another GUID. Area panels are U.Panels (key `sct_<area>`, `noScale`, `afterMove`
  writes x / y from the screen centre and clears db.pos) so Arrange panels places them.
- Client facts from this install: CVar CombatDamage (WoW.exe), HealingText (SuperWoW, SuperAPI uses
  it); GlobalStrings (patch-3) SELFKILLOTHER, COMBATLOG_HONORGAIN / HONORAWARD, FACTION_STANDING_*
  ("Your %s reputation has increased by %d."), SKILL_RANK_UP, COMBATLOG_XPGAIN_*, YOU_LOOT_MONEY,
  LOOT_ITEM_* , SPELLEXTRAATTACKSSELF(_SINGULAR), SPELLINTERRUPTSELFOTHER; PlaySound names from
  FrameXML: RaidWarning, TellMessage, igQuestListComplete.
- Not verified in game: every combat text path (mock only); SuperWoW SpellInfo icon return order
  (Casts.lua uses name, _, texture); overheal estimate (UNIT_HEALTH vs heal event order); FontString
  SetTextHeight scaling look; the SCT low-health / low-mana sound files' paths.

## Map drag, base calls, INC accuracy, EFC calls (17 Oct 2026)
- User: drag the zoomed map to look at other places (AB: check the stables from the farm); INC bar
  should show when it is in auto mode; calls more accurate; click a base on the map to report how
  many are incoming there; WSG: mark the flag carrier on the map and call "where he is and how many
  people are with him (Enemy Flag Carrier Horde Tunnel With 4)".
- TacMap: `TM.pan` = dragged view centre (map coords), `TM:Center` picks pan or you, SetView clamps
  it to the map edge. Left down + 4 px move = drag (`DragStart/DragTick/DragStop`, cursor via
  `TM:Cursor`); a mouse-up after a drag is not a click. "Back to me" button (top left) and zoom 1 /
  OBG_ZONE clear the pan. `TM:BaseUnder` (INC bar's bases within 14 px) -> hover: ring of
  db.inc.radius to map scale + counts; click: `I:Post("auto")`; right-click: pin it on the INC bar.
  EFC: red `circle` ring + "EFC +n" text at the server-sent position of our flag (`F.pos[B.faction]`).
- `Tracker:CountIncoming(x, y, r)` -> at (within r), coming (within 3r / 150 yd, moving, heading
  within 45 degrees of the line to the base). `I:Counts`, `I:CallText` ("5 INC STABLES (3 on the
  way)"); guard alert counts both. INC bar: info line AUTO (green border) / PICKED (gold), top-right
  "auto-post on/off" toggle (on asks via OCTOBG_AUTOPOST), base button tooltips.
- Flags: `F:Escort(c)` = enemies within 30 yd of a carrier (any fresh position, team sync too);
  `F:CallText` "EFC Name (Rogue) 64% - Horde base - with 4" (our FC: "n chasing"), Ctrl-click and
  "Call it now" use it. `F:AutoCall` (db.flags.autoCall, off, popup OCTOBG_EFC_CALL): place held 2 s,
  >= 10 s between calls, new place / escort +-2, else every 30 s.
- Tunnels (user: "isnt there a way to just look at an image online of the battleground maps"): yes -
  warcraft.wiki.gg WorldMap-WarsongGulch.jpg is the classic world map at 1002 x 668 = the map's own
  coordinates (OctoBG's flag / buff positions drawn on it sit on the buff icons). Its "Main Base"
  diagram (TQP_WSGbasev03.jpg) puts the tunnel on the 1st floor from the flag room towards midfield
  beside the speed buff. Measured as map px segments (Alliance x 525, y 100-195; Horde x 500, y
  520-605), `M.WSG.tunnels` world points, 11 yd wide; height: none or <= flag + 4 = tunnel, <= +9 =
  "upper hallway", else roof. Not checked in game: the exact ends and width, the height thresholds.
- Not verified in game: drag feel / threshold, OnMouseUp after dragging off the map, the base hover
  ring size, heading-based "on the way" counts in real fights.

## Position axes measured, not only learned (20 Oct 2026)
- User: the friend does run SuperWoW. The other way to get exactly that picture (raid dots and
  distances fine, no enemy triangles, also the earlier Gadgetzan report): a wrong saved
  db.swapXY. All three of the user's accounts saved swapXY = true (this client's UnitPosition
  is (y, x) against the map's world axes). CalibrateTick's no-SuperWoW path (map positions)
  never votes for "swapped", so a copy that calibrated while SuperWoW wasn't detected saved false
  forever: every enemy mirrored off the map. `M:CheckAxes()` (every 3 s, bgOnly) compares
  U.RawPosition("player") with M:ToWorld(map position): the way round within 40 yd while the
  other is 4x + 40 yd further wins, overwrites db.swapXY and says so in chat when it changed a
  saved value; the votes now set swapXY only while it is nil. Not confirmed in game that this was
  the friend's cause (ask for /obg probe if enemies still don't show).

## No SuperWoW = no enemies on the map (19 Oct 2026)
- User's friend (same OctoBG zip, AV): enemy list with distances, own team's dots on the map, no
  enemy triangles. Enemy positions come only from SuperWoW's UnitPosition (B.env.position);
  distances from UnitXP_SP3, raid dots from GetPlayerMapPosition. On the user's PC SuperWoW is
  SuperWoWhook.dll listed in dlls.txt (SuperWoWlauncher.exe also present); an addon zip doesn't
  carry it. Now: a chat line once per login when B.env.position is false, and the map's line under
  it says "no enemy positions: start WoW with SuperWoW" (+ "(n via team)" for team-sync enemies).

## Your arrow under the enemies (19 Oct 2026)
- User (friend's screen, Gadgetzan, map "Zoom outside" 4x): an enemy mage 10 yd away in the Nearby
  list but not on the map. On a zone map at 4x one pixel is ~6-7 yd, so his triangle sat under the
  player arrow, which was on topLayer above foeLayer. `TM.me` now lives on palLayer (OVERLAY, above
  the raid pips' ARTWORK, below enemies). Not seen in game yet.

## Base circles and AT / INC wording (17 Oct 2026)
- User (AB screenshot, a base buried under enemy names): hovering a base only brought up enemy
  tooltips; wanted the circles visible and clickable with enemies there; clicks should say "3 AT
  Stables", the auto caller should do INC calls for people incoming.
- `TM:DrawBases` (db.map.bases, on): in battlegrounds every INC-bar base gets its counting circle
  (ring.tga on the ovl layer; red tint when enemies are in it) and a flat label button on the
  circle's top edge, topLayer +3 (above enemy markers): "ST 3 +2". Label click = `I:Post("at")`,
  right-click = pin on the INC bar, hover = `TM:BaseTip`. Counts on the 0.2 s redraw; `Repin`
  only moves them (`DrawBases(true)`). The empty-map hover / click on a base spot still works
  (`BaseUnder`); the old hover-only ring is gone.
- Incoming: `I:AtText` "3 AT STABLES" / "3 AT STABLES + 2 INC" / "2 INC STABLES" / "STABLES - no enemies
  seen" (map clicks, Auto button, Ctrl-click a base); `I:IncText` "2 INC STABLES (3 already there)" for
  the automatic caller, which now posts only when enemies are running in (coming > 0, 2+ total).

## Whole zones uncovered, map as the world map (17 Oct 2026)
- User (screenshot of Durotar mostly blank on OctoBG's map): "ALL zones unlocked ... fully unlocked".
  The zone tiles are the unexplored base; explored areas are overlay pictures. `data\MapOverlays.lua`
  (generated by `tools\MakeMapOverlays.ps1` from patch-4.mpq's WorldMapOverlay.dbc + WorldMapArea.dbc,
  extracted with MpqRead.ps1): 707 overlays in 53 zones incl. OctoWoW's (Gilneas, Lapidis, Gillijim,
  TelAbim, Icepoint, ThalassianHighlands, GrimReaches, Balor, Northwind, Moonwhisper...). DBC fields:
  overlay 1 = WorldMapArea ID, 8 = texture name, 9-12 = w, h, x, y; area 0 = ID, 3 = map file name.
  TacMap `BuildOverlays` tiles them exactly as patch-4 WorldMapFrame.lua (256 px tiles, last row /
  column in a power-of-two file), `CropOverlays` crops them with the zoom. Layers now: canvas (base
  tiles) lv+1, `ovl` (overlays BACKGROUND, dim BORDER, POIs ARTWORK) lv+2, pals +3, foes +4, top +5.
  `db.map.explore` (on). pfUI's own mapreveal does the same for the game's world map.
- User: "use OBG as world map ... simple switch ... size". `db.map.worldKey` game | obg | off,
  `db.map.bigWidth`: ToggleWorldMap is wrapped (`HookMapKey`, re-applied at OBG_INIT, PLAYER_LOGIN,
  PLAYER_ENTERING_WORLD because pfUI's map module defines its own ToggleWorldMap when pfUI loads -
  pfUI loads after OctoBG). obg -> `TM:SetBig` (centre, DIALOG strata, zone name title, works anywhere:
  B:WorldWanted counts TM.big, M:RefreshWorld forced; Escape via the hidden UISpecialFrames frame
  OctoBGBigMap). The user may merge pfUI parts into OctoBG later - keep things working alongside pfUI.
- pfUI's "addon arrow" = modules\addonbuttons.lua (pfMinimapButton toggling pfMinimapButtons, placed
  against pfUI.minimap by C.abuttons.position in SetupMainFrame, run from ProcessButtons on every
  OnShow and every 5 s). User: arrow in the map's corner opening it beside the map. `TM.abButton`
  (bottom right, gold arrow, only when pfUI.addonbuttons exists) -> `TM:ToggleAddonButtons`;
  `TM.abOwned` + `KeepAddonButtons` (map OnUpdate) re-anchors it beside the map (right, or left
  without room) whenever pfUI moved it; `ReleaseAddonButtons` on close / map hide calls pfUI's
  ProcessButtons so it goes back to the minimap. Not verified in game.
- Not verified in game: overlay alignment (offsets should match the game's map), the big map at
  1200 px, Escape closing it alongside pfUI's WorldMapFrame entry.

## Blizzard's scrolling combat text (17 Oct 2026)
- User (screenshots): after switching the game's text back on, heals read "+875 [0x0000000000000512]"
  until a reload; with OctoBG's text on, the game's heals ("+954" over the character) still showed.
- This client has Blizzard_CombatText (TBC-style FCT, patch-4.mpq; on disk only the .pub;
  LoadOnDemand, `## Secure: 1`), switched by the saved UI variable SHOW_COMBAT_TEXT ("1"/"0",
  UIOptionsFrame.lua), `CombatText_UpdateDisplayedMessages()` (un)registers COMBAT_TEXT_UPDATE etc.
  HEAL / HEAL_CRIT show as "+n [data]" with COMBAT_TEXT_SHOW_FRIENDLY_NAMES; under SuperWoW data is a
  GUID. SuperAPI renames it by hooking CombatText_AddMessage at its load - lost when the addon loads
  later (its file redefines the global). Read with tools\MpqRead.ps1.
- SCTEvents.lua: `CT:FixHealerNames` (wraps CombatText_AddMessage when neither SuperAPI's working hook
  nor ours is current; GUID -> UnitName, the player's own -> dropped; run on every ADDON_LOADED and
  PLAYER_ENTERING_WORLD). `GameNumbers("fct")` / `GameNumbersOn("fct")` = SHOW_COMBAT_TEXT (+ LoadAddOn
  when switching on); `CT:SetEnabled` switches it with the rest; once per account at login with ours on
  it is switched off (`db.sct.gameFctDone`). Checkbox "Game scrolling text over you" on Basics.
- Not verified in game: that LoadAddOn of the secure LoadOnDemand addon works from OctoBG; the
  game's Interface Options box showing the new value.

## Resize grip on move boxes (17 Oct 2026)
- User: "should have a resize draggable arrow on the bottom right of the box clear to see". Every
  move box (U.Panel handle) has `hd.grip` (media\resize-bottomright, tinted, ADD highlight).
  `U.GripStart` / `L:GripTick` / `U.GripStop` (Layout.lua): right + down = bigger; panels with their
  own size (combat text areas) step it every 12 px, the rest scale 50-200 % with the top left kept
  in place, saved (U.SavePos) on release. The hover toolbar is flat now (W.Button, W.Flat).
- Not verified in game: grip size / visibility on small boxes, mouse-up outside the grip.

## Focus keys (17 Oct 2026)
- User: "can we set focus quick while in combat". 1.12 has no protected targeting, so every focus
  call works in combat. Added `FO:SetFromUnit(unit)`, bindings OCTOBG_FOCUS_MOUSE
  (`OctoBG_FocusMouseover`, focus the mouseover unit without touching the target) and
  OCTOBG_FOCUS_SWAP (`OctoBG_FocusSwap`, target <-> focus). The Focus page has a "Focus keys" card
  (W.KeyBind rows for set / mouseover / target focus / swap) and a key row under each focus spell.
- Not verified in game: "mouseover" on pfUI nameplates (1.12 gives mouseover for world models and
  unit frames; whether hovering a nameplate counts is unknown).

## Keep target through Feign Death (10 Oct 2026, modules/Retarget.lua)
- Feign Death = 5384 (ECD harvested data); Chronicle logs show SPELL_GO, BUFF_ADD and BUFF_REM (stand up).
- Re-targets (GUID, else exact name) only when the target dropped within 1.5 s of that enemy's
  Feign Death; a manual clear while they lie there or a new target is left alone. Not yet seen in game.
- 16 Oct 2026, user: "make rogue target function like feign but if rogue shows quick or you see him
  with hunters mark this will focus him". Same module: target lost + a stealth event (T.STEALTH)
  within 1.5 s, or a ROGUE target that left the object list (event missed) -> `R.hunt`, polled every
  0.1 s for `rogueTime` (20 s); `U.GuidExists` again (after being gone, or still there after 0.6 s =
  you see them in stealth) -> `R:Act`. Hunter's Mark 1130 / 14323 / 14324 / 14325 (Cursive's data)
  from SPELL_GO_OTHER target, DEBUFF_ADDED_OTHER, UNIT_CASTEVENT, OBG_ENEMY + aura field scan; marks
  on enemy ROGUE / DRUID only, 2 min, max 40, DEBUFF_REMOVED only counts while the unit is in view.
  Act: `rogueDo` target (only with no target) / focus (`B.Focus:Set`, pfUI's focus) / both; 2 s per
  GUID. "Focus" in the user's words read as target by default - the dropdown has real focus.
- Not verified in game: whether Vanish clears the marking hunter's target and whether the server
  keeps sending a marked rogue in stealth to that hunter; whether nampower fires DEBUFF_ADDED_OTHER
  for auras a unit already has when it comes into view (OBG_ENEMY scan covers it where OctoBG is active).

## Focus, casts, roster (10 Oct 2026, v1.2.0)
- User's rule for this round: "dont double do anything or over do anything unless its improving".
  pfUI is enabled with its focus (GUID focus via SuperWoW, pfUI\modules\superwow.lua), target / focus
  castbars and nameplate castbars, so OctoBG draws none of those again.
- Focus.lua uses pfUI's focus fields (`pfUI.uf.focus.label` = GUID, `.id` = "", `.unitname` = nil,
  same for `focustarget` with GUID.."target"; clear = all nil, as pfUI's /clearfocus). Own focus only
  without pfUI. Adds `/fcast` + bindings OCTOBG_FOCUS_1..3 via SuperWoW `CastSpellByName(spell, guid)`
  (pfUI's /pfcast uses the same call; usage string found in the DLL) and the "Focus extras" strip
  under `pfUI.castbar.focus` / `pfUI.uf.focus` (cast row only when pfUI has no focus castbar).
- Casts.lua: UNIT_CASTEVENT START/CHANNEL (ms > 0, enemies only) -> `Casts.db[guid]`; CAST with the
  same id or FAIL ends it. Evicted on read, a 5 s sweep and zone change.
- Roster.lua replaces HUD's list (same panel key "list", frame OctoBGList). In a BG it merges the
  scoreboard (GetBattlefieldScore faction 0 Horde / 1 Alliance, class localized -> `U.ClassToken`) with
  tracker units by name; requests the scoreboard every 10 s (moved here from Flags). Dead rows show
  `Timers.spirit:NextWave(B.enemy)` (soonest enemy guide). xN = raid/party members' targets
  (+ own target when not in a raid).
- Not verified in game yet: `CastSpellByName(spell, guid)` on an out-of-sight GUID (code checks
  GuidExists first); the scoreboard only lists enemies when its faction filter is not set to our
  side (OctoBG does not touch SetBattlefieldScoreFaction); spell names from SpellInfo for enemy casts.

## Team sync (10 Oct 2026, v1.3.0, modules/Sync.lua)
- User asked whether a DLL could find enemies beyond the server's range: no (VanillaHelpers' SetUnitBlip
  draws only units in the client's object list and refuses non-friendly ones). Team sync is the real
  way: each OctoBG shares what its own client sees.
- SendAddonMessage("OBG", text, "BATTLEGROUND") (pfUI's updatenotify uses that channel here); RAID /
  PARTY outside BGs while OctoBG is active there (v2: sightings only once another OctoBG user said hello, `SY:Worth`). Wire format is in the file header. Positions are RAW
  UnitPosition values: each client applies its own `db.swapXY`. Player GUIDs travel as low hex digits
  and are rebuilt as "0x%016X" uppercase - the format nampower's GetUnitGUID returns (string in the DLL);
  a client keying units by SuperWoW's UnitExists GUID in another case would not match (nampower is
  installed, so U.GuidOf uses GetUnitGUID).
- Only the OctoBG user nearest an enemy reports it (`SY:Best`, other users' raid map positions, 10 yd
  margin). Token bucket 500 B/s (burst 1200), at most 3 messages per 0.2 s; events before the position
  snapshot (every 2 s, replaced if unsent).
- Receivers: `Tracker:Team` (never overwrites a unit this client sees; a GUID in our object list goes
  through Consider), `u.teamAt` / `u.teamBy`, fresh for `Tracker.TEAM_FRESH` (4 s); `Tracker:TeamStealth`;
  `CD:TeamCast` (no learning, no alerts, no cdCollected writes; `CD.seenLocal` / `seenTeam` 3 s dedupe so
  DR counts once); `Timers.spirit:Team` (ignored for 40 s after a wave this client saw).
- Not verified in game yet: the server's chat flood limits for addon messages (if users get muted,
  lower BYTES_PER_SEC); delivery of "BATTLEGROUND" addon messages on this server.

## Not verified in game yet (check with /obg probe)
- `UnitPosition` axis order and the arrow's facing direction: learned at run time
  (`Map:CalibrateTick`, saved as `db.swapXY` / `db.facingSign`), `/obg calib` resets.
- `UnitPosition(guid)` on enemy players far away / on spirit guides (NPC): may be nil; code falls back.
- Flag token meaning: assumed to name the flag; checked the first time our team carries one
  (`Flags:LearnTokens`, `db.flagTokens`).
- AB world state text "Bases: N  Resources: X/2000" (prediction parses "(%d+)/(%d+)" and "Bases").
- WSG height thresholds (roof > flag + 9, lower level < flag - 6) are heuristics.
- Thorn Gorge rules (only generic features are wired: res timers, HUD, map, flags if messages match).

## New DLLs (24 Dec 2026, NOT seen in game)
User: "update it to run with all the new dlls", then "find what new we could do what we cant do what we could
tidy up i will add art work". Installed: nampower 5.0.x, ClassicAPI 1.25.2, SuperWoW 2.2, UnitXP_SP3,
DucielPerf, VanillaHelpers. Docs: brues-code/ClassicAPI docs/api/*.md, brues-code/nampower EVENTS.md /
SCRIPTS.md / CHANGELOG.md, BigWigs\Plugins\Areas.lua (the only DP_* user here).
- Done: `HasSP3` (Core); versions in /obg status; UnitPosition from ClassicAPI counts as positions; distance, sight
  and spell names fall back to ClassicAPI; nampower SPELL_START / GO / FAILED are passed on as UNIT_CASTEVENT when
  SuperWoW is missing (Casts.lua, "OBG_CLIENT"); unlisted cooldowns of 10 s and more from GetSpellBaseCooldown
  (GetSpellIdCooldown only knows spells YOU cast); GetPlayerFacing needs no learned sign; plates from
  C_NamePlate.GetNamePlateGUIDs(buf); event CVars only set below nampower 4.5; "Show where they look"
  (map / hud .looking, off) turns a standing enemy's triangle to UnitFacing.
- Built the same day (user picked "Ground circles"; `/obg circles` under a bot SEEN working in AB on the test realm,
  24 Dec; the WSG carrier and dropped flag circles not yet): modules\Ground.lua, `db.ground`, WSG only.
  Carriers = DP_AttachGroundShape on `Flags.carriers[..].guid` (red / green), dropped flags = game objects 179785
  Silverwing / 179786 Warsong (179830 / 179831 are the ones on the stands) by DP_ScanGameObjects (100 yd, 4 Hz) +
  DP_SpawnGroundShape. One new shape per 0.25 s tick (each costs the DLL ms), refused = again after 1 s, all removed on
  zone change / loading screen. Thorn Gorge's flag objects are not known (`/dperf go` near one prints the entry).
- Test realm (user's private server, client C:\Games\DarkCore, account TESTER): `tools\ToTest.ps1` copies this
  folder there (old copy to AddOns\_Backups) and switches OctoBG on. Same DLLs as here. Bots fill WSG / AB / AV 60 s
  after a real level 60 queues, carry / drop / return flags by the same server events; ids from 0x70000000 up; the
  server's code uses 179785 / 179786 for flags on the ground. `/obg circles` with a target draws under them (20 s).
- Without DucielPerf (user, 24 Dec: "they shouldnt need perf", then picked "Flag over the head"; its test SEEN working
  24 Dec, dark middle + coloured ring added after that screenshot; on a real carrier not yet):
  Ground.lua `G:HeadTick` hangs a flag on the carrier's nameplate (`CDPlates:PlateOf(guid)`, needs nampower), above the
  cooldown icons; only while `G:Available()` is false. Test with DucielPerf on: `/obg circles head` with a target.
  Checked: ClassicAPI's circles / reticle / Project3DPointTo2D belong to its 3D panels (ModelScene), WeirdUtils' world
  markers are refused in battlegrounds, SuperWoW only styles the target's circle: no ground drawing without DucielPerf.
- Possible, not built: traps as game objects (DP_ScanGameObjects), ground spells (DP_ScanAreaEffects), spoken alerts (C_VoiceChat.SpeakText),
  "casting at you" (PlayerIsSpellTarget / UnitSpellTargetName), exact kicks and kills
  (COMBAT_LOG_EVENT_UNFILTERED: SPELL_INTERRUPT, PARTY_KILL), enemies on the game's minimap
  (C_Minimap.GetViewRadius gives the scale), names by GUID (GetPlayerInfoByGUID).
- Not possible: units the server doesn't send, stealthed enemies' positions, other players' DR (we count it),
  enemy gear; C_LossOfControl is the player only.
- Tidy-ups left: the 5 wand tests assert the timing from before the rewrite (L3); the "repeat" branches in
  TT:KeepAttacking after its KeepShooting return never run; data\MapOverlays.lua could be C_Map.GetMapOverlays
  (its docs say 108 of 707 overlays have art that doesn't match the DBC sizes), kept as the fallback.
- Art: 32-bit TGA with alpha, sides powers of two, at most 512 (1024 needs VanillaHelpers). Markers are white with a
  black rim (coloured in game), pointing up; now 32x32 (tri, dart, pip, badge, player, circle, disc).

## Voice, danger, minimap enemies, 3D battlefield (24 Dec 2026)
SEEN in WSG on the test realm (screenshot): 3D window with terrain, stumps, players and rings (SetModelByUnit takes a
GUID), red circle under an enemy ground spell. Then: names drawn by OctoBG (the scene's were tiny), click = target.
The four `/obg danger` samples seen too (sides and arrows right; the name of the one behind moved above its icon).
Not seen yet: these names / clicks, a real cast at you, traps, the voice. Minimap arrows: seen in WSG on the square minimap; "pretty small" at 12 px,
now 20 (`db.mini.dot`; the short-lived `db.mini.size` = 12 is ignored).
User: "lets try a c and d the traps sounds good ... when someone is casting an arrow showing where from ... and the
minimap also with them on" (a = 3D battlefield, c = spoken alerts, d = danger warnings). Options pages "Warnings and
voice" (danger) and "3D battlefield" (scene), minimap card on the Enemy map page.
- Speech.lua, `db.speech`, `/obg say [next]`: C_VoiceChat.SpeakText (ClassicAPI, Windows voices, local only). Own chat
  parsing for flags / bases; `B.Speech:Say(kind, text, urgent)` from Flags (EFC low), Incoming (guard alert), Danger.
  The DLL queues, so lines are dropped at more than 4 s of backlog (length estimated, 0.07 s a letter).
- Danger.lua, `db.danger`, `/obg danger`: UNIT_CASTEVENT with target = you (or PlayerIsSpellTarget when none is
  given), players only. Direction = character facing (the camera's isn't available). Traps = game object entries
  from the test server's gameobject_template (type 6); no owner in the object, so matched to a "... Trap" cast within
  8 yd and 4 s, unknown = orange. Ground spells = DP_ScanAreaEffects, a.caster hostile. DucielPerf only.
- MiniFoes.lua, `db.mini`: scale from C_Minimap.GetViewRadius, else the outdoor zoom table; square rim with pfUI.
- Scene3D.lua, `db.scene`, `/obg 3d`: ModelScene:SetWorldTerrain(map id) shows ground + WMOs + trees in map
  coordinates; actors by SetModelByUnit(GUID), one per 0.1 s; position is multiplied by
  the actor's scale. First error closes it (`S.broken`, until /reload). Docs: brues-code/ClassicAPI docs/api/ModelScene.md.
- 3D polish (same day, user: "if you click a character it should take you to them in the 3d view", "make it follow
  them"): click = target + follow (`S.watch`, 0.5 s glide; waits where they were when out of sight), right click / Me /
  click yourself = back. Clicks also take the nearest name or body within 26 px. Flags: GameObjectDisplay 5912 / 5913 on
  the stands (M.WSG), dropped = DP scan, else the carrier's last seen position. Danger.areas / traps now carry positions
  (scanned for the window even when their circles are off); drawn with SetModelBySpellArea + SetGroundReticle, one new
  model a tick. Their sounds can't be muted: a listener actor sits 20000 yd below (NOT proven; needs the
  SoundListenerAtCharacter cvar), switch `db.scene.effects`. Full = DIALOG strata, in UISpecialFrames only while big.
- User's screenshot "following is not working": it was aimed at the player, but 70 yd off, outside the base's wall, never
  turning. Now a chase camera: 9 x player size behind them, pitch 0.3, yaw eases to their facing (3 s pause after a
  drag), TraceSegment(..., true) keeps every view in front of walls; Me = the overview's distance again.
- User: "it follows if i select them in the window but not just by clicking a raid frame": S:Target() follows every new
  target that is on the field (`db.scene.target`); Me / right click stays until the target changes.
- Casts in the 3D view (user: "it doesnt show them casting spells in the preview"): S:Cast from UNIT_CASTEVENT ->
  actor:PlaySpellVisual (START plays the whole cast, its CAST is skipped), S:Swing from AUTO_ATTACK_* -> PlaySwing.
- Match replay (Replay.lua, `/obg replay [n | list]`, saved variable OctoBGReplays, `db.replay`): samples every 0.5 s and
  only on change, packed base 64 in 50s with the last one repeated (fields < 2^24, floats are safe); events 15 letters;
  flags, scores, areas as small tables. S.replay switches Scene3D's Where / Tick / Layout to the recording; actors are
  "r" .. index. Gear via GetItemTransmogInfoList on a hidden actor; skin / face / hair are not readable (nampower's and
  ClassicAPI's field lists have none), so hashed from the name. /reload in a match goes on in the same recording
  (< 5 min). MAXSIZE 4 MB. User asked about memory: 600 KB = 20 players running for 15 min. Real size NOT measured.
- Replay seen working in game (user: "It works"). Then: R:Moments (flags from rec.flags, captures by a score change
  within 3 s, deaths read off the packed states, so older recordings have them too), << >> jump 3 s ahead of one and
  watch who it is about, filter All / Flags / Deaths / My deaths, captions, marks; Replay button = list, Live = back.
- "there should be a name list in the replay ... can be collapsed": R:Names over the left of the picture, both teams by
  class, click = watch, dim = out of sight at that moment, folds as a whole or per team (`db.replay.names / foldUs /
  foldThem`), wheel scrolls.
- "can we also add free flight mode!": S.fly (Fly button, live and replay). IsKeyDown polling; the keys are swallowed by
  SetOverrideBindingClick to a dummy button only while the picture is selected, nobody types and none of them was
  held when it starts (else the character would run on). Going to somebody (click, name, jump, Me) lands.
- "when i drag my mouse out the window it stops ... select the window when you click it then deselect when u click off":
  S.sel (gold edge): click on the picture takes the keys, a new press outside the window or Escape lets go, a drag may
  leave the window; at the screen's edge a held drag keeps turning.
- "doesnt feel right yet ... should be like controling your character normally": flight reads the player's own movement
  bindings (GetBindingKey; W A S D Q E X defaults), turn keys turn 180 deg/s and strafe while the right button is held,
  both buttons = ahead, autorun, no easing to speak of, LOOK 0.005 rad / px x `db.scene.look`. The cursor stays visible:
  the only locks (MouselookStart, CameraOrSelectOrMoveStart) move the real character / camera; GetCursorDelta exists.
- Overhaul look (24 Dec 2026), checked with the user's real recording: data clean (no broken strings, time never goes
  back), playback 0.05 ms a frame and a tick in LuaJIT. Fixed: ground spells / traps were only scanned within 60 yd (all
  9 casts of that match were 79-286 yd away: none recorded) -> 150 yd while recording or the 3D window is open, circles
  still 60; the played match is let go when the window closes; name labels and minimap dots set words / pictures only on
  change. DucielPerf is installed as dll\ducielperf.dll.
- Voice page (24 Dec 2026, user: "rogue tracking in the voice", "a call when somebody is capping a flag", "choose what the
  voices tell you in each BG"; NOT seen in game): `SP.CALLS` x `SP.PLACES` in Speech.lua drive defaults, page and
  `db.speech.say[place][key]`; old flags / bases / inc / danger switches are carried over once. Capping = START of Opening
  21651 (10 s; every AB and AV banner has lock 1479 on the server) by an enemy within 45 yd of a landmark. Stealth: said on
  the alert, again within 20 yd every 7 s (Tracker scan, stealthAura), and for teammates' marks within 60 yd. Voice no
  longer needs the stealth box on. Scene3D: corner grip (`f.grip`), 320 x 200 to 1600 x 1000.
- "stop it bugging like this" (24 Dec 2026, user's screenshot, Arathi Basin): players in front of flat blue sky, no ground.
  AB's files are fine (PVPZone04, all ADTs within the loader's limits). ClassicAPI's SceneTerrain.cpp TileAt marks a tile
  "not listed" for good after ONE failed read, only SetWorldTerrain resets it: likely, not proven. `S:Bare` traces down
  every 0.3 s and loads the ground again (then with 150 yd view); tries are in `db.scene.bare`.
- Field.lua (same message: "live list of players ... listed by where they are on the map"): places from M:Describe, the raid
  by map position, enemies counted up to 20 s after last seen. SEEN in AB; "this jumps around ALOT": no sorting by what
  happens any more. Places in fixed order (`FIXED`), one fixed row per player with a place column (`rec`), new ones at the
  bottom, unseen enemies keep their row 5 min. `db.scene.group` (off) = names under places, moved every 3 s, not under the mouse.
- Watch.lua (24 Dec 2026, user: "add modes on the live view. Rogue watch, Incoming watch, Capping watch etc.", "go directly to
  the cappers", "go to the inc calls", "think of more", "hover overs explaining what they do"; NOT seen in game): FIND[mode]
  makes offers, V:Tick keeps the subject 5 s unless clearly beaten. `S:Spot` = look at a place (height by TraceSegment from
  above). `u.outAt` = left stealth. A pick by hand holds the mode 12 s, Me / right click switches it off. INC calls are read
  from battleground and raid chat (V.Call), nothing is posted.
- Test realm queue (24 Dec 2026, user: "make battlegrounds pop instantly on test realm"): the bots wait 60 s for real
  players (BotTeams.cpp WarTick). `tools/TestRealmInstantBG.py [seconds]` sets it to 0 in the running test server's memory
  (WSL, root); gone after every server restart, run it again. The bot source belongs to another session: not changed.
- Next ideas: death replay, rivals, bot practice scores. User also said "minimap with potions": taken as positions; the pick-ups on the ground not built.
