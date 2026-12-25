-- OctoBG :: totem killer
-- Enemy totems within a range you pick get a button each (the most important
-- first). A click targets that totem and does what you chose: melee attack,
-- wand, Auto Shot, your bow / gun / thrown weapon, a spell, or only target it.
-- When the totem dies your old target comes back. Works everywhere: battle-
-- grounds, arenas, duels, the open world, dungeons.
--
-- Finding them: this client cannot list the units around you, so a totem is
-- noticed the moment anything names its GUID: its nameplate (twice a second),
-- any cast, hit, heal or aura event with it (nampower, SuperWoW), your target
-- or mouseover. A GUID is a totem when UnitCreatureType says so (SuperWoW takes
-- GUIDs). Player GUIDs are thrown out by their first digits and every other
-- GUID is asked once, so the events cost next to nothing in a raid.
--
-- Eviction: candidates leave when their GUID is gone or dead (40 at most);
-- the "not a totem" memory is wiped at 800 and on every loading screen.

local B = OctoBG
local U = B.U
local TT = { cand = {}, ncand = 0, known = {}, nknown = 0, list = {}, buttons = {}, nextEval = 0, nextPlates = 0 }
B.Totems = TT

-- (off until you want it, 25 Dec 2026: it targets and attacks)
B.DEFAULTS.totems = { enabled = false, range = 30, count = 3, order = "important", action = "auto", spell = "",
                      pet = false, back = true, chain = false, sight = false, sound = false, names = true, ignore = {},
                      mine = {}, onlyMine = false }

local MAX, SZ, GAP = 5, 38, 6
TT.SLOTS = 8          -- places in "my own order"
local ICONS = "Interface\\Icons\\"
local UNKNOWN = { 30, "Spell_Totem_WardOfDraining" }

-- Name without its rank -> how much it matters (1 = kill first), icon.
-- Icons from this client's Spell.dbc / SpellIcon.dbc (patch-O); the order is a
-- PvP judgement: what stops your spells and fears first, then what wins fights.
TT.KINDS = {
  ["Grounding Totem"] = { 1, "Spell_Nature_GroundingTotem" },
  ["Tremor Totem"] = { 2, "Spell_Nature_TremorTotem" },
  ["Mana Tide Totem"] = { 3, "Spell_Frost_SummonWaterElemental" },
  ["Windfury Totem"] = { 4, "Spell_Nature_Windfury" },
  ["Poison Cleansing Totem"] = { 5, "Spell_Nature_PoisonCleansingTotem" },
  ["Disease Cleansing Totem"] = { 6, "Spell_Nature_DiseaseCleansingTotem" },
  ["Earthbind Totem"] = { 7, "Spell_Nature_StrengthOfEarthTotem02" },
  ["Earthgrab Totem"] = { 7, "Spell_Nature_NatureTouchDecay" },
  ["Healing Stream Totem"] = { 8, "INV_Spear_04" },
  ["Mana Spring Totem"] = { 9, "Spell_Nature_ManaRegenTotem" },
  ["Searing Totem"] = { 10, "Spell_Fire_SearingTotem" },
  ["Magma Totem"] = { 11, "Spell_Fire_SelfDestruct" },
  ["Fire Nova Totem"] = { 12, "Spell_Fire_SealOfFire" },
  ["Stoneclaw Totem"] = { 13, "Spell_Nature_StoneClawTotem" },
  ["Grace of Air Totem"] = { 14, "Spell_Nature_InvisibilityTotem" },
  ["Strength of Earth Totem"] = { 15, "Spell_Nature_EarthBindTotem" },
  ["Flametongue Totem"] = { 16, "Spell_Nature_GuardianWard" },
  ["Stoneskin Totem"] = { 17, "Spell_Nature_StoneSkinTotem" },
  ["Windwall Totem"] = { 18, "Spell_Nature_EarthBind" },
  ["Tranquil Air Totem"] = { 19, "Spell_Nature_Brilliance" },
  ["Elemental Protection Totem"] = { 20, "Spell_Nature_NullWard" },
  ["Fire Resistance Totem"] = { 21, "Spell_FireResistanceTotem_01" },
  ["Frost Resistance Totem"] = { 22, "Spell_FrostResistanceTotem_01" },
  ["Nature Resistance Totem"] = { 23, "Spell_Nature_NatureResistanceTotem" },
  ["Sentry Totem"] = { 25, "Spell_Nature_RemoveCurse" },
}

TT.ACTIONS = {
  { key = "auto", label = "Best for my class" },
  { key = "attack", label = "Melee attack" },
  { key = "wand", label = "Wand (Shoot)" },
  { key = "shot", label = "Auto Shot (hunters)" },
  { key = "ranged", label = "Bow, gun or thrown weapon" },
  { key = "spell", label = "A spell I pick" },
  { key = "target", label = "Only target it" },
}
TT.ORDERS = { { key = "important", label = "Most important first" }, { key = "near", label = "Nearest first" },
              { key = "mine", label = "My own order (below)" } }

