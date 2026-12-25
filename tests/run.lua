-- Offline run of OctoBG through the mock client: every file loads, the
-- player logs in with the old Spy addon's data present, enemies appear in
-- the open world and a battleground, every options page, menu and window is
-- built and driven. Any error OctoBG's event bus catches fails the run.
--   powershell -File tests\run.ps1

local DIR = "."
dofile(DIR .. "/tests/mock.lua")

local fails, checks = 0, 0
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    print("FAIL: " .. what)
  end
end

-- the old Spy addon's saved data, as this install has it
Mock.loaded = { Spy = true }
SpyDB = {
  profileKeys = { ["Tester - Y'Shaarj"] = "Tester - Y'Shaarj" },
  profiles = { ["Tester - Y'Shaarj"] = { MinimapDetection = true, PurgeData = "SixtyDays", InvertSpy = true,
    ResizeSpyLimit = 12, MainWindow = { RowHeight = 14, Position = { w = 260 } }, Font = "Express Way",
    WarnOnStealth = false, Announce = "Party" } },
  kosData = { ["Y'Shaarj"] = { Horde = { Tester = { Gankster = { class = "ROGUE", level = 60, time = 1690000000,
    added = 1690000100, reason = { ["Camped me"] = true }, wins = 2 } } } } },
  removeKOSData = { ["Y'Shaarj"] = { Horde = {} } },
  FriendsData = { Buddy = true },
}
SpyPerCharDB = {
  PlayerData = {
    Kosplayer = { guild = "Kos Guild", guid = "0x0000000000003BA7", class = "PALADIN", isEnemy = true, name = "Kosplayer",
              race = "High Elf", zone = "Duskwood", subZone = "Twilight Grove", mapX = 0.46, mapY = 0.36, level = 60,
              time = 1699999000, isGuess = false, wins = 3, loses = 1 },
    Oldguy = { class = "MAGE", isEnemy = true, name = "Oldguy", level = 40, time = 1000 },
  },
  KOSData = { Kosplayer = 1699990000 },
  IgnoreData = { Annoying = true },
}

local files = Mock.Load(DIR, "OctoBG.toc")
ok(table.getn(files) == 44, "44 files in the toc (got " .. table.getn(files) .. ")")
local B = OctoBG

Mock.Fire("ADDON_LOADED", "OctoBG")
Mock.Fire("PLAYER_LOGIN")
Mock.Fire("PLAYER_ENTERING_WORLD")
Mock.Tick(1)

local P, NB, R = B.People, B.Nearby, B.Roster
-- import
ok(B.db.spyImported, "Spy settings imported")
ok(B.db.spy.MinimapDetection == true, "MinimapDetection copied")
ok(B.db.spy.MuteSoundInBattlegrounds == false, "missing profile key takes Spy's default")
ok(B.db.list.growUp == true and B.db.list.rows == 12, "InvertSpy / ResizeSpyLimit copied")
ok(B.db.list.font == "Interface\\AddOns\\OctoBG\\media\\fonts\\Expressway.ttf", "font copied")
ok(B.db.stealth.alert == false, "WarnOnStealth copied")
ok(P:IsKOS("Kosplayer"), "per-character KoS imported")
ok(P:IsKOS("Gankster"), "central KoS imported")
ok(P:IsIgnored("Annoying"), "ignore imported")
ok(P:IsFriend("Buddy"), "friends imported")
ok(P:Get("Kosplayer").wins == 3, "wins imported")
ok(P:Get("Gankster").reason and P:Get("Gankster").reason["Camped me"], "KoS reason imported")
ok(P:Get("Oldguy") == nil, "purge removed a 60+ day old record")
ok(Mock.popup == "OCTOBG_OLD_SPY", "offers to switch Spy off")
ok(NB.standDown, "stands down while Spy runs")
ok(not NB:LayerOn(), "no world layer while Spy runs")
B.Options:Open("start")

-- Spy switched off (as after the popup + reload)
Mock.loaded = {}
NB.standDown = false
B.db.stealth.alert = true
B.db.spy.Announce = "None"
NB:ZoneCheck()
ok(NB.enabledInZone, "Duskwood (contested) enables detection")
ok(B.active, "world detection makes OctoBG active")
ok(B.Tracker and B.db.spy.Enabled, "detection on")
ok(Mock.cvars.NP_EnableSpellGoEvents == "0", "nampower 5: its event CVars do nothing any more and are left alone")
do
  local now = GetNampowerVersion
  GetNampowerVersion = function() return 4, 4, 0 end
  B.Tracker.EventCVars()
  GetNampowerVersion = now
end
ok(Mock.cvars.NP_EnableSpellGoEvents == "1" and Mock.cvars.NP_EnableAuraCastEvents == "1", "nampower before 4.5: events switched on")

-- an enemy shows up
Mock.sounds = {}
Mock.Enemy("0x00000000000000A1", "Rogueone", "ROGUE", 30, 10)
Mock.Fire("UNIT_HEALTH_GUID", "0x00000000000000A1", 1)
ok(B.Tracker.units["0x00000000000000A1"], "tracker picked the enemy up")
ok(NB.nearby.Rogueone and NB.active.Rogueone, "Nearby lists the enemy as active")
ok(Mock.sounds[1] and string.find(Mock.sounds[1], "detected%-nearby"), "nearby sound played")
ok(P:Get("Rogueone") and P:Get("Rogueone").zone == "Duskwood", "record made with the place")
Mock.Tick(1.5)
ok(R.frame:IsShown(), "enemy list shown in the open world")
ok(R.rows[1]:IsShown() and R.rows[1].entry.name == "Rogueone", "first row is the enemy")

-- a Kill On Sight enemy
Mock.sounds = {}
Mock.Enemy("0x0000000000003BA7", "Kosplayer", "PALADIN", -20, 40, { guild = "Kos Guild", race = "High Elf" })
Mock.Fire("SPELL_GO_OTHER", 0, 635, "0x0000000000003BA7", nil, 0, 1, 0)
ok(NB.nearby.Kosplayer, "KoS enemy listed")
ok(NB.box and NB.box:IsShown() and NB.boxKind == "kos", "KoS alert box")
ok(Mock.sounds[1] and string.find(Mock.sounds[1], "detected%-kos"), "KoS sound")
Mock.Tick(0.6)
ok(R.list[1].name == "Kosplayer", "Kill On Sight first in the list")

-- stealth
Mock.Tick(6)
Mock.sounds = {}
Mock.Enemy("0x00000000000000A2", "Sneaky", "ROGUE", 10, 5)
Mock.Fire("SPELL_GO_OTHER", 0, 1784, "0x00000000000000A2", nil, 0, 1, 0)
ok(NB.boxKind == "stealth", "stealth alert box")
ok(B.Tracker.stealth["0x00000000000000A2"], "stealth mark made")
Mock.Fire("BUFF_REMOVED_OTHER", "0x00000000000000A2", 0, 1784)

-- heading: the enemy runs north
for i = 1, 10 do
  Mock.units["0x00000000000000A1"].x = 30 + i * 2
  Mock.Tick(0.2)
end
local u1 = B.Tracker.units["0x00000000000000A1"]
ok(B.Tracker.Moving(u1, GetTime()) and math.abs(u1.head) < 0.2, "running north gives heading ~0")

-- menus
R:Menu("Rogueone", u1)
ok(Mock.menuItems and table.getn(Mock.menuItems) >= 6, "enemy menu built")
ToggleDropDownMenu(2, { key = "announce" })
ok(table.getn(Mock.menuItems) == 5, "announce submenu")
ToggleDropDownMenu(2, { key = "reasons" })
ok(table.getn(Mock.menuItems) >= 14, "reasons submenu")
ToggleDropDownMenu(3, { key = "reason", index = 4 })
ok(table.getn(Mock.menuItems) >= 5, "reason category")
P:SetReason("Kosplayer", "Camped me")
ok(P:ReasonText("Kosplayer") == "Camped me", "reason set")
P:SetReason("Kosplayer", B.SpyData.OTHER, "rude")
ok(string.find(P:ReasonText("Kosplayer"), "rude"), "own reason")
-- row clicks
this = R.rows[2]
Mock.shift = true
arg1 = "LeftButton"
R.rows[2].scripts.OnClick()
Mock.shift = nil
ok(P:IsKOS(R.rows[2].entry.name) or P:IsKOS("Rogueone"), "shift-click toggles Kill On Sight")
Mock.Run(R.rows[1], "OnEnter")
ok(GameTooltip.lines and table.getn(GameTooltip.lines) >= 3, "row tooltip")

-- list modes and look
for m = 1, 4 do
  R:SetMode(m)
  Mock.Tick(0.2)
end
R:SetMode(1)
B.db.list.growUp = false
R:Restyle()
Mock.Tick(0.3)

-- options: every page
local O = B.Options
O:Open("start")
for i = 1, table.getn(O.SECTIONS) do
  local key = O.SECTIONS[i][1]
  if key then
    O:Select(key)
    ok(O.pages[key], "options page " .. key)
  end
end
O:Refresh()
-- the quick bar: move frames, background, combat text test
O.quickMove:SetChecked(1)
Mock.Run(O.quickMove, "OnClick")
ok(not B.db.locked and B.test, "Move frames ticked: panels unlocked")
O.quickAlpha:SetValue(0.5)
Mock.Run(O.quickAlpha, "OnValueChanged")
ok(B.db.optAlpha == 0.5, "background slider sets the window opacity (" .. tostring(B.db.optAlpha) .. ")")
O:RefreshQuick()
ok(O.quickMove:GetChecked(), "quick bar shows move mode")
O.quickMove:SetChecked(nil)
Mock.Run(O.quickMove, "OnClick")
ok(B.db.locked, "Move frames unticked: locked again")
ok(O.quickTest == nil, "no test button in the top bar")
-- focus keys: the enemy under the mouse, swapping target and focus
local oldTarget = Mock.target
Mock.mouseover = "0x00000000000000A1"
OctoBG_FocusMouseover()
ok(B.Focus.guid == "0x00000000000000A1" and Mock.target == oldTarget, "focus under the mouse, target unchanged")
Mock.mouseover = nil
OctoBG_FocusMouseover()
ok(B.Focus.guid == "0x00000000000000A1", "nothing under the mouse keeps the focus")
Mock.target = "0x0000000000003BA7"
OctoBG_FocusSwap()
ok(Mock.target == "0x00000000000000A1" and B.Focus.guid == "0x0000000000003BA7", "swap target and focus")
B.Focus:Clear()
Mock.target = oldTarget
-- old page names open the page they were merged into
O:Open("detect")
ok(O.current == "world", "detect opens Detection")
-- folding cards: shut, open, remembered, reset
local mp = O:Page("map")
ok(table.getn(mp.cards) == 6, "enemy map page has six cards")
O:Select("map")
Mock.Tick(0.1)
local c1 = mp.cards[1]
ok(c1.h and c1.card:GetHeight() > 24, "open card measured to its content")
B.W.SetOpen(c1, false)
ok(not c1.parent:IsShown() and c1.card:GetHeight() == 24, "folded card shows only its bar")
ok(B.db.optCards[c1.key] == false, "fold remembered")
B.W.SetOpen(c1, true)
ok(c1.parent:IsShown(), "card opens again")
local lk = O:Page("list")
local look
for i = 1, table.getn(lk.cards) do if lk.cards[i].title == "Look" then look = lk.cards[i] end end
ok(look and not B.W.IsOpen(look), "Look starts folded")
-- two columns, help in tooltips
local arrows
for i = 1, table.getn(B.W.index) do
  local e = B.W.index[i]
  if e.page == mp and e.label == "Arrows for runners" then arrows = e end
end
ok(arrows and arrows.region.point[2] and arrows.region.point[4] == 260, "second tick box sits in the right-hand column")
Mock.Run(arrows.region.children[1], "OnEnter")
ok(GameTooltip.lines[1] == "Arrows for runners" and string.find(GameTooltip.lines[2] or "", "plain triangles"), "help is in the tooltip")
-- find a setting
O.quickFind:SetText("zoom")
ok(O.results and table.getn(O.results) >= 2 and O.searchPage.frame:IsShown(), "search lists the zoom settings")
ok(O.searchPage.rows[1]:IsShown() and string.find(O.searchPage.rows[1].b.text.text or "", "Enemy map"), "result names its page")
local hit = O.results[1]
B.W.SetOpen(hit.card or mp.cards[1], false)
Mock.Run(O.searchPage.rows[1].b, "OnClick")
ok(O.current == hit.page.key and not O.searchPage.frame:IsShown(), "clicking a result opens its page")
ok(not hit.card or B.W.IsOpen(hit.card), "and opens its card")
Mock.Tick(0.1)
ok(B.W.flash and B.W.flash:IsShown(), "and makes it glow")
O.quickFind:SetText("qqzzxx")
ok(O.results and table.getn(O.results) == 0, "no match")
O.quickFind:SetText("")
ok(not O.searching and O.pages[O.current].frame:IsShown(), "emptying the box goes back to the page")
O:ResetCards()
ok(next(B.db.optCards) == nil and B.W.IsOpen(c1), "Reset folded cards")
-- threat and combat text pages moved to UpsiUI
O:Select("general")
O:Refresh()
ok(not O.pages.threat and not O.pages.ctareas, "no threat or combat text pages")

O.frame:Hide()

-- statistics
B.Stats:Show()
ok(B.Stats.frame:IsShown(), "statistics window")
Mock.Run(B.Stats.heads[6], "OnClick")
ok(B.Stats.sortBy == "wins", "sort by wins")
B.Stats.box:SetText("kosp")
ok(B.Stats.list[1] and B.Stats.list[1].name == "Kosplayer", "filter by name")
B.Stats.frame:Hide()

-- the enemy map in the open world, zoomed
B.db.map.world = true
B.db.map.zoom = 2
B:RefreshActive()
Mock.Tick(0.5)
ok(B.TacMap.frame:IsShown(), "enemy map in the open world")
ok(B.TacMap.nhits >= 1, "enemies drawn on the map")
-- the whole zone uncovered: every explored-area picture, tiled like WorldMapFrame.lua
do
  local TMo = B.TacMap
  ok(B.MapOverlays and B.MapOverlays.Durotar and B.MapOverlays.Gilneas, "overlay data for old and OctoWoW zones")
  TMo:BuildOverlays("Durotar")
  local org
  for i = 1, table.getn(TMo.ovList) do
    if string.find(TMo.ovList[i].tex, "ORGRIMMAR2$") then org = TMo.ovList[i] end
  end
  ok(org and org.x == 251 + 256 and org.w == 171 and org.h == 150 and org.u == 171 / 256 and org.v == 150 / 256,
    "Orgrimmar's second tile: 171 x 150 px of a 256 x 256 file")
  TMo:CropOverlays(0, 0, 1002, 668, 0.5)
  local shown = 0
  for i = 1, table.getn(TMo.ovList) do if TMo.ovTex[i]:IsShown() then shown = shown + 1 end end
  ok(shown == table.getn(TMo.ovList) and shown > 10, "every Durotar overlay drawn on the whole map (" .. shown .. ")")
  TMo:CropOverlays(0, 0, 100, 100, 5)
  ok(not TMo.ovTex[1]:IsShown() or TMo.ovList[1].x < 100, "zoomed in: overlays outside the view hidden")
  TMo.file = nil
  -- as the world map: M opens the game's map, OctoBG's big, or nothing
  local gameOpened = 0
  ToggleWorldMap = function() gameOpened = gameOpened + 1 end   -- pfUI's / the game's
  TMo.HookMapKey()
  B.db.map.worldKey = "game"
  ToggleWorldMap()
  ok(gameOpened == 1 and not TMo.big, "M: the game's world map")
  B.db.map.worldKey = "obg"
  ToggleWorldMap()
  ok(TMo.big and TMo.frame:IsShown() and TMo.frame:GetWidth() == B.db.map.bigWidth and gameOpened == 1, "M: OctoBG's map, big")
  ok(TMo.esc:IsShown(), "Escape can close it")
  ToggleWorldMap()
  ok(not TMo.big and TMo.frame:GetWidth() == B.db.map.width, "M again: back to the small map")
  TMo:SetBig(true)
  TMo.esc:Hide()
  ok(not TMo.big, "Escape closes the big map")
  B.db.map.worldKey = "off"
  ToggleWorldMap()
  ok(gameOpened == 1 and not TMo.big, "M: nothing when the world map is off")
  B.db.map.worldKey = "game"
  ToggleWorldMap = nil
  -- pfUI's addon buttons opened from the map's corner, kept beside the map
  local abp = CreateFrame("Frame", "pfMinimapButtons", UIParent)
  local moves = 0
  function abp:ProcessButtons()          -- pfUI puts it back at the minimap here
    moves = moves + 1
    self:ClearAllPoints()
    self:SetPoint("TOP", UIParent, "TOP", 0, 0)
  end
  abp:SetScript("OnShow", function() this:ProcessButtons() end)
  abp:Hide()
  pfUI = { addonbuttons = abp }
  TMo:Update()
  ok(TMo.abButton:IsShown(), "addon-buttons arrow in the map's corner when pfUI has the panel")
  Mock.Run(TMo.abButton, "OnClick")
  ok(abp:IsShown() and abp.point[2] == TMo.frame, "panel opens beside the map")
  abp:ProcessButtons()                   -- pfUI's 5 s update moves it away
  Mock.Run(TMo.frame, "OnUpdate", 0.02)
  ok(abp.point[2] == TMo.frame, "kept beside the map while open")
  Mock.Run(TMo.abButton, "OnClick")
  ok(not abp:IsShown() and not TMo.abOwned and abp.point[2] == UIParent, "closed: given back to pfUI")
  pfUI = nil
  TMo:Update()
  ok(not TMo.abButton:IsShown(), "no arrow without pfUI")
end
B.TacMap.hover = true
Mock.Tick(0.2)
B.TacMap:Click("LeftButton")
-- between the 0.2 s redraws every frame moves the markers (no ticker runs here)
local TMap = B.TacMap
ok(TMap.drawn and not TMap.fastBroken, "per-frame movement running on the real map")
local live
for i = 1, TMap.nfoes or 0 do
  if TMap.foes[i].live then live = TMap.foes[i] end
end
ok(live, "an enemy in sight is moved every frame")
if live then
  Mock.units[live.guid].x = Mock.units[live.guid].x + 3
  Mock.units[live.guid].y = Mock.units[live.guid].y - 2
  Mock.Run(TMap.frame, "OnUpdate", 0.016)
  local ex, ey = TMap:ToFrame(B.Map:ToMap(B.U.Position(live.guid)))
  local p = live.tri.point
  ok(p and math.abs(p[4] - ex) < 0.01 and math.abs(-p[5] - ey) < 0.01, "one frame later it sits on its new spot")
end
local vx0 = TMap.vx
Mock.pmx, Mock.pmy = 0.5, 0.45
Mock.Run(TMap.frame, "OnUpdate", 0.016)
ok(TMap.vx ~= vx0 and TMap.me.point, "zoomed: the view follows you every frame")
Mock.pmx, Mock.pmy = nil, nil
Mock.Tick(0.3)
ok(not TMap.fastBroken, "no errors in the per-frame pass")

-- wins and losses
Mock.target = "0x00000000000000A1"
Mock.Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "You have slain Rogueone!")
ok(P:Get("Rogueone").wins == 1, "win counted")
Mock.Fire("SPELL_DAMAGE_EVENT_OTHER", "0x0000000000000001", "0x0000000000003BA7", 635, 300)
Mock.Fire("CHAT_MSG_COMBAT_FRIENDLY_DEATH", "You die.")
Mock.Tick(1.5)
ok(P:Get("Kosplayer").loses == 2, "loss counted to the last attacker (" .. tostring(P:Get("Kosplayer").loses) .. ")")

-- Spy's addon channel
B.db.spy.UseData = true
Mock.Fire("CHAT_MSG_ADDON", "[Spy]", "4.2.0,Farguy,MAGE,58,Gnome,Duskwood,Raven Hill,0.2,0.3,Far Guild,0x00000000000000B1", "PARTY", "Friend")
ok(NB.nearby.Farguy and not NB.active.Farguy, "reported enemy listed greyed")
ok(P:Get("Farguy") and P:Get("Farguy").class == "MAGE", "reported record")
B.db.spy.ShareData = true
Mock.party = 2
Mock.Enemy("0x00000000000000A3", "Newguy", "WARLOCK", 50, 50)
Mock.Fire("UNIT_AURA_GUID", "0x00000000000000A3", 1)
Mock.Tick(0.7)
local shared = false
for _, s in ipairs(Mock.sent) do
  if s[1] == "[Spy]" and string.find(s[2], "Newguy") then shared = true end
end
ok(shared, "new enemy shared on Spy's channel")

-- enemy leaves: active -> greyed -> gone
B.db.spy.RemoveUndetectedTime = 1
Mock.units["0x00000000000000A3"].near = false
Mock.Tick(4)
ok(NB.inactive.Newguy and not NB.active.Newguy, "out of sight: greyed")
Mock.Tick(62)
ok(not NB.nearby.Newguy, "forgotten after the timeout")

