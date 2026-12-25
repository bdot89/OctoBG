-- OctoBG :: watch modes of the 3D battlefield
-- The camera picks by itself what to show: rogues coming out of stealth,
-- whoever caps, incoming calls, the biggest fight ... or, as "Auto director",
-- the most important of all of them. Live only, never in a replay.
--
-- Every mode offers what it sees four times a second: offer(score, id, guid,
-- x, y, z, why). The camera stays on its subject for DWELL seconds at least
-- and changes only for something clearly better, so it doesn't flicker; an
-- offer worth a thousand more (a higher rank of the director) cuts in sooner.
-- Somebody this client can't see is shown as the place where they were.

local B = OctoBG
local U = B.U
local M = B.Map
local V = { caps = {}, calls = {}, heals = {}, why = nil }
B.Watch = V

local EVERY, DWELL, CUT, LINGER, HOLD = 0.25, 5, 1.5, 3, 12
local CAP = 21651           -- "Opening", the 10 s cast on a base's flag (Speech.lua)

V.MODES = {
  { "off", "Off", "The camera follows you, or whoever you click." },
  { "auto", "Auto director", "Shows whatever matters most right now: a cap, then a Kill On Sight player, a rogue near you, an incoming call, your base in trouble, a flag carrier, a fight." },
  { "rogue", "Rogue watch", "Goes to rogues, druids and others the moment they come out of stealth, and follows them. Back in stealth: the spot where they were last seen." },
  { "cap", "Capping watch", "Goes straight to whoever is taking a base's flag and stays until they are done or stopped. Warsong: the flag carriers." },
  { "inc", "Incoming watch", "Goes to the base of the newest INC or HELP call in battleground chat, or where enemies are running to." },
  { "guard", "Defence watch", "Goes to the base your side holds with the most enemies on it." },
  { "flag", "Flag carrier watch", "Follows the enemy with your flag; else your own carrier; else a flag on the ground." },
  { "fight", "Fight watch", "Goes to the place where the most players of both sides are together." },
  { "healer", "Healer watch", "Follows enemies you can see casting heals." },
  { "low", "Low health watch", "Goes to whoever is closest to dying, on either side." },
  { "kos", "Kill On Sight watch", "Follows players on your Kill On Sight list as soon as you can see them." },
}
local LABEL = {}
for i = 1, table.getn(V.MODES) do LABEL[V.MODES[i][1]] = V.MODES[i][2] end

function V:Mode() return B.db.scene.mode or "off" end
function V:On() return self:Mode() ~= "off" end

-- ---------------------------------------------------------------- what is known

-- Living enemies in sight; cb(guid, u).
local function Enemies(cb)
  for guid, u in pairs(B.Tracker.units) do
    if u.visible and u.x and not u.dead and not u.fake then cb(guid, u) end
  end
end

-- The enemy nearest to a place; the one being watched wins while in range.
local function EnemyNear(x, y, r)
  local cur = V.cur and V.cur.guid
  local best, bd
  Enemies(function(guid, u)
    local d = M.Dist(x, y, u.x, u.y)
    if d <= r then
      if guid == cur then d = -1 end
      if not bd or d < bd then best, bd = guid, d end
    end
  end)
  return best
end

-- caster -> { start, till, done, enemy }
B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, spell, ms)
  if not caster then return end
  local c = V.caps[caster]
  if spell == CAP and kind == "START" and ms and ms >= 5000 and B.zone and B.zone ~= "WSG" then
    if not B.env.safe or not UnitIsPlayer(caster) then return end
    V.caps[caster] = { till = GetTime() + ms / 1000, enemy = B.Danger.Hostile(caster), name = UnitName(caster) }
  elseif c and not c.done then
    if kind == "CAST" and spell == CAP then c.done = GetTime()
    elseif kind == "FAIL" or kind == "START" then V.caps[caster] = nil end
  end
  if kind ~= "FAIL" and V.IsHeal(spell) and B.env.safe and B.Danger.Hostile(caster) then V.heals[caster] = GetTime() end
