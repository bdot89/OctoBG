-- OctoBG :: danger
-- 1. A cast aimed at you: the spell's icon, its time and an arrow on a circle
--    around your character, on the side it comes from. From UNIT_CASTEVENT
--    (SuperWoW, or nampower's events through Casts.lua). Directions follow
--    the way your character faces, not the camera.
-- 2. Circles under enemy traps (game objects) and enemy ground spells
--    (Blizzard, Volley...), drawn by DucielPerf like the flag circles.
-- The game doesn't tell who laid a trap: it is matched to the hunter seen
-- casting one there. Nobody seen = orange (could be either side's).
-- Seen in game (24 Dec 2026): the sample casts and a ground spell's circle.

local B = OctoBG
local U = B.U
local M = B.Map
local D = { casts = {}, traps = {}, areas = {}, laid = {} }
B.Danger = D

B.DEFAULTS.danger = { casts = true, ccOnly = false, sound = true, radius = 130, size = 34, traps = true, ground = true }

local MAX = 4
-- worth red, a sound and a word: losing control, or a big hit
D.CC = { ["Polymorph"] = true, ["Fear"] = true, ["Howl of Terror"] = true, ["Seduction"] = true, ["Mind Control"] = true,
         ["Entangling Roots"] = true, ["Hibernate"] = true, ["Scare Beast"] = true, ["Banish"] = true }
D.BIG = { ["Pyroblast"] = true, ["Aimed Shot"] = true, ["Soul Fire"] = true, ["Mana Burn"] = true }

function D.Hostile(guid)
  if not guid then return nil end
  if B:IsBG() then
    local side = B:SideOf(guid)
    if side then return side == "enemy" end
  end
  if B.Tracker.units[guid] then return true end
  if not U.GuidExists(guid) then return nil end
  return UnitCanAttack("player", guid) and true or false
end

-- ---------------------------------------------------------------- casts at you

local function AtMe(caster, target)
  if target and target ~= "" then return target == U.GuidOf("player") end
  if PlayerIsSpellTarget and B.env.classicapi then
    local ok, v = pcall(PlayerIsSpellTarget, caster)
    return ok and v and true or false
  end
  return false
end

function D:Add(caster, c)
  self.casts[caster] = c
  if self.frame then self.frame:Show() else self:Create() end
end

B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, spellID, ms)
  if not caster or not B.db or not B.db.danger.casts then return end
  if kind == "START" or kind == "CHANNEL" then
    D.casts[caster] = nil
    if not ms or ms <= 0 or not B.env.safe or not AtMe(caster, target) then return end
    if not UnitIsPlayer(caster) or not D.Hostile(caster) then return end
    local name, _, icon = U.SpellInfo(spellID)
    local cc, big = D.CC[name or ""], D.BIG[name or ""]
    if B.db.danger.ccOnly and not cc then return end
    local _, class = UnitClass(caster)
    D:Add(caster, { spell = name or "?", icon = icon, id = spellID, start = GetTime(), dur = ms / 1000,
                    cc = cc, big = big, who = UnitName(caster), class = class })
    if cc or big then
      if B.db.danger.sound then PlaySound("RaidWarning") end
      B.Speech:Say(cc and "cc" or "big", name, true)
    end
  elseif kind == "FAIL" or (kind == "CAST" and D.casts[caster] and D.casts[caster].id == spellID) then
    D.casts[caster] = nil
  end
end)

local function Slot(f, i)
  local s = f.slots[i]
  if s then return s end
  s = CreateFrame("Frame", nil, f)
  s:EnableMouse(false)
  s.edge = U.Tex(s, U.WHITE, "BACKGROUND")
  s.edge:SetPoint("TOPLEFT", s, "TOPLEFT", -2, 2)
  s.edge:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 2, -2)
  s.icon = s:CreateTexture(nil, "ARTWORK")
  s.icon:SetAllPoints(s)
  s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  s.arrow = U.Tex(f, U.MEDIA .. "dart", "ARTWORK")
  s.time = U.Text(s, 13)
  s.time:SetPoint("CENTER", s, "CENTER", 0, 0)
  s.name = U.Text(s, 11, U.NARROW)
  s.name:SetPoint("TOP", s, "BOTTOM", 0, -3)
  f.slots[i] = s
  return s
end

-- Where a cast comes from: angle counted from straight ahead towards the left, or nil.
function D:Angle(guid, c, px, py, f)
  local x, y = c.x, c.y
  if not x then x, y = U.Position(guid) end
  if not x or not px or not f then return nil end
  local rx, fy = M.Relative(px, py, f, x, y, true)
  if rx * rx + fy * fy < 0.25 then return nil end
  return math.atan2(-rx, fy)
end