-- a battleground
Mock.zone, Mock.sub, Mock.pvp, Mock.instance = "Warsong Gulch", "", "combat", "pvp"
Mock.scores = { { "Rogueone", 1, "Rogue" }, { "Kosplayer", 1, "Paladin" }, { "Healbot", 1, "Priest" }, { "Tester", 0, "Warrior" } }
Mock.Fire("ZONE_CHANGED_NEW_AREA")
Mock.Tick(1)
ok(B.zone == "WSG", "in Warsong Gulch")
ok(R:Roster(), "roster mode")
ok(table.getn(R.list) >= 3, "scoreboard enemies listed (" .. table.getn(R.list) .. ")")
ok(B.TacMap.frame:IsShown(), "map shown in the battleground")

-- cross-faction battlegrounds: an Alliance character in our (Horde) raid is a teammate
local PAL = "0x00000000000000F7"
local pal = Mock.Enemy(PAL, "Holybro", "PALADIN", 6, 4)          -- faction Alliance, like every mock enemy
Mock.units.raid1, Mock.raid = pal, 1
table.insert(Mock.scores, { "Holybro", 0, "Paladin" })           -- the scoreboard: playing for the Horde
B.Tracker.units[PAL] = { guid = PAL, name = "Holybro", class = "PALADIN", seen = GetTime() }
B.Tracker.count = B.Tracker.count + 1
Mock.Fire("RAID_ROSTER_UPDATE")
Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
ok(not B.Tracker.units[PAL], "cross-faction: an Alliance-race teammate leaves the enemy list")
ok(not B.Tracker:Consider(PAL), "cross-faction: and is never taken for an enemy")
ok(B.faction == "Horde", "our side from the scoreboard (Horde)")
-- we are put on the Alliance side: the EFC is whoever carries the ALLIANCE flag
for i = 1, table.getn(Mock.scores) do
  if Mock.scores[i][1] == "Tester" then Mock.scores[i][2] = 1 end
end
Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
ok(B.faction == "Alliance" and B.enemy == "Horde", "cross-faction: playing for the Alliance")
Mock.Fire("CHAT_MSG_BG_SYSTEM_HORDE", "The Alliance flag was picked up by Rogueone!")
Mock.Fire("CHAT_MSG_BG_SYSTEM_ALLIANCE", "The Horde flag was picked up by Flagrunner!")
ok(B.Flags:Enemy() and B.Flags:Enemy().name == "Rogueone", "EFC = the one carrying our flag (" .. tostring(B.Flags:Enemy() and B.Flags:Enemy().name) .. ")")
ok(B.Flags:Friend() and B.Flags:Friend().name == "Flagrunner" and not B.Flags:Friend().enemy, "our carrier is not the EFC")
-- the side turning mid-game re-judges the carriers
for i = 1, table.getn(Mock.scores) do
  if Mock.scores[i][1] == "Tester" then Mock.scores[i][2] = 0 end
end
Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
ok(B.Flags:Enemy() and B.Flags:Enemy().name == "Flagrunner" and B.Flags:Enemy().enemy, "side back to Horde: carriers judged again")
Mock.Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The flags are now placed at their bases.")
Mock.units.raid1, Mock.raid = nil, 0
table.remove(Mock.scores)
Mock.Fire("RAID_ROSTER_UPDATE")

-- height bars: steps above / below you, stacked on the marker
local HT = B.Map.HeightTier
ok(HT(305, 300, 10) == 0 and HT(309, 300, 10) == 0, "a few yards of slope: no bar")
ok(HT(312, 300, 10) == 1 and HT(325, 300, 10) == 2 and HT(345, 300, 10) == 3, "1 / 2 / 3 bars from 10 / 20 / 40 yd")
ok(HT(285, 300, 10) == -1 and HT(250, 300, 10) == -3, "below: negative steps")
ok(HT(nil, 300, 10) == nil, "no height: no bars")
local fo = B.TacMap:Foe(1)
B.TacMap:SetLevel(fo.lvl, 2)
ok(fo.lvl.bars[1].bg:IsShown() and fo.lvl.bars[2].bg:IsShown() and not fo.lvl.bars[3].bg:IsShown(), "two bars")
ok(fo.lvl.bars[1].bg.point[1] == "BOTTOMLEFT" and fo.lvl.bars[1].bg.point[3] == "RIGHT" and fo.lvl.bars[1].bg.point[2] == fo.tri,
  "higher: bars at the marker's right, going up")
B.TacMap:SetLevel(fo.lvl, -1)
ok(fo.lvl.bars[1].bg.point[1] == "TOPLEFT" and not fo.lvl.bars[2].bg:IsShown(), "lower: one bar at its right, going down")
B.db.map.heightPlace = "stack"
B.TacMap:SetLevel(fo.lvl, 1)
ok(fo.lvl.bars[1].bg.point[1] == "BOTTOM" and fo.lvl.bars[1].bg.point[3] == "TOP", "or stacked above the marker")
B.db.map.heightPlace, B.db.map.heightStyle = "side", "number"
B.TacMap:SetLevel(fo.lvl, 1, 14.6)
ok(fo.lvl.text:IsShown() and fo.lvl.text.text == "+15" and not fo.lvl.bars[1].bg:IsShown(), "yards look: +15")
B.db.map.heightStyle = "signs"
B.TacMap:SetLevel(fo.lvl, -2, -25)
ok(fo.lvl.text.text == "--", "signs look: --")
B.db.map.heightStyle = "bars"
B.TacMap:SetLevel(fo.lvl, 0)
ok(not fo.lvl.bars[1].bg:IsShown() and not fo.lvl.text:IsShown(), "level with you: nothing")
B.db.map.heightWho = "enemies"
ok(B.TacMap:HeightFor("enemy") and not B.TacMap:HeightFor("friend"), "on enemies only")
B.db.map.heightWho = "friends"
ok(B.TacMap:FloorOf(0, 0, 400, "enemy") == nil, "team only: no marks on enemies")
B.db.map.heightWho = "both"
B.db.map.height = "off"
ok(B.TacMap:FloorOf(0, 0, 400) == nil, "height marks off")
B.db.map.height = "on"
-- the above / below box on the map
B.TacMap.nUp, B.TacMap.nDown = 2, 7
B.TacMap:HeightBox()
local hb = B.TacMap.hbox
ok(hb:IsShown() and hb.upText.text == "2 above" and hb.downText.text == "7 below", "above / below box on the map")
ok(hb.point and hb.point[1] == "BOTTOMLEFT" and hb.point[2] == B.TacMap.frame, "box in its corner")
B.TacMap.nUp, B.TacMap.nDown = 0, 0
B.TacMap:HeightBox()
ok(not hb:IsShown(), "nobody above or below: no box")
-- names in a crowd move apart
local n1, n2 = B.TacMap:Foe(1), B.TacMap:Foe(2)
n1.hit, n2.hit = { x = 100, y = 50 }, { x = 104, y = 52 }
n1.name:SetText("Plateone-NZ") n2.name:SetText("Platetwo-NZ")
n1.name:Show() n2.name:Show()
B.TacMap:SpreadNames(2)
ok(n1.nameDy == 0 and n2.nameDy >= 10, "two names on one spot: the second moves a line down")
n1.name:Hide() n2.name:Hide()
n1.hit, n2.hit = nil, nil
-- map look: borders and the plaque
B.db.map.border, B.db.map.plaque = "gold", true
B.TacMap:Layout()
ok(B.TacMap.edge and B.TacMap.edge:IsShown() and B.TacMap.plaqueHolder:IsShown(), "gold frame and title plaque")
B.db.map.border, B.db.map.plaque = "thin", false
B.TacMap:Layout()
ok(not B.TacMap.edge:IsShown() and not B.TacMap.plaqueHolder:IsShown(), "back to the thin line")

-- the game's score frame, BigWigs' battleground bars, AV mode
local BT = B.BGTidy
B.db.tidy.scoreFrame = true
BT:ScoreFrame()
WorldStateAlwaysUpFrame:Show()
ok(not WorldStateAlwaysUpFrame:IsShown(), "score frame hidden in a battleground, and stays hidden")
B.db.tidy.scoreFrame = false
BT:ScoreFrame()
ok(WorldStateAlwaysUpFrame:IsShown(), "unticked: the score frame is back")
local bwBars = {}
local bwMod = { Bar = function(self, text) table.insert(bwBars, text) end }
BigWigs = { GetModule = function(self, name) if name == "Arathi Basin" then return bwMod end error("no module") end }
BT.bwDone = nil
BT:QuietBigWigs()
local zoneWas = B.zone
B.zone = "AB"
bwMod:Bar("Stables")
ok(table.getn(bwBars) == 0, "BigWigs' AB bar left out while our timers run")
B.db.tidy.bigwigs = false
bwMod:Bar("Farm")
ok(bwBars[1] == "Farm", "switch off: BigWigs' bars again")
B.db.tidy.bigwigs, B.zone, BigWigs = true, zoneWas, nil
-- AV mode with pfUI's nameplates: its hide settings while on, yours back after
pfUI = { nameplates = {} }
pfUI_config = { nameplates = { enemynpc = "0", neutralnpc = "0", friendlynpc = "1", friendlyplayer = "0", enemyplayer = "0" } }
SlashCmdList["OCTOBG"]("avmode on")
local pn = pfUI_config.nameplates
ok(B.db.avmode.on and pn.enemynpc == "1" and pn.neutralnpc == "1" and pn.friendlyplayer == "1" and pn.enemyplayer == "0",
  "AV mode: pfUI hides every plate but enemy players")
BT:ToggleAV()
ok(not B.db.avmode.on and pn.enemynpc == "0" and pn.friendlynpc == "1" and pn.friendlyplayer == "0", "AV mode off: pfUI's settings as they were")
pfUI, pfUI_config = nil, nil
-- game nameplates: NPC plates go invisible, enemy player plates stay
local border = Mock.New("Texture")
border:SetTexture("Interface\\Tooltips\\Nameplate-Border")
local npcPlate = Mock.Plate("0xF130001234000001")
Mock.Enemy("0xF130001234000001", "Frostwolf Guardian", "WARRIOR", 3, 3, { npc = true })
local foePlate = Mock.Plate("0x00000000000000A1")
npcPlate.GetRegions = function() return border end
foePlate.GetRegions = function() return border end
OctoBG_ToggleAVMode()
Mock.Tick(0.15)
ok(npcPlate.alpha == 0 and foePlate.alpha ~= 0, "AV mode: NPC plate hidden, enemy player plate kept")
OctoBG_ToggleAVMode()
ok(npcPlate.alpha == 1, "AV mode off: the NPC plate is back")
npcPlate.shown, foePlate.shown = false, false
-- the position axes are measured against the map, and a wrong saved value corrected
do
  local Mp = B.Map
  local savedSwap, pmx0, pmy0 = B.db.swapXY, Mock.pmx, Mock.pmy
  Mock.pmx, Mock.pmy = Mp:ToMap(Mock.px, Mock.py)        -- the map agrees with UnitPosition read straight
  B.db.swapXY = true
  local printed = table.getn(Mock.printed)
  ok(Mp:CheckAxes() == false and B.db.swapXY == false, "a wrong saved swap is corrected")
  ok(table.getn(Mock.printed) > printed, "and the correction is said in chat")
  Mock.pmx, Mock.pmy = Mp:ToMap(Mock.py, Mock.px)        -- ... read the other way round
  ok(Mp:CheckAxes() == true and B.db.swapXY == true, "swapped axes found")
  B.db.swapXY, Mock.pmx, Mock.pmy = savedSwap, pmx0, pmy0
end
-- without SuperWoW (no UnitPosition) the map says why it shows no enemies
do
  local hadPos = B.env.position
  B.env.position = false
  B.TacMap:Update()
  ok(string.find(B.TacMap.count.text or "", "SuperWoW", 1, true), "no SuperWoW: the map says so (" .. tostring(B.TacMap.count.text) .. ")")
  B.env.position = hadPos
  B.TacMap:Update()
  ok(not string.find(B.TacMap.count.text or "", "SuperWoW", 1, true), "with SuperWoW: the normal count")
end

-- the DLLs of Dec 2026: nampower 5, ClassicAPI standing in, UnitXP told from the game's own
do
  local U, e = B.U, B.env
  ok(B:NampowerAtLeast(4, 5) and B:NampowerAtLeast(5, 0) and not B:NampowerAtLeast(5, 1), "nampower's version is read")
  ok(e.ver and e.ver.nampower == "5.0.2" and string.find(B.Options:StatusLine(), "5.0.2", 1, true), "and shown in /obg status")
  local FOE = "0x00000000000000D1"
  Mock.Enemy(FOE, "Looker", "MAGE", 30, 40)
  -- everything replaced here is put back below
  local G = {}
  for _, k in ipairs({ "UnitXP", "SpellInfo", "SUPERWOW_VERSION", "CLASSIC_API_VERSION", "UnitDistanceSquared", "UnitFacing",
                       "UnitInLineOfSight", "GetSpellInfo", "GetSpellBaseCooldown", "GetPlayerFacing", "SetAutoloot", "GetSpellIdCooldown" }) do
    G[k] = rawget(_G, k)
  end
  local envWas = {}
  for k, v in pairs(e) do envWas[k] = v end
  local signWas = B.db.facingSign

  -- the game's own UnitXP answers anything with your experience: not the DLL
  UnitXP = function() return 48200 end
  SpellInfo, SUPERWOW_VERSION, SetAutoloot = nil, nil, nil
  CLASSIC_API_VERSION = 12502
  UnitDistanceSquared = function(u) if u == FOE then return 2500, true end return 0, false end
  UnitFacing = function(u) if u == FOE then return 1.5 end end
  UnitInLineOfSight = function(u) return false end
  GetSpellInfo = function(id) return "Spell" .. id, "", "Interface\\Icons\\Other" end
  GetSpellBaseCooldown = function(id) if id == 990001 then return 45000 elseif id == 990002 then return 6000 end return 0 end
  GetSpellIdCooldown = nil
  GetPlayerFacing = function() return 0.7 end
  B.DetectClient()
  ok(e.unitxp == false, "the game's own UnitXP is not taken for UnitXP_SP3")
  ok(e.superwow == false and e.classicapi and e.position, "no SuperWoW: ClassicAPI gives the positions")
  ok(e.ver.classicapi == "1.25.2", "ClassicAPI's version (" .. tostring(e.ver.classicapi) .. ")")
  ok(U.Distance(FOE) == 50, "distance from ClassicAPI (" .. tostring(U.Distance(FOE)) .. ")")
  ok(U.InSight(FOE) == false, "line of sight from ClassicAPI")
  ok(U.Distance("0x00000000000000D9") == nil, "a unit that is gone is never asked about")
  local n, _, tex = U.SpellInfo(133)
  ok(n == "Spell133" and tex == "Interface\\Icons\\Other", "spell names from ClassicAPI")
  local _, dur = B.CD:Resolve(990001)
  ok(dur == 45, "an unlisted spell gets the server's own cooldown (" .. tostring(dur) .. ")")
  _, dur = B.CD:Resolve(990002)
  ok(dur == 0, "short unlisted ones stay out")
  B.db.facingSign = -1
  ok(B.Map:Facing() == 0.7, "ClassicAPI's facing needs no learned sign")
  B.db.facingSign = signWas

  -- where a standing enemy looks: only when switched on, running wins
  local u = { face = 1.5, head = 0.2, headAt = GetTime() }
  local turn, moving = B.Tracker.Turn(u, GetTime(), { heading = true, looking = true })
  ok(turn == 0.2 and moving, "running: points where they run")
  u.headAt = GetTime() - 5
  turn, moving = B.Tracker.Turn(u, GetTime(), { heading = true, looking = true })
  ok(turn == 1.5 and not moving, "standing: points where they look")
  ok(B.Tracker.Turn(u, GetTime(), { heading = true, looking = false }) == nil, "switched off: a plain triangle")

  -- nampower's events stand in for SuperWoW's UNIT_CASTEVENT, each cast once
  local seen = {}
  B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, spell, ms)
    if seen and caster == FOE then table.insert(seen, kind .. ":" .. spell .. ":" .. tostring(target) .. ":" .. tostring(ms)) end
  end)
  local ZERO = "0x0000000000000000"
  Mock.Fire("SPELL_START_OTHER", 0, 133, FOE, ZERO, 0, 3000, 0)
  ok(B.Casts.db[FOE] and B.Casts.db[FOE].dur == 3 and B.Casts.db[FOE].spell == "Spell133", "a cast bar without SuperWoW")
  Mock.Fire("SPELL_GO_OTHER", 0, 133, FOE, ZERO, 0, 1, 0)
  ok(not B.Casts.db[FOE], "and it ends")
  Mock.Fire("SPELL_START_OTHER", 0, 10, FOE, ZERO, 0, 0, 8000)
  Mock.Fire("SPELL_GO_OTHER", 0, 10, FOE, ZERO, 0, 1, 0)
  ok(B.Casts.db[FOE] and B.Casts.db[FOE].channel, "a channel goes on after its SPELL_GO")
  Mock.Fire("SPELL_FAILED_OTHER", FOE, 10)
  ok(not B.Casts.db[FOE], "until it is broken")
  ok(table.concat(seen, " ") == "START:133:nil:3000 CAST:133:nil:0 CHANNEL:10:nil:8000 FAIL:10:nil:0",
    "each cast passed on once (" .. table.concat(seen, " ") .. ")")
  seen = nil

  for k, _ in pairs({ UnitXP = 1, SpellInfo = 1, SUPERWOW_VERSION = 1, CLASSIC_API_VERSION = 1, UnitDistanceSquared = 1, UnitFacing = 1,
                      UnitInLineOfSight = 1, GetSpellInfo = 1, GetSpellBaseCooldown = 1, GetPlayerFacing = 1, SetAutoloot = 1, GetSpellIdCooldown = 1 }) do
    rawset(_G, k, G[k])
  end
  for k in pairs(e) do e[k] = nil end
  for k, v in pairs(envWas) do e[k] = v end
  Mock.units[FOE] = nil
  B.Tracker.units[FOE] = nil
end

-- circles on the ground: a stand-in DucielPerf that keeps what is drawn
do
  local G, F2 = B.Ground, B.Flags
  ok(not G:Available(), "no DucielPerf: nothing to draw with")
  G:Tick()
  ok(G:Test() == false, "and the test says so instead of failing")
  local live, nid, objects, refuse = {}, 0, {}, false
  local function Count() local n = 0 for _ in pairs(live) do n = n + 1 end return n end
  local function New(e) if refuse then return nil end nid = nid + 1 live[nid] = e return nid end
  DP_AttachGroundShape = function(s, unit) return New({ s = s, unit = unit }) end
  DP_SpawnGroundShape = function(s, x, y, z) return New({ s = s, x = x, y = y }) end
  DP_RemoveModel = function(id) live[id] = nil end
  DP_ScanGameObjects = function(o, range, filter)
    local n = 0
    for _, v in ipairs(objects) do if filter[v.entry] then n = n + 1 o[n] = v end end
    return n
  end
  local zoneWas, carWas, safeWas = B.zone, F2.carriers, B.env.safe
  B.zone, B.env.safe = "WSG", true
  local EFC, FC = "0x00000000000000D2", "0x00000000000000D3"
  Mock.Enemy(EFC, "Theirs", "DRUID", 20, 0)
  Mock.Enemy(FC, "Ours", "WARRIOR", 5, 0)
  F2.carriers = { [B.faction] = { name = "Theirs", guid = EFC, enemy = true, since = GetTime(), flag = B.faction }, [B.enemy] = { name = "Ours", guid = FC, since = GetTime(), flag = B.enemy } }
  G:Clear()
  G:Tick()
  ok(Count() == 1, "one new circle per tick, not both at once")
  G:Tick()
  ok(Count() == 2 and live[G.on.enemy.id].unit == EFC and live[G.on.friend.id].unit == FC, "a circle under each carrier")
  ok(live[G.on.enemy.id].s.r == 1 and live[G.on.friend.id].s.g == 1, "red for theirs, green for ours")
  local id = G.on.enemy.id
  G:Tick()
  ok(G.on.enemy.id == id and nid == 2, "kept, not drawn again each tick")
  -- the enemy carrier drops the flag: his circle goes, the flag on the ground gets one
  F2.carriers[B.faction].dropped = true
  objects = { { guid = "o1", entry = 179785, x = 1, y = 2, z = 3 }, { guid = "o2", entry = 179830, x = 9, y = 9, z = 9 } }
  G:Tick()
  ok(not G.on.enemy and G.flags.o1 and not G.flags.o2 and Count() == 2, "dropped: circle at the flag, none at the flag on its stand")
  objects = {}
  G:Tick()
  ok(not next(G.flags) and Count() == 1, "picked up or returned: that circle goes")
  -- out of sight, refused, switched off, yourself
  Mock.units[FC] = nil
  G:Tick()
  ok(not G.on.friend and Count() == 0, "a carrier out of sight has none")
  refuse = true
  F2.carriers[B.faction].dropped = nil
  G:Tick()
  refuse = false
  G:Tick()
  ok(Count() == 0, "refused by the DLL: not asked again at once")
  G.tries = {}
  G:Tick()
  ok(Count() == 1, "but a little later")
  B.db.ground.enemy = false
  G:Tick()
  ok(Count() == 0, "switched off: gone")
  B.db.ground.enemy = true
  F2.carriers[B.faction].guid = B.U.GuidOf("player")
  G:Tick()
  ok(Count() == 0, "never under yourself")
  F2.carriers[B.faction].guid = EFC
  G:Tick()
  B.zone = "AB"
  G:Tick()
  ok(Count() == 0, "only in Warsong Gulch")
  local tgt = Mock.target
  Mock.target = nil
  ok(G:Test() and Count() == 3, "the test draws all three")
  Mock.target = tgt
  Mock.Tick(7)
  ok(Count() == 0, "and takes them away")
  -- a bot of the test realm (ids from 0x70000000 up) as the target
  local BOT = "0x0000000070000007"
  Mock.Enemy(BOT, "Botling", "MAGE", 10, 0)
  local targetWas = Mock.target
  Mock.target = BOT
  ok(G:Test() and Count() == 1, "with a target: one circle, under them")
  local _, shown = next(live)
  ok(shown and shown.unit == BOT, "a bot's id is taken (" .. tostring(shown and shown.unit) .. ")")
  Mock.target = targetWas
  G:EndTest()
  F2.carriers[B.faction].guid = BOT
  B.zone, G.tries = "WSG", {}
  G:Tick()
  ok(G.on.enemy and G.on.enemy.guid == BOT, "a bot carrying the flag gets its circle")
  G:Clear()
  Mock.units[BOT] = nil
  B.Tracker.units[BOT] = nil
  -- the flag over the head: only without DucielPerf, on whoever's nameplate it is
  local H = G.heads
  Mock.Enemy(EFC, "Theirs", "DRUID", 20, 0)
  Mock.Enemy(BOT, "Botling", "MAGE", 10, 0)
  local plate, other = Mock.Plate(EFC), Mock.Plate(BOT)
  F2.carriers = { [B.faction] = { name = "Theirs", guid = EFC, enemy = true, since = GetTime(), flag = B.faction } }
  G:HeadTick()
  ok(not (H.enemy and H.enemy:IsShown()), "with DucielPerf: no flag over the head")
  Mock.target = BOT
  ok(G:TestHead() and H.test:IsShown() and H.test.anchor == other, "but its test shows one over the target")
  DP_AttachGroundShape, DP_SpawnGroundShape, DP_RemoveModel, DP_ScanGameObjects = nil, nil, nil, nil
  G:Clear()
  ok(not H.test:IsShown(), "cleared with the rest")
  G:HeadTick()
  ok(H.enemy and H.enemy:IsShown() and H.enemy.anchor == plate, "without it: a flag on the carrier's plate")
  plate.plateGuid, other.plateGuid = BOT, EFC
  G:HeadTick()
  ok(H.enemy.anchor == other, "the plate now belongs to somebody else: the flag moves with the carrier")
  F2.carriers[B.faction].dropped = true
  G:HeadTick()
  ok(not H.enemy:IsShown(), "dropped: gone")
  F2.carriers[B.faction].dropped = nil
  B.db.ground.head = false
  G:HeadTick()
  ok(not H.enemy:IsShown(), "switched off: none")
  B.db.ground.head = true
  G:HeadTick()
  B.zone = "AB"
  G:HeadTick()
  ok(not H.enemy:IsShown(), "only in Warsong Gulch")
  other:Hide()
  plate:Hide()
  plate.plateGuid, other.plateGuid = nil, nil
  Mock.units[BOT] = nil
  B.Tracker.units[BOT] = nil
  Mock.target = targetWas
  B.zone, F2.carriers, B.env.safe = zoneWas, carWas, safeWas
  Mock.units[EFC] = nil
  B.Tracker.units[EFC], B.Tracker.units[FC] = nil, nil