end, true)

local HEAL = { ["Heal"] = 1, ["Lesser Heal"] = 1, ["Greater Heal"] = 1, ["Flash Heal"] = 1, ["Prayer of Healing"] = 1, ["Renew"] = 1,
  ["Healing Touch"] = 1, ["Regrowth"] = 1, ["Rejuvenation"] = 1, ["Tranquility"] = 1, ["Holy Light"] = 1, ["Flash of Light"] = 1,
  ["Holy Shock"] = 1, ["Healing Wave"] = 1, ["Lesser Healing Wave"] = 1, ["Chain Heal"] = 1 }
local isHeal, nheal = {}, 0
function V.IsHeal(id)
  if not id then return false end
  local h = isHeal[id]
  if h == nil then
    if nheal > 400 then isHeal, nheal = {}, 0 end
    h = HEAL[U.SpellInfo(id) or ""] and true or false
    isHeal[id] = h
    nheal = nheal + 1
  end
  return h
end

-- INC and HELP calls in chat -> the base they are about.
local ALIAS = { ["Stables"] = { "stable" }, ["Gold Mine"] = { "mine" }, ["Blacksmith"] = { "smith" }, ["Lumber Mill"] = { "lumber", " mill " },
  ["Farm"] = { "farm" }, ["Flag room"] = { "flag room", "flagroom" }, ["Midfield"] = { " mid ", "middle" } }
function V.Call(msg)
  local low = " " .. string.gsub(string.lower(msg or ""), "[^%a%d]+", " ") .. " "
  if string.find(low, " safe ", 1, true) or string.find(low, " clear ", 1, true) or string.find(low, " no inc", 1, true) then return nil end
  if not (string.find(low, " inc", 1, true) or string.find(low, " help ", 1, true) or string.find(low, " attack", 1, true)
      or string.find(low, "^ %d+ %a+ $") or string.find(low, "^ %a+ %d+ $")) then return nil end
  local list = B.Incoming.bases
  for i = 1, table.getn(list) do
    local b = list[i]
    if b.x then
      if string.find(low, string.lower(b.name), 1, true) or string.find(low, " " .. string.lower(b.short) .. " ", 1, true) then return b end
      local al = ALIAS[b.name]
      for j = 1, al and table.getn(al) or 0 do
        if string.find(low, al[j], 1, true) then return b end
      end
    end
  end
  if B.zone == "AV" then
    local marks = M:Landmarks()
    for i = 1, table.getn(marks) do
      if marks[i].wx and string.find(low, string.lower(marks[i].name), 1, true) then
        return { name = marks[i].name, x = marks[i].wx, y = marks[i].wy }
      end
    end
  end
  return nil
end

local function OnChat(ev, msg, who)
  if not B:IsBG() then return end
  local b = V.Call(msg)
  if b then V.calls[b.name] = { at = GetTime(), by = who, x = b.x, y = b.y } end
end
B:On("CHAT_MSG_BATTLEGROUND", OnChat, true)
B:On("CHAT_MSG_BATTLEGROUND_LEADER", OnChat, true)
B:On("CHAT_MSG_RAID", OnChat, true)
B:On("CHAT_MSG_RAID_LEADER", OnChat, true)

-- ---------------------------------------------------------------- the modes

local FIND = {}

-- Out of stealth in the last 15 s; seen while stealthed; the marks where one
-- vanished; last of all any rogue in sight.
function FIND.rogue(offer, now)
  local T = B.Tracker
  for guid, u in pairs(T.units) do
    if u.visible and u.x and not u.dead and not u.fake then
      local out = u.outAt and now - u.outAt
      if u.stealthAura then offer(100, guid, guid, u.x, u.y, u.z, "stealthed")
      elseif out and out < 15 then offer(90 - out, guid, guid, u.x, u.y, u.z, "out of stealth")
      elseif u.class == "ROGUE" then offer(10, guid, guid, u.x, u.y, u.z) end
    end
  end
  for guid, m in pairs(T.stealth) do
    local u = T.units[guid]
    if m.x and not m.fake and not (u and u.visible) then
      offer(60 - (now - m.lastSeen), guid, nil, m.x, m.y, nil, (m.name or "Somebody") .. " last seen here")
    end
  end
