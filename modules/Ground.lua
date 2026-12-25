-- OctoBG :: circles on the ground (Warsong Gulch)
-- A circle in the game world under each flag carrier and under a flag lying on
-- the field, drawn by DucielPerf (the DLL BigWigs draws its danger areas with):
--   DP_AttachGroundShape(shape, guid, turn, ms, yards) -> id   follows the unit
--   DP_SpawnGroundShape(shape, x, y, z) -> id                  stays on the spot
--   DP_ScanGameObjects(out, range, { [entry] = true }) -> n    guid, entry, x, y, z
--   DP_RemoveModel(id)
-- Only units and flags this client can see get one. Building a circle costs the
-- DLL some milliseconds, so at most one is made per tick. Seen in game with
-- /obg circles under a bot (24 Dec 2026); in Warsong Gulch itself not yet.
--
-- Without DucielPerf (nothing else installed can draw on the ground: checked
-- 24 Dec 2026) the carriers get a flag over the head instead, hung on their
-- nameplate: only while that shows, and none for a flag on the ground.

local B = OctoBG
local U = B.U
local G = { on = {}, flags = {}, tries = {} }
B.Ground = G

B.DEFAULTS.ground = { enabled = true, enemy = true, friend = true, dropped = true, radius = 4, fill = 0.2, head = true, headSize = 28,
                      cEnemy = { 1, 0.15, 0.1 }, cFriend = { 0.2, 1, 0.3 }, cDropped = { 1, 0.82, 0 } }

-- The flags lying on the field (the ones on their stands are 179830 / 179831).
G.FLAGS = { [179785] = true, [179786] = true }
local SCAN_RANGE = 100
local FLAG_RADIUS = 5      -- yards: about how close you must be to click it
local RETRY = 1            -- seconds before asking again after the DLL refused

function G:Available()
  return type(DP_AttachGroundShape) == "function" and type(DP_SpawnGroundShape) == "function"
    and type(DP_RemoveModel) == "function"
end

local function Shape(radius, c, dash)
  return { shape = "circle", radius = radius, r = c[1], g = c[2], b = c[3], fill = B.db.ground.fill, edge = 0.9,
           dash = dash and 1.5 or nil, dashGap = dash and 1 or nil }
end

local function Remove(id)
  if id then pcall(DP_RemoveModel, id) end
end

-- One new circle per tick; a refused one is tried again RETRY seconds later.
local made
local function Make(key, now, fn, a1, a2, a3, a4, a5)
  if made or (G.tries[key] or 0) > now then return nil end
  made = true
  local ok, id = pcall(fn, a1, a2, a3, a4, a5)
  if ok and id then
    G.tries[key] = nil
    return id
  end
  G.tries[key] = now + RETRY
  return nil
end

-- ---------------------------------------------------------------- carriers

-- on[side] = { guid, id }; side "enemy" / "friend"
function G:Drop(side)
  local o = self.on[side]
  if o then
    self.on[side] = nil
    Remove(o.id)
  end
end

function G:Carrier(side, c, wanted, colour, now)
  local guid = wanted and c and not c.dropped and not c.fake and c.guid or nil
  -- never under yourself; the DLL frees a circle whose unit is gone, so forget it then
  if guid and (guid == U.GuidOf("player") or not U.GuidExists(guid)) then guid = nil end
  local o = self.on[side]
  if o and o.guid ~= guid then
    self:Drop(side)
    o = nil
  end
  if o or not guid then return end
  local id = Make(side, now, DP_AttachGroundShape, Shape(B.db.ground.radius, colour), guid, false, 100, 1)
  if id then self.on[side] = { guid = guid, id = id } end
end

-- ---------------------------------------------------------------- flags on the field

local out, seen = {}, {}
function G:Dropped(wanted, now)
  for g in pairs(seen) do seen[g] = nil end
  if wanted and type(DP_ScanGameObjects) == "function" then
    local ok, n = pcall(DP_ScanGameObjects, out, SCAN_RANGE, self.FLAGS)
    if not ok or type(n) ~= "number" then n = 0 end
    for i = 1, n do
      local o = out[i]
      if o and o.guid and o.x and self.FLAGS[o.entry] then
        seen[o.guid] = true
        if not self.flags[o.guid] then
          self.flags[o.guid] = Make(o.guid, now, DP_SpawnGroundShape, Shape(FLAG_RADIUS, B.db.ground.cDropped, true), o.x, o.y, o.z)
        end
      end
    end
  end
  for g, id in pairs(self.flags) do
    if not seen[g] then
      self.flags[g] = nil
      Remove(id)
    end
  end
end

-- ---------------------------------------------------------------- flag over the head

local heads = {}   -- "enemy" / "friend" / "test" -> frame
G.heads = heads

local function Head(key, guid, flag, colour)
  local f = heads[key]
  local anchor = guid and B.CDPlates:PlateOf(guid)
  if not anchor then
    if f then f:Hide() end
    return false
  end
  if not f then
    f = CreateFrame("Frame", nil, anchor)
    f:EnableMouse(false)
    f.disc = U.Tex(f, U.MEDIA .. "pip", "BACKGROUND")
    f.disc:SetAllPoints(f)
    f.dark = U.Tex(f, U.MEDIA .. "pip", "BORDER")   -- dark middle: a red flag on red was hard to see
    f.dark:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.dark:SetVertexColor(0.05, 0.05, 0.05, 1)
    f.icon = U.Tex(f, U.FLAG.Alliance, "ARTWORK")
    f.icon:SetPoint("CENTER", f, "CENTER", 0, 0)
    heads[key] = f
  end
  if f.anchor ~= anchor then
    f.anchor = anchor
    f:SetParent(anchor)
    f:SetFrameStrata("HIGH")
  end
  local size = B.db.ground.headSize
  f:SetWidth(size)
  f:SetHeight(size)
  f.dark:SetWidth(size * 0.8)
  f.dark:SetHeight(size * 0.8)
  f.icon:SetWidth(size * 0.72)
  f.icon:SetHeight(size * 0.72)
  f.icon:SetTexture(U.FLAG[flag])
  f.disc:SetVertexColor(colour[1], colour[2], colour[3], 0.9)
  f:ClearAllPoints()
  f:SetPoint("BOTTOM", anchor, "TOP", 0, 4 + B.CDPlates:TopOf(anchor))
  f:Show()
  return true