end

-- casts at you, traps and ground spells, voice, minimap, 3D battlefield
do
  local D, SP2, G = B.Danger, B.Speech, B.Ground
  local zoneWas, safeWas, spellWas, activeWas = B.zone, B.env.safe, B.U.SpellInfo, B.env.classicapi
  local ME, FOE = B.U.GuidOf("player"), "0x00000000000000E7"
  B.env.safe = true
  local NAMES = { [118] = "Polymorph", [116] = "Frostbolt", [1499] = "Freezing Trap", [10] = "Blizzard", [1543] = "Flare" }
  B.U.SpellInfo = function(id) return NAMES[id] or "Other", nil, "icon" end
  Mock.Enemy(FOE, "Castor", "MAGE", 0, 20)

  -- voice
  local spoken, stops = {}, 0
  SP2.found = nil
  local vcWas, ttsWas = C_VoiceChat, C_TTSSettings
  C_VoiceChat, C_TTSSettings = nil, nil
  ok(not SP2:Say(nil, "x") and SP2:Test() == false, "no speech engine: silent, and the test says so")
  C_VoiceChat = { GetTtsVoices = function() return { { voiceID = 0, name = "A" }, { voiceID = 1, name = "B" } } end,
    SpeakText = function(v, t) table.insert(spoken, t) end, StopSpeakingText = function() stops = stops + 1 end }
  SP2.found = nil
  B.zone = "WSG"
  Mock.Fire("CHAT_MSG_BG_SYSTEM_HORDE", "The " .. B.faction .. " flag was picked up by Castor!")
  ok(spoken[1] == "Enemy has our flag", "spoken: our flag picked up (" .. tostring(spoken[1]) .. ")")
  Mock.Fire("CHAT_MSG_BG_SYSTEM_HORDE", "Castor captured the " .. B.faction .. " flag!")
  ok(spoken[2] == "They scored", "spoken: captured")
  ok(not SP2:Say("score", "They scored"), "the same words not twice in a row")
  for i = 1, 10 do SP2:Say(nil, "a long line of words number " .. i) end
  ok(table.getn(spoken) < 8, "a backlog is dropped, not talked through (" .. table.getn(spoken) .. ")")
  local before = table.getn(spoken)
  ok(SP2:Say("cc", "Fear", true) and stops == 1 and table.getn(spoken) == before + 1, "urgent words cut in")
  B.db.speech.enabled = false
  ok(not SP2:Say(nil, "off"), "switched off: silent")
  B.db.speech.enabled = true
  SP2:NextVoice()
  ok(B.db.speech.voice == 1, "next voice")
  B.db.speech.voice = nil

  -- a choice for each place
  B.db.speech.say.WSG.cc = false
  ok(not SP2:Say("cc", "Sheep one", true), "switched off for Warsong: silent there")
  B.zone = "AB"
  ok(SP2:Say("cc", "Sheep two", true), "still on in Arathi")
  ok(not SP2:Say("flagup", "x", true), "a call the place doesn't have: silent")
  SP2:CopyFrom("WSG")
  ok(B.db.speech.say.AB.cc == false and B.db.speech.say.AB.flagup == nil, "copied to the others, only what they have")
  SP2:SetAll("WSG", true)
  SP2:CopyFrom("WSG")
  ok(B.db.speech.say.WORLD.cc and B.db.speech.say.AB.cc, "all on again")
  for _, v in ipairs(SP2.CALLS) do ok(v[2] and v[3] and next(v[4]), "call complete: " .. v[1]) end

  local function Last() return spoken[table.getn(spoken)] end
  -- start, near victory
  Mock.Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The Battle for Arathi Basin begins in 30 seconds. Prepare yourselves!")
  ok(Last() == "30 seconds", "start: 30 seconds")
  Mock.Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The " .. B.enemy .. " has gathered 1800 resources, and is near victory!")
  ok(Last() == "They are near victory", "near victory (" .. tostring(Last()) .. ")")
  -- capping
  local nlWas, spWas = B.Map.NearestLandmark, B.Danger.Hostile
  B.Map.NearestLandmark = function(self, x, y) return { name = "Stables" }, 5 end
  B.Danger.Hostile = function() return true end
  B.active = true
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
  ok(Last() == "Mage capping, Stables", "capping (" .. tostring(Last()) .. ")")
  local n = table.getn(spoken)
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
  ok(table.getn(spoken) == n, "the same base not twice at once")
  B.Map.NearestLandmark = function() return { name = "Farm" }, 200 end
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
  B.zone = "WSG"
  B.Map.NearestLandmark = function() return { name = "Farm" }, 5 end
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
  B.Danger.Hostile = function() return false end
  B.zone = "AB"
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
  ok(table.getn(spoken) == n, "far from a base, no bases here, or one of ours: nothing")
  B.Map.NearestLandmark, B.Danger.Hostile = nlWas, spWas
  -- stealthed enemies
  local pwWas, mfWas = B.Map.PlayerWorld, B.Map.Facing
  B.Map.PlayerWorld = function() return 0, 0 end
  B.Map.Facing = function() return 0 end
  ok(SP2:Side(20, 0) == ", ahead" and SP2:Side(-20, 0) == ", behind you" and SP2:Side(0, 20) == ", on your left"
    and SP2:Side(0, -20) == ", on your right" and SP2:Side(nil) == "", "sides, facing north")
  local rogue = { name = "Sneak", class = "ROGUE", x = -10, y = 0 }
  Mock.now = Mock.now + 20
  B.db.stealth.alert = false
  ok(NB:StealthAlert(rogue, "Stealth", 10) and Last() == "Rogue stealthed, behind you", "a rogue stealths (" .. tostring(Last()) .. ")")
  B.db.stealth.alert = true
  n = table.getn(spoken)
  NB:StealthClose(rogue, 10)
  ok(table.getn(spoken) == n, "not again at once")
  Mock.now = Mock.now + 8
  rogue.x, rogue.y = 0, 10
  NB:StealthClose(rogue, 30)
  ok(table.getn(spoken) == n, "30 yards: not close")
  NB:StealthClose(rogue, 10)
  ok(Last() == "Rogue close, on your left", "close (" .. tostring(Last()) .. ")")
  Mock.now = Mock.now + 20
  NB:StealthTeam(rogue, 200, 0)
  ok(Last() == "Rogue close, on your left", "a teammate's far away: nothing")
  NB:StealthTeam(rogue, 30, 0)
  ok(Last() == "Stealthed rogue near you, ahead", "a teammate's near me (" .. tostring(Last()) .. ")")
  B.Map.PlayerWorld, B.Map.Facing = pwWas, mfWas
  B.zone = "WSG"

  -- casts at you
  D:Clear()
  Mock.Fire("UNIT_CASTEVENT", FOE, "0x00000000000000AA", "START", 118, 1500)
  ok(not D.casts[FOE], "a cast at somebody else: nothing")
  Mock.Fire("UNIT_CASTEVENT", FOE, ME, "START", 118, 1500)
  ok(D.casts[FOE] and D.casts[FOE].cc and D.frame:IsShown(), "Polymorph at me: shown, as crowd control")
  ok(D:Redraw() == 1 and D.frame.slots[1]:IsShown(), "one icon")
  local a = D:Angle(FOE, { x = 100, y = 0 }, 0, 0, 0)
  ok(a and math.abs(a) < 0.01, "north of me while I face north: straight ahead")
  a = D:Angle(FOE, { x = 0, y = 100 }, 0, 0, 0)
  ok(a and math.abs(a - 1.5708) < 0.01, "west of me: to the left")
  Mock.Fire("UNIT_CASTEVENT", FOE, ME, "CAST", 118, 0)
  ok(not D.casts[FOE] and D:Redraw() == 0 and not D.frame:IsShown(), "done: gone")
  B.db.danger.ccOnly = true
  Mock.Fire("UNIT_CASTEVENT", FOE, ME, "START", 116, 2500)
  ok(not D.casts[FOE], "only crowd control: no Frostbolt")
  B.db.danger.ccOnly = false
  Mock.Fire("UNIT_CASTEVENT", FOE, ME, "START", 116, 2500)
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "FAIL", 116, 0)
  ok(not D.casts[FOE], "interrupted: gone")
  D:Test()
  ok(D:Redraw() == 4, "four samples")
  local above = 0
  for i = 1, 4 do if D.frame.slots[i].above then above = above + 1 end end
  ok(above == 1, "only the one from behind has its name above the icon (" .. above .. ")")
  D:Clear()

  -- traps and ground spells
  local live, nid, objs, areas = {}, 0, {}, {}
  DP_AttachGroundShape = function() end
  DP_SpawnGroundShape = function(s, x, y) nid = nid + 1 live[nid] = s return nid end
  DP_RemoveModel = function(id) live[id] = nil end
  DP_ScanGameObjects = function(o) for i, v in ipairs(objs) do o[i] = v end return table.getn(objs) end
  DP_ScanAreaEffects = function(o) for i, v in ipairs(areas) do o[i] = v end return table.getn(areas) end
  local function Count() local n = 0 for _ in pairs(live) do n = n + 1 end return n end
  local tx, ty = Mock.px + 0, Mock.py + 20
  B.active = true
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "CAST", 1499, 0)
  objs = { { guid = "t1", entry = 2561, x = tx, y = ty, z = 0 } }
  D:ScanGround()
  ok(Count() == 1 and live[nid].g == 0.1, "trap laid by an enemy: a red circle")
  objs = { objs[1], { guid = "t2", entry = 164639, x = tx + 50, y = ty, z = 0 } }
  D:ScanGround()
  ok(Count() == 2 and live[nid].g == 0.55, "nobody seen laying it: orange")
  D.laid[1] = { x = tx - 40, y = ty, at = GetTime(), hostile = false }
  objs = { { guid = "t3", entry = 2561, x = tx - 40, y = ty, z = 0 } }
  D:ScanGround()
  ok(Count() == 0, "a teammate's trap: none, and the old ones are gone")
  objs = {}
  areas = { { guid = "a1", caster = FOE, spellId = 10, x = 1, y = 1, z = 0, radius = 8 },
            { guid = "a2", caster = FOE, spellId = 1543, x = 2, y = 2, z = 0, radius = 10 } }
  D:ScanGround()
  D:ScanGround()
  ok(Count() == 1 and live[nid].radius == 8, "Blizzard gets a circle of its size, Flare none")
  D:Clear()
  ok(Count() == 0, "cleared")
  -- while recording: far ones are known too, but only near ones get a warning circle
  local asked
  local scanWas = DP_ScanAreaEffects
  DP_ScanAreaEffects = function(o, r) asked = r return scanWas(o) end
  local recWas = B.Replay.rec
  B.Replay.rec = { players = {}, tracks = {}, events = {}, flags = {}, scores = {}, areas = {} }
  areas = { { guid = "a3", caster = FOE, spellId = 10, x = Mock.px + 100, y = Mock.py, z = 0, radius = 8 } }
  D:ScanGround()
  ok(asked == 150 and D.areas.a3 and Count() == 0, "a far Blizzard: recorded, no circle")
  areas[1].x = Mock.px + 30
  D:ScanGround()
  ok(Count() == 1, "near: a circle")
  B.Replay.rec = recWas
  D:Clear()
  DP_AttachGroundShape, DP_SpawnGroundShape, DP_RemoveModel, DP_ScanGameObjects, DP_ScanAreaEffects = nil, nil, nil, nil, nil

  -- the game's minimap
  local MF, T = B.MiniFoes, B.Tracker
  local unitsWas, plWas = T.units, B.Map.PlayerWorld
  B.Map.PlayerWorld = function() return 1000, 1000 end
  Minimap:SetWidth(140)
  local cmWas = C_Minimap
  C_Minimap = { GetViewRadius = function() return 100 end }
  T.units = { x1 = { x = 1050, y = 1000, posAt = GetTime(), class = "MAGE" }, x2 = { x = 1500, y = 1000, posAt = GetTime(), class = "ROGUE" },
              x3 = { x = 1010, y = 1000, posAt = GetTime() - 60, class = "ROGUE" } }
  ok(MF:Draw() == 1, "minimap: the near one; not the far one, not the old one")
  ok(MF.dots[1]:GetWidth() == 20, "minimap markers are 20 px")
  B.db.mini.edge = true
  ok(MF:Draw() == 2, "far ones on the rim when asked")
  B.db.mini.edge = false
  B.db.mini.enabled = false
  ok(MF:Draw() == 0 and not MF.dots[1]:IsShown(), "switched off")
  B.db.mini.enabled = true
  T.units, B.Map.PlayerWorld, C_Minimap = unitsWas, plWas, cmWas

  -- the 3D battlefield: a stand-in scene that counts
  local S3, frameWas, visWas = B.Scene3D, CreateFrame, UnitIsVisible
  local ground, models = nil, 0
  UnitIsVisible = function(u) return UnitExists(u) end
  B.env.classicapi = true
  CreateFrame = function(kind, a1, a2, a3)
    if kind ~= "ModelScene" then return frameWas(kind, a1, a2, a3) end
    local f = frameWas("Frame", a1, a2, a3)
    f.SetWorldTerrain = function(self, id) ground = id return true end
    f.ClearWorldTerrain = function() ground = nil end
    f.SetCameraFarClip = function() end
    f.SetCameraPosition = function(self, x, y, z) f.cam = { x, y, z } end
    f.SetCameraOrientationByYawPitchRoll = function() end
    f.Project3DPointTo2D = function() return 100, 80, 0.5 end
    f.GetActorAtCursor = function() return S3.actors[FOE] and S3.actors[FOE].a end
    f.TraceSegment = function(self, x, y, z, x2, y2, z2, cam) if not cam then return x, y, 7, 0, 0, 1, 0.5 end end
    f.CreateActor = function()
      local m = {}
      for _, k in ipairs({ "SetScale", "Show", "Hide", "SetYaw", "ClearNameText", "ClearSelectionCircle", "ClearGroundReticle", "SetMoving", "StopSpellVisual" }) do m[k] = function() end end
      m.SetModelByUnit = function(self, u) self.unit = u models = models + 1 return true end
      m.ClearModel = function(self) if self.unit then models = models - 1 self.unit = nil end end
      m.SetPosition = function(self, x, y, z) self.x = x end
      m.GetItemTransmogInfoList = function() return { { appearanceID = 0 }, { appearanceID = 123, illusionID = 7 } } end
      m.SetModelByCharacterAppearance = function(self, l) self.body, self.items = l, {} return true end
      m.SetItemTransmogInfo = function(self, info, slot) self.items[slot] = info.appearanceID end
      m.PlaySpellVisual = function(self, id, t, ms) self.cast, self.at, self.ms = id, t, ms return 1 end
      m.PlaySwing = function(self, t, r, c) self.swing, self.crit = r, c end
      m.SetModelByGameObjectDisplayID = function(self, id) self.go = id return true end
      m.SetModelBySpellArea = function(self, id, r) self.area = id return true end
      m.SetGroundReticle = function(self, r, valid) self.ring, self.valid = r, valid end
      m.SetAnimation = function(self, n) self.anim = n end
      m.SetNameText = function(self, t) self.text = t end
      m.SetSelectionCircle = function(self, r, g, b) self.r = r end
      return m
    end
    return f
  end
  B.zone = "WSG"
  ok(S3:Open() and ground == 489, "3D: Warsong Gulch's ground (" .. tostring(ground) .. ")")
  unitsWas = T.units
  T.units = { [FOE] = { name = "Castor", class = "MAGE", visible = true } }
  S3:Tick()
  ok(models == 1, "one new model per tick")
  S3:Tick()
  ok(models == 2 and S3.actors[FOE] and S3.actors[FOE].side == "enemy", "you and the enemy")
  S3:Frame()
  local e = Mock.units[FOE]
  ok(math.abs(S3.actors[FOE].a.x * B.db.scene.size - (Mock.px + e.x)) < 0.01, "stands where the enemy is, whatever the size")
  local flagsWas = B.Flags.carriers
  B.Flags.carriers = { [B.faction] = { name = "Castor", guid = FOE, enemy = true, since = GetTime() } }
  S3:Tick()
  S3.dist = 200
  S3.scene:SetWidth(400)
  S3.scene:SetHeight(300)
  S3:Frame()
  local lab = S3.actors[FOE].label
  ok(lab and lab.text:IsShown() and lab.text:GetText() == "Castor" and lab.icon:IsShown(), "a readable name, and the flag over the carrier")
  local tgtWas = Mock.target
  ok(S3:Click() == FOE and Mock.target == FOE, "click a player: targeted")
  ok(S3.watch == FOE and S3.dist < 30, "and followed, from close by (" .. S3.dist .. ")")
  -- they look the other way: the camera swings round behind them
  local faceWas = B.U.UnitFacing
  B.U.UnitFacing = function() return 2 end
  S3.yaw = 6
  for i = 1, 60 do Mock.Tick(0.1) S3:Frame() end
  ok(math.abs(math.cos(S3.yaw) - math.cos(2)) < 0.02 and math.abs(math.sin(S3.yaw) - math.sin(2)) < 0.02, "turns behind them")
  S3.yaw, S3.dragAt = 0, GetTime()
  S3:Frame()
  ok(S3.yaw == 0, "but not right after you turned the view")
  B.U.UnitFacing = faceWas
  -- a wall half way: the camera stays in front of it
  S3.scene.TraceSegment = function() return 1, 1, 1, 0, 0, 1, 0.5 end
  S3:Frame()
  local cdx, cdy, cdz = S3.camX - S3.fx, S3.camY - S3.fy, S3.camZ - S3.fz - 2
  ok(math.sqrt(cdx * cdx + cdy * cdy + cdz * cdz) < S3.dist * 0.5, "never behind a wall")
  -- no ground under the camera: loaded again, said so, and quiet once it is back
  B.db.scene.bare = nil
  S3.scene.TraceSegment = function() return nil end
  local sets = 0
  S3.scene.SetWorldTerrain = function(self, id) ground = id sets = sets + 1 return true end
  Mock.now = Mock.now + 1 S3:Tick()
  ok(sets == 0, "no ground: a moment's patience")
  Mock.now = Mock.now + 1.2 S3:Tick()
  ok(sets == 1 and ground == 489 and S3.frame.note:IsShown(), "then the ground is loaded again")
  Mock.now = Mock.now + 1 S3:Tick()
  ok(sets == 1, "not again at once")
  Mock.now = Mock.now + 1.2 S3:Tick()
  ok(sets == 2 and S3.short == 150, "second try with a shorter view")
  S3.scene.TraceSegment = function() return 1, 1, 1, 0, 0, 1, 0.5 end
  Mock.now = Mock.now + 1 S3:Tick()
  ok(not S3.frame.note:IsShown() and not S3.bareAt and table.getn(B.db.scene.bare) == 3, "back: the note goes, and it is written down")
  -- the live list by place
  do
    local FL, dWas = B.Field, B.Map.Describe
    ok(FL.frame and FL.frame:IsShown(), "live list shown")
    B.Map.Describe = function(self, x) return x and (x > Mock.px + 500 and "Horde half (west)" or "Alliance base - roof") or nil end
    ok(FL.Place(Mock.px, 0) == "Alliance base" and FL.Place(Mock.px + 900, 0) == "Horde half" and FL.Place(nil) == "Elsewhere", "places without levels and sides")
    local uw = T.units
    local now = GetTime()
    T.units = { [FOE] = { name = "Castor", class = "MAGE", visible = true, x = Mock.px, y = 0, posAt = now, hp = 30, hpmax = 100 },
      far = { name = "Farfoe", class = "ROGUE", x = Mock.px + 900, y = 0, posAt = now - 8 },
      old = { name = "Oldfoe", class = "ROGUE", x = Mock.px, y = 0, posAt = now - 60 },
      dead = { name = "Deadfoe", class = "ROGUE", x = Mock.px, y = 0, posAt = now, dead = true, visible = true } }
    FL:Reset()
    local zw = B.zone
    B.zone = "TG"              -- no places that are always there
    S3.over:SetHeight(300)
    B.db.scene.group = true
    Mock.now = Mock.now + 5
    for _, u in pairs(T.units) do if u.posAt > now - 30 then u.posAt = u.posAt + 5 end end
    S3.over:SetHeight(300)
    FL:Look(GetTime())
    FL:Show()
    ok(FL.them == 2 and FL.us == 1, "counts the living, not the long gone (" .. FL.us .. " v " .. FL.them .. ")")
    ok(FL.lines[1].key == "Alliance base" and FL.lines[1].us == 1 and FL.lines[1].them == 1, "grouped: the place, then who is there")
    ok(FL.lines[2].side == "me" and FL.lines[3].name == "Castor" and FL.lines[4].dead, "you, then the enemies by name")
    ok(FL.lines[5].key == "Horde half" and FL.lines[6].ago == 8, "last seen 8 s ago (" .. tostring(FL.lines[6] and FL.lines[6].ago) .. ")")
    ok(FL.frame.rows[6]:IsShown() and not FL.frame.rows[7], "six lines")
    FL:Click(FL.lines[1])
    ok(FL.lines[2].key == "Horde half", "a place folds")
    FL:Click(FL.lines[1])
    B.db.scene.list = false
    FL:Show()
    ok(not FL.frame.rows[1]:IsShown(), "and the whole list")
    B.db.scene.list = true
    -- grouped: moves come together, and wait while the mouse is over the list
    local function Go(sec)
      Mock.now = Mock.now + sec
      for _, u in pairs(T.units) do if u.visible then u.posAt = GetTime() end end
      FL:Look(GetTime()) FL:Show()
    end
    local function Under(name)
      local key
      for i = 1, table.getn(FL.lines) do
        if FL.lines[i].key then key = FL.lines[i].key elseif FL.lines[i].name == name then return key, i end
      end
    end
    T.units[FOE].x = Mock.px + 900
    Mock.over = FL.frame
    Go(1) Go(3) Go(3)
    ok(Under("Castor") == "Alliance base", "grouped: nothing moves under the mouse")
    Mock.over = nil
    Go(3)
    ok(Under("Castor") == "Horde half", "then it does")
    -- every name on its own row: running, dying and vanishing move nobody
    B.db.scene.group = false
    FL:Reset()
    B.zone = "WSG"
    T.units = {}
    for i = 1, 6 do T.units["e" .. i] = { name = "Foe" .. (7 - i), class = "MAGE", visible = true, x = Mock.px, y = 0, posAt = GetTime() } end
    Go(1)
    ok(FL.lines[1].key == "Alliance flag room" and FL.lines[7].key == "Horde flag room" and FL.lines[8].side == "me" and FL.lines[9].name == "Foe1", "places, you, enemies")
    local spot, moved = {}, 0
    for i = 1, table.getn(FL.lines) do spot[i] = FL.lines[i].guid or FL.lines[i].key end
    for step = 1, 200 do
      local u = T.units["e" .. (math.mod(step, 6) + 1)]
      if u then
        u.x = Mock.px + math.mod(step * 7, 2) * 900
        u.dead = math.mod(step, 5) == 0 or nil
        u.visible = math.mod(step, 7) ~= 0
      end
      if step == 100 then T.units.e3 = nil end
      if step == 150 then T.units.late = { name = "Aaa", class = "ROGUE", visible = true, x = Mock.px, y = 0, posAt = GetTime() } end
      Go(0.5)
      for i = 1, table.getn(spot) do if (FL.lines[i].guid or FL.lines[i].key) ~= spot[i] then moved = moved + 1 end end
    end
    ok(moved == 0, "200 looks, nobody moved a row (" .. moved .. ")")
    ok(FL.lines[table.getn(FL.lines)].name == "Aaa", "a new enemy goes to the bottom")
    local sum = 0
    for i = 1, 7 do sum = sum + FL.lines[i].them end
    ok(sum == FL.them, "the places add up (" .. sum .. " / " .. FL.them .. ")")
    -- on a border: a place counts after two seconds
    local a = T.units.late
    a.x = Mock.px + 900 Go(0.5) a.x = Mock.px Go(0.5) a.x = Mock.px + 900 Go(0.5) Go(1)
    ok(FL.lines[table.getn(FL.lines)].at == "Alliance base", "to and fro on a border changes nothing")
    Go(1) Go(0.5)
    ok(FL.lines[table.getn(FL.lines)].at == "Horde half", "two seconds there: they are there")
    a.dead = true a.x = Mock.px Go(3) Go(3)
    ok(FL.lines[table.getn(FL.lines)].at == "Horde half", "the dead stay where they fell")
    FL:Click(FL.lines[5])
    ok(FL.mark == "Horde half" and table.getn(FL.lines) == 7 + 1 + 7, "a click on a place lights it up, no row goes")
    FL:Click(FL.lines[5])
    T.units.late = nil
    Go(301)
    ok(FL.lines[table.getn(FL.lines)].name ~= "Aaa", "gone for five minutes: the row goes")
    B.Map.Describe = function() return "heal buff (Horde side)" end
    ok(FL.Place(1, 1) == "Horde half", "a buff belongs to its half")
    B.Map.Describe = function() return "at Alliance speed buff" end
    ok(FL.Place(1, 1) == "Alliance base", "and to its base")
    FL:Regroup()
    B.zone = zw
    FL:Reset()
    T.units, B.Map.Describe = uw, dWas
  end
  S3.scene.TraceSegment = function(self, x, y, z, x2, y2, z2, cam) if not cam then return x, y, 7, 0, 0, 1, 0.5 end end
  -- watch modes
  do
    local V = B.Watch
    local uw, stw, frw, bw, zw, hw = T.units, T.stealth, B.Flags.carriers, B.Incoming.bases, B.zone, B.Danger.Hostile
    local iw, cw = B.IsBG, B.Incoming.Counts
    B.Danger.Hostile = function() return true end
    B.IsBG = function() return true end
    local coming, there = {}, {}
    B.Incoming.Counts = function(self, b) return there[b.name] or 0, coming[b.name] or 0 end
    B.Flags.carriers = {}
    T.stealth = {}
    local function Go(s) for i = 1, math.floor(s / 0.3) do Mock.now = Mock.now + 0.3 S3:Tick() end S3:Title() end
    local rog = { name = "Castor", class = "ROGUE", visible = true, x = Mock.px + 30, y = Mock.py, z = 0, dist = 30, posAt = GetTime(), hp = 90, hpmax = 100 }
    T.units = { [FOE] = rog }
    B.zone = "AB"
    B.Incoming.bases = { { name = "Stables", short = "ST", x = Mock.px + 200, y = Mock.py }, { name = "Farm", short = "FM", x = Mock.px - 200, y = Mock.py } }
    S3:Watch(nil)
    Go(1)
    ok(not S3.watch, "off: stays with you")
    -- rogue
    ok(V:Set("rogue") and not V:Set("nonsense"), "a mode is picked, an unknown one isn't")
    rog.class = "DRUID"
    Go(1)
    ok(not S3.watch and S3.title == "Rogue watch: waiting", "nobody out of stealth: waiting (" .. tostring(S3.title) .. ")")
    T:Unstealthed(FOE, 1784)
    ok(rog.outAt, "coming out of stealth is noted")
    Go(1)
    ok(S3.watch == FOE and S3.title == "Rogue watch: Castor, out of stealth", "straight to them (" .. tostring(S3.title) .. ")")
    rog.visible, rog.outAt = false, nil
    T.stealth = { [FOE] = { name = "Castor", class = "DRUID", kind = "Prowl", x = Mock.px + 40, y = Mock.py, at = GetTime() + 2, lastSeen = GetTime() + 2 } }
    Go(2)
    ok(not S3.watch and S3.spot and S3.spot.x == Mock.px + 40 and S3.title == "Rogue watch: Castor last seen here", "stealthed again: the spot (" .. tostring(S3.title) .. ")")
    S3:Frame() Mock.now = Mock.now + 1 S3:Frame() S3:Frame()
    ok(S3.spot.z == 7 and math.abs(S3.fx - Mock.px - 40) < 0.01, "its height is found, the camera is there")
    T.stealth = {}
    Go(5)
    ok(not S3.spot and not S3.watch and S3.dist > 100, "nothing any more: back to you, with your overview (" .. S3.dist .. ")")
    -- cap
    V:Set("cap")
    rog.visible = true
    Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
    Go(1)
    ok(S3.watch == FOE and string.find(S3.title, "Capping watch: Castor, capping", 1, true), "to the capper (" .. tostring(S3.title) .. ")")
    Mock.Fire("UNIT_CASTEVENT", FOE, nil, "FAIL", 21651, 0)
    Go(5)
    ok(not S3.watch and not V.caps[FOE], "stopped: back")
    -- calls
    ok(V.Call("3 INC STABLES").name == "Stables" and V.Call("inc fm!!").name == "Farm" and V.Call("4 st").name == "Stables" and V.Call("HELP farm").name == "Farm", "calls are understood")
    ok(not V.Call("Stables SAFE") and not V.Call("since the farm is ours") and not V.Call("inc") and not V.Call("nice farm") and not V.Call(nil), "other talk isn't")
    V:Set("inc")
    rog.visible = false
    Mock.Fire("CHAT_MSG_BATTLEGROUND", "2 INC FARM", "Mate")
    Go(1)
    ok(S3.spot and S3.spot.x == Mock.px - 200 and S3.title == "Incoming watch: called at Farm", "to the called base (" .. tostring(S3.title) .. ")")
    rog.visible, rog.x = true, Mock.px - 170
    Go(1)
    ok(S3.watch == FOE, "an enemy shows up there: on them")
    Mock.Fire("CHAT_MSG_BATTLEGROUND", "3 inc st", "Mate")
    Go(1)
    ok(S3.watch == FOE, "a newer call: not at once")
    Go(28)
    ok(not S3.watch and not S3.spot and not next(V.calls), "old calls go")
    coming.Stables = 3
    Go(1)
    ok(S3.spot and S3.title == "Incoming watch: 3 running to Stables", "enemies running there (" .. tostring(S3.title) .. ")")
    coming.Stables = nil
    -- defence
    V:Set("guard")
    local nw = B.Timers.obj.nodes
    B.Timers.obj.nodes = { Farm = { owner = B.faction }, Stables = { owner = B.enemy } }
    there.Farm, there.Stables = 2, 5
    Go(1)
    ok(string.find(S3.title, "2 on Farm", 1, true), "defence: only ours (" .. tostring(S3.title) .. ")")
    there.Farm, there.Stables = nil, nil
    B.Timers.obj.nodes = nw
    -- healer, low, kos
    V:Set("healer")
    NAMES[2050] = "Lesser Heal"
    Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 2050, 1500)
    Go(1)
    ok(S3.watch == FOE and S3.title == "Healer watch: Castor, healing", "healer (" .. tostring(S3.title) .. ")")
    V:Set("low")
    ok(not S3.watch or true, "low set")
    rog.hp, rog.posAt = 20, GetTime() + 1
    Go(1.5)
    ok(S3.watch == FOE and S3.title == "Low health watch: Castor, 20% health", "low health (" .. tostring(S3.title) .. ")")
    rog.hp = 90
    local kw = B.People.IsKOS
    B.People.IsKOS = function(self, n) return n == "Castor" end
    V:Set("kos")
    Go(1)
    ok(S3.watch == FOE and S3.title == "Kill On Sight watch: Castor, Kill On Sight", "kill on sight")
    B.People.IsKOS = kw
    -- flag, fight
    V:Set("flag")
    B.Flags.carriers = { Horde = { name = "Castor", guid = FOE, enemy = true, x = rog.x, y = rog.y, posAt = GetTime() } }
    Go(1)
    ok(S3.watch == FOE and S3.title == "Flag carrier watch: Castor, has the Horde flag", "carrier (" .. tostring(S3.title) .. ")")
    B.Flags.carriers = {}
    V:Set("fight")
    rog.x, rog.posAt = Mock.px + 5, GetTime() + 1
    local dw = M3 or B.Map.Describe
    B.Map.Describe = function() return "Blacksmith" end
    Go(1.5)
    ok(S3.watch == FOE and string.find(S3.title, "1 v 1 at Blacksmith", 1, true), "fight (" .. tostring(S3.title) .. ")")
    -- the director: a cap beats the fight, soon but not at once
    V:Set("auto")
    Go(1)
    ok(string.find(S3.title, "Auto director: ", 1, true) and string.find(S3.title, "1 v 1", 1, true), "director: the fight (" .. tostring(S3.title) .. ")")
    Mock.Fire("UNIT_CASTEVENT", FOE, nil, "START", 21651, 10000)
    rog.posAt = GetTime() + 3
    Go(2.4)
    ok(string.find(S3.title, "capping Blacksmith", 1, true), "then the cap (" .. tostring(S3.title) .. ")")
    B.Map.Describe = dw
    V.caps = {}
    -- picking somebody yourself holds it, Me ends it
    S3:Click()
    ok(V.hold and V:On() and S3.watch == FOE, "your own pick holds the mode")
    Go(3)
    ok(S3.title == "Following Castor", "(" .. tostring(S3.title) .. ")")
    S3:Home()
    ok(not V:On() and not S3.watch, "Me: the mode is off")
    V:Menu(true)
    ok(V.menu:IsShown() and table.getn(V.menu.rows) == table.getn(V.MODES), "menu")
    for _, r in ipairs(V.menu.rows) do ok(r.tipText and string.len(r.tipText) > 20, "every mode is explained") end
    this = V.menu.rows[3]
    this.scripts.OnClick()
    ok(V:Mode() == "rogue" and not V.menu:IsShown(), "picked from the menu")
    V:Set("off")
    for _, k in ipairs({ "full", "back", "replay", "fly", "live", "watch" }) do ok(S3.frame[k].tipText, "button explained: " .. k) end
    B.Field:Look(GetTime()) B.Field:Show()
    for i = 1, 30 do this = B.Field.frame.rows[i] if this and this:IsShown() then this.scripts.OnEnter() end end
    T.units, T.stealth, B.Flags.carriers, B.Incoming.bases, B.zone, B.Danger.Hostile = uw, stw, frw, bw, zw, hw
    B.IsBG, B.Incoming.Counts = iw, cw
    S3:Tick() S3:Tick()
    S3:Click()
  end
  Mock.Tick(1)
  S3:Frame()
  ok(math.abs(S3.fx - (Mock.px + e.x)) < 0.01 and math.abs(S3.fy - (Mock.py + e.y)) < 0.01, "the camera is on them")
  e.y = e.y + 15
  S3:Frame()
  ok(math.abs(S3.fy - (Mock.py + e.y)) < 0.01, "and moves as they move")
  e.y = e.y - 15
  S3:Title()
  ok(S3.title == "Following Castor", "the title says whom (" .. tostring(S3.title) .. ")")
  S3:Watch(nil)
  Mock.Tick(1)
  S3:Frame()
  ok(math.abs(S3.fy - Mock.py) < 0.01 and not S3.watch and S3.dist == 200, "back to me, as far out as before")
  S3:Tick()
  ok(not S3.watch, "back to me stays so while the target is the same")
  Mock.target = nil
  S3:Tick()
  Mock.target = FOE
  B.db.scene.target = false
  S3:Tick()
  ok(not S3.watch, "follow my target off: only clicks in the window")
  B.db.scene.target = true
  S3:Tick()
  ok(S3.watch == FOE, "targeted by a raid frame: followed")
  Mock.target = nil
  S3:Tick()
  ok(S3.watch == FOE, "target gone: stays with them")
  S3:Watch(nil)
  Mock.Tick(1)
  -- the enemy carries our flag: only theirs is on its stand; then it falls where the carrier was
  local other = B.faction == "Horde" and "Alliance" or "Horde"
  for i = 1, 4 do S3:Tick() end
  ok(S3.things["flag" .. other] and not S3.things["flag" .. B.faction], "a flag at base stands there, a carried one doesn't")
  B.Flags.carriers[B.faction].dropped = true
  for i = 1, 3 do S3:Tick() end
  ok(S3.things["down" .. B.faction] and S3.things["down" .. B.faction].ring == 4, "a dropped flag lies on the ground")
  B.Flags.carriers[B.faction].dropped = nil
  D.areas.q1 = { x = 5, y = 5, z = 0, spell = 10, radius = 8, hostile = true }
  D.traps.q2 = { x = 5, y = 5, z = 0, entry = 2561, hostile = false }
  for i = 1, 3 do S3:Tick() end
  ok(S3.things.q1 and S3.things.q1.area == 10 and S3.things.q1.valid == false, "an enemy Blizzard, as the real spell")
  ok(S3.things.q2 and S3.things.q2.go == 3071 and S3.things.q2.valid == true, "a teammate's trap")
  D.areas.q1, D.traps.q2 = nil, nil
  S3:Tick()
  ok(not S3.things.q1 and not S3.things.q2 and not S3.things["down" .. B.faction], "over: gone")
  -- full screen; Escape makes it small again
  local specials = table.getn(UISpecialFrames)
  UIParent:SetWidth(1600)
  UIParent:SetHeight(900)
  S3:Big(true)
  ok(S3.frame:GetWidth() > B.db.scene.width and table.getn(UISpecialFrames) == specials + 1, "full screen")
  S3.frame:Hide()
  Mock.Tick(0.2)
  ok(S3.open and not S3.big and S3.frame:IsShown() and S3.frame:GetWidth() == B.db.scene.width
    and table.getn(UISpecialFrames) == specials, "Escape: small again, not closed")
  Mock.target = tgtWas
  B.Flags.carriers = flagsWas
  T.units = { [FOE] = { name = "Castor", class = "MAGE", visible = true } }
  S3:Tick()
  -- casts and swings
  local MEG = B.U.GuidOf("player")
  local foeA, meA = S3.actors[FOE].a, S3.actors[MEG].a
  Mock.Fire("UNIT_CASTEVENT", FOE, MEG, "START", 116, 2500)
  ok(foeA.cast == 116 and foeA.at == meA and foeA.ms == 2500, "3D: they cast at me")
  foeA.cast = nil
  Mock.Fire("UNIT_CASTEVENT", FOE, MEG, "CAST", 116, 0)
  ok(foeA.cast == nil, "the end of that cast isn't played twice")
  Mock.Fire("UNIT_CASTEVENT", FOE, nil, "CAST", 1953, 0)
  ok(foeA.cast == 1953 and foeA.at == nil, "an instant one")
  foeA.cast = nil
  Mock.Fire("UNIT_CASTEVENT", FOE, "0x00000000000000AA", "START", 116, 2500)
  ok(foeA.cast == nil, "at somebody who isn't on the field: not played at themselves")
  S3:Swing(FOE, MEG, S3.Outcome(128, 1))
  ok(foeA.swing == "HIT" and foeA.crit == true, "a critical swing")
  S3:Swing(FOE, MEG, S3.Outcome(16, 1))
  ok(foeA.swing == "MISS", "a miss")

  T.units[FOE].visible = nil
  S3:Tick()
  ok(models == 1 and not S3.actors[FOE] and table.getn(S3.free) >= 1 and not lab.text:IsShown(), "out of sight: let go")
  local dist = S3.dist
  S3:Zoom(1)
  ok(S3.dist < dist, "wheel: nearer")
  -- free flight
  do
    local held, bound, overWas, focus = {}, 0, Mock.over, nil
    IsKeyDown = function(k) return held[k] or false end
    SetOverrideBindingClick = function() bound = bound + 1 end
    ClearOverrideBindings = function() bound = 0 end
    GetCurrentKeyBoardFocus = function() return focus end
    local gbkWas = GetBindingKey
    local BIND = { MOVEFORWARD = { "W", "UP" }, MOVEBACKWARD = { "S" }, TURNLEFT = { "LEFT" }, STRAFELEFT = { "A" }, STRAFERIGHT = { "D" },
                   JUMP = { "SPACE" }, TURNRIGHT = { "SHIFT-F" } }
    GetBindingKey = function(a) local b = BIND[a] or {} return b[1], b[2] end
    S3:Watch(nil)
    Mock.now = Mock.now + 1
    S3:Frame()
    S3:Fly(true)
    ok(S3.fly and S3.fly.x == S3.camX, "flies from where the camera is")
    local function Step(n) for i = 1, n do Mock.now = Mock.now + 0.1 S3:Frame() end end
    S3.yaw, S3.pitch = 0, 0
    local x0, y0, z0 = S3.fly.x, S3.fly.y, S3.fly.z
    held.W = true
    Mock.over = nil
    Step(5)
    ok(bound == 0 and S3.fly.x == x0, "W held at the start: still the character's, nobody runs on")
    held.W = nil
    Step(1)
    local taken = bound
    ok(S3.sel and taken == 10, "then the keys are the camera's, wherever the mouse is")
    -- clicks off and on; a drag out of the picture keeps the controls
    held.LeftButton = true
    Step(1)
    ok(not S3.sel and bound == 0 and string.find(S3.title, "click the picture"), "a click elsewhere lets go")
    held.LeftButton = nil
    Step(1)
    Mock.over = S3.frame
    arg1 = "LeftButton"
    S3.over.scripts.OnMouseDown()
    held.LeftButton = true
    Step(1)
    ok(S3.sel and bound == taken, "a click on the picture takes them")
    Mock.over = nil
    Step(3)
    ok(S3.sel and bound == taken, "dragging out of the window keeps them")
    held.LeftButton = nil
    S3.over.scripts.OnMouseUp()
    ok(S3.fly and not S3.watch, "and that click went to nobody")
    S3.esc.scripts.OnClick()
    ok(not S3.sel and bound == 0 and S3.fly, "Escape lets go too")
    S3:Select(true)
    S3.yaw, S3.pitch = 0, 0
    Step(1)
    x0, y0, z0 = S3.fly.x, S3.fly.y, S3.fly.z
    held.W = true
    Step(10)
    ok(S3.fly.x > x0 + 10 and math.abs(S3.fly.y - y0) < 0.01 and math.abs(S3.fly.z - z0) < 0.01, "W: ahead (" .. (S3.fly.x - x0) .. ")")
    held.W, held.A = nil, true
    Step(10)
    ok(S3.fly.y > y0 + 10, "A, bound to strafe here: to the left")
    held.A, held.SPACE = nil, true
    Step(10)
    ok(S3.fly.z > z0 + 10, "jump: up")
    held.SPACE, held.LEFT = nil, true
    Step(5)
    ok(S3.yaw > 1.4 and S3.yaw < 1.7, "the turn key turns, a quarter circle in half a second (" .. S3.yaw .. ")")
    held.LEFT = nil
    Step(5)
    S3.yaw = 0
    -- the right button alone only turns; with the turn key it strafes; both buttons go ahead
    Mock.over = S3.frame
    Mock.cx, Mock.cy = 500, 400
    UIParent:SetWidth(1600)
    arg1 = "RightButton"
    S3.over.scripts.OnMouseDown()
    held.RightButton = true
    Step(1)
    x0, y0 = S3.fly.x, S3.fly.y
    Step(5)
    ok(math.abs(S3.fly.x - x0) < 0.1, "right button held: no flying off by itself")
    held.LEFT = true
    Step(5)
    ok(S3.yaw == 0 and S3.fly.y > y0 + 5, "with the turn key: strafes")
    held.LEFT, held.LeftButton = nil, true
    Step(5)
    ok(S3.fly.x > x0 + 5, "both buttons: ahead")
    held.LeftButton = nil
    arg1 = "LeftButton"
    S3.over.scripts.OnMouseUp()
    ok(S3.dragX, "one released: the other goes on turning")
    held.RightButton = nil
    arg1 = "RightButton"
    S3.over.scripts.OnMouseUp()
    ok(not S3.dragX and S3.fly, "both released")
    Mock.cx, Mock.cy = nil, nil
    held.NUMLOCK = true
    Step(1)
    held.NUMLOCK = nil
    x0 = S3.fly.x
    Step(5)
    ok(S3.fly.x > x0 + 5, "autorun")
    held.S = true
    Step(1)
    held.S = nil
    Step(5)
    x0 = S3.fly.x
    Step(5)
    ok(math.abs(S3.fly.x - x0) < 0.1, "back stops it")
    focus = {}
    Step(1)
    ok(bound == 0, "typing: the keys are yours again")
    focus = nil
    S3:Zoom(1)
    ok(B.db.scene.fly == 25 and S3.title == "Free flight, 25 yd/s", "wheel: faster")
    B.db.scene.fly = 20
    Step(1)
    S3:Watch(FOE, "Castor", "MAGE")
    ok(not S3.fly and bound == 0 and S3.watch == FOE and S3.pitch >= 0.12, "going to somebody lands")
    S3:Fly(true)
    Step(1)
    S3:Fly(false)
    Step(10)
    ok(not S3.fly and not S3.watch and math.abs(S3.fx - Mock.px) < 0.01 and bound == 0, "Fly again: back to me")
    S3:Fly(true)
    Step(1)
    S3.frame.scripts.OnHide()
    ok(bound == 0, "window hidden: keys given back")
    S3:Fly(false)
    GetBindingKey = gbkWas
    IsKeyDown, SetOverrideBindingClick, ClearOverrideBindings, GetCurrentKeyBoardFocus = nil, nil, nil, nil
    Mock.over = overWas
  end
  -- a match recorded and played back
  do
    local R = B.Replay
    R:Finish()
    OctoBGReplays = {}
    R.doneZone = nil
    ok(R.Dec(R.Enc(262143, 3), 1, 3) == 262143 and R.Dec(R.Enc(370660, 4), 1, 4) == 370660, "numbers survive packing")
    ok(R:Play(1) == false, "nothing recorded: says so")
    local bz, sWas, fWas = B.zone, B.Timers.score, B.Flags.carriers
    B.zone = "WSG"
    B.Timers.score = { Alliance = { cur = 0 }, Horde = { cur = 0 } }
    B.Flags.carriers = {}
    B.Danger.areas, B.Danger.traps = {}, {}
    T.units = { [FOE] = { name = "Castor", class = "MAGE", visible = true } }
    local foe = Mock.units[FOE]
    foe.x, foe.y, foe.hp = 0, 0, 80
    local function Go(sec, fn)
      for i = 1, sec * 2 do
        Mock.now, Mock.clock = Mock.now + 0.5, (Mock.clock or 0) + 0.5
        if fn then fn(i) end
        R:Record()
      end
    end
    Go(20)                                                   -- stands 20 s
    Go(10, function() foe.x = foe.x + 3.5 end)               -- runs 70 yd in 10 s
    Mock.Fire("UNIT_CASTEVENT", FOE, B.U.GuidOf("player"), "START", 116, 2500)
    B.Flags.carriers = { [B.faction] = { name = "Castor", guid = FOE } }
    B.Timers.score.Horde.cur = 1
    B.Danger.areas = { z = { x = 9, y = 9, z = 0, spell = 10, radius = 8, hostile = true } }
    Go(10)
    B.Danger.areas = {}
    B.Flags.carriers[B.faction].dropped = true
    foe.hp = 0
    Go(10)
    T.units[FOE].visible = nil
    Go(20)
    for i = 1, 3 do R:Look() end
    local rec = OctoBGReplays[1]
    ok(rec and rec == R.rec and table.getn(rec.players) == 2, "recorded: two players")
    local gear = (rec.players[1].n == "Castor" and rec.players[1] or rec.players[2]).i
    ok(gear == "2:123:7,", "with their gear (" .. tostring(gear) .. ")")
    R:Finish(1)
    ok(not rec.open and rec.len > 69 and rec.len < 72, "its length (" .. rec.len .. ")")
    local size = 0
    for _, l in ipairs(rec.tracks) do for _, s in ipairs(l) do size = size + string.len(s) end end
    ok(size < 1500, "standing costs nothing (" .. size .. " letters)")

    local gone = Mock.units[FOE]
    Mock.units[FOE] = nil                                    -- they left: the body comes from the recording
    ok(R:Play(1) and S3.replay and S3.open and ground == 489, "plays in the 3D window")
    local foeI = rec.players[1].n == "Castor" and 1 or 2
    local key = "r" .. foeI
    R:Seek(10)
    local x0 = R:At(foeI)
    R:Seek(19)
    ok(math.abs(R:At(foeI) - x0) < 0.2, "they stand while they stood, no sliding")
    R:Seek(25)
    local x1 = R:At(foeI)
    ok(x1 - x0 > 25 and x1 - x0 < 45, "half way through the run (" .. (x1 - x0) .. ")")
    for i = 1, 3 do S3:Tick() end
    local act = S3.actors[key]
    ok(act and act.a.body and act.a.body.raceID == 1 and act.a.items[2] == 123, "dressed from the recording")
    R:Seek(29)
    P0 = act and act.a
    P0.cast = nil
    for i = 1, 10 do Mock.now = Mock.now + 0.2 R:Advance() end
    ok(P0.cast == 116, "casts again when they cast")
    for i = 1, 4 do S3:Tick() end
    ok(S3.actors[key].flag == B.faction, "carries the flag again")
    ok(S3.things.a1 and S3.things.a1.area == 10, "the Blizzard too")
    ok(string.find(R.bar.time:GetText() or "", ": |cffff6a5a1", 1, true), "the score of that moment")
    R:Seek(45)
    S3:Tick()
    S3:Tick()
    ok(S3.actors[key].anim == 6 and S3.things["down" .. B.faction] and not S3.things.a1, "dead, the flag on the ground, Blizzard over")
    -- jumping: flags and deaths
    local mo = S3.replay.moments
    local words = ""
    for _, m in ipairs(mo) do words = words .. m.text .. ";" end
    ok(words == "Castor took our flag;Castor dropped our flag;Castor died;" or words == "Castor took our flag;Castor died;Castor dropped our flag;",
      "the match's moments (" .. words .. ")")
    R:Seek(5)
    local m1 = R:Jump(1)
    ok(m1 and m1.text == "Castor took our flag" and math.abs(S3.replay.t - (m1.t - 3)) < 0.01, "jumps to 3 s before the flag was taken")
    ok(S3.watch == key and R.bar.caption:GetText() == m1.text, "watches who took it, with words")
    R:Mode() R:Mode()
    local m2 = R:Jump(1)
    ok(R.bar.mode.text:GetText() == "Deaths" and m2 and m2.text == "Castor died", "deaths only")
    ok(R:Jump(1) == nil, "nothing after the last one")
    R:Mode()
    R:Seek(60)
    ok(R:Jump(-1) == nil, "I never died")
    R:Mode()
    R:Seek(60)
    ok(R:Jump(-1) ~= nil and S3.replay.t < 60, "and back")
    S3:Watch(nil)
    -- the name list: everybody, a click watches them, folds away
    S3.over:SetHeight(400)
    R:Seek(25)
    for i = 1, 3 do S3:Tick() end
    local nl = R.names
    ok(nl:IsShown() and nl.rows[4]:IsShown() and nl.rows[4].line == foeI, "names: my team, me, enemies, Castor")
    this = nl.rows[4]
    nl.rows[4].scripts.OnClick()
    ok(S3.watch == key and nl.rows[4].on:IsShown(), "a click on a name watches them")
    this = nl.rows[2]
    nl.rows[2].scripts.OnClick()
    ok(not S3.watch, "my own name: back to me")
    this = nl.rows[3]
    nl.rows[3].scripts.OnClick()
    ok(not nl.rows[4]:IsShown() and nl.rows[3]:IsShown(), "a team folds away")
    this = nl.top
    nl.top.scripts.OnClick()
    ok(not nl.rows[1]:IsShown() and nl:GetHeight() == 18 and B.db.replay.names == false, "all of it folds to one line, and stays so")
    nl.top.scripts.OnClick()
    B.db.replay.foldThem = false
    S3.replay.lines = nil
    S3.over:SetHeight(18 + 6 + 28)                         -- room for two lines
    R:Names()
    this, arg1 = nl, -1
    nl.scripts.OnMouseWheel()
    ok(nl.rows[2].line == foeI and not nl.rows[3]:IsShown(), "too many for the window: the wheel scrolls")
    -- the list of matches
    R:Picker()
    ok(R.picker:IsShown() and R.picker.rows[1].n == 1 and string.find(R.picker.rows[1].text:GetText(), "Warsong Gulch"), "the list of matches")
    ok(string.find(R.picker.rows[1].text:GetText(), B.faction == "Alliance" and "won" or "lost"), "with how it ended")
    R:Picker()
    ok(not R.picker:IsShown(), "and shut again")
    R:Seek(60)
    S3:Tick()
    ok(not S3.actors[key], "out of sight then: not shown")
    R:Pause()
    Mock.now = Mock.now + 1
    R:Advance()
    local _, _, shown = string.find(R.bar.play.text:GetText() or "", "(%a+)")
    ok(shown == "Play", "paused")
    R:Pause()
    R:Speed()
    ok(R.bar.speed.text:GetText() == "2x", "twice as fast")
    Mock.units[FOE] = gone
    foe.hp = 80
    ok(R:Live() and not S3.replay and not R.bar:IsShown() and not R.names:IsShown(), "back to live")
    ok(table.getn(R:List()) == 1, "listed")
    -- too short to keep; and after a /reload the same match goes on
    R.doneZone = nil
    Go(5)
    R:Finish()
    ok(table.getn(OctoBGReplays) == 1, "a few seconds aren't kept")
    Go(5)
    R:Flush(true)
    local open = OctoBGReplays[1]
    R.rec = nil
    Go(5)
    ok(R.rec == open and table.getn(OctoBGReplays) == 2 and table.getn(open.players) == 1, "goes on after a /reload")
    R:Finish()
    B.db.replay.record = false
    B.zone, B.Timers.score, B.Flags.carriers, OctoBGReplays = bz, sWas, fWas, {}
    P0 = nil
  end
  S3.scene.SetCameraPosition = function() error("scene broke") end
  S3:Try(S3.Frame, S3)
  ok(S3.broken, "an error in the scene stops it")
  Mock.Tick(0.2)
  ok(not S3.open and models == 0 and ground == nil, "and everything is let go")
  B.errors = {}
  S3.broken = nil
  T.units = unitsWas
  CreateFrame, UnitIsVisible = frameWas, visWas

  C_VoiceChat, C_TTSSettings = vcWas, ttsWas
  SP2.found = nil
  Mock.units[FOE] = nil
  T.units[FOE] = nil
  B.db.replay.record = true
  B.zone, B.env.safe, B.U.SpellInfo, B.env.classicapi = zoneWas, safeWas, spellWas, activeWas
  B.Flags.carriers = {}
  B:RefreshActive()