end

function FIND.flag(offer, now)
  for flag, c in pairs(B.Flags.carriers) do
    if c.x and (not c.posAt or now - c.posAt < 15 or c.dropped) then
      local guid = c.guid or (c.unit and U.GuidOf(c.unit))
      if c.dropped then offer(80, "flag" .. flag, nil, c.x, c.y, c.z, flag .. " flag on the ground")
      else offer(c.enemy and 100 or 60, "flag" .. flag, guid, c.x, c.y, c.z, "has the " .. flag .. " flag") end
    end
  end
end

function FIND.cap(offer, now)
  if B.zone == "WSG" then return FIND.flag(offer, now) end
  for guid, c in pairs(V.caps) do
    if (c.done and now - c.done > 4) or now > c.till + 5 then
      V.caps[guid] = nil
    else
      local x, y, z = U.Position(guid)
      if x then
        local base = M:Describe(x, y, z)
        offer((c.enemy and 100 or 60) - (c.done and 45 or 0), guid, guid, x, y, z, (c.done and "has taken " or "capping ") .. (base or "a flag"))
      end
    end
  end
end

function FIND.inc(offer, now)
  for name, c in pairs(V.calls) do
    local age = now - c.at
    if age > 25 then V.calls[name] = nil
    else offer(100 - age, "inc" .. name, EnemyNear(c.x, c.y, 60), c.x, c.y, nil, "called at " .. name) end
  end
  local list = B.Incoming.bases
  for i = 1, table.getn(list) do
    local b = list[i]
    if b.x and not V.calls[b.name] then
      local _, coming = B.Incoming:Counts(b)
      if coming > 0 then offer(40 + coming * 5, "inc" .. b.name, EnemyNear(b.x, b.y, 110), b.x, b.y, nil, coming .. " running to " .. b.name) end
    end
  end
end

function FIND.guard(offer, now)
  local list = B.Incoming.bases
  for i = 1, table.getn(list) do
    local b = list[i]
    local node = B.Timers.obj.nodes[b.name]
    local ours = (B.zone == "WSG" and i == 1) or (node and node.owner == B.faction)
    if ours and b.x then
      local at, coming = B.Incoming:Counts(b)
      if at + coming > 0 then
        offer(at * 10 + coming * 5, "guard" .. b.name, EnemyNear(b.x, b.y, 110), b.x, b.y, nil, (at + coming) .. " on " .. b.name)
      end
    end
  end
end

-- The places of the live list, so nothing is counted twice.
function FIND.fight(offer, now)
  B.Field:Fresh(now)
  for key, pl in pairs(B.Field:Places()) do
    if pl.us > 0 and pl.them > 0 then
      local cur, pick, any = V.cur and V.cur.guid, nil, nil
      for i = 1, table.getn(pl.list) do
        local p = pl.list[i]
        if p.x and not p.dead then
          any = any or p
          if B.Scene3D.actors[p.guid] and (not pick or p.guid == cur or (pick.side ~= "enemy" and p.side == "enemy" and pick.guid ~= cur)) then pick = p end
        end
      end
      local p = pick or any
      if p then offer(math.min(pl.us, pl.them) * 10 + pl.us + pl.them, "fight" .. key, pick and pick.guid, p.x, p.y, p.z, pl.us .. " v " .. pl.them .. " at " .. key) end
    end
  end
end