-- Every kind for the "my own order" menus: empty first, then by importance.
TT.KIND_OPTIONS = { { key = "", label = "-" } }
do
  local names = {}
  for k in pairs(TT.KINDS) do table.insert(names, k) end
  table.sort(names, function(a, b)
    local x, y = TT.KINDS[a][1], TT.KINDS[b][1]
    if x ~= y then return x < y end
    return a < b
  end)
  for i = 1, table.getn(names) do
    table.insert(TT.KIND_OPTIONS, { key = names[i], label = string.gsub(names[i], " Totem$", "") })
  end
end

-- Puts a kind in a place of my own order; it leaves any other place it had.
function TT:SetMine(slot, kind)
  local m = B.db.totems.mine
  if kind and kind ~= "" then
    for i = 1, self.SLOTS do
      if i ~= slot and m[i] == kind then m[i] = m[slot] or "" end
    end
  end
  m[slot] = kind or ""
  if kind and kind ~= "" then B.db.totems.order = "mine" end
  self:Changed()
end

-- My own order filled with the usual one / emptied.
function TT:FillMine(empty)
  local m = B.db.totems.mine
  for i = 1, self.SLOTS do
    local o = self.KIND_OPTIONS[i + 1]
    m[i] = (not empty and o) and o.key or ""
  end
  self:Changed()
end

-- kind -> place in my own order, and whether the list has anything in it.
local function MineIndex(db)
  local idx, any = {}, false
  local m = db.mine or {}
  for i = 1, TT.SLOTS do
    local k = m[i]
    if k and k ~= "" and not idx[k] then
      idx[k] = i
      any = true
    end
  end
  return idx, any
end

local RANGED_SPELL = { Bows = "Shoot Bow", Guns = "Shoot Gun", Crossbows = "Shoot Crossbow", Thrown = "Throw", Wands = "Shoot" }

-- "Searing Totem IV" -> "Searing Totem"
local function Base(name)
  local b = string.gsub(name or "", " [IVX]+$", "")
  return b
end
TT.Base = Base

local function Dead(guid)
  local ok, d = pcall(UnitIsDead, guid)
  return ok and d and true or false
end