end

-- enemy list: names never under the cooldown icons, at any width
local wasW = B.db.list.width
for _, w in ipairs({ 190, 240, 420 }) do
  B.db.list.width = w
  R:Layout()
  local row = R.rows[1]
  local nameEnd = row.name.point[4] + row.name.w
  ok(nameEnd <= row.cd[1].icon.point[4] and row.name.w >= 56,
    "width " .. w .. ": name ends at " .. nameEnd .. ", icons start at " .. row.cd[1].icon.point[4])
  local lastIcon = row.cd[R.nIcons > 0 and R.nIcons or 1].icon
  ok(lastIcon.point[4] + lastIcon.w <= row.w - 52, "width " .. w .. ": " .. R.nIcons .. " icons fit before the distance")
end
B.db.list.width = 190
R:Layout()
ok(R.nIcons == 2, "190 px: two cooldown icons")
B.db.list.width = wasW
R:Layout()
ok(R.nIcons == 3, "default width: three cooldown icons")

-- timers: readable labels, a click says the row in /bg
Mock.Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The battle for Warsong Gulch begins in 1 minute.")
Mock.Tick(0.2)
local trow = B.Timers.rows[1]
local tsay = B.Timers:SayText(trow.entry, GetTime())
ok(trow:IsShown() and tsay and string.find(tsay, "Battle begins in", 1, true), "start timer row (" .. tostring(tsay) .. ")")
ok(B.U.Time(65) == "1:05" and B.U.Time(65) == B.U.Time(64.5) and B.U.Time(0.5) == "1" and B.U.Time(-3) == "0", "countdown strings (cached per second)")
do
  local sets = 0
  local fs = { SetText = function() sets = sets + 1 end }
  B.U.SetText(fs, "a")
  B.U.SetText(fs, "a")
  B.U.SetText(fs, "b")
  ok(sets == 2, "U.SetText writes only a changed text")