function D:Redraw()
  local f = self.frame
  local db, now = B.db.danger, GetTime()
  local px, py = M:PlayerWorld()
  local facing = M:Facing()
  local n = 0
  for guid, c in pairs(self.casts) do
    local left = c.start + c.dur - now
    if left <= 0 or (not c.fake and not U.GuidExists(guid)) then
      self.casts[guid] = nil
    elseif n < MAX then
      n = n + 1
      local s = Slot(f, n)
      local a = self:Angle(guid, c, px, py, facing)
      -- two from the same side: the later one further out
      local r = db.radius
      for i = 1, n - 1 do
        if math.abs(f.slots[i].angle - (a or 0)) < 0.35 then r = f.slots[i].r + db.size + 26 end
      end
      s.angle, s.r = a or 0, r
      local sx, sy = -math.sin(s.angle), math.cos(s.angle)
      s:SetWidth(db.size)
      s:SetHeight(db.size)
      s:ClearAllPoints()
      s:SetPoint("CENTER", f, "CENTER", sx * r, sy * r)
      -- the arrow is on the outer side: from behind that is below, so the name goes above
      s.above = a and sy < -0.5 and true or false
      s.name:ClearAllPoints()
      if s.above then s.name:SetPoint("BOTTOM", s, "TOP", 0, 3) else s.name:SetPoint("TOP", s, "BOTTOM", 0, -3) end
      s.icon:SetTexture(c.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      local er, eg, eb = 1, 0.55, 0.1
      if c.cc then er, eg, eb = 1, 0.1, 0.1 elseif c.big then er, eg, eb = 1, 0.35, 0.1 end
      s.edge:SetVertexColor(er, eg, eb, 1)
      s.time:SetText(string.format("%.1f", left))
      s.name:SetText(c.spell .. (c.who and (" - " .. c.who) or ""))
      s.name:SetTextColor(U.ClassColor(c.class))
      if a then
        local out = r + db.size * 0.5 + 16
        s.arrow:SetWidth(db.size * 0.9)
        s.arrow:SetHeight(db.size * 0.9)
        s.arrow:ClearAllPoints()
        s.arrow:SetPoint("CENTER", f, "CENTER", sx * out, sy * out)
        U.Rotate(s.arrow, a)
        s.arrow:SetVertexColor(er, eg, eb, 1)
        s.arrow:Show()
      else
        s.arrow:Hide()
      end
      s:Show()
    end
  end
  for i = n + 1, table.getn(f.slots) do
    f.slots[i]:Hide()
    f.slots[i].arrow:Hide()
  end
  if n == 0 then f:Hide() end
  return n
end

function D:Create()
  local f = CreateFrame("Frame", "OctoBGDanger", UIParent)
  f:SetWidth(1)
  f:SetHeight(1)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("HIGH")
  f:EnableMouse(false)
  f.slots = {}
  self.frame = f
  f:SetScript("OnUpdate", function()
    local ok, err = pcall(D.Redraw, D)
    if not ok then
      D.casts = {}
      f:Hide()
      B:Error(err)
    end
  end)
end

-- Four sample casts around you: ahead, left, behind, right of where you face.
function D:Test()
  local px, py = M:PlayerWorld()
  local f = M:Facing()
  local list = { { "Polymorph", "Spell_Nature_Polymorph", "MAGE", 0, true }, { "Shadow Bolt", "Spell_Shadow_ShadowBolt", "WARLOCK", 1.571 },
                 { "Aimed Shot", "INV_Spear_07", "HUNTER", 3.142 }, { "Mind Blast", "Spell_Shadow_UnholyFrenzy", "PRIEST", -1.571 } }
  for i = 1, 4 do
    local s = list[i]
    local c = { spell = s[1], icon = "Interface\\Icons\\" .. s[2], id = 0, start = GetTime(), dur = 6 + i, class = s[3],
                cc = s[5], big = D.BIG[s[1]], who = "Test", fake = true }
    if px and f then c.x, c.y = px + 20 * math.cos(f + s[4]), py + 20 * math.sin(f + s[4]) end
    self:Add("sample" .. i, c)
  end
  B.Speech:Say("cc", "Polymorph", true)
  B:Print("sample casts: ahead of you, left, behind and right")
end

-- ---------------------------------------------------------------- traps and ground spells

D.TRAPS = {}
for _, e in ipairs({ 2561, 164876, 164877, 164639, 164638, 164872, 164873, 164874, 164875, 164839, 164879, 164880 }) do D.TRAPS[e] = true end
-- ground spells that hurt nobody
D.HARMLESS = { ["Flare"] = true, ["Eye of Kilrogg"] = true, ["Eyes of the Beast"] = true }
local RANGE = 60               -- yards for the warning circles
local FAR = 150                -- for the 3D battlefield and recordings: as far as the game sends them

-- A hunter who just laid a trap: where, and whose side. laid = the last 8.
B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, spellID)
  if kind ~= "CAST" or not caster or not B.db or not B.db.danger.traps then return end
  local name = U.SpellInfo(spellID)
  if not name or not string.find(name, " Trap$") then return end
  local x, y = U.Position(caster)
  if not x then return end
  table.insert(D.laid, { x = x, y = y, at = GetTime(), hostile = D.Hostile(caster) })
  if table.getn(D.laid) > 8 then table.remove(D.laid, 1) end