-- One spelling for every GUID ("0x" + 16 upper-case hex digits, nampower's), so a totem
-- seen by its nameplate, by an event and as your target is always the same key.
local function Norm(g)
  if type(g) ~= "string" or not U.IsGuid(g) then return g end
  local h = string.upper(string.sub(g, 3))
  local n = string.len(h)
  if n < 16 then h = string.rep("0", 16 - n) .. h end
  return "0x" .. h
end
TT.Norm = Norm
local function Target() return Norm(U.GuidOf("target")) end

-- Debug trace: /obg totem debug
local function Trace(msg)
  if TT.debug then B:Print("|cff88ccffTotem|r " .. string.format("%.1f", GetTime()) .. " " .. msg) end
end
local function Short2(g)
  local c = g and TT.cand[g]
  return c and c.base or tostring(g)
end

-- ---------------------------------------------------------------- your bars
-- Is the swing / wand / Auto Shot really running? The game's events about it can come
-- late or be missed, so the real answer comes from your action bars: the Attack button
-- (IsCurrentAction) and the Shoot / Auto Shot button (IsAutoRepeatAction).

local REPEAT_NAMES = { ["Shoot"] = true, ["Auto Shot"] = true, ["Shoot Bow"] = true, ["Shoot Gun"] = true,
                       ["Shoot Crossbow"] = true, ["Throw"] = true }
local tip
local function ActionName(slot)
  if not tip then
    tip = CreateFrame("GameTooltip", "OctoBGTotemTip", nil, "GameTooltipTemplate")
  end
  if not tip or not tip.SetAction then return nil end
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:ClearLines()
  tip:SetAction(slot)
  local fs = getglobal("OctoBGTotemTipTextLeft1")
  local t = fs and fs.GetText and fs:GetText()
  tip:Hide()
  return t
end

function TT:ScanSlots()
  self.slotsDirty = false
  self.attackSlot, self.repeatSlot = nil, {}
  if not HasAction then return end
  for i = 1, 120 do
    if HasAction(i) and not (GetActionText and GetActionText(i)) then     -- macros left out
      local ok, name = pcall(ActionName, i)
      name = ok and name or nil
      if name == "Attack" or (not name and IsAttackAction and IsAttackAction(i)) then
        self.attackSlot = self.attackSlot or i
      elseif name and REPEAT_NAMES[name] and not self.repeatSlot[name] then
        self.repeatSlot[name] = i
      end
    end
  end
end

-- running, sure (true = read off a button, false = only the events' word)
function TT:Running(kind, spell)
  if self.slotsDirty ~= false then self:ScanSlots() end
  if kind == "attack" then
    local s = self.attackSlot
    if s and IsCurrentAction then return IsCurrentAction(s) and true or false, true end
    return self.melee and true or false, false
  end
  local s = spell and self.repeatSlot[spell]
  if s and IsAutoRepeatAction then return IsAutoRepeatAction(s) and true or false, true end
  return self.repeating and true or false, false
end
B:On("ACTIONBAR_SLOT_CHANGED", function() TT.slotsDirty = true end)
B:On("SPELLS_CHANGED", function() TT.slotsDirty = true end)

-- ---------------------------------------------------------------- finding

function TT:Recheck()
  self.on = (B.db and B.db.totems.enabled and B.env.superwow) and true or false
end

function TT:Consider(guid)
  guid = Norm(guid)
  if not self.on or type(guid) ~= "string" or self.cand[guid] or self.known[guid] == false then return end
  if string.sub(guid, 3, 6) == "0000" or not B.env.safe then return end     -- a player
  if not U.GuidExists(guid) then return end
  local ok, kind = pcall(UnitCreatureType, guid)
  if not ok or kind ~= "Totem" then
    if self.nknown >= 800 then self.known, self.nknown = {}, 0 end
    self.known[guid] = false
    self.nknown = self.nknown + 1
    return
  end
  if self.ncand >= 40 then return end
  local name = UnitName(guid) or "Totem"
  local base = Base(name)
  local k = self.KINDS[base] or UNKNOWN
  self.cand[guid] = { guid = guid, name = name, base = base, prio = k[1], icon = ICONS .. k[2] }
  self.ncand = self.ncand + 1
  self.nextEval = 0
end

function TT:Drop(guid)
  if self.cand[guid] then
    self.cand[guid] = nil
    self.ncand = self.ncand - 1
  end
end

-- Nameplates: ClassicAPI's list of GUIDs, else the plates among WorldFrame's
-- children (nampower: GetName(1) is the plate's GUID).
function TT:ScanPlates()
  if C_NamePlate and C_NamePlate.GetNamePlateGUIDs then
    local r = { pcall(C_NamePlate.GetNamePlateGUIDs) }
    if r[1] then
      if type(r[2]) == "table" then
        for _, g in pairs(r[2]) do self:Consider(g) end
      else
        for i = 2, table.getn(r) do self:Consider(r[i]) end
      end
      return
    end
  end
  if not B.env.nampower then return end
  local kids = { WorldFrame:GetChildren() }
  for i = 1, table.getn(kids) do
    local ok, g = pcall(kids[i].GetName, kids[i], 1)
    if ok and g then self:Consider(g) end
  end
end

local function One(ev, a) TT:Consider(a) end
local function Two(ev, a, b)
  TT:Consider(a)
  TT:Consider(b)
end
B:On("UNIT_CASTEVENT", Two)                                   -- caster, target
B:On("SPELL_GO_OTHER", function(ev, item, spell, caster, target)
  TT:Consider(caster)
  TT:Consider(target)
end)
B:On("SPELL_DAMAGE_EVENT_OTHER", Two)                         -- target, caster
B:On("SPELL_DAMAGE_EVENT_SELF", One)                          -- target
B:On("SPELL_HEAL_BY_OTHER", function(ev, target, caster) TT:Consider(caster) end)
B:On("AURA_CAST_ON_OTHER", function(ev, spell, caster) TT:Consider(caster) end)
B:On("AURA_CAST_ON_SELF", function(ev, spell, caster) TT:Consider(caster) end)
B:On("BUFF_ADDED_OTHER", One)
B:On("UNIT_AURA_GUID", One)
B:On("UNIT_FLAGS_GUID", One)
B:On("UNIT_MODEL_CHANGED_GUID", One)
B:On("PLAYER_TARGET_CHANGED", function()
  local g = Target()
  TT:Consider(g)
  -- you picked someone who is not a totem yourself: the hunt stops, your new target stays
  if TT.hunt and g and g ~= TT.cur and g ~= TT.restoring and not TT.cand[g] and not Dead(g) then
    Trace("you targeted " .. tostring(UnitName("target")) .. ": hunt stops")
    TT.hunt, TT.huntIdle, TT.prev = nil, nil, nil
  end
  -- armed after a hunt: picking someone else yourself disarms it
  if not TT.hunt and TT.armedUntil and g and g ~= TT.restoring and not TT.cand[g] then
    Trace("you targeted " .. tostring(UnitName("target")) .. ": no longer armed")
    TT.armedUntil = nil
  end
end)
B:On("UPDATE_MOUSEOVER_UNIT", function() TT:Consider(U.GuidOf("mouseover")) end)
B:On("UNIT_DIED", function(ev, guid)
  guid = Norm(guid)
  if guid and TT.cand[guid] then
    TT:Drop(guid)
    TT.nextEval = 0
    if guid == TT.cur then TT:Gone() end
  end
end)
B:On("PLAYER_ENTERING_WORLD", function()
  TT.cand, TT.ncand, TT.known, TT.nknown = {}, 0, {}, 0
  TT.cur, TT.prev, TT.want, TT.hunt, TT.huntIdle, TT.armedUntil = nil, nil, nil, nil, nil, nil
  TT:Recheck()
end)

-- Are you swinging / shooting? (so a second click never switches it off)
B:On("PLAYER_ENTER_COMBAT", function() TT.melee = true end)
B:On("PLAYER_LEAVE_COMBAT", function() TT.melee = nil end)
B:On("START_AUTOREPEAT_SPELL", function()
  TT.repeating = true
  if TT.want then
    TT.want.started = GetTime()
    Trace("game says: wand on")
  end
end)
-- why the game refused (for the trace and the skip line). For the wand only "wand on"
-- after a press counts as working, so a refusal is just noted; melee looks again soon.
local function Refused(why)
  local w = TT.want
  if not w or not why or why == "" then return end
  local now = GetTime()
  TT.lastError = why
  Trace("game says: " .. why)
  if (w.refusedAt or 0) < now - 0.2 then w.nrefused = (w.nrefused or 0) + 1 end   -- "Interrupted" comes twice
  w.refusedAt = now
  if w.kind ~= "repeat" and w.at > now + 0.5 then w.at = now + 0.5 end
end
B:On("UI_ERROR_MESSAGE", function(ev, msg) Refused(msg) end)
B:On("SPELLCAST_FAILED", function() Refused("cast failed") end)
B:On("SPELLCAST_INTERRUPTED", function() Refused("interrupted") end)
B:On("STOP_AUTOREPEAT_SPELL", function()
  TT.repeating = nil
  if TT.want then
    TT.want.offAt = GetTime()
    TT.want.started = nil     -- on and off can come in the same frame (same GetTime): off was last
    Trace("game says: wand off")
  end
end)

-- ---------------------------------------------------------------- the list

local function ByPrio(a, b)
  if a.rank ~= b.rank then return a.rank < b.rank end
  return (a.dist or 999) < (b.dist or 999)
end
local function ByDist(a, b)
  local x, y = a.dist or 999, b.dist or 999
  if x ~= y then return x < y end
  return a.rank < b.rank
end

local function DistanceTo(guid)
  local d = U.Distance(guid)
  if d then return d end
  local px, py = U.Position("player")
  local x, y = U.Position(guid)
  if px and x then return math.sqrt((px - x) * (px - x) + (py - y) * (py - y)) end
  return nil
end

local SAMPLES = {
  { fake = true, name = "Grounding Totem", base = "Grounding Totem", prio = 1, dist = 12, icon = ICONS .. "Spell_Nature_GroundingTotem" },
  { fake = true, name = "Tremor Totem", base = "Tremor Totem", prio = 2, dist = 18, icon = ICONS .. "Spell_Nature_TremorTotem" },
  { fake = true, name = "Windfury Totem", base = "Windfury Totem", prio = 4, dist = 26, icon = ICONS .. "Spell_Nature_Windfury" },
}

-- The enemy totems in range now, in the chosen order.
function TT:Collect(now)
  local db = B.db.totems
  local list = self.list
  for i = table.getn(list), 1, -1 do table.remove(list, i) end
  local mine, any = MineIndex(db)
  local own = (db.order == "mine")
  local only = db.onlyMine and any
  for guid, c in pairs(self.cand) do
    if not U.GuidExists(guid) or Dead(guid) then
      self:Drop(guid)
    elseif not db.ignore[c.base] and not (only and not mine[c.base]) and (c.skipUntil or 0) <= now then
      if not UnitCanAttack("player", guid) then
        c.skipUntil = now + 2          -- a friend's totem: looked at again now and then (duels)
      else
        c.dist = DistanceTo(guid)
        if (not c.dist or c.dist <= db.range) and not (db.sight and U.InSight(guid) == false) then
          table.insert(list, c)
          if not c.told then
            c.told, c.flash = true, now + 0.8
            if db.sound and PlaySound then PlaySound("TellMessage") end
          end
        end
      end
    end
  end
  if not list[1] and B.test then
    for i = 1, table.getn(SAMPLES) do table.insert(list, SAMPLES[i]) end
  end
  for i = 1, table.getn(list) do
    local c = list[i]
    c.rank = own and (mine[c.base] or (100 + c.prio)) or c.prio
  end
  table.sort(list, (db.order == "near") and ByDist or ByPrio)
  return list
end

-- ---------------------------------------------------------------- attacking

-- What a click does now: kind ("attack", "repeat", "cast", "spell", "target"), spell, label.
function TT:Mode(e)
  local db = B.db.totems
  local a = db.action
  local _, class = UnitClass("player")
  if a == "auto" then
    if class == "HUNTER" then
      a = (e and e.dist and e.dist < 8) and "attack" or "shot"
    elseif HasWandEquipped and HasWandEquipped() then
      a = "wand"
    else
      a = "attack"
    end
  end
  if a == "wand" then return "repeat", "Shoot", "Wand" end
  if a == "shot" then return "repeat", "Auto Shot", "Auto Shot" end
  if a == "ranged" then
    if class == "HUNTER" then return "repeat", "Auto Shot", "Auto Shot" end
    local spell = "Throw"
    local link = GetInventoryItemLink and GetInventoryItemLink("player", 18)
    local _, _, id = string.find(link or "", "item:(%d+)")
    if id and GetItemInfo then
      local _, _, _, _, _, sub = GetItemInfo(tonumber(id))
      spell = RANGED_SPELL[sub or ""] or spell
    end
    if spell == "Shoot" then return "repeat", spell, "Wand" end
    return "cast", spell, spell
  end
  if a == "spell" then return "spell", db.spell or "", (db.spell ~= "" and db.spell) or "no spell set" end
  if a == "target" then return "target", nil, "Target" end
  return "attack", nil, "Attack"
end

-- Starts the swing / shot. Shoot and Auto Shot are pressed on your own bar button when it
-- is there (exactly your click); after two refusals in a row every other try goes
-- through CastSpellByName instead, so if one way is refused the other gets its turn.
local function Go(kind, spell, try, refused)
  if kind == "attack" then
    if AttackTarget then AttackTarget() end
    return "attack"
  end
  local slot = spell and TT.repeatSlot and TT.repeatSlot[spell]
  if slot and UseAction and math.mod(try or 1, 2) == 1 then
    UseAction(slot)
    return "button"
  end
  CastSpellByName(spell)
  return "by name"
end

-- How long a fresh shot needs before it lands: your ranged weapon's speed + a margin
-- (in game a wand shot hit 1.2 s after the press; pressing again before that starts
-- the aim over, so the shot never lands).
local function ShotTime(kind)
  if kind == "attack" then return 1.0 end
  local speed = UnitRangedDamage and UnitRangedDamage("player")
  if type(speed) ~= "number" or speed <= 0 then speed = 2 end
  return speed + 0.6
end
TT.ShotTime = ShotTime

-- Targets the totem and does the chosen thing. True when it went through.
function TT:Attack(e)
  if not e or e.fake then return false end
  local db = B.db.totems
  local kind, spell = self:Mode(e)
  if kind == "spell" then
    if spell == "" then
      B:Print("Totem killer: no spell set - type one on its options page (/obg totem options)")
      return false
    end
    pcall(CastSpellByName, spell, e.guid)     -- SuperWoW: straight at the totem, your target stays
    if db.chain then
      self.cur, self.want, self.hunt, self.huntIdle = e.guid, nil, true, nil
    end
    return true
  end
  local had = Target()
  local switched = (had ~= e.guid)
  local stopped = false
  if switched then
    -- who to go back to: kept from the start of a hunt (later targets are only totems)
    if not self.hunt then
      if not had then self.prev = nil
      elseif not self.cand[had] and not Dead(had) then self.prev = had end
    end
    -- In game: switching target while the wand still fires at the dead totem cuts the
    -- shot off ("Interrupted") and leaves Shoot stuck - presses after that did nothing.
    -- So the wand is stopped first, then the target changes, then Shoot is pressed fresh.
    if kind == "repeat" and SpellStopCasting and (self:Running(kind, spell) or self.repeating) then
      SpellStopCasting()
      stopped = true
      Trace("wand stopped before the switch")
    end
    TargetUnit(e.guid)
    if Target() ~= e.guid then
      Trace("can't target " .. e.base .. " (target is " .. tostring(Target()) .. ", wanted " .. e.guid .. ")")
      UIErrorsFrame:AddMessage(e.name .. " can't be targeted from here", 1, 0.3, 0.2)
      return false
    end
  end
  self.cur = e.guid
  self.want = nil
  if db.chain then self.hunt, self.huntIdle, self.armedUntil = true, nil, nil end
  if kind == "attack" or kind == "repeat" then
    -- Swing / Shoot are on / off switches. Whether one runs is read off your action bar
    -- (sure) or, without the button there, from the game's events (which can lag).
    -- While you are on this totem it is checked again and again and started when it
    -- is not running: without end when read off the bar, 3 tries on the events' word.
    local running, sure = self:Running(kind, spell)
    local tries = 0
    local now = GetTime()
    self.lastError = nil
    self.want = { kind = kind, spell = spell, guid = e.guid, tries = 0, nrefused = 0, since = now }
    if stopped then
      -- pressed once the game says "wand off" (+ a beat; see KeepShooting)
      running = false
      self.want.waitOff, self.want.stopAt, self.want.at = true, now, now + 0.1
    elseif not running then
      Go(kind, spell, 1)
      tries = 1
      self.want.lastGo = now
      -- the wand: "wand on" is looked for half a second later; melee: a swing later
      self.want.at = now + ((kind == "repeat") and 0.5 or ShotTime(kind))
    elseif kind == "repeat" then
      -- shooting this one already (a second click): counts as on
      self.want.lastGo, self.want.started, self.want.at = now, now, now + 0.5
    else
      -- already shooting / swinging: the target switch may cut it off ("Interrupted"),
      -- which brings the next look forward; otherwise it is looked at once a shot later
      self.want.at = now + ((kind == "attack") and 0.4 or 0.6)
    end
    self.want.tries = tries
    Trace("on " .. e.base .. (switched and " (switched)" or "") .. ": " .. (spell or "attack")
      .. (stopped and " pressed after 'wand off'" or (running and " already running" or " started"))
      .. (sure and "" or " [no button on your bars: guessing]"))
  elseif kind == "cast" then
    Go(kind, spell)
  end
  if db.pet and PetAttack and UnitExists("pet") then PetAttack() end
  return true
end

-- The next totem while hunting (not the one just gone, not one that failed a moment ago).
function TT:Next(old)
  local now = GetTime()
  local list = self:Collect(now)
  for i = 1, table.getn(list) do
    local e = list[i]
    if not e.fake and e.guid ~= old and (e.failUntil or 0) <= now then
      if self:Attack(e) then return true end
      e.failUntil = now + 3
    end
  end
  Trace("next: none to attack (" .. table.getn(list) .. " in the list)")
  return false
end

-- Every tick: the swing / shot on the totem you are on is started when it isn't running.
-- Rules learnt from the user's traces:
--  * a press needs a whole shot (ShotTime) undisturbed; pressing sooner starts the aim over
--  * "Interrupted" is not a failure to fight: it echoes our own stop, and it is what moving
--    does to a wand. After one the wand is just pressed again (0.5 s), never stopped.
--  * only a press followed by a whole shot of nothing at all gets the wand stopped
--    (SpellStopCasting) and pressed fresh 0.6 s later
--  * a totem is given up by time, not by presses (moving burns presses quickly)
-- The wand (Shoot / Auto Shot). Learnt from the user's traces: a press that works is
-- followed by the game's "wand on" at once; one that doesn't never gets it (an
-- "Interrupted" came instead, 0.1 s after a press made right at "wand off").
--  * after a press: "wand on" within 0.5 s = working, left alone until the totem dies
--    (pressing again would start the aim over); no "wand on" = press again
--  * looks on but no "wand on" (the button or the flag says so): stuck - stop it, wait for
--    "wand off" (at most 0.8 s), then a beat (0.3 s), then press
--  * on, but still alive two whole shots later: stuck the same way
local function Press(self, w, now)
  w.tries = w.tries + 1
  w.lastGo, w.started, w.force = now, nil, nil
  w.at = now + 0.5
  local how = Go(w.kind, w.spell, w.tries, w.nrefused)
  local d, sight = U.Distance(w.guid), U.InSight(w.guid)
  Trace("press " .. w.spell .. " on " .. Short2(w.guid) .. " (try " .. w.tries .. ", " .. how .. ", "
    .. (d and (math.floor(d) .. " yd") or "? yd") .. ((sight == false) and ", NOT in sight" or "") .. ")")
end
local function StopFirst(self, w, now, why)
  if SpellStopCasting then SpellStopCasting() end
  w.waitOff, w.stopAt, w.at = true, now, now + 0.1
  Trace(why .. ": stop the wand, press after 'wand off'")
end
function TT:KeepShooting(w, now)
  if w.waitOff then
    if (w.offAt and w.offAt >= w.stopAt) or now >= w.stopAt + 0.8 then
      w.waitOff, w.force, w.at = nil, true, now + 0.3
    else
      w.at = now + 0.1
    end
    return
  end
  if w.force or not w.lastGo then return Press(self, w, now) end
  local on = w.started and w.started >= w.lastGo and not (w.offAt and w.offAt > w.started)
  if on then
    if now - w.lastGo > 2 * ShotTime("repeat") then return StopFirst(self, w, now, "on but no kill") end
    w.at = now + 0.3
    return
  end
  local running = self:Running("repeat", w.spell) or self.repeating
  if running then return StopFirst(self, w, now, "no 'wand on' but it looks on") end
  Press(self, w, now)
end

local SKIP_TIME = 8          -- seconds on one totem without killing it before a hunt moves on
local GIVE_UP_TIME = 12      -- the same for a single click
function TT:KeepAttacking(now)
  local w = self.want
  if not w or now < w.at then return end
  if w.guid ~= self.cur or Target() ~= w.guid then
    Trace("stop watching the swing: target changed")
    self.want = nil
    return
  end
  local since = now - (w.since or now)
  if self.hunt and since >= SKIP_TIME then
    local c = self.cand[w.guid]
    if c then c.failUntil = now + 5 end
    Trace("skip " .. Short2(w.guid) .. " for 5 s: " .. math.floor(since) .. " s, " .. w.tries .. " presses, still alive ("
      .. (self.lastError or "no reason given") .. ")")
    self.want = nil
    self:Gone()
    return
  end
  if not self.hunt and since >= GIVE_UP_TIME then
    Trace("gave up on " .. Short2(w.guid) .. " (" .. (self.lastError or "no reason given") .. ")")
    self.want = nil
    return
  end
  if w.kind == "repeat" then return self:KeepShooting(w, now) end
  local refused = w.refusedAt and w.refusedAt >= (w.lastGo or 0) and not (w.started and w.started > w.refusedAt)
  local running, sure = self:Running(w.kind, w.spell)
  local press = w.force or refused
  if not press then
    -- the wand's button can say "off" while it shoots, so a START_AUTOREPEAT_SPELL after
    -- our press counts as running too
    if running or w.started then
      w.at = now + 0.3
      return
    end
    if not sure and w.tries >= 3 then
      self.want = nil
      Trace("gave up restarting (no button on your bars to check it)")
      return
    end
    -- a whole shot went by after a press with nothing at all: stop the wand, press fresh
    if w.kind == "repeat" and w.tries >= 1 and SpellStopCasting then
      SpellStopCasting()
      w.force, w.at, w.quietUntil = true, now + 0.6, now + 0.8
      Trace("nothing happened: stop the wand, press fresh in 0.6 s")
      return
    end
  end
  w.force = nil
  w.tries = w.tries + 1
  w.lastGo, w.started = now, nil
  w.at = now + ShotTime(w.kind)
  local how = Go(w.kind, w.spell, w.tries, w.nrefused)
  local d, sight = U.Distance(w.guid), U.InSight(w.guid)
  Trace("press " .. (w.spell or "attack") .. " on " .. Short2(w.guid) .. " (try " .. w.tries .. ", " .. how
    .. (refused and ", after a refusal" or "") .. ", " .. (d and (math.floor(d) .. " yd") or "? yd")
    .. ((sight == false) and ", NOT in sight" or "") .. "), next look in "
    .. string.format("%.1f", w.at - now) .. " s")
end

-- Hunt over (or never on): back to who you had.
local REARM = 20
function TT:EndHunt(old)
  local db = B.db.totems
  if self.hunt then
    -- stays armed: a totem dropped in the next REARM seconds starts the hunt again by itself
    if db.chain then self.armedUntil = GetTime() + REARM end
    Trace("hunt over" .. (db.chain and (", armed " .. REARM .. " s for new drops") or ""))
  end
  self.hunt, self.huntIdle = nil, nil
  local prev = self.prev
  self.prev = nil
  if not db.back or not prev then return end
  local now = Target()
  if (now == nil or now == old or self.cand[now] or Dead(now)) and U.GuidExists(prev) and not Dead(prev) then
    self.restoring = prev
    TargetUnit(prev)
  end
end

-- The totem you were on is gone: on to the next one (as long as any is left in range,
-- new ones too), or back to who you had.
function TT:Gone()
  local old = self.cur
  self.cur, self.want = nil, nil
  Trace(Short2(old) .. " gone" .. (self.hunt and ", hunting" or ", no hunt"))
  if self.hunt and B.db.totems.chain then
    if self:Next(old) then return end
    self.huntIdle = GetTime()     -- none right now: looked for again a moment (a new drop, one just noticed)
    self.lastGone = old
    return
  end
  self:EndHunt(old)
end

-- Every tick while hunting with nothing to hit: try again; after HUNT_WAIT seconds
-- with no totem at all the hunt ends.
local HUNT_WAIT = 1.5
function TT:HuntTick(now)
  if not self.hunt and self.armedUntil then
    if now >= self.armedUntil or not B.db.totems.chain then
      self.armedUntil = nil
    elseif now >= (self.nextArmLook or 0) then
      self.nextArmLook = now + 0.3
      local list = self:Collect(now)
      if list[1] and not list[1].fake then
        Trace("new totem while armed: hunting again")
        self:Next(nil)
      end
    end
    return
  end
  if not self.hunt or self.cur or not self.huntIdle then return end
  if not B.db.totems.chain then return self:EndHunt(self.lastGone) end
  if self:Next(nil) then return end
  if now - self.huntIdle >= HUNT_WAIT then self:EndHunt(self.lastGone) end
end

function TT:Top()
  if not self.on then return nil end
  local list = self:Collect(GetTime())
  return list[1]
end

function OctoBG_AttackTotem()
  local e = TT:Top()
  if e and not e.fake then TT:Attack(e) else UIErrorsFrame:AddMessage("No enemy totem in range", 1, 0.82, 0) end
end

B:Command("totem", "attack the most important enemy totem in range (options: /obg totem options)", function(arg)
  if arg == "options" and B.Options then
    B.Options:Open("totems")
  elseif arg == "debug" then
    TT.debug = not TT.debug
    TT:ScanSlots()
    B:Print("Totem killer trace " .. (TT.debug and "on" or "off") .. ". Attack button: slot "
      .. tostring(TT.attackSlot) .. ", Shoot: " .. tostring(TT.repeatSlot["Shoot"]) .. ", Auto Shot: "
      .. tostring(TT.repeatSlot["Auto Shot"]))
  else
    OctoBG_AttackTotem()
  end
end)

-- ---------------------------------------------------------------- the buttons

local function Short(base)
  local s = string.gsub(base, " Totem$", "")
  return s
end

function TT:Build()
  local f = U.Panel("OctoBGTotems", "totems", "Totem killer", MAX * (SZ + GAP), SZ + 14, "CENTER", 0, -150)
  f:Hide()
  self.frame = f
  for i = 1, MAX do
    local b = CreateFrame("Button", "OctoBGTotemButton" .. i, f)
    b:SetWidth(SZ)
    b:SetHeight(SZ)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.edge = U.Tex(b, U.WHITE, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b.icon = U.Tex(b, nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.glow = U.Tex(b, "Interface\\Buttons\\UI-ActionButton-Border", "OVERLAY")
    b.glow:SetBlendMode("ADD")
    b.glow:SetWidth(SZ * 1.75)
    b.glow:SetHeight(SZ * 1.75)
    b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.glow:Hide()
    b.hl = U.Tex(b, "Interface\\Buttons\\ButtonHilight-Square", "HIGHLIGHT")
    b.hl:SetAllPoints(b)
    b.hl:SetBlendMode("ADD")
    b.dist = U.Text(b, 11)
    b.dist:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 2)
    b.label = U.Text(b, 9, U.NARROW)
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b:SetScript("OnClick", function()
      local e = this.entry
      if not e then return end
      if arg1 == "RightButton" then
        if IsShiftKeyDown() then
          B.db.totems.ignore[e.base] = true
          B:Print("Totem killer: " .. e.base .. " hidden from now on. Bring it back on its options page.")
          TT.nextEval = 0
        elseif not e.fake then
          TargetUnit(e.guid)
        end
      else
        TT:Attack(e)
      end
    end)
    b:SetScript("OnEnter", function()
      local e = this.entry
      if not e then return end
      GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(e.name, 1, 0.82, 0)
      if e.dist then GameTooltip:AddLine(math.floor(e.dist) .. " yards away", 1, 1, 1) end
      local _, _, label = TT:Mode(e)
      GameTooltip:AddLine("Click: " .. label, 0.4, 1, 0.45)
      GameTooltip:AddLine("Right-click: only target it", 0.75, 0.75, 0.75)
      GameTooltip:AddLine("Shift + right-click: never show this kind", 0.75, 0.75, 0.75)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    self.buttons[i] = b
  end
end

function TT:Paint(now)
  local f = self.frame
  if not f then return end
  local db = B.db.totems
  local list = self.list
  local n = math.min(table.getn(list), db.count or 3, MAX)
  if n == 0 then
    if f:IsShown() then f:Hide() end
    return
  end
  if not f:IsShown() then f:Show() end
  local total = n * SZ + (n - 1) * GAP
  for i = 1, MAX do
    local b = self.buttons[i]
    local e = (i <= n) and list[i] or nil
    b.entry = e
    if e then
      if b.at ~= i or b.of ~= n then
        b.at, b.of = i, n
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOP", -total / 2 + (i - 1) * (SZ + GAP), 0)
      end
      b.icon:SetTexture(e.icon)
      -- the one you are on in green, the first in red, the rest dark
      if e.guid and e.guid == self.cur then b.edge:SetVertexColor(0.3, 1, 0.35, 1)
      elseif i == 1 then b.edge:SetVertexColor(1, 0.25, 0.2, 1)
      else b.edge:SetVertexColor(0, 0, 0, 0.9) end
      b.dist:SetText(e.dist and math.floor(e.dist) or "")
      b.label:SetText(db.names and Short(e.base) or "")
      if e.flash and e.flash > now then b.glow:Show() else b.glow:Hide() end
      b:Show()
    else
      b:Hide()
    end
  end
end

-- A setting changed.
function TT:Changed()
  self:Recheck()
  self.nextEval = 0
end

B:On("OBG_INIT", function()
  TT:Build()
  TT:Recheck()
end)
B:On("OBG_LAYOUT", function() TT.nextEval = 0 end)

B:Every(0.1, function()
  if not TT.frame or not B.env.safe then return end
  local now = GetTime()
  if not TT.on then
    if TT.frame:IsShown() then TT.frame:Hide() end
    return
  end
  if now >= TT.nextPlates then
    TT.nextPlates = now + 0.5
    TT:ScanPlates()
  end
  if TT.cur and (not U.GuidExists(TT.cur) or Dead(TT.cur)) then TT:Gone() end
  TT:KeepAttacking(now)
  TT:HuntTick(now)
  if TT.ncand == 0 and not B.test then
    if TT.frame:IsShown() then
      TT:Collect(now)
      TT:Paint(now)
    end
    return
  end
  if now < TT.nextEval then return end
  TT.nextEval = now + 0.2
  TT:Collect(now)
  TT:Paint(now)
end)