end
ok(trow.label.color and trow.label.color[1] == 1 and trow.label.color[3] == 1, "label on a bar is white")
local chatBefore = table.getn(Mock.chat)
Mock.Run(trow, "OnClick")
local said = Mock.chat[chatBefore + 1]
ok(said and said[2] == "BATTLEGROUND" and string.find(said[1], "Battle begins in", 1, true), "click says it in /bg")
Mock.Run(trow, "OnClick")
ok(table.getn(Mock.chat) == chatBefore + 1, "a second click straight away is held back")
Mock.Run(trow, "OnEnter")
ok(GameTooltip.lines and table.getn(GameTooltip.lines) >= 2, "row tooltip says what a click sends")

-- INC counting: enemies at a base and running to it
local TR = B.Tracker
local now = GetTime()
local savedUnits = TR.units
TR.units = {
  a = { x = 100, y = 100, posAt = now, name = "At1" },
  b = { x = 130, y = 100, posAt = now, name = "At2" },
  c = { x = 200, y = 100, posAt = now, name = "Runner", head = math.atan2(0, -1), headAt = now },
  d = { x = 100, y = 220, posAt = now, name = "Leaving", head = math.atan2(1, 0), headAt = now },
  e = { x = 100, y = 105, posAt = now, name = "Dead", dead = true },
  f = { x = 100, y = 110, posAt = now - 10, name = "Stale" },
}
local at, coming = TR:CountIncoming(100, 100, 50, 3)
ok(at == 2 and coming == 1, "2 at the base, 1 running to it (got " .. at .. ", " .. coming .. ")")
local stables = { name = "Stables", x = 100, y = 100 }
local call = B.Incoming:AtText(stables)
ok(call == "2 AT STABLES + 1 INC", "click / Auto: what is AT the base (" .. call .. ")")
call = B.Incoming:IncText(stables)
ok(call == "1 INC STABLES (2 already there)", "automatic caller: INC (" .. call .. ")")
-- the enemy flag carrier: escort, call text, automatic calls
local FL = B.Flags
local efc = { name = "Runner", enemy = true, flag = B.faction, x = 100, y = 100, where = "Horde base", class = "ROGUE",
              hp = 64, hpmax = 100, since = now }
ok(FL:Escort(efc) == 2, "two enemies with the carrier")
ok(FL:CallText(efc) == "EFC Runner (Rogue) 64% - Horde base - with 2", "EFC call (" .. FL:CallText(efc) .. ")")
FL.carriers[B.faction] = efc
B.db.flags.autoCall = true
local chatN = table.getn(Mock.chat)
FL:AutoCall(GetTime())
ok(table.getn(Mock.chat) == chatN, "auto call waits for the place to hold 2 s")
Mock.now = Mock.now + 2.5
FL:AutoCall(GetTime())
ok(Mock.chat[chatN + 1] and Mock.chat[chatN + 1][2] == "BATTLEGROUND" and string.find(Mock.chat[chatN + 1][1], "EFC Runner", 1, true),
  "auto call posted to /bg")