end

local headTest
local function CarrierGuid(flag, wanted)
  local c = wanted and B.Flags.carriers[flag or ""]
  if c and not c.dropped and not c.fake then return c.guid end
  return nil
end

function G:HeadTick()
  if not B.env.safe then return end
  local db = B.db.ground
  local on = db.enabled and db.head and B.zone == "WSG" and not self:Available()
  if headTest and GetTime() > headTest.till then headTest = nil end
  if not on and not headTest and not self.headsOn then return end
  self.headsOn = (on or headTest) and true or false
  Head("enemy", on and CarrierGuid(B.faction, db.enemy), B.faction, db.cEnemy)
  Head("friend", on and CarrierGuid(B.enemy, db.friend), B.enemy, db.cFriend)
  Head("test", headTest and headTest.guid, B.faction, db.cEnemy)
end
B:Every(0.1, function() G:HeadTick() end)

-- The flag over your target's nameplate for 20 seconds, with or without DucielPerf.
function G:TestHead()
  local guid = UnitExists("target") and U.GuidOf("target") or nil
  if not guid then
    B:Print("target somebody first: the flag shows over their nameplate")
    return false
  end
  headTest = { guid = guid, till = GetTime() + 20 }
  self:HeadTick()
  if heads.test and heads.test:IsShown() then
    B:Print("flag over your target's nameplate for 20 seconds")
  elseif not B.env.nampower then
    B:Print("|cffff7a3athe flag over the head needs nampower|r (it tells whose nameplate is whose)")
  else
    B:Print("your target shows no nameplate: V turns on enemy ones, Shift-V friendly ones")
  end
  return heads.test ~= nil and heads.test:IsShown() and true or false
end

-- ---------------------------------------------------------------- driving

-- Everything away; the next tick draws again what is still wanted (also after
-- a colour or size change).
function G:Clear()
  self:Drop("enemy")
  self:Drop("friend")
  headTest = nil
  for _, f in pairs(heads) do f:Hide() end
  for g, id in pairs(self.flags) do
    self.flags[g] = nil
    Remove(id)
  end
  self.tries = {}
end

function G:Tick()
  if not B.env.safe or not self:Available() then return end
  local db, now = B.db.ground, GetTime()
  local on = db.enabled and B.zone == "WSG"
  made = nil
  self:Carrier("enemy", on and B.Flags.carriers[B.faction or ""], db.enemy, db.cEnemy, now)
  self:Carrier("friend", on and B.Flags.carriers[B.enemy or ""], db.friend, db.cFriend, now)
  self:Dropped(on and db.dropped, now)
end
B:Every(0.25, function() G:Tick() end, true)

B:On("OBG_ZONE", function() G:Clear() end)
B:On("PLAYER_LEAVING_WORLD", function()
  G:Clear()
  G:EndTest()
end)

-- ---------------------------------------------------------------- the test

-- All three circles around you for a few seconds: the way to check the DLL draws.
-- With somebody else targeted (a bot on the test realm): the enemy carrier's circle
-- under them for longer, to see it follow without playing a battleground.
local test
function G:EndTest()
  if not test then return end
  for i = 1, table.getn(test.ids) do Remove(test.ids[i]) end
  test = nil
end

function G:Test()
  if not self:Available() then
    if UnitExists("target") then return self:TestHead() end
    B:Print("ground circles need DucielPerf (with its models module on); without it carriers get a flag over the head: target somebody to see it")
    return false
  end
  self:EndTest()
  local db = B.db.ground
  local me = U.GuidOf("player") or "player"
  local foe = UnitExists("target") and U.GuidOf("target") or nil
  if foe and foe ~= me then
    test = { ids = {}, till = GetTime() + 20 }
    local ok, id = pcall(DP_AttachGroundShape, Shape(db.radius, db.cEnemy), foe, false, 100, 1)
    if ok and id then table.insert(test.ids, id) end
    B:Print(test.ids[1] and "ground circle under your target for 20 seconds" or "|cffff7a3aDucielPerf refused to draw under your target|r")
    return test.ids[1] ~= nil
  end
  test = { ids = {}, till = GetTime() + 6 }
  local list = { { db.radius, db.cEnemy }, { db.radius + 2, db.cFriend }, { db.radius + 4, db.cDropped, true } }
  for i = 1, 3 do
    local ok, id = pcall(DP_AttachGroundShape, Shape(list[i][1], list[i][2], list[i][3]), me, false, 100, 1)
    if ok and id then table.insert(test.ids, id) end
  end
  local n = table.getn(test.ids)
  B:Print(n > 0 and "ground circles around you for 6 seconds" or "|cffff7a3aDucielPerf refused to draw a circle|r")
  return n > 0
end
B:Every(0.5, function() if test and GetTime() > test.till then G:EndTest() end end)

B:Command("circles", "show sample ground circles around you, or under your target ; 'circles head' = the flag over your target's head", function(arg)
  if string.find(string.lower(arg or ""), "head") then G:TestHead() else G:Test() end
end)