function FIND.healer(offer, now)
  for guid, at in pairs(V.heals) do
    local u = B.Tracker.units[guid]
    if now - at > 12 or not u then V.heals[guid] = nil
    elseif u.visible and u.x and not u.dead then offer(100 - (now - at) * 5, guid, guid, u.x, u.y, u.z, "healing") end
  end
end

function FIND.low(offer, now)
  B.Field:Fresh(now)
  for _, pl in pairs(B.Field:Places()) do
    for i = 1, table.getn(pl.list) do
      local p = pl.list[i]
      if p.x and p.hp and p.hp > 0 and p.hp <= 40 and not p.dead and not p.ago and B.Scene3D.actors[p.guid] then
        offer(100 - p.hp, p.guid, p.guid, p.x, p.y, p.z, p.hp .. "% health")
      end
    end
  end
end

function FIND.kos(offer, now)
  Enemies(function(guid, u)
    if u.name and B.People:IsKOS(u.name) then offer(100 - math.min(60, (u.dist or 100) / 5), guid, guid, u.x, u.y, u.z, "Kill On Sight") end
  end)
end

-- The director: rank, then the mode's own score; least = the lowest score worth it.
local RANKS = { { "cap", 8, 60 }, { "kos", 7, 0 }, { "rogue", 6, 70 }, { "inc", 5, 50 }, { "guard", 4, 20 }, { "flag", 3, 0 },
                { "fight", 2, 0 }, { "low", 1, 0 } }
function FIND.auto(offer, now)
  for i = 1, table.getn(RANKS) do
    local r = RANKS[i]
    -- Warsong has no caps: its carriers come as "flag"
    if not (r[1] == "cap" and B.zone == "WSG") then
      FIND[r[1]](function(score, id, guid, x, y, z, why)
        if score < r[3] then return end
        -- a rogue on the other side of the map can wait
        if r[1] == "rogue" then
          local px, py = M:PlayerWorld()
          if px and M.Dist(px, py, x, y) > 100 then return end
        end
        offer(r[2] * 1000 + score, id, guid, x, y, z, why)
      end, now)
    end
  end
end

-- ---------------------------------------------------------------- the camera

local function Describe(o)
  local a = o.guid and B.Scene3D.actors[o.guid]
  if a and a.name then return a.name .. (o.why and (", " .. o.why) or "") end
  return o.why or "?"
end

function V:Apply(o, now)
  local S = B.Scene3D
  local cur = self.cur
  if not cur or cur.id ~= o.id then
    cur = { id = o.id, since = now }
    self.cur = cur
  end
  cur.seen, cur.guid = now, o.guid
  self.why = Describe(o)
  local a = o.guid and S.actors[o.guid]
  if a then
    if a.side == "me" then
      if S.watch or S.spot then S:Watch(nil) end
    elseif S.watch ~= o.guid then S:Watch(o.guid, a.name, a.class) end
  else
    S:Spot(o.x, o.y, o.z)
  end
end

local at = -99
function V:Tick(now)
  local S = B.Scene3D
  if not self:On() or S.replay or S.fly or (now - at < EVERY and now >= at) then return end
  at = now
  if self.hold then
    if now < self.hold then return end
    self.hold = nil
  end
  local cur = self.cur
  local best, mine
  FIND[self:Mode()](function(score, id, guid, x, y, z, why)
    if not x then return end
    local isCur = cur and cur.id == id
    if (not best or score > best.score) or (isCur and (not mine or score > mine.score)) then
      local o = { score = score, id = id, guid = guid, x = x, y = y, z = z, why = why }
      if not best or score > best.score then best = o end
      if isCur and (not mine or score > mine.score) then mine = o end
    end
  end, now)
  if mine and best.id ~= mine.id then
    local been = now - cur.since
    local much = best.score >= mine.score + 1000
    if (much and been < CUT) or (not much and (been < DWELL or best.score < mine.score + 5)) then best = mine end
  end
  if best then
    if cur and not mine and now - cur.seen < 1 then return end      -- a moment's grace: they may only have blinked
    self:Apply(best, now)
  elseif not cur or now - cur.seen > LINGER then
    if cur then
      self.cur = nil
      S:Watch(nil)
    end
    self.why = "waiting"
  end