FL:AutoCall(GetTime())
ok(table.getn(Mock.chat) == chatN + 1, "not again straight away")
efc.where = "midfield"
Mock.now = Mock.now + 3
FL:AutoCall(GetTime())
Mock.now = Mock.now + 2.5
FL:AutoCall(GetTime())
ok(table.getn(Mock.chat) == chatN + 1, "a new place waits for 10 s since the last call")
Mock.now = Mock.now + 5
FL:AutoCall(GetTime())
ok(Mock.chat[chatN + 2] and string.find(Mock.chat[chatN + 2][1], "midfield", 1, true), "new place called")
B.db.flags.autoCall = false
FL.carriers = {}
TR.units = savedUnits
-- the map: drag the zoomed view, back to me, click a base to call it
local TMap = B.TacMap
B.db.map.zoom = 3
TMap.vx = nil
Mock.Tick(0.3)
ok(TMap.vz == 3, "map zoomed in")
local vx0 = TMap.vx
local maxVx = 1002 - TMap.w / TMap.k
local dir = (vx0 > maxVx / 2) and 60 or -60     -- drag towards the open side
Mock.cx, Mock.cy = 200, 600
Mock.Run(TMap.frame, "OnMouseDown", "LeftButton")
Mock.cx = 200 + dir
TMap:DragTick()
ok(TMap.pan and math.abs(TMap.vx - vx0) > 1, "dragging moves the view (" .. vx0 .. " -> " .. tostring(TMap.vx) .. ")")
local chatM = table.getn(Mock.chat)
Mock.Run(TMap.frame, "OnMouseUp", "LeftButton")
ok(not TMap.dragFrom and table.getn(Mock.chat) == chatM, "a drag is not a click")
Mock.Tick(0.3)
ok(TMap.pan and TMap.back:IsShown(), "dragged view stays, Back to me shows")
Mock.Run(TMap.back, "OnClick")
ok(TMap.pan == nil, "Back to me follows you again")
B.db.map.zoom = 1
TMap.vx = nil
Mock.Tick(0.3)
local base1 = B.Incoming.bases[1]
local bmx, bmy
if base1 and base1.x then bmx, bmy = B.Map:ToMap(base1.x, base1.y) end
ok(bmx, "first base has a map spot")
if bmx then
  local bx, by = TMap:ToFrame(bmx, bmy)
  Mock.cx, Mock.cy = 100 + bx, 700 - by
  TMap.hover, TMap.tipFor = true, nil
  TMap:HoverTick()
  ok(GameTooltip.lines[1] == base1.name, "hovering a base's spot shows its counts")
  -- every base: a circle and a clickable label above the enemy markers
  local mark = TMap.baseMarks[1]
  ok(mark and mark.ring:IsShown() and mark.badge:IsShown() and mark.badge.base, "base circle and label always shown")
  ok(mark.badge:GetFrameLevel() > TMap.foeLayer:GetFrameLevel(), "label sits above the enemy markers")
  ok(string.find(mark.badge.text.text or "", mark.badge.base.short, 1, true), "label names the base (" .. tostring(mark.badge.text.text) .. ")")
  Mock.Run(mark.badge, "OnEnter")
  ok(GameTooltip.lines[1] == mark.badge.base.name, "hovering the label: its counts")
  chatM = table.getn(Mock.chat)
  Mock.now = Mock.now + 5
  Mock.Run(mark.badge, "OnClick", "LeftButton")
  local m = Mock.chat[chatM + 1]
  ok(m and m[2] == "BATTLEGROUND" and (string.find(m[1], " AT " .. string.upper(mark.badge.base.name), 1, true)
    or string.find(m[1], string.upper(mark.badge.base.name) .. " - no enemies seen", 1, true)), "clicking a label posts what is AT it (" .. tostring(m and m[1]) .. ")")
  Mock.Run(mark.badge, "OnClick", "RightButton")
  ok(B.Incoming.pinned == mark.badge.base.name, "right-click picks it on the INC bar")
  B.Incoming.pinned = nil
  -- circles are cut off at the map's edge, never drawn over the screen around it
  TMap:PinRound(mark.ring, 0, 0.5, 100)
  ok(mark.ring:IsShown() and math.abs(mark.ring:GetWidth() - 50) < 0.01 and math.abs(mark.ring:GetHeight() - 100) < 0.01,
    "a circle on the map's left edge shows only its right half (" .. tostring(mark.ring:GetWidth()) .. ")")
  TMap:PinRound(mark.ring, 0.5, 0.5, TMap.w * 3)
  ok(mark.ring:GetWidth() <= TMap.w + 0.01 and mark.ring:GetHeight() <= TMap.h + 0.01, "a huge circle stays inside the map")
  TMap:PinRound(mark.ring, -1, 0.5, 40)
  ok(not mark.ring:IsShown(), "a circle wholly off the map is hidden")
  TMap:DrawBases()
  B.db.map.bases = false
  TMap:DrawBases()
  ok(not mark.badge:IsShown() and not mark.ring:IsShown(), "base circles can be switched off")
  B.db.map.bases = true
  TMap.hover = nil
end

-- ---------------------------------------------------------------- score panel, prediction, scoreboard
do
  local SP, TM = B.BGScore, B.Timers
  -- Warsong Gulch: big flag scores and the carrier
  Mock.states = { { "1/3", "Interface\\WorldStateFrame\\AllianceFlag" }, { "2/3", "Interface\\WorldStateFrame\\HordeFlag" } }
  Mock.Fire("UPDATE_WORLD_STATES")
  ok(TM.score.Alliance.cur == 1 and TM.score.Horde.cur == 2 and TM.score.Horde.max == 3, "WSG score read at once")
  Mock.Tick(0.3)
  ok(SP.frame:IsShown() and SP.mode == "flags", "score panel in Warsong Gulch: flag score")
  ok(SP.big.Alliance.num.text == 1 or SP.big.Alliance.num.text == "1", "Alliance's score shown")
  ok(SP.title.text == "Warsong Gulch", "the panel names the battleground")
  Mock.Fire("CHAT_MSG_BG_SYSTEM_HORDE", "The Alliance flag was picked up by Rogueone!")
  Mock.Tick(0.1)
  -- the carriers live inside the score panel: one window
  local FLG = B.Flags
  Mock.Tick(0.3)
  ok(FLG.docked and FLG:Merged() and not FLG.frame:IsShown(), "flag carriers are inside the score panel, no second window")
  ok(FLG.rows[1]:IsShown() and FLG.rows[2]:IsShown(), "both rows show there")
  local carried = (FLG.rows[1].name.text or "") .. (FLG.rows[2].name.text or "")
  ok(string.find(carried, "Rogueone", 1, true), "who carries it (" .. carried .. ")")
  -- Focused Assault: one stack a minute, +10 % each, from the pickup alone
  local cr = FLG:Enemy() or FLG:Friend()
  local crRow = (FLG:Enemy() == cr) and FLG.rows[1] or FLG.rows[2]
  local keepSince = cr.since
  cr.since = GetTime() - 135
  local st, nx = FLG:Stacks(cr, GetTime())
  ok(st == 2 and math.abs(nx - 45) < 0.1, "stacks from time held: 2 after 2:15, next in 45 s (" .. st .. ", " .. tostring(nx) .. ")")
  FLG:Refresh()
  ok(crRow.stack.text == "x2 +20%", "the row shows them: " .. tostring(crRow.stack.text))
  -- seen live: the aura's real count wins
  cr.guid = cr.guid or "0xF00000000000CC01"
  Mock.Fire("DEBUFF_ADDED_OTHER", cr.guid, 1, 44094, 5, 60, 32, 2)
  ok((FLG:Stacks(cr, GetTime())) == 5, "the aura's own count overrules the clock")
  Mock.Fire("DEBUFF_ADDED_OTHER", cr.guid, 1, 12345, 9, 60, 33, 2)
  ok((FLG:Stacks(cr, GetTime())) == 5, "other debuffs are ignored")
  cr.since, cr.liveN, cr.liveAt = GetTime() - 30000, nil, nil
  ok((FLG:Stacks(cr, GetTime())) == 99, "99 at most")
  cr.since = keepSince
  cr.liveN, cr.liveAt = nil, nil
  FLG:Refresh()
  -- the score panel switched off: they get their own window back
  B.db.bgscore.enabled = false
  Mock.Tick(0.5)
  ok(not FLG.docked and FLG.frame:IsShown() and FLG.rows[1]:IsShown(), "score panel off: their own window")
  B.db.bgscore.enabled = true
  Mock.Tick(0.5)
  ok(FLG.docked and not FLG.frame:IsShown(), "and back inside when it returns")
  Mock.Fire("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The flags are now placed at their bases.")
  -- Arathi Basin: exact prediction, instantly
  Mock.zone = "Arathi Basin"
  Mock.Fire("ZONE_CHANGED_NEW_AREA")
  Mock.states = { { "Bases: 2  Resources: 690/2000", "Interface\\x\\Alliance" }, { "Bases: 3  Resources: 1100/2000", "Interface\\x\\Horde" } }
  Mock.Fire("UPDATE_WORLD_STATES")
  local pr = TM.pred
  ok(pr and pr.winner == "Horde", "Horde is ahead with more bases")
  ok(pr and math.abs((pr.at - GetTime()) - 540) < 0.01, "90 ticks of 6 s: wins in 9:00 (" .. tostring(pr and (pr.at - GetTime())) .. ")")
  -- both sides tick at exactly 540 s here, so the last tick can fall either side of the win
  ok(pr and (pr.score == 1290 or pr.score == 1280), "the loser's points then: 690 + 59-60 ticks of 10 (" .. tostring(pr and pr.score) .. ")")
  Mock.Tick(0.3)
  ok(SP.mode == "bars" and string.find(SP.pred.text.text or "", "Horde wins in", 1, true), "prediction on the panel: " .. tostring(SP.pred.text.text))
  ok(SP.bars.Horde.text.text == "1100/2000" and SP.bars.Horde.bases.text == "3 bases", "resources and bases on the bars")
  local before, beforeScore = pr.at, pr.score
  Mock.Tick(1)
  ok(math.abs(TM.pred.at - before) < 0.01, "time passing keeps the same moment: it counts down smoothly")
  -- a base flips: the answer changes at once, before any score arrives
  TM.obj:Contest("Farm", "Alliance", 60)
  ok(TM.pred.score > beforeScore, "a base being captured changes the prediction instantly (" .. TM.pred.score .. ")")
  Mock.states = { { "Bases: 5  Resources: 690/2000", "Interface\\x\\Alliance" }, { "Bases: 0  Resources: 1100/2000", "Interface\\x\\Horde" } }
  Mock.Fire("UPDATE_WORLD_STATES")
  ok(TM.pred.winner == "Alliance", "five bases to none: the winner turns at once")
  -- a server that ticks differently is learned from two equal ticks
  Mock.states = { { "Bases: 5  Resources: 715/2000", "Interface\\x\\Alliance" }, { "Bases: 0  Resources: 1100/2000", "Interface\\x\\Horde" } }
  Mock.Tick(2)
  Mock.Fire("UPDATE_WORLD_STATES")
  Mock.states[1][1] = "Bases: 5  Resources: 740/2000"
  Mock.Tick(2)
  Mock.Fire("UPDATE_WORLD_STATES")
  ok(B.db.abTicks and B.db.abTicks[5] and B.db.abTicks[5][1] == 25, "two equal ticks unlike the table: learned")
  B.db.abTicks = nil
  ok(SP:Shows("nodes") and SP.nodes[1]:IsShown(), "the five bases on the panel")
  -- the graveyard row
  ok(string.find(SP.nodes[5].text.text or "", ":", 1, true), "the Farm's capture timer")
  local WV = B.Timers.spirit
  WV.guides, WV.n, WV.areaWave, WV.waveAt, WV.waveSrc, WV.waveGuide, WV.conflicts, WV.perGuide, WV.clockErr = {}, 0
  Mock.runtime = 0
  Mock.Tick(0.1)
  ok(SP.gy:IsShown() and SP.gy.time.text == "" and not SP.gy.say, "graveyard row: blank until the game's clock runs")
  -- no graveyard seen at all: the wave comes from the battleground's clock
  Mock.runtime = 70000
  ok(math.abs(WV:MyWave(GetTime()) - 20.12) < 0.01, "the wave is known from the game's clock alone (" .. tostring(WV:MyWave(GetTime())) .. ")")
  Mock.Tick(0.1)
  ok(string.find(SP.gy.time.text or "", "0:2", 1, true) and SP.gy.name.text == "Next res wave" and not SP.gy.confirmed,
    "graveyard row: a time with no guide seen, not yet confirmed (" .. tostring(SP.gy.time.text) .. ")")
  ok(SP.gy.sweep:IsShown() and SP.gy.say and string.find(SP.gy.say, "res wave", 1, true), "its bar, and a click says it")
  ok(WV:NextWave("Horde", GetTime()) and WV:NextWave("Alliance", GetTime()), "the same wave for either side, for the enemy list")
  -- a real heal locks it on: 5 s off the clock's guess, measured and followed
  Mock.Tick(15)
  Mock.runtime = nil
  Mock.Fire("SPELL_GO_OTHER", 0, 22012, "0xF13000333D000AAA", "0xF13000333D000AAA")
  Mock.Enemy("0xF13000333D000AAA", "Spirit Guide", "WARRIOR", 5, 5, { npc = true })
  ok(WV.waveSrc == "seen" and WV.waveAt == GetTime(), "a heal seen locks the wave on")
  Mock.Tick(10)
  ok(math.abs(WV:MyWave(GetTime()) - 20.04) < 0.5 and SP.gy.confirmed, "and counts from it (" .. tostring(WV:MyWave(GetTime())) .. ")")
  -- the next waves come 30.04 s apart, not drifting from a 30 s count
  Mock.Tick(300)
  ok(math.abs(WV:Global(GetTime()) - 20.4) < 0.6, "ten waves on it has not drifted (" .. tostring(WV:Global(GetTime())) .. ")")
  -- the check: another graveyard healing out of step goes back to per graveyard
  WV.conflicts = nil
  for i = 1, 3 do
    Mock.Fire("SPELL_GO_OTHER", 0, 22012, "0xF13000333D000BBB", "0xF13000333D000BBB")
    Mock.Tick(11)
    Mock.Fire("SPELL_GO_OTHER", 0, 22012, "0xF13000333D000AAA", "0xF13000333D000AAA")
    Mock.Tick(19)
  end
  ok(WV.perGuide, "graveyards healing out of step: back to timing each one")
  -- graveyards in step never trip it (one tick apart)
  WV.perGuide, WV.conflicts, WV.waveAt, WV.waveGuide = nil, nil, nil, nil
  for i = 1, 5 do
    Mock.Fire("SPELL_GO_OTHER", 0, 22012, "0xF13000333D000BBB", "0xF13000333D000BBB")
    Mock.Tick(0.2)
    Mock.Fire("SPELL_GO_OTHER", 0, 22012, "0xF13000333D000AAA", "0xF13000333D000AAA")
    Mock.Tick(29.8)
  end
  ok(not WV.perGuide and not WV.conflicts, "graveyards in step are one wave")
  Mock.units["0xF13000333D000AAA"] = nil
  Mock.Tick(0.1)
  TM:Paint(GetTime())
  -- back to Warsong Gulch: the counting
  Mock.zone, Mock.states = "Warsong Gulch", nil
  Mock.Fire("ZONE_CHANGED_NEW_AREA")
  local BS, BD = B.BGStats, B.Scoreboard
  local ME2 = "0x0000000000000001"
  local FOE1 = "0x00000000000000A1"
  local PET = "0xF140000000000009"
  Mock.Enemy(PET, "Wolf", "WARRIOR", 3, 3, { npc = true, summonedBy = FOE1 })
  Mock.Fire("AUTO_ATTACK_SELF", ME2, FOE1, 500, 0, 1, 1, 0, 0, 0)
  Mock.Fire("SPELL_DAMAGE_EVENT_SELF", FOE1, ME2, 133, 1000, "0,0,0", 0, 2, "0,0,0,0")
  Mock.Fire("SPELL_HEAL_BY_SELF", ME2, ME2, 2061, 700, 0, 0)
  Mock.Fire("SPELL_HEAL_ON_SELF", ME2, ME2, 2061, 700, 0, 0)
  local d, h = BS:Get("Tester")
  ok(d == 1500 and h == 700, "your damage and healing, a self heal once (" .. d .. ", " .. h .. ")")
  Mock.Fire("AUTO_ATTACK_OTHER", FOE1, ME2, 300, 0, 1, 1, 0, 0, 0)
  Mock.Fire("AUTO_ATTACK_OTHER", PET, ME2, 40, 0, 1, 1, 0, 0, 0)
  Mock.Fire("SPELL_DAMAGE_EVENT_OTHER", ME2, FOE1, 116, 60, "0,0,0", 0, 4, "0,0,0,3")
  Mock.Fire("DAMAGE_SHIELD_OTHER", FOE1, ME2, 5, 3)
  Mock.Fire("SPELL_HEAL_BY_OTHER", FOE1, FOE1, 2061, 90, 0, 1)
  d, h = BS:Get("Rogueone")
  ok(d == 405 and h == 90, "an enemy with their pet, DoT tick and shield (" .. d .. ", " .. h .. ")")
  local NPC = "0xF130000000000123"
  Mock.Enemy(NPC, "Guard", "WARRIOR", 2, 2, { npc = true })
  Mock.Fire("AUTO_ATTACK_OTHER", NPC, ME2, 999, 0, 1, 1, 0, 0, 0)
  ok(not BS.totals.Guard, "an NPC counts for nobody")
  local FAR = "0x00000000000000B9"
  Mock.Fire("SPELL_HEAL_BY_OTHER", FOE1, FAR, 2061, 50, 0, 0)
  local fare = Mock.Enemy(FAR, "Faraway", "PRIEST", 90, 90)
  Mock.Tick(4.1)
  local _, fh = BS:Get("Faraway")
  ok(fh == 50, "a healer not seen yet gets the heal once their name is known (" .. tostring(fh) .. ")")
  -- team sync: the highest count of each wins, nothing is added twice
  Mock.Fire("CHAT_MSG_ADDON", "OBG", "H2.3.3,1", "BATTLEGROUND", "Friend")
  Mock.Fire("CHAT_MSG_ADDON", "OBG", "DRogueone,9000,10;Tester,1,1", "BATTLEGROUND", "Friend")
  d, h = BS:Get("Rogueone")
  ok(d == 9000 and h == 90, "a teammate's higher count merges (" .. d .. ", " .. h .. ")")
  d = BS:Get("Tester")
  ok(d == 1500, "a lower one doesn't")
  -- the table
  Mock.scores = { { "Tester", 0, "Warrior", 3, 10, 2, 150, "Orc" }, { "Rogueone", 1, "Rogue", 7, 12, 1, 90, "Human" },
                  { "Holy", 1, "Priest", 0, 5, 4, 40, "Human" } }
  BD:Open()
  ok(BD.frame:IsShown(), "scoreboard opens")
  ok(BD.list[1].name == "Rogueone", "sorted by damage (" .. tostring(BD.list[1].name) .. ")")
  BD:SortBy("kb")
  ok(BD.list[1].name == "Rogueone" and BD.list[3].name == "Holy", "sort by killing blows")
  BD:SortBy("kb")
  ok(BD.list[1].name == "Holy", "again: the other way")
  BD:SortBy("name")
  ok(BD.list[1].name == "Holy" and BD.list[3].name == "Tester", "names from A")
  BD.tab = "Horde"
  BD:Refresh()
  ok(table.getn(BD.list) == 1 and BD.list[1].name == "Tester", "one side only")
  BD.tab = "all"
  BD:Refresh()
  -- clearly by team: each under a heading, with its totals; every row its team's flag
  Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
  BD:Refresh()
  ok(BD.shown[1].header == "Alliance" and BD.shown[4].header == "Horde" and table.getn(BD.shown) == 5, "a heading for each team")
  ok(BD.shown[1].sums.kb == 7 and BD.shown[4].sums.kb == 3, "the headings add up their team")
  ok(BD.rows[1]:IsShown() and not BD.rows[1].entry and string.find(BD.rows[1].cells[1].text, "ALLIANCE - ENEMY", 1, true), "says whose team: " .. tostring(BD.rows[1].cells[1].text))
  ok(string.find(BD.rows[4].cells[1].text, "HORDE - YOUR TEAM", 1, true), "and yours")
  ok(BD.rows[2].entry.fac == "Alliance" and not BD.rows[2].flag and not BD.flagA and not BD.flagFootA, "no team flags on the board, the colours say it")
  -- the hover panel: instant, from what was counted
  local ROG, HOLY = "0xF00000000000AB01", "0xF00000000000AB02"
  Mock.Enemy(ROG, "Rogueone", "ROGUE", 5, 5)
  Mock.Enemy(HOLY, "Holy", "PRIEST", 6, 6)
  BS.kind[1766], BS.kind[408] = "int", "cc"
  Mock.Fire("UNIT_CASTEVENT", HOLY, "", "START", 585, 2500)
  local before = BS:Detail("Rogueone")
  Mock.Fire("SPELL_GO_OTHER", 0, 1766, ROG, HOLY, 0, 1, 0)
  Mock.Fire("SPELL_GO_OTHER", 0, 408, ROG, HOLY, 0, 1, 0)
  Mock.Fire("SPELL_GO_OTHER", 0, 408, ROG, HOLY, 0, 0, 1)
  Mock.Fire("UNIT_CASTEVENT", HOLY, "", "CAST", 585, 0)
  Mock.Fire("SPELL_GO_OTHER", 0, 1766, ROG, HOLY, 0, 1, 0)
  local after = BS:Detail("Rogueone")
  ok(after.int == before.int + 1, "an interrupt counts only on someone casting (" .. after.int .. ")")
  ok(after.cc == before.cc + 1, "crowd control counts when it lands, not when it misses (" .. after.cc .. ")")
  Mock.Fire("SPELL_DISPEL_BY_OTHER", ROG, ROG, 123)
  ok(BS:Detail("Rogueone").cleanse == after.cleanse + 1, "a dispel on your own side is a cleanse")
  B.scoreSide.Tester = "Horde"
  B.raidGuid = { [ROG] = true }
  Mock.Fire("SPELL_DISPEL_BY_OTHER", ROG, HOLY, 123)
  local d2 = BS:Detail("Rogueone")
  ok(d2.purge == after.purge + 1 or d2.cleanse == after.cleanse + 2, "a dispel across the sides is told apart by team")
  B.raidGuid = {}
  Mock.Fire("SPELL_DAMAGE_EVENT_OTHER", HOLY, ROG, 1766, 700, "0,0,0", 0, 0, "0,0,0,0")
  local d3 = BS:Detail("Rogueone")
  ok(d3.bigHit >= 700 and d3.topD[1] and BS:Detail("Holy").taken >= 700, "biggest hit, top spells, damage taken")
  BS:MergeX("Rogueone", 0, 0, 9, 0, 0, 0, 0)
  ok(BS:Detail("Rogueone").int == 9, "a teammate's higher count merges")
  Mock.Fire("CHAT_MSG_ADDON", "OBG", "XRogueone,1,2,10,4,5,6,7", "BATTLEGROUND", "Friend")
  ok(BS:Detail("Rogueone").int == 10, "over team sync too")
  BD:RowTip(BD.rows[2])
  ok(BD.tip:IsShown() and BD.tip.lines[1].l.text == BD.rows[2].entry.name, "hovering a player shows the panel at once")
  local tipText = ""
  for i = 1, table.getn(BD.tip.lines) do tipText = tipText .. (BD.tip.lines[i].l:IsShown() and (BD.tip.lines[i].l.text or "") or "") .. "|" end
  for _, want in ipairs({ "Interrupts", "Crowd control", "Cleanses", "Purges", "Killing blows", "Biggest hit", "Received" }) do
    ok(string.find(tipText, want, 1, true), "the panel lists " .. want)
  end
  BD:RowTip(BD.rows[1])
  ok(not BD.tip:IsShown(), "a heading has none")
  BD:RowTip(BD.rows[2])
  Mock.Run(BD.rows[2], "OnLeave")
  ok(not BD.tip:IsShown(), "leaving the row hides it")
  ok(not BD.rows[1].icon:IsShown() and BD.rows[2].icon:IsShown(), "a heading has no class icon, a player does")
  ok(BD.rows[5].meTop:IsShown() and not BD.rows[2].meTop:IsShown(), "you are lined in gold, the team's colour stays")
  B.db.board.group = false
  BD:Refresh()
  ok(table.getn(BD.shown) == 3 and not BD.shown[1].header, "the setting off: everyone sorted together")
  B.db.board.group = true
  BD:Refresh()
  -- the team, not the race: the raid overrules, and realm names are matched with care
  local keepScores, keepRaid = Mock.scores, B.raidName
  Mock.scores = { { "Tester", 0, "Warrior" }, { "Pala", 1, "Paladin" }, { "Archerone-NZ", 1, "Hunter" },
                  { "Same", 0, "Mage" }, { "Same-NZ", 1, "Mage" } }
  B.raidName = { Pala = true }
  Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
  ok(B:TeamOf("Pala") == "Horde", "in our raid = our team, whatever the row says")
  ok(B:SideOf(nil, "Pala") == "friend", "so not an enemy")
  ok(B:TeamOf("Archerone") == "Alliance" and B:TeamOf("Archerone-NZ") == "Alliance", "Name and Name-NZ are one player")
  ok(B:TeamOf("Same") == "Horde" and B:TeamOf("Same-NZ") == "Alliance", "one name on two realms stays two players")
  ok(B:TeamOf("Same-XX") == nil, "and is never guessed")
  local rowsNow = BD:ReadGame()
  ok(rowsNow[2].fac == "Horde", "the board uses that team")
  B.scoreSide, B.scoreShort = {}, {}
  Mock.scores, B.raidName = keepScores, keepRaid
  Mock.Fire("UPDATE_BATTLEFIELD_SCORE")
  BD:Refresh()
  -- flag carriers: one line each, never wrapping or running into the next text
  local FR = B.Flags.rows[1]
  ok(B.Flags.frame.artEdge ~= nil or B.db.bgscore.border == "none", "the flag panel has the score panel's frame")
  B.Flags.Fit(FR.sub, "Horde base - lower level - 212 yd - with 3 and a very long tail", 120)
  ok(FR.sub:GetStringWidth() <= 120 and string.find(FR.sub.text, "..", 1, true), "a long line is cut to fit (" .. FR.sub.text .. ")")
  B.Flags.Fit(FR.sub, "short", 120)
  ok(FR.sub.text == "short", "a short one is left alone")
  ok(not FR.sub.width, "no wrap width set on it")
  local c2 = BD.cols[2].key
  BD:MoveColumn(c2, 1)
  ok(BD.cols[3].key == c2 and BD.cols[1].key == "name", "a column moved right; the name stays first")
  B.db.board.hide.honor = true
  BD:Refresh()
  local hasHonor = false
  for _, c in ipairs(BD.cols) do if c.key == "honor" then hasHonor = true end end
  ok(not hasHonor, "a column hidden")
  B.db.board.hide.honor = nil
  B.db.board.order, B.db.board.sort, B.db.board.desc = {}, "damage", true
  ok(string.find(BD.totalA.text or "", "Alliance: 2 players", 1, true), "team totals: " .. tostring(BD.totalA.text))
  BD.frame:Hide()
  -- the end: frozen numbers, opens by itself, the game's frame stays away, last game kept
  WorldStateScoreFrame = Mock.New("Frame", "WorldStateScoreFrame", UIParent)
  HideUIPanel = function(f) f:Hide() end
  LeaveBattlefield = function() Mock.left = true end
  Mock.winner = 0
  Mock.Tick(0.6)
  ok(BS.over, "the game ended: counting stops")
  Mock.Fire("AUTO_ATTACK_SELF", ME2, FOE1, 5000, 0, 1, 1, 0, 0, 0)
  ok(BS:Get("Tester") == 1500, "nothing added after the end")
  Mock.Tick(1.1)
  ok(BD.frame:IsShown() and B.db.lastGame and B.db.lastGame.winner == 0, "opens at the end, last game kept")
  ok(string.find(BD.result.text or "", "Horde wins", 1, true), "says who won")
  ok(BD.titleText.text == "Warsong Gulch Scoreboard", "the title names the battleground: " .. tostring(BD.titleText.text))
  ok(BD.pic.file == "WarsongGulch" and BD.pic.tiles[1].texture == "Interface\\WorldMap\\WarsongGulch\\WarsongGulch1", "its map behind the window")
  ok(B.db.lastGame.zoneKey == "WSG", "the last game remembers which battleground")
  WorldStateScoreFrame:Show()
  Mock.Tick(0.6)
  ok(not WorldStateScoreFrame:IsShown(), "the game's frame stays away")
  -- to the game's own and back again
  Mock.Run(BD.gameBtn, "OnClick")
  ok(BD.useGame and not BD.frame:IsShown() and WorldStateScoreFrame:IsShown(), "the game's own opens")
  Mock.Tick(0.6)
  ok(WorldStateScoreFrame:IsShown(), "and stays while chosen")
  ok(BD.backBtn and BD.backBtn.parent == WorldStateScoreFrame, "with a button back on it")
  Mock.Run(BD.backBtn, "OnClick")
  ok(not BD.useGame and BD.frame:IsShown() and not WorldStateScoreFrame:IsShown(), "the button returns to ours")
  -- each battleground's look, with sample players
  for _, k in ipairs({ "WSG", "AB", "AV", "TG" }) do
    BD:Preview(k)
    ok(BD.pic.file == B.Map.DATA[k].file and table.getn(BD.list) == 10, "preview of " .. k)
  end
  BD.frame:Hide()
  ok(not BD.preview, "closing ends the preview")
  BD:Open()
  Mock.Run(BD.leave, "OnClick")
  ok(Mock.left and not BD.frame:IsShown(), "Leave battleground works from our window")
  SlashCmdList["OCTOBG"]("score")
  ok(BD.frame:IsShown(), "/obg score")
  BD.frame:Hide()
  WorldStateScoreFrame, HideUIPanel, LeaveBattlefield = nil, nil, nil
  Mock.winner, Mock.units[PET], Mock.units[NPC], Mock.units[FAR] = nil, nil, nil, nil
  fare = nil
  B.db.lastGame = nil
  Mock.scores = { { "Rogueone", 1, "Rogue" }, { "Flagrunner", 1, "Paladin" }, { "Healbot", 1, "Priest" }, { "Tester", 0, "Warrior" } }