end, true)

-- true enemy / false friend / nil unknown. The DLL's x / y may be the other way round.
local function TrapSide(o, now)
  for i = table.getn(D.laid), 1, -1 do
    local l = D.laid[i]
    if now - l.at < 4 then
      local d1 = (l.x - o.x) * (l.x - o.x) + (l.y - o.y) * (l.y - o.y)
      local d2 = (l.x - o.y) * (l.x - o.y) + (l.y - o.x) * (l.y - o.x)
      if d1 < 64 or d2 < 64 then return l.hostile end
    end
  end
  return nil
end

local function Remove(id)
  if id then pcall(DP_RemoveModel, id) end
end

local made
local function Circle(x, y, z, radius, r, g, b)
  if made then return nil end      -- one new shape per tick: each costs the DLL milliseconds
  made = true
  local ok, id = pcall(DP_SpawnGroundShape, { shape = "circle", radius = radius, r = r, g = g, b = b, fill = 0.18, edge = 0.9 }, x, y, z)
  return ok and id or nil
end

local out, outA, seen = {}, {}, {}

local function Sweep(list)
  for g, e in pairs(list) do
    if not seen[g] then
      Remove(e.id)
      list[g] = nil
    end
  end
end

function D:ScanGround()
  if not B.env.safe or not B.Ground:Available() then return end
  local db, now = B.db.danger, GetTime()
  -- the 3D battlefield shows them too, everybody's
  local s3 = B.Scene3D
  s3 = (s3 and s3.open and B.db.scene.spells) or (B.Replay and B.Replay.rec)      -- a match being recorded too
  local range = s3 and FAR or RANGE
  local px, py = U.Position("player")
  local function Near(x, y)
    if range == RANGE or not px then return true end
    return (x - px) * (x - px) + (y - py) * (y - py) <= RANGE * RANGE
  end
  made = nil
  for g in pairs(seen) do seen[g] = nil end
  if (db.traps or s3) and type(DP_ScanGameObjects) == "function" then
    local ok, n = pcall(DP_ScanGameObjects, out, range, self.TRAPS)
    for i = 1, ok and type(n) == "number" and n or 0 do
      local o = out[i]
      if o and o.guid and o.x and self.TRAPS[o.entry] then
        seen[o.guid] = true
        local e = self.traps[o.guid]
        if not e then
          e = { hostile = TrapSide(o, now), entry = o.entry, x = o.x, y = o.y, z = o.z }
          self.traps[o.guid] = e
        end
        if db.traps and e.hostile ~= false and not e.id and (e.retry or 0) <= now and Near(o.x, o.y) then
          e.retry = now + 1
          if e.hostile then e.id = Circle(o.x, o.y, o.z, 5, 1, 0.1, 0.1)
          else e.id = Circle(o.x, o.y, o.z, 5, 1, 0.55, 0.1) end
        end
      end
    end
  end
  Sweep(self.traps)
  for g in pairs(seen) do seen[g] = nil end
  if (db.ground or s3) and type(DP_ScanAreaEffects) == "function" then
    local ok, n = pcall(DP_ScanAreaEffects, outA, range)
    for i = 1, ok and type(n) == "number" and n or 0 do
      local a = outA[i]
      if a and a.guid and a.x then
        seen[a.guid] = true
        local e = self.areas[a.guid]
        if not e then
          local name = U.SpellInfo(a.spellId)
          local hostile = D.Hostile(a.caster)
          e = { draw = hostile and not D.HARMLESS[name or ""], hostile = hostile, spell = a.spellId,
                x = a.x, y = a.y, z = a.z, radius = a.radius and a.radius > 0 and a.radius or 8 }
          self.areas[a.guid] = e
        end
        if db.ground and e.draw and not e.id and (e.retry or 0) <= now and Near(a.x, a.y) then
          e.retry = now + 1
          e.id = Circle(a.x, a.y, a.z, e.radius, 1, 0.1, 0.1)
        end
      end
    end
  end
  Sweep(self.areas)
end
B:Every(0.2, function() D:ScanGround() end, true)

function D:Clear()
  for _, list in ipairs({ self.traps, self.areas }) do
    for g, e in pairs(list) do
      Remove(e.id)
      list[g] = nil
    end
  end
  self.laid, self.casts = {}, {}
end
B:On("OBG_ZONE", function() D:Clear() end)
B:On("PLAYER_LEAVING_WORLD", function() D:Clear() end)
B:On("OBG_ACTIVE", function(ev, on) if not on then D:Clear() end end)

B:Command("danger", "show sample casts coming at you from four sides", function() D:Test() end)