end

-- You picked somebody yourself: the mode waits a while.
function V:Manual()
  if not self:On() then return end
  self.hold, self.cur, self.why = GetTime() + HOLD, nil, nil
end

function V:Set(mode)
  if not LABEL[mode] then return false end
  local S = B.Scene3D
  local was = self:On()
  B.db.scene.mode = mode
  self.cur, self.hold, self.why = nil, nil, nil
  at = -99
  if S.open and not S.replay and (S.fly or mode == "off" and was) then S:Watch(nil) end
  self:Paint()
  if S.open then S:Title() end
  return true
end

-- "Rogue watch: Sneaky, out of stealth" for the title bar, or nil.
function V:Title()
  if not self:On() then return nil end
  if self.hold then return nil end
  return LABEL[self:Mode()] .. ": " .. (self.why or "waiting")
end

-- ---------------------------------------------------------------- the menu

local ROW, WIDTH = 17, 138
function V:Paint()
  local b = B.Scene3D.frame and B.Scene3D.frame.watch
  if b then
    if self:On() then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(1, 1, 1) end
  end
  local f = self.menu
  if not f then return end
  for i = 1, table.getn(V.MODES) do
    if V.MODES[i][1] == self:Mode() then f.rows[i].text:SetTextColor(1, 0.82, 0) else f.rows[i].text:SetTextColor(1, 1, 1) end
  end
end

function V:Menu(on)
  local f = self.menu
  if on == nil then on = not (f and f:IsShown()) end
  if not on then
    if f then f:Hide() end
    return
  end
  if not f then
    local S = B.Scene3D
    f = CreateFrame("Frame", nil, S.frame)
    f:SetFrameLevel(S.over:GetFrameLevel() + 10)
    f:SetWidth(WIDTH)
    f:SetHeight(table.getn(V.MODES) * ROW + 6)
    f:SetPoint("TOPRIGHT", S.frame.watch, "BOTTOMRIGHT", 0, -1)
    U.Backdrop(f, 0.95)
    f:EnableMouse(true)
    f.rows = {}
    for i = 1, table.getn(V.MODES) do
      local m = V.MODES[i]
      local r = CreateFrame("Button", nil, f)
      r:SetWidth(WIDTH - 6)
      r:SetHeight(ROW)
      r:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3 - (i - 1) * ROW)
      local hl = r:CreateTexture(nil, "HIGHLIGHT")
      hl:SetTexture(U.WHITE)
      hl:SetAllPoints(r)
      hl:SetVertexColor(0.3, 0.7, 1, 0.25)
      r.text = U.Text(r, 11)
      r.text:SetPoint("LEFT", r, "LEFT", 5, 0)
      r.text:SetText(m[2])
      r.key = m[1]
      r:SetScript("OnClick", function()
        V:Set(this.key)
        V:Menu(false)
        GameTooltip:Hide()
      end)
      B.W.Tip(r, m[2], m[3])
      f.rows[i] = r
    end
    self.menu = f
  end
  self:Paint()
  f:Show()
end

B:On("OBG_ZONE", function()
  V.caps, V.calls, V.heals, V.cur, V.why, V.hold = {}, {}, {}, nil, nil, nil
  at = -99
end)

B:Command("watch", "what the 3D battlefield's camera follows by itself: rogue, cap, inc, guard, flag, fight, healer, low, kos, auto, off", function(rest)
  local mode = string.gsub(string.lower(rest or ""), "%s", "")
  if mode == "" then mode = V:On() and "off" or "auto" end
  if not V:Set(mode) then
    B:Print("/obg watch rogue | cap | inc | guard | flag | fight | healer | low | kos | auto | off")
    return
  end
  B:Print("3D camera: " .. LABEL[mode])
end)