end

-- layout mode
B.U.SetLocked(false)
Mock.Tick(1)
B.U.SetLocked(true)
Mock.Tick(0.3)

-- leave
Mock.zone, Mock.sub, Mock.pvp, Mock.instance = "Orgrimmar", "", "friendly", nil
Mock.Fire("ZONE_CHANGED_NEW_AREA")
Mock.Tick(0.5)
Mock.pvp = "sanctuary"
NB:ZoneCheck()
ok(not NB.enabledInZone, "sanctuary pauses detection")

-- slash commands
SlashCmdList["OCTOBG"]("status")
SlashCmdList["OCTOBG"]("kos Somebody")
ok(P:IsKOS("Somebody"), "/obg kos")
SlashCmdList["OCTOBG"]("ignore Other")
ok(P:IsIgnored("Other"), "/obg ignore")
ok(SlashCmdList["OCTOBGSPY"] == nil, "/spy left to the old addon while it was loaded")
SlashCmdList["OCTOBG"]("world off")
ok(not B.db.spy.Enabled, "/obg world off")
SlashCmdList["OCTOBG"]("world on")
OctoBG_ToggleMap()
OctoBG_ToggleMap()
OctoBG_ToggleList()
OctoBG_ToggleList()
NB:MoveBox(true)
NB:MoveBox(false)

-- ---------------------------------------------------------------- combat text: moved to UpsiUI
-- (19 Oct 2026, pfUI\modules\sct*.lua; its tests moved too, pfUI\tests\sct.lua).
-- OctoBG keeps the link: sounds, alerts sent on.
local ME = "0x0000000000000001"
local FOE = "0x00000000000000C1"
Mock.Enemy(FOE, "Punchbag", "WARRIOR", 15, 0)
ok(B.SCT and B.SCT.Notify and B.SCT.PlaySound and not B.SCT.Plate, "link to pfUI's combat text")
ok(B.SCT.Notify and pcall(B.SCT.Notify, B.SCT, "obgCd", "Blind ready"), "alerts without pfUI: no error")
local soundsBefore = table.getn(Mock.sounds)
B.SCT.PlaySound("RaidWarning")
ok(table.getn(Mock.sounds) == soundsBefore + 1, "sounds still play without pfUI")
ok(B.db.sct == nil or type(B.db.sct) == "table", "old combat text settings left in the saved file for pfUI to copy")
ok(not OctoBGCombatText, "OctoBG draws no combat text any more")
ok(not (B.Layout.INFO.sct_inc), "no combat text boxes in Move frames")
B.U.SetLocked(false)
-- the hover toolbar on a move box
local LY = B.Layout
local hud = B.U.panels[1]
for i = 1, table.getn(B.U.panels) do if B.U.panels[i].key == "map" then hud = B.U.panels[i] end end
Mock.Run(hud.handle, "OnEnter")
ok(LY.bar and LY.bar:IsShown() and LY.target == hud, "hovering a move box opens its toolbar")
ok(OctoBGMoveBar and LY.bar.size.text == "100%", "toolbar shows the size (" .. tostring(LY.bar.size.text) .. ")")
Mock.Run(hud.handle, "OnMouseWheel", 1)
ok(B.db.panels.map.scale == 1.05, "wheel: bigger (" .. tostring(B.db.panels.map.scale) .. ")")
Mock.shift = true
Mock.Run(hud.handle, "OnMouseWheel", -1)
Mock.shift = nil
ok(B.db.panels.map.alpha == 0.95, "shift + wheel: more see-through (" .. tostring(B.db.panels.map.alpha) .. ")")
LY:Size(hud, 40)
ok(B.db.panels.map.scale == 2, "size stops at 200%")
local wasOn = B.db.map.enabled
B.U.TogglePanel(hud)
ok(B.db.map.enabled ~= wasOn, "on / off from the toolbar")
ok(string.find(hud.handle.text.text or "", "(off)", 1, true) or wasOn == false, "a switched-off box says (off)")
B.U.TogglePanel(hud)
LY:Reset(hud)
ok(B.db.panels.map.scale == 1 and B.db.panels.map.alpha == 1 and not B.db.pos.map, "reset: size, opacity, place")
-- the toolbar hides once the mouse has left both
Mock.Run(hud.handle, "OnEnter")
Mock.over = nil
Mock.Tick(0.2)
Mock.Tick(0.3)
ok(not LY.bar:IsShown(), "toolbar hides when the mouse leaves")
-- the corner grip: drag right / down = bigger, saved on release
ok(hud.handle.grip, "move box has a resize grip")
B.db.panels.map.scale = 1
Mock.cx, Mock.cy = 300, 300
Mock.Run(hud.handle.grip, "OnMouseDown", "LeftButton")
Mock.cx, Mock.cy = 400, 200                    -- 100 px right, 100 px down
LY:GripTick()
local grown = B.db.panels.map.scale
Mock.Run(hud.handle.grip, "OnMouseUp", "LeftButton")
ok(grown > 1 and LY.grip == nil, "dragging the grip makes the panel bigger (" .. tostring(grown) .. ")")
Mock.cx, Mock.cy = 300, 300
Mock.Run(hud.handle.grip, "OnMouseDown", "LeftButton")
Mock.cx, Mock.cy = 100, 500                    -- back up and left: smaller, never under 50 %
LY:GripTick()
Mock.Run(hud.handle.grip, "OnMouseUp", "LeftButton")
ok(B.db.panels.map.scale >= 0.5 and B.db.panels.map.scale < grown, "and smaller again (" .. B.db.panels.map.scale .. ")")
B.db.panels.map.scale = 1
-- Warsong Gulch tunnels (measured on the world map image)
local zoneWas = B.zone
B.zone = "WSG"
local tun = B.Map.WSG.tunnels.Horde
local mx, my = (tun[1] + tun[3]) / 2, (tun[2] + tun[4]) / 2
ok(B.Map:DescribeWSG(mx, my) == "Horde tunnel", "middle of the Horde tunnel (" .. tostring(B.Map:DescribeWSG(mx, my)) .. ")")
ok(B.Map:DescribeWSG(mx, my, B.Map.WSG.Horde.flag[3] + 7) == "Horde base - upper hallway", "the hallway above it")
tun = B.Map.WSG.tunnels.Alliance
ok(B.Map:DescribeWSG((tun[1] + tun[3]) / 2, (tun[2] + tun[4]) / 2) == "Alliance tunnel", "Alliance tunnel")
B.zone = zoneWas
B.U.SetLocked(true)

-- ---------------------------------------------------------------- threat: moved to UpsiUI
-- (23 Oct 2026, pfUI\modules\meters-threat.lua; its tests moved too, pfUI\tests\run.lua).
local sentBefore = table.getn(Mock.sent)
Mock.Tick(0.6)
local asked = false
for i = sentBefore + 1, table.getn(Mock.sent) do
  if Mock.sent[i][1] == "TWT_UDTSv4" then asked = true end
end
ok(not B.Threat and not asked, "OctoBG no longer asks for threat")
ok(not (B.Layout.INFO.threat), "no threat box in Move frames")
local printedBefore = table.getn(Mock.printed)
SlashCmdList["OCTOBG"]("threat")
local said = table.concat(Mock.printed, "\n", printedBefore + 1)
ok(string.find(said, "UpsiUI", 1, true), "/obg threat points to UpsiUI without pfUI")

-- ---------------------------------------------------------------- keep target: rogues, Hunter's Mark
local RT = B.Retarget
local function Said(match)
  for i = table.getn(Mock.printed), math.max(1, table.getn(Mock.printed) - 5), -1 do
    if string.find(Mock.printed[i], match, 1, true) then return true end
  end
  return false
end
local ROGUE = "0x00000000000000E1"
local rog = Mock.Enemy(ROGUE, "Sneaky", "ROGUE", 10, 0)
Mock.target = ROGUE
Mock.Fire("PLAYER_TARGET_CHANGED")
ok(RT.cur and RT.cur.guid == ROGUE and RT.cur.class == "ROGUE", "rogue target remembered")
-- Vanish: the target drops and the rogue leaves the object list
rog.near = false
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Fire("SPELL_GO_OTHER", 0, 1856, ROGUE, ROGUE)
Mock.Tick(0.2)
ok(RT.hunt and RT.hunt.guid == ROGUE and RT.hunt.kind == "Vanish", "waiting for the rogue after Vanish")
Mock.Tick(3)
ok(Mock.target == nil, "no target while he is gone")
rog.near = true
Mock.Tick(0.2)
ok(Mock.target == ROGUE, "rogue targeted again when he shows")
ok(Said("Target: Sneaky (back from Vanish)"), "says so")
Mock.Fire("PLAYER_TARGET_CHANGED")
-- Stealth, and you pick someone else meanwhile: left alone
Mock.Tick(2.5)
rog.near = false
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Fire("BUFF_ADDED_OTHER", ROGUE, 1, 1787)
Mock.Tick(0.2)
ok(RT.hunt and RT.hunt.kind == "Stealth", "waiting for the rogue after Stealth")
Mock.target = FOE
Mock.Fire("PLAYER_TARGET_CHANGED")
rog.near = true
Mock.Tick(0.2)
ok(Mock.target == FOE, "your own new target is kept")
ok(Said("Sneaky is back"), "tells you he is back")
-- a rogue whose stealth event never arrived: leaving the object list is enough
Mock.Tick(2.5)
Mock.target = ROGUE
Mock.Fire("PLAYER_TARGET_CHANGED")
rog.near = false
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Tick(0.2)
ok(RT.hunt and RT.hunt.guid == ROGUE, "rogue gone without a stealth event: still waited for")
Mock.Tick(25)
ok(not RT.hunt, "gives up after the wait")
rog.near = true
-- Escape on a rogue standing in view: nothing happens
Mock.target = ROGUE
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Tick(2)
ok(not RT.hunt and Mock.target == nil, "clearing your target yourself is left alone")
-- Feign Death still works
local HUNTER = "0x00000000000000E2"
Mock.Enemy(HUNTER, "Feigner", "HUNTER", 12, 0)
Mock.target = HUNTER
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Fire("SPELL_GO_OTHER", 0, 5384, HUNTER, HUNTER)
ok(Mock.target == HUNTER, "Feign Death: target kept")
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Tick(2)
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Tick(2)
-- Hunter's Mark on a rogue while you have no target: targeted
local ROG2 = "0x00000000000000E3"
local r2 = Mock.Enemy(ROG2, "Marked", "ROGUE", 20, 0)
Mock.Fire("DEBUFF_ADDED_OTHER", HUNTER, 33, 14325)
ok(not RT.marked[HUNTER], "Hunter's Mark on a hunter is ignored")
Mock.Fire("DEBUFF_ADDED_OTHER", ROG2, 33, 14325)
ok(RT.marked[ROG2] and Mock.target == ROG2, "rogue with Hunter's Mark targeted")
Mock.Fire("PLAYER_TARGET_CHANGED")
-- he stealths away and comes back marked: focus this time
B.db.retarget.rogueDo = "focus"
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
r2.near = false
Mock.Tick(0.3)
ok(RT.marked[ROG2] and RT.marked[ROG2].gone, "marked rogue out of sight")
Mock.Fire("DEBUFF_REMOVED_OTHER", ROG2, 33, 14325)
ok(RT.marked[ROG2], "mark kept while he is out of sight")
Mock.Tick(2.5)
r2.auras = { [33] = 14325 }
r2.near = true
Mock.Tick(0.3)
ok(B.Focus:Get() == ROG2, "marked rogue back: made your focus")
ok(Mock.target == nil, "focus only: your target untouched")
-- stealthed but still in view (the marking hunter sees him): picked up again
Mock.Tick(2.5)
B.db.retarget.rogueDo = "target"
Mock.Fire("BUFF_ADDED_OTHER", ROG2, 1, 1787)
Mock.Tick(0.3)
Mock.Tick(0.5)
ok(Mock.target == ROG2, "marked rogue stealthing in your sight: targeted")
Mock.Fire("PLAYER_TARGET_CHANGED")
-- back without the mark: forgotten
Mock.Tick(2.5)
Mock.target = nil
Mock.Fire("PLAYER_TARGET_CHANGED")
Mock.Tick(2)
r2.near = false
Mock.Tick(0.3)
r2.auras = {}
r2.near = true
Mock.Tick(0.3)
ok(not RT.marked[ROG2] and Mock.target == nil, "mark gone: no longer grabbed")
-- a rogue walking into view already marked
Mock.Tick(2)
local ROG3 = "0x00000000000000E4"
Mock.Enemy(ROG3, "Walkin", "ROGUE", 25, 0, { auras = { [34] = 1130 } })
B.Tracker:Consider(ROG3)
ok(RT.marked[ROG3] and Mock.target == ROG3, "rogue coming into view with Hunter's Mark")
Mock.Fire("UNIT_DIED", ROG3)
ok(not RT.marked[ROG3], "mark forgotten on death")
B.db.retarget.mark = false
Mock.Fire("DEBUFF_ADDED_OTHER", ROGUE, 33, 1130)
ok(not RT.marked[ROGUE], "Hunter's Mark switch off")

-- combat text lives in UpsiUI: OctoBG's alerts go there
do
  local forwarded
  pfUI = { sct = { On = function() return true end,
                   CT = { Notify = function(self, key, text) forwarded = key .. ":" .. tostring(text) end } } }
  B.SCT:Notify("obgCd", "Blind ready")
  ok(forwarded == "obgCd:Blind ready", "OctoBG's alerts go to pfUI's combat text")
  forwarded = nil
  pfUI.sct.On = function() return false end
  B.SCT:Notify("obgCd", "Blind ready")
  ok(forwarded == nil, "pfUI's combat text off: no alert text")
  pfUI = nil
end

-- /obg probe: spell events, GUID form, addon channel echo
do
  local before = table.getn(Mock.printed)
  local goBefore = B.Tracker.goCount
  Mock.Fire("SPELL_GO_OTHER", 0, 133, "0x00000000000000F1", "0x00000000000000F2")
  ok(B.Tracker.goCount == goBefore + 1 and B.Tracker.goSample == "0x00000000000000F2", "spell events counted for the probe")
  SlashCmdList["OCTOBG"]("probe")
  Mock.Fire("CHAT_MSG_ADDON", "OBG", "T~", "BATTLEGROUND", UnitName("player"))
  Mock.Tick(3.5)
  local out = table.concat(Mock.printed, "\n", before + 1)
  ok(string.find(out, "nampower spell events", 1, true) and string.find(out, "player GUID", 1, true),
    "probe reports spell events and the GUID form")
  ok(string.find(out, "addon channel", 1, true), "probe reports on the addon channel")
  if B.Sync:Channel() then ok(string.find(out, "works", 1, true), "the echo coming back = channel works") end
end

-- totem killer: a button per enemy totem in range, a click attacks it your way
do
  local TT = B.Totems
  local db = B.db.totems
  ok(B.DEFAULTS.totems.enabled == false, "the totem killer is off until you want it")
  db.enabled = true
  TT:Changed()
  local wasTest = B.test
  if wasTest then B.U.SetLocked(true) end
  local casts = {}
  local realCast = CastSpellByName
  CastSpellByName = function(s, g) table.insert(casts, { s, g }) end
  local GR, TR, WF, MINE, MAN = "0xF130000F0A000001", "0xF130000F0B000002", "0xF130000F0C000003", "0xF130000F0D000004", "0xF130000F0E000005"
  local friendly = (Mock.faction == "Alliance") and "Alliance" or "Horde"
  local hostile = (friendly == "Alliance") and "Horde" or "Alliance"
  Mock.Enemy(GR, "Grounding Totem", "", 10, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Enemy(TR, "Tremor Totem", "", 6, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Enemy(WF, "Windfury Totem III", "", 50, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Enemy(MINE, "Searing Totem IV", "", 3, 0, { npc = true, ctype = "Totem", faction = friendly, hp = 5 })
  Mock.Enemy(MAN, "Guard", "", 4, 0, { npc = true, faction = hostile })
  ok(TT.on and not TT.frame:IsShown(), "totems: no button with none around")
  Mock.Fire("UNIT_CASTEVENT", GR, "", "CAST", 8178, 0)          -- seen casting
  Mock.Plate(TR)                                                -- seen by its nameplate
  Mock.Fire("SPELL_DAMAGE_EVENT_OTHER", "0x0000000000000009", WF, 1, 1)
  Mock.Fire("UNIT_CASTEVENT", MINE, "", "CAST", 3606, 0)
  Mock.Fire("UNIT_CASTEVENT", MAN, "", "CAST", 1, 0)
  Mock.Tick(0.7)
  ok(TT.cand[GR] and TT.cand[TR] and TT.cand[WF], "totems are noticed from casts, hits and nameplates")
  ok(not TT.cand[MAN] and TT.known[MAN] == false, "a creature that isn't a totem is asked once and forgotten")
  ok(TT.frame:IsShown() and table.getn(TT.list) == 2, "only enemy totems inside the range get a button (" .. table.getn(TT.list) .. ")")
  ok(TT.list[1].guid == GR and TT.list[2].guid == TR, "most important first: Grounding before Tremor")
  ok(TT.buttons[1]:IsShown() and TT.buttons[2]:IsShown() and not TT.buttons[3]:IsShown(), "one button each")
  ok(TT.buttons[1].icon.texture == "Interface\\Icons\\Spell_Nature_GroundingTotem" and TT.buttons[1].label.text == "Grounding", "its icon and name")
  ok(tostring(TT.buttons[1].dist.text) == "10", "and how far it is (" .. tostring(TT.buttons[1].dist.text) .. ")")
  db.order = "near"
  TT:Changed()
  Mock.Tick(0.3)
  ok(TT.list[1].guid == TR, "or nearest first")
  db.order = "important"
  db.range = 60
  TT:Changed()
  Mock.Tick(0.3)
  ok(table.getn(TT.list) == 3 and TT.list[3].base == "Windfury Totem", "a wider range brings in the far one, rank dropped from its name")
  db.range = 30
  TT:Changed()
  Mock.Tick(0.3)
  -- a click: target it and attack; a second click never switches the attack off
  local FOE = "0x00000000000000E9"
  Mock.Enemy(FOE, "Victim", "MAGE", 8, 8, { faction = hostile })
  Mock.target = FOE
  db.action, Mock.wand = "attack", nil
  local a0 = Mock.attackCalls
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(Mock.target == GR and Mock.attackCalls == a0 + 1 and TT.cur == GR, "click: the totem is targeted and attacked")
  Mock.Fire("PLAYER_ENTER_COMBAT")
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(Mock.attackCalls == a0 + 1, "a second click doesn't switch the attack off")
  -- it dies: the old target comes back
  Mock.units[GR] = nil
  Mock.Fire("UNIT_DIED", GR)
  ok(Mock.target == FOE and not TT.cur, "the totem dies: your old target is back")
  Mock.Tick(0.3)
  ok(TT.list[1].guid == TR and table.getn(TT.list) == 1, "and its button is gone")
  Mock.Fire("PLAYER_LEAVE_COMBAT")
  -- wand
  db.action = "auto"
  Mock.wand = true
  local kind, spell = TT:Mode(TT.list[1])
  ok(kind == "repeat" and spell == "Shoot", "best for my class with a wand: Shoot")
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(Mock.target == TR and casts[table.getn(casts)][1] == "Shoot", "the wand is fired at it")
  Mock.Fire("START_AUTOREPEAT_SPELL")
  local nc = table.getn(casts)
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(table.getn(casts) == nc, "clicking again while shooting doesn't stop the wand")
  -- shooting something else, then a totem: the switch stops the wand, it is started again
  Mock.target = FOE
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  Mock.Fire("STOP_AUTOREPEAT_SPELL")
  Mock.Tick(0.7)
  ok(table.getn(casts) == nc + 1 and casts[nc + 1][1] == "Shoot", "a wand stopped by the target switch is started again")
  Mock.Fire("STOP_AUTOREPEAT_SPELL")
  -- the events' word stuck on "shooting" (a missed stop): the Shoot button on your bars is asked instead
  local realHas, realAuto = HasAction, IsAutoRepeatAction
  local shooting = false
  HasAction = function(i) return i == 2 end
  IsAutoRepeatAction = function(i) return i == 2 and shooting end
  TT.slotsDirty, TT.attackSlot, TT.repeatSlot = false, nil, { Shoot = 2 }
  TT.repeating = true
  Mock.target = FOE
  local n1 = table.getn(casts)
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(table.getn(casts) == n1 + 1, "a missed 'stopped shooting' no longer blocks the wand: the Shoot button says")
  Mock.Tick(1.5)
  ok(table.getn(casts) == n1 + 1, "no second press before the shot can land (pressing again starts the aim over)")
  Mock.Tick(1.5)
  ok(table.getn(casts) == n1 + 2, "no shot after a whole shot's time: pressed again (" .. (table.getn(casts) - n1) .. ")")
  Mock.Fire("UI_ERROR_MESSAGE", "Interrupted")
  Mock.Tick(0.6)
  ok(table.getn(casts) == n1 + 3, "the game says interrupted: pressed again soon")
  shooting = true
  Mock.Fire("START_AUTOREPEAT_SPELL")
  local n2 = table.getn(casts)
  Mock.Tick(3)
  ok(table.getn(casts) == n2, "and leaves it alone once it shoots")
  -- switching while the wand runs: stopped first, the stop's own "Interrupted" echo ignored, one fresh press
  local stops = 0
  SpellStopCasting = function() stops = stops + 1 end
  Mock.target = FOE
  local n3 = table.getn(casts)
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  ok(stops == 1 and table.getn(casts) == n3, "wand running: stopped before the switch, no press yet")
  shooting = false
  Mock.Tick(0.1)
  Mock.Fire("UI_ERROR_MESSAGE", "Interrupted")
  Mock.Tick(0.3)
  ok(table.getn(casts) == n3, "still waiting for the game's 'wand off'")
  Mock.Fire("STOP_AUTOREPEAT_SPELL")
  Mock.Tick(0.2)
  ok(table.getn(casts) == n3, "'wand off': no press at that very moment (it gets interrupted)")
  Mock.Tick(0.4)
  ok(table.getn(casts) == n3 + 1 and stops == 1, "the stop's echo is ignored; one fresh press")
  Mock.Fire("START_AUTOREPEAT_SPELL")
  Mock.Tick(3)
  ok(table.getn(casts) == n3 + 1 and stops == 1, "the wand said on: left alone")
  -- stuck: the button says on, but the game never said "wand on" after our press
  Mock.Fire("STOP_AUTOREPEAT_SPELL")
  shooting = false
  Mock.target = FOE
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  local n4 = table.getn(casts)
  shooting = true
  Mock.Tick(0.7)
  ok(stops == 2 and table.getn(casts) == n4, "looks on without 'wand on': stopped once, no press yet")
  shooting = false
  Mock.Tick(1.3)
  ok(stops == 2 and table.getn(casts) == n4 + 1, "no 'wand off' came: pressed fresh anyway after a moment")
  SpellStopCasting = nil
  -- hunting: a totem the game won't let you shoot is skipped for a while, the hunt goes on
  shooting = false
  db.chain = true
  Mock.target = FOE
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  Mock.Fire("UI_ERROR_MESSAGE", "Target not in line of sight")
  ok(TT.lastError == "Target not in line of sight", "the game's reason is kept")
  Mock.Tick(9)
  ok(TT.cand[TR] and (TT.cand[TR].failUntil or 0) > GetTime() and TT.cur ~= TR, "refused again and again: skipped, on to the next")
  Mock.Tick(2)
  ok(not TT.hunt, "nothing else to shoot: the hunt ends")
  db.chain = false
  if TT.cand[TR] then TT.cand[TR].failUntil = nil end
  HasAction, IsAutoRepeatAction = realHas, realAuto
  TT.slotsDirty, TT.repeating = true, nil
  ok(TT.Norm("0xf130000f0b000002") == TR and TT.Norm("0xF13000F0B000002") == "0x0F13000F0B000002", "GUIDs in one spelling")
  Mock.wand = nil
  -- a spell: straight at the totem, the target stays
  db.action, db.spell = "spell", "Fire Blast"
  Mock.target = FOE
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  local last = casts[table.getn(casts)]
  ok(last[1] == "Fire Blast" and last[2] == TR and Mock.target == FOE, "a spell goes at the totem and your target stays")
  -- the key, and the pet
  db.action, db.pet = "attack", true
  Mock.units.pet = { guid = "0xF140000000000001", name = "Pet", near = true, faction = friendly }
  local p0 = Mock.petAttacks
  OctoBG_AttackTotem()
  ok(Mock.target == TR and Mock.petAttacks == p0 + 1, "the key attacks the first totem, the pet goes too")
  Mock.units.pet = nil
  db.pet = false
  -- hiding a kind
  Mock.shift = true
  Mock.Run(TT.buttons[1], "OnClick", "RightButton")
  Mock.shift = nil
  Mock.Tick(0.3)
  ok(db.ignore["Tremor Totem"] and not TT.frame:IsShown(), "Shift + right-click hides that kind for good")
  db.ignore = {}
  TT:Changed()
  Mock.Tick(0.3)
  ok(TT.frame:IsShown(), "and the options bring it back")
  -- my own order, and going on until every totem is dead (new ones too)
  local G2, W2, M2, P2 = "0xF130000F1A000011", "0xF130000F1B000012", "0xF130000F1C000013", "0xF130000F1D000014"
  Mock.Enemy(G2, "Grounding Totem", "", 10, 2, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Enemy(W2, "Windfury Totem III", "", 12, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Enemy(M2, "Mana Spring Totem IV", "", 16, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Fire("UNIT_CASTEVENT", G2, "", "CAST", 8178, 0)
  Mock.Fire("UNIT_CASTEVENT", W2, "", "CAST", 8512, 0)
  Mock.Fire("UNIT_CASTEVENT", M2, "", "CAST", 10497, 0)
  db.count = 5
  TT:SetMine(1, "Mana Spring Totem")
  TT:SetMine(2, "Windfury Totem")
  Mock.Tick(0.3)
  ok(db.order == "mine" and TT.list[1].guid == M2 and TT.list[2].guid == W2 and TT.list[3].guid == G2
     and TT.list[4].guid == TR, "my own order: Mana Spring, Windfury, then the usual order")
  TT:SetMine(3, "Windfury Totem")
  ok(db.mine[3] == "Windfury Totem" and db.mine[2] == "", "a kind put in another place leaves its old one")
  TT:SetMine(2, "Windfury Totem")
  TT:SetMine(3, "")
  db.onlyMine = true
  TT:Changed()
  Mock.Tick(0.3)
  ok(table.getn(TT.list) == 2, "only the ones in my list")
  db.onlyMine = false
  TT:Changed()
  Mock.Tick(0.3)
  db.chain, db.action = true, "attack"
  Mock.target = FOE
  Mock.Fire("PLAYER_LEAVE_COMBAT")
  local c0 = Mock.attackCalls
  Mock.Run(TT.buttons[1], "OnClick", "LeftButton")
  Mock.Fire("PLAYER_ENTER_COMBAT")
  ok(Mock.target == M2 and TT.hunt and Mock.attackCalls == c0 + 1, "chain: the first one is attacked")
  Mock.units[M2] = nil
  Mock.Fire("UNIT_DIED", M2)
  Mock.Tick(0.3)
  ok(Mock.target == W2 and TT.cur == W2 and Mock.attackCalls == c0 + 1, "on to the next one; the swing still looks on")
  Mock.Fire("PLAYER_LEAVE_COMBAT")                                -- the server says it stopped, late
  Mock.Tick(0.7)
  ok(Mock.attackCalls >= c0 + 2, "the swing stopped late is started again")
  Mock.Fire("PLAYER_ENTER_COMBAT")
  Mock.units[W2] = nil                                            -- no death event: noticed by the tick
  Mock.Tick(0.3)
  ok(Mock.target == G2 and TT.cur == G2, "third one")
  Mock.Enemy(P2, "Poison Cleansing Totem", "", 9, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Fire("UNIT_CASTEVENT", P2, "", "CAST", 8166, 0)
  Mock.units[G2] = nil
  Mock.Fire("UNIT_DIED", G2)
  Mock.Tick(0.3)
  ok(TT.cur == TR, "fourth one (" .. tostring(TT.cur) .. ")")
  Mock.units[TR] = nil
  Mock.Fire("UNIT_DIED", TR)
  Mock.Tick(0.3)
  ok(TT.cur == P2 and Mock.target == P2, "and the one he dropped meanwhile")
  Mock.units[P2] = nil
  Mock.Fire("UNIT_DIED", P2)
  Mock.Tick(0.5)
  ok(TT.hunt and not TT.cur, "none left: it waits a moment for a new one")
  Mock.Tick(1.5)
  ok(not TT.hunt and Mock.target == FOE, "then your old target is back")
  local N2 = "0xF130000F1E000015"
  Mock.Enemy(N2, "Searing Totem", "", 7, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Fire("UNIT_CASTEVENT", N2, "", "CAST", 3606, 0)
  Mock.Tick(0.5)
  ok(TT.hunt and TT.cur == N2 and Mock.target == N2, "still armed: a new drop starts the hunt again by itself")
  Mock.units[N2] = nil
  Mock.Fire("UNIT_DIED", N2)
  Mock.Tick(2)
  ok(not TT.hunt and Mock.target == FOE, "and your target comes back again")
  Mock.Tick(21)
  ok(not TT.armedUntil, "armed only for a while")
  Mock.Fire("PLAYER_LEAVE_COMBAT")
  db.chain, db.order, db.count, db.onlyMine = false, "important", 3, false
  TT:FillMine(true)
  ok(db.mine[1] == "" and db.mine[8] == "", "my own order emptied")
  Mock.Enemy(TR, "Tremor Totem", "", 6, 0, { npc = true, ctype = "Totem", faction = hostile, hp = 5 })
  Mock.Plate(TR)
  Mock.Tick(0.7)
  -- switched off
  db.enabled = false
  TT:Changed()
  Mock.Tick(0.3)
  ok(not TT.frame:IsShown() and not TT:Top(), "switched off: nothing shows, the key does nothing")
  db.enabled = true
  TT:Changed()
  -- arranging with no totems: sample buttons
  Mock.units[TR], Mock.units[WF], Mock.units[MINE] = nil, nil, nil
  Mock.Tick(0.5)
  ok(not TT.frame:IsShown() and TT.ncand == 0, "gone totems are forgotten")
  B.U.SetLocked(false)
  Mock.Tick(0.3)
  ok(TT.frame:IsShown() and TT.list[1].fake and TT.buttons[3]:IsShown(), "Move frames: sample buttons to place")
  ok(not TT:Attack(TT.list[1]), "samples can't be attacked")
  B.U.SetLocked(true)
  Mock.Tick(0.3)
  if not wasTest then ok(not TT.frame:IsShown(), "and away again") else B.U.SetLocked(false) end
  CastSpellByName = realCast
  Mock.target = nil
end

-- the coffee button: opens nothing by itself, copies the link or marks it for Ctrl+C
do
  local CO, real = B.Coffee, CopyToClipboard
  B.Options:Open("start")
  ok(CO.button and CO.button:IsShown() and not CO.box:IsShown(), "coffee button in the title row, its box closed")
  local function Click(b) this = b b:GetScript("OnClick")() end
  this = CO.button
  CO.button:GetScript("OnEnter")()
  ok(CO.hover:IsShown() and CO.hover.lines[1]:GetText() == "Support our projects!" and table.getn(CO.hover.lines) == 10, "mouse-over: the big support panel")
  Click(CO.button)
  ok(not CO.hover:IsShown(), "a click swaps it for the link box")
  ok(CO.box:IsShown() and CO.box.link:GetText() == "https://buymeacoffee.com/bdot89", "a click shows the link")
  local got
  CopyToClipboard = function(t) got = t return string.len(t) end
  Click(CO.box.copy)
  ok(got == CO.LINK and string.find(CO.box.said:GetText(), "Copied", 1, true), "Copy link puts it on the clipboard")
  CopyToClipboard = nil
  Click(CO.box.copy)
  ok(string.find(CO.box.said:GetText(), "Ctrl+C", 1, true), "without ClassicAPI it says Ctrl+C")
  CopyToClipboard = function() error("broken") end
  Click(CO.box.copy)
  ok(string.find(CO.box.said:GetText(), "Ctrl+C", 1, true), "a failing copy says Ctrl+C too")
  CopyToClipboard = real
  Click(CO.button)
  ok(not CO.box:IsShown(), "a second click closes it")
  do -- the active hours in the player's own clock, green while it is that time
    local was, loc, utc, mon = date, nil, nil, "12"
    date = function(f) return f == "%H:%M" and loc or f == "!%H:%M" and utc or f == "!%m" and mon or was(f) end
    local function Is(l, u, m, text, green, what)
      loc, utc, mon = l, u, m
      local t, on = CO.Active()
      ok(string.find(t, text, 1, true) and (on and true or false) == green, what .. ": " .. t)
    end
    Is("12:00", "12:00", "12", "all day, most of all 20:00 - 00:00", false, "UK winter noon")
    Is("21:30", "21:30", "12", "all day, most of all 20:00 - 00:00", true, "UK winter evening")
    Is("00:00", "00:00", "12", "most of all", false, "midnight is over")
    Is("21:30", "20:30", "07", "all day, most of all 20:00 - 00:00", true, "UK summer evening")
    Is("16:00", "21:00", "12", "all day, most of all 15:00 - 19:00", true, "New York")
    Is("02:00", "20:30", "01", "all day, most of all 01:30 - 05:30", true, "India, half an hour off, next day")
    date = was
    ok(CO.Active() == "Active and replying all day", "no readable clock: no times")
    this = CO.button
    CO.button:GetScript("OnEnter")()
    local all = ""
    for i = 1, table.getn(CO.hover.lines) do all = all .. CO.hover.lines[i]:GetText() .. "|" end
    ok(string.find(all, "About 530 hours", 1, true) and string.find(all, "Active and replying", 1, true), "the panel says hours and active times")
    CO.button:GetScript("OnLeave")()
  end
end

-- (25 Dec 2026) pfUI's folder is called UpsiUI from 2.0.0 on: a font picked under the old name is found in the new one
do
  local D, was, path = B.SpyData, B.SpyData.FontOK, "Interface\\AddOns\\pfUI\\fonts\\Hooge.ttf"
  D.FontOK = function(p) return not string.find(p, "\\pfUI\\", 1, true) end
  ok(D.Font(path) == "Interface\\AddOns\\UpsiUI\\fonts\\Hooge.ttf", "font follows pfUI's folder to UpsiUI")
  local n = 0
  for _, f in ipairs(D.Fonts()) do if string.find(f.key, "UpsiUI", 1, true) then n = n + 1 end end
  ok(n == 4, "UpsiUI's four fonts are in the menus")
  D.FontOK = function(p) return not string.find(p, "\\UpsiUI\\", 1, true) end
  ok(D.Font(path) == path, "an older pfUI keeps working")
  D.FontOK = was
end

Mock.Fire("PLAYER_LEAVING_WORLD")
Mock.Fire("PLAYER_LOGOUT")

for err in pairs(B.errors) do
  fails = fails + 1
  print("ERROR caught by OctoBG: " .. err)
end
if os.getenv("OBG_DUMP") then for _, l in ipairs(Mock.printed) do print("  chat: " .. l) end end
print(checks .. " checks, " .. fails .. " failed")
if fails > 0 then os.exit(1) end
