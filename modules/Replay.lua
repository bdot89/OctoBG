-- OctoBG :: match replay
-- Records a battleground while you play it - where everybody this client sees
-- stands, their casts, swings, deaths, the flags, ground spells, traps and the
-- score - and plays it back in the 3D battlefield window (Scene3D.lua).
-- Saved in OctoBGReplays (its own saved variable), the newest db.replay.keep.
--
-- Samples and events are packed into strings, base 64: a player's sample is
-- 17 letters, taken every STEP seconds and only when something changed, 50 to
-- a string. Each string starts with the last sample of the one before, so any
-- moment is found and blended inside one string. Every field stays under 2^24.
-- Looks: race, sex and gear are kept (gear read off a 3D copy); skin, face and
-- hair can't be read, so they are made up from the name, the same every time.
-- Whoever is near while you watch is copied as they are.
-- Seen in game (24 Dec 2026). A real Warsong Gulch, 11 minutes, 20 players:
-- 13 000 samples, 5 900 events, all gear read, about 0.3 MB in the saved file.

local B = OctoBG
local U = B.U
local R = {}
B.Replay = R

B.DEFAULTS.replay = { record = true, keep = 3, names = true, foldUs = false, foldThem = false }

local STEP, CHUNK, MINLEN = 0.5, 50, 60
local MAXP, MAXAREAS = 80, 800
local MAXSIZE = 4000000          -- letters; a full 15 minutes of 20 players running is 600 000
local UNKNOWN = 4095
local PI = U.PI
local floor, getn = math.floor, table.getn
local ZONES = { WSG = "Warsong Gulch", AB = "Arathi Basin", AV = "Alterac Valley", TG = "Thorn Gorge" }
local RACES = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8, Goblin = 9, BloodElf = 10 }

-- ---------------------------------------------------------------- packing

local ABC = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-"
local DIGIT, VALUE = {}, {}
for i = 1, 64 do
  DIGIT[i - 1] = string.sub(ABC, i, i)
  VALUE[string.byte(ABC, i)] = i - 1
end

local function Enc(v, n)
  v = floor(v)
  if v < 0 then v = 0 end
  local s = ""
  for i = 1, n do
    local low = math.mod(v, 64)
    s = DIGIT[low] .. s
    v = (v - low) / 64
  end
  return s
end

local function Dec(s, at, n)
  local v = 0
  for i = at, at + n - 1 do v = v * 64 + (VALUE[string.byte(s, i)] or 0) end
  return v
end
R.Enc, R.Dec = Enc, Dec

-- state: 0 alive, 1 dead, 2 gone from sight
local SAMPLE, EVENT = 17, 15
local function PackSample(t, x, y, z, f, state)
  local a = math.mod(f or 0, 2 * PI)
  if a < 0 then a = a + 2 * PI end
  return Enc(t * 10 + 0.5, 4) .. Enc((x + 20000) * 10 + 0.5, 4) .. Enc((y + 20000) * 10 + 0.5, 4)
    .. Enc((z + 2000) * 10 + 0.5, 3) .. Enc(state * 1024 + math.min(1023, a / (2 * PI) * 1023 + 0.5), 2)
end

local KINDS = { START = 1, CAST = 2, CHANNEL = 3, FAIL = 4, SWING = 5 }
local KINDNAME = { "START", "CAST", "CHANNEL", "FAIL", "SWING" }

-- ---------------------------------------------------------------- recording

function R:Store()
  if type(OctoBGReplays) ~= "table" then OctoBGReplays = {} end
  return OctoBGReplays
end

local live = {}      -- index -> the last sample of a player being recorded
local index = {}     -- guid -> index
local zones = {}     -- ground spell / trap guid -> its entry in rec.areas
local events, looks = {}, {}

local function CloseTrack(rec, i)
  local l = live[i]
  if not l or getn(l.buf) < (l.over and 2 or 1) then return end
  local s = table.concat(l.buf)
  rec.size = (rec.size or 0) + string.len(s)
  table.insert(rec.tracks[i], s)
  l.buf = { l.buf[getn(l.buf)] }
  l.over = true
end

local function Emit(rec, i, t, x, y, z, f, state)
  local l = live[i]
  table.insert(l.buf, PackSample(t, x, y, z, f, state))
  l.et = t
  if getn(l.buf) >= CHUNK then CloseTrack(rec, i) end
end

local function CloseEvents(rec)
  if events[1] then
    table.insert(rec.events, table.concat(events))
    events = {}
  end
end

function R:Clock() return GetTime() - self.base end

function R:Start()
  local store = self:Store()
  live, index, zones, events, looks = {}, {}, {}, {}, {}
  self.flagWas, self.scoreWas = {}, nil
  local rec = store[1]
  if rec and rec.open and rec.zone == B.zone and time() - (rec.last or 0) < 300 then
    -- the same match after a /reload: go on where it stopped
    -- whole seconds only: never earlier than what is already in there
    self.base = math.min(GetTime() - (time() - rec.epoch), GetTime() - rec.len - STEP)
    for i, p in ipairs(rec.players) do index[p.g] = i end
  else
    rec = { zone = B.zone, epoch = time(), last = time(), day = date("%d %b %H:%M"), len = 0, open = true, side = B.faction,
            players = {}, tracks = {}, events = {}, flags = {}, scores = {}, areas = {} }
    table.insert(store, 1, rec)
    self.base = GetTime()
    self:Trim()
  end
  self.rec = rec
end

function R:Trim()
  local store = self:Store()
  while getn(store) > math.max(1, B.db.replay.keep) do table.remove(store) end
end

-- Everything so far into the saved strings; gone = nobody is followed further.
function R:Flush(gone)
  local rec = self.rec
  if not rec then return end
  local t = self:Clock()
  for i, l in pairs(live) do
    if gone and l.x and not l.gone then
      Emit(rec, i, t, l.x, l.y, l.z, l.f, 2)
      l.gone = true
    end
    CloseTrack(rec, i)
  end
  CloseEvents(rec)
  rec.len, rec.last = t, time()
end

function R:Finish(winner)
  local rec = self.rec
  if not rec then return end
  self:Flush(true)
  rec.open, rec.winner = nil, winner
  self.rec = nil
  local store = self:Store()
  if rec.len < MINLEN and store[1] == rec then table.remove(store, 1) end
  live, index, zones, events, looks = {}, {}, {}, {}, {}
end

local function Index(rec, guid, unit, name, class, side)
  local i = index[guid]
  if i then return i end
  if not name or getn(rec.players) >= MAXP then return nil end
  local _, race = UnitRace(unit)
  local sex = UnitSex and UnitSex(unit) or 2
  table.insert(rec.players, { g = guid, n = name, c = class, s = side, r = RACES[race or ""], x = sex == 3 and 1 or 0 })
  i = getn(rec.players)
  rec.tracks[i] = {}
  index[guid] = i
  table.insert(looks, { i = i, unit = unit, guid = guid, tries = 0 })
  return i
end

local function Sample(rec, t, guid, unit, name, class, side)
  if not guid then return end
  local x, y, z = U.Position(unit)
  if not x or not z then return end
  local i = Index(rec, guid, unit, name, class, side)
  if not i then return end
  local l = live[i]
  if not l then
    l = { buf = {} }
    live[i] = l
  end
  if l.tick == t then return end
  l.tick = t
  local f = U.UnitFacing(unit)
  local state = UnitIsDeadOrGhost(unit) and 1 or 0
  if l.x and not l.gone and state == l.state and math.abs(x - l.x) + math.abs(y - l.y) + math.abs(z - l.z) < 0.3
    and math.abs((f or 0) - (l.f or 0)) < 0.15 then return end
  -- stood still until a moment ago: say so, or the replay slides them here slowly
  if l.x and not l.gone and t - l.et > STEP * 1.6 then Emit(rec, i, t - STEP, l.x, l.y, l.z, l.f, l.state) end
  if not f and l.x and (x ~= l.x or y ~= l.y) then f = math.atan2(y - l.y, x - l.x) end
  l.x, l.y, l.z, l.f, l.state, l.gone = x, y, z, f or l.f, state, nil
  Emit(rec, i, t, x, y, z, l.f, state)
end

function R:Flags(rec, t)
  for _, f in ipairs({ "Alliance", "Horde" }) do
    local c = B.Flags.carriers[f]
    local key = c and ((c.dropped and "d" or "c") .. (c.name or "")) or "b"
    if key ~= self.flagWas[f] then
      self.flagWas[f] = key
      local e = { t = t, f = f, w = string.sub(key, 1, 1) }
      if c then
        for i, p in ipairs(rec.players) do
          if p.n == c.name then
            e.p = i
            local l = live[i]
            if c.dropped and l and l.x then e.x, e.y, e.z = l.x, l.y, l.z end
          end
        end
      end
      table.insert(rec.flags, e)
    end
  end
end

local still = {}
function R:Areas(rec, t)
  for g in pairs(still) do still[g] = nil end
  for k, list in pairs({ s = B.Danger.areas, t = B.Danger.traps }) do
    for g, e in pairs(list) do
      if e.x then
        still[g] = true
        if not zones[g] and getn(rec.areas) < MAXAREAS then
          local a = { t = t, k = k, id = e.spell or e.entry, x = e.x, y = e.y, z = e.z, r = e.radius or 5, bad = e.hostile and true or nil }
          zones[g] = a
          table.insert(rec.areas, a)
        end
      end
    end
  end
  for g, a in pairs(zones) do
    if not still[g] then
      a.e = t
      zones[g] = nil
    end
  end
end

-- Gear, one player at a time, read off a 3D copy that is never shown.
function R:Look()
  local q = table.remove(looks, 1)
  if not q or not self.rec then return end
  local p = self.rec.players[q.i]
  if not p or p.i then return end
  if not U.GuidExists(q.guid) then      -- out of sight just now: later
    table.insert(looks, q)
    return
  end
  if not self.model then
    local ok, sc = pcall(CreateFrame, "ModelScene", nil, UIParent)
    if not ok or not sc or not sc.CreateActor then
      looks = {}
      return
    end
    sc:Hide()
    self.model = sc:CreateActor()
  end
  local a, items = self.model, ""
  local ok, err = pcall(function()
    if not a:SetModelByUnit(q.guid) then return end
    local list = a:GetItemTransmogInfoList()
    for slot = 1, list and getn(list) or 0 do
      local it = list[slot]
      if it and (it.appearanceID or 0) > 0 then items = items .. slot .. ":" .. it.appearanceID .. ":" .. (it.illusionID or 0) .. "," end
    end
  end)
  pcall(a.ClearModel, a)
  if not ok then B:Error(err) end
  if items ~= "" then
    p.i = items
  elseif q.tries < 3 then
    q.tries = q.tries + 1
    table.insert(looks, q)
  end
end

function R:Wanted()
  return B.db.replay.record and B:IsBG() and ZONES[B.zone] and self.doneZone ~= B.zone and B.env.safe and B.env.classicapi
end

function R:Record()
  if not self:Wanted() then return end
  if not self.rec then
    if not U.Position("player") then return end
    self:Start()
  end
  local winner = GetBattlefieldWinner and GetBattlefieldWinner()
  if winner or (self.rec.size or 0) > MAXSIZE then
    self.doneZone = B.zone
    self:Finish(winner)
    return
  end
  local rec, t = self.rec, self:Clock()
  local _, class = UnitClass("player")
  Sample(rec, t, U.GuidOf("player"), "player", UnitName("player"), class, "me")
  for i = 1, GetNumRaidMembers() do
    local unit = "raid" .. i
    if UnitExists(unit) and UnitIsVisible(unit) then
      _, class = UnitClass(unit)
      Sample(rec, t, U.GuidOf(unit), unit, UnitName(unit), class, "friend")
    end
  end
  for guid, u in pairs(B.Tracker.units) do
    if u.visible and not u.fake then Sample(rec, t, guid, guid, u.name, u.class, "enemy") end
  end
  for i, l in pairs(live) do
    if l.tick ~= t and not l.gone then
      Emit(rec, i, t, l.x, l.y, l.z, l.f, 2)
      l.gone = true
    end
  end
  self:Flags(rec, t)
  self:Areas(rec, t)
  local P = B.Timers.score
  local a, h = P and P.Alliance.cur, P and P.Horde.cur
  if a and h and (a .. ":" .. h) ~= self.scoreWas then
    self.scoreWas = a .. ":" .. h
    table.insert(rec.scores, { t = t, a = a, h = h })
  end
  rec.len, rec.last = t, time()
end
B:Every(STEP, function() R:Record() end, true)
B:Every(1, function() R:Look() end, true)

function R:Event(kind, caster, target, id, ms)
  local c = self.rec and index[caster]
  if not c then return end
  local t = target and target ~= "" and (index[target] or UNKNOWN) or 0
  table.insert(events, Enc(self:Clock() * 10 + 0.5, 4) .. KINDS[kind] .. Enc(c, 2) .. Enc(t, 2) .. Enc(id or 0, 3) .. Enc(math.min(ms or 0, 262143), 3))
  if getn(events) >= CHUNK then CloseEvents(self.rec) end
end

B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, id, ms)
  if R.rec and caster and KINDS[kind] and kind ~= "SWING" then R:Event(kind, caster, target, id, ms) end
end)
local function OnSwing(ev, att, tgt, dmg, info, state)
  if not R.rec or not att or not tgt then return end
  local r, crit = B.Scene3D.Outcome(info, state)
  R:Event("SWING", att, tgt, r, crit and 1 or 0)
end
B:On("AUTO_ATTACK_SELF", OnSwing, true)
B:On("AUTO_ATTACK_OTHER", OnSwing, true)

B:On("OBG_ZONE", function()
  if R.rec and R.rec.zone ~= B.zone then R:Finish() end
  if R.doneZone ~= B.zone then R.doneZone = nil end
end)
B:On("PLAYER_LOGOUT", function() R:Flush(true) end)

-- ---------------------------------------------------------------- playing

local P           -- what is being played: { rec, t, len, speed, tracks, me }

function R:Name(rec)
  return "Replay: " .. (ZONES[rec.zone] or rec.zone) .. ", " .. (rec.day or "")
end

local function Clock(t)
  return string.format("%d:%02d", floor(t / 60), math.mod(floor(t), 60))
end

function R:Play(n)
  local S = B.Scene3D
  local rec = self:Store()[n or 1]
  if not rec then
    B:Print("no match recorded yet: play a battleground, it is recorded by itself")
    return false
  end
  if rec == self.rec then self:Flush() end
  if S.open then S:Close() end
  P = { rec = rec, t = 0, len = rec.len, speed = 1, tracks = {}, ec = 1, ei = 0 }
  for i, list in ipairs(rec.tracks) do
    local T = { list = list, starts = {} }
    for c = 1, getn(list) do T.starts[c] = Dec(list[c], 1, 4) / 10 end
    P.tracks[i] = T
    if rec.players[i].s == "me" then P.me = i end
  end
  P.me = P.me or 1
  local first = P.tracks[P.me] and P.tracks[P.me].starts[1]
  if not first then
    B:Print("that recording is empty")
    P = nil
    return false
  end
  P.t = first
  P.moments = self:Moments(rec)
  S.replay = P
  if not S:Open() then
    S.replay, P = nil, nil
    return false
  end
  self:Seek(first)
  return true
end

-- The window closed: nothing of the match is kept unpacked.
function R:Stop() P = nil end

function R:Live()
  local S = B.Scene3D
  S:Close()
  return S:Open()
end

local function Decode(T, c)
  local s = T.list[c]
  local n = floor(string.len(s) / SAMPLE)
  T.dc, T.n, T.i = c, n, 1
  T.t, T.x, T.y, T.z, T.f, T.s = {}, {}, {}, {}, {}, {}
  for i = 1, n do
    local o = (i - 1) * SAMPLE + 1
    T.t[i] = Dec(s, o, 4) / 10
    T.x[i] = Dec(s, o + 4, 4) / 10 - 20000
    T.y[i] = Dec(s, o + 8, 4) / 10 - 20000
    T.z[i] = Dec(s, o + 12, 3) / 10 - 2000
    local fs = Dec(s, o + 15, 2)
    T.f[i] = math.mod(fs, 1024) / 1023 * 2 * PI
    T.s[i] = floor(fs / 1024)
  end
end

-- x, y, z, facing, dead of player i at the replay's moment; nil = not in sight then.
function R:At(i)
  local T = P and i and P.tracks[i]
  if not T or not T.starts[1] then return nil end
  local t = P.t
  if t < T.starts[1] - 0.05 then return nil end
  local c = T.c or 1
  while T.starts[c + 1] and T.starts[c + 1] <= t do c = c + 1 end
  while c > 1 and T.starts[c] > t do c = c - 1 end
  T.c = c
  if T.dc ~= c then Decode(T, c) end
  local k = T.i
  if T.t[k] > t then k = 1 end
  while k < T.n and T.t[k + 1] <= t do k = k + 1 end
  T.i = k
  if T.s[k] == 2 then return nil end
  local x, y, z, f = T.x[k], T.y[k], T.z[k], T.f[k]
  if k < T.n then
    local span = T.t[k + 1] - T.t[k]
    local w = span > 0 and math.max(0, math.min(1, (t - T.t[k]) / span)) or 0
    x, y, z = x + (T.x[k + 1] - x) * w, y + (T.y[k + 1] - y) * w, z + (T.z[k + 1] - z) * w
    local d = T.f[k + 1] - f
    if d > PI then d = d - 2 * PI elseif d < -PI then d = d + 2 * PI end
    f = f + d * w
  end
  return x, y, z, f, T.s[k] == 1
end

function R:First() return self:At(P.me) end

-- the event the cursor stands before: time, letters
local function Peek()
  local s = P.rec.events[P.ec]
  while s and P.ei * EVENT >= string.len(s) do
    P.ec, P.ei = P.ec + 1, 0
    s = P.rec.events[P.ec]
  end
  if not s then return nil end
  return Dec(s, P.ei * EVENT + 1, 4) / 10, s, P.ei * EVENT + 1
end

function R:Seek(t)
  if not P then return end
  P.t = math.max(0, math.min(P.len, t))
  P.ec, P.ei = 1, 0
  local list = P.rec.events
  while list[P.ec + 1] and Dec(list[P.ec + 1], 1, 4) / 10 < P.t do P.ec = P.ec + 1 end
  local at = Peek()
  while at and at < P.t do
    P.ei = P.ei + 1
    at = Peek()
  end
  P.last = GetTime()
end

function R:Advance()
  if not P then return end
  local now = GetTime()
  local dt = math.min(now - (P.last or now), 0.5)
  P.last = now
  if P.paused or P.drag then return end
  P.t = P.t + dt * P.speed
  if P.t >= P.len then
    P.t = P.len
    P.paused = true
  end
  local S = B.Scene3D
  local at, s, o = Peek()
  while at and at <= P.t do
    local kind = KINDNAME[VALUE[string.byte(s, o + 4)]]
    local c, g, id, ms = Dec(s, o + 5, 2), Dec(s, o + 7, 2), Dec(s, o + 9, 3), Dec(s, o + 12, 3)
    if P.t - at < 1.5 * P.speed then
      local tgt = g > 0 and ("r" .. g) or nil
      if kind == "SWING" then S:Swing("r" .. c, tgt, id, ms == 1)
      else S:Cast("r" .. c, tgt, kind, id, ms / P.speed, now) end
    end
    P.ei = P.ei + 1
    at, s, o = Peek()
  end
end

-- The last entry of a time-ordered list at or before the replay's moment.
local function LastAt(list, f)
  local e
  for i = 1, getn(list) do
    if list[i].t > P.t then break end
    if not f or list[i].f == f then e = list[i] end
  end
  return e
end

-- One tick of the scene: everybody, flags, ground.
function R:Feed(now)
  if not P then return end
  local S, rec, db = B.Scene3D, P.rec, B.db.scene
  local fa, fh
  if rec.zone == "WSG" then fa, fh = LastAt(rec.flags, "Alliance"), LastAt(rec.flags, "Horde") end
  for i, p in ipairs(rec.players) do
    local x, y, _, _, dead = self:At(i)
    if x then
      local flag = (fa and fa.w == "c" and fa.p == i and "Alliance") or (fh and fh.w == "c" and fh.p == i and "Horde") or nil
      local o = S:Put("r" .. i, p, p.s, p.n, p.c, now, x, y, dead, flag)
      if o then o.index = i end
    end
  end
  if rec.zone == "WSG" and db.flags then
    for f, e in pairs({ Alliance = fa or 0, Horde = fh or 0 }) do
      if e == 0 or e.w == "b" then S:Flag(f)
      elseif e.w == "d" and e.x then S:Flag(f, e.x, e.y, e.z) end
    end
  end
  if db.spells then
    for i = 1, getn(rec.areas) do
      local a = rec.areas[i]
      if a.t > P.t then break end
      if P.t < (a.e or P.len) then S:Area("a" .. i, a.k, a.id, a.x, a.y, a.z, a.r, a.bad) end
    end
  end
  self:Refresh()
end

-- A recorded player's body on an actor.
function R:Dress(a, p)
  if p.g and B.env.safe and U.GuidExists(p.g) and a:SetModelByUnit(p.g) then return true end
  local h = 0
  for i = 1, string.len(p.n) do h = math.mod(h * 31 + string.byte(p.n, i), 65521) end
  local look = { raceID = p.r or (p.s == "enemy" and 1 or 2), sex = p.x or 0, skin = math.mod(h, 5), face = math.mod(floor(h / 5), 5),
                 hairStyle = math.mod(floor(h / 25), 5), hairColor = math.mod(floor(h / 125), 5), facialHair = math.mod(floor(h / 625), 4) }
  if not a:SetModelByCharacterAppearance(look) then
    look.raceID = 1
    if not a:SetModelByCharacterAppearance(look) then return false end
  end
  for slot, id, ill in string.gfind(p.i or "", "(%d+):(%d+):(%d+),") do
    a:SetItemTransmogInfo({ appearanceID = tonumber(id), secondaryAppearanceID = 0, illusionID = tonumber(ill) }, tonumber(slot))
  end
  return true
end

-- ---------------------------------------------------------------- moments

local LEAD = 3           -- seconds a jump lands before the moment
local SHOW = 4           -- seconds its words stay

-- Deaths, read off the packed samples: the state is the top of the 16th letter.
local function Deaths(rec, list)
  for i, chunks in ipairs(rec.tracks) do
    local was
    for _, s in ipairs(chunks) do
      for o = 1, string.len(s), SAMPLE do
        local state = floor((VALUE[string.byte(s, o + 15)] or 0) / 16)
        if state == 1 and was == 0 then
          local p = rec.players[i]
          table.insert(list, { t = Dec(s, o, 4) / 10, k = "death", p = i, me = p.s == "me", side = p.s, text = p.n .. " died" })
        end
        was = state
      end
    end
  end
end

-- Everything worth jumping to, in order of time.
function R:Moments(rec)
  local list = {}
  Deaths(rec, list)
  local was = {}
  for _, e in ipairs(rec.flags) do
    local ours = e.f == rec.side
    local whose = ours and "our flag" or "their flag"
    local w = was[e.f]
    local who = e.p and rec.players[e.p].n or "Somebody"
    local m
    if e.w == "c" then
      m = { k = "flag", p = e.p, text = who .. " took " .. whose }
    elseif e.w == "d" then
      m = { k = "flag", p = e.p, text = who .. " dropped " .. whose }
    elseif w then
      -- back at its base: captured when a team's score went up at about that time
      local cap
      for i = 2, getn(rec.scores) do
        local s, b = rec.scores[i], rec.scores[i - 1]
        local up = (e.f == "Horde" and s.a > b.a) or (e.f == "Alliance" and s.h > b.h)
        if up and math.abs(s.t - e.t) < 3 then cap = true end
      end
      if cap then m = { k = "flag", cap = true, p = w.p, text = (w.p and rec.players[w.p].n or "Somebody") .. " captured " .. whose }
      else m = { k = "flag", text = (ours and "Our flag" or "Their flag") .. " was returned" } end
    end
    was[e.f] = e.w ~= "b" and e or nil
    if m then
      m.t, m.ours = e.t, ours
      table.insert(list, m)
    end
  end
  table.sort(list, function(a, b) return a.t < b.t end)
  return list
end

local MODES = { "All", "Flags", "Deaths", "My deaths" }
local function Fits(m)
  local mode = MODES[P.mode or 1]
  return mode == "All" or (mode == "Flags" and m.k == "flag") or (mode == "Deaths" and m.k == "death") or (mode == "My deaths" and m.me)
end

-- dir 1 = the next moment, -1 = the one before: a little ahead of it, watching who it is about.
function R:Jump(dir)
  if not P then return end
  local pick
  for _, m in ipairs(P.moments) do
    if Fits(m) then
      local at = math.max(0, m.t - LEAD)
      if dir > 0 then
        if not pick and at > P.t + 0.2 then pick = m end
      elseif at < P.t - 1.5 then
        pick = m
      end
    end
  end
  if not pick then return nil end
  self:Seek(pick.t - LEAD)
  local S = B.Scene3D
  if pick.p == P.me then S:Watch(nil)
  elseif pick.p then S:Watch("r" .. pick.p, P.rec.players[pick.p].n, P.rec.players[pick.p].c) end
  P.said, P.saidAt = pick, GetTime()       -- its words at once, not only when it happens
  self:Refresh()
  return pick
end

function R:Mode()
  if not P then return end
  P.mode = math.mod(P.mode or 1, getn(MODES)) + 1
  if self.bar then self.bar.track.rec = nil end
  self:Refresh()
end

local function MomentColor(m)
  if m.k == "death" then
    if m.side == "enemy" then return 0.45, 0.8, 0.45 end
    return 0.75, 0.75, 0.78
  end
  if m.ours then return 1, 0.25, 0.2 end
  return 1, 0.82, 0
end

-- The words over the picture: what just happened, or what a jump is about.
function R:Caption()
  local m
  if P.said and GetTime() - P.saidAt < SHOW then m = P.said end
  for _, e in ipairs(P.moments) do
    if e.t > P.t then break end
    if P.t - e.t < SHOW and Fits(e) then m = e end
  end
  local c = self.bar.caption
  if m then
    c:SetText(m.text)
    c:SetTextColor(MomentColor(m))
    c:Show()
  else
    c:Hide()
  end
end

-- ---------------------------------------------------------------- the list of matches

function R:Picker(on)
  local S = B.Scene3D
  local f = self.picker
  if on == nil then on = not (f and f:IsShown()) end
  if not on then
    if f then f:Hide() end
    return
  end
  if not f then
    f = CreateFrame("Frame", nil, S.frame)
    f:SetFrameLevel(S.frame:GetFrameLevel() + 20)
    f:SetPoint("TOPRIGHT", S.frame, "TOPRIGHT", -3, -20)
    f:SetWidth(330)
    U.Backdrop(f, 0.95)
    f:EnableMouse(true)
    f.rows = {}
    self.picker = f
  end
  local list = self:List()
  local n = math.min(10, getn(list))
  for i = 1, math.max(n, 1) do
    local r = f.rows[i]
    if not r then
      r = CreateFrame("Button", nil, f)
      r:SetHeight(18)
      r:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4 - (i - 1) * 18)
      r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4 - (i - 1) * 18)
      local hl = r:CreateTexture(nil, "HIGHLIGHT")
      hl:SetTexture(U.WHITE)
      hl:SetAllPoints(r)
      hl:SetVertexColor(0.3, 0.7, 1, 0.25)
      r.text = U.Text(r, 11)
      r.text:SetPoint("LEFT", r, "LEFT", 4, 0)
      r:SetScript("OnClick", function() if this.n then R:Play(this.n) end end)
      f.rows[i] = r
    end
    r.n = list[i] and i or nil
    r.text:SetText(list[i] or "No match recorded yet: play a battleground")
    if P and S.replay and self:Store()[i] == P.rec then r.text:SetTextColor(1, 0.82, 0) else r.text:SetTextColor(1, 1, 1) end
    r:Show()
  end
  for i = math.max(n, 1) + 1, getn(f.rows) do f.rows[i]:Hide() end
  f:SetHeight(math.max(n, 1) * 18 + 8)
  f:Show()
end

-- ---------------------------------------------------------------- the name list

-- Over the left of the picture: both teams, a click watches that player. The
-- top line folds it all away, a team's line that team; the wheel scrolls.
-- White = in sight at this moment, dim = not, "dead", and a flag for carriers.
local ROW, TOPROW, NAMEW = 14, 18, 118

local function Lines()
  local rec, db = P.rec, B.db.replay
  local us, them = {}, {}
  for i, p in ipairs(rec.players) do table.insert(p.s == "enemy" and them or us, i) end
  local function ByClass(a, b)
    local pa, pb = rec.players[a], rec.players[b]
    if (pa.s == "me") ~= (pb.s == "me") then return pa.s == "me" end
    if pa.c ~= pb.c then return (pa.c or "") < (pb.c or "") end
    return pa.n < pb.n
  end
  table.sort(us, ByClass)
  table.sort(them, ByClass)
  local out = {}
  local function Team(list, name, fold)
    table.insert(out, { head = name .. " (" .. getn(list) .. ")", fold = fold })
    if not db[fold] then
      for _, i in ipairs(list) do table.insert(out, i) end
    end
  end
  Team(us, "Your team", "foldUs")
  Team(them, "Enemies", "foldThem")
  return out
end

local function RowClick()
  local l = this.line
  if type(l) == "table" then
    B.db.replay[l.fold] = not B.db.replay[l.fold]
    P.lines = nil
  elseif l then
    local p = P.rec.players[l]
    if l == P.me then B.Scene3D:Watch(nil) else B.Scene3D:Watch("r" .. l, p.n, p.c) end
  end
  R:Names()
end

function R:Names()
  local S, f = B.Scene3D, self.names
  if not P or not S.replay then
    if f then f:Hide() end
    return
  end
  if not f then
    f = CreateFrame("Frame", nil, S.over)
    f:SetFrameLevel(S.over:GetFrameLevel() + 3)
    f:SetPoint("TOPLEFT", S.over, "TOPLEFT", 0, 0)
    f:SetWidth(NAMEW)
    U.Backdrop(f, 0.6)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function()
      if not P then return end
      P.scroll = (P.scroll or 0) - arg1 * 3
      R:Names()
    end)
    f.top = CreateFrame("Button", nil, f)
    f.top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.top:SetWidth(NAMEW)
    f.top:SetHeight(TOPROW)
    f.top.text = U.Text(f.top, 11)
    f.top.text:SetPoint("LEFT", f.top, "LEFT", 5, 0)
    f.top:SetScript("OnClick", function()
      B.db.replay.names = not B.db.replay.names
      R:Names()
    end)
    f.rows = {}
    self.names = f
  end
  f:Show()
  local open = B.db.replay.names
  f.top.text:SetText((open and "- " or "+ ") .. "Players")
  local n = 0
  if open then
    if not P.lines then P.lines = Lines() end
    local total = getn(P.lines)
    n = math.max(1, math.min(total, floor((S.over:GetHeight() - TOPROW - 6) / ROW)))
    P.scroll = math.max(0, math.min(total - n, P.scroll or 0))
    for k = 1, n do
      local r = f.rows[k]
      if not r then
        r = CreateFrame("Button", nil, f)
        r:SetWidth(NAMEW - 4)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -TOPROW - (k - 1) * ROW)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture(U.WHITE)
        hl:SetAllPoints(r)
        hl:SetVertexColor(0.3, 0.7, 1, 0.25)
        r.on = U.Tex(r, U.WHITE, "BACKGROUND")
        r.on:SetAllPoints(r)
        r.on:SetVertexColor(1, 0.82, 0, 0.25)
        r.flag = U.Tex(r, U.FLAG.Alliance, "ARTWORK")
        r.flag:SetWidth(12)
        r.flag:SetHeight(12)
        r.flag:SetPoint("RIGHT", r, "RIGHT", -2, 0)
        r.text = U.Text(r, 10)
        r.text:SetPoint("LEFT", r, "LEFT", 3, 0)
        r:SetScript("OnClick", RowClick)
        B.W.Tip(r, "Players", "Click a name: the camera follows them. Click a team: fold it. Faded = not in sight at this moment.")
        f.rows[k] = r
      end
      local l = P.lines[k + P.scroll]
      r.line = l
      r.on:Hide()
      r.flag:Hide()
      if type(l) == "table" then
        r.text:SetText((B.db.replay[l.fold] and "+ " or "- ") .. l.head)
        r.text:SetTextColor(0.75, 0.8, 0.9)
        r:SetAlpha(1)
      else
        local p = P.rec.players[l]
        local x, _, _, _, dead = self:At(l)
        r.text:SetText("  " .. p.n .. (dead and " (dead)" or ""))
        if dead then r.text:SetTextColor(0.6, 0.6, 0.6) else r.text:SetTextColor(U.ClassColor(p.c)) end
        r:SetAlpha(x and 1 or 0.45)
        if S.watch == "r" .. l or (not S.watch and l == P.me) then r.on:Show() end
        local o = S.actors["r" .. l]
        if x and o and o.flag then
          r.flag:SetTexture(U.FLAG[o.flag])
          r.flag:Show()
        end
      end
      r:Show()
    end
  end
  for k = n + 1, getn(f.rows) do f.rows[k]:Hide() end
  f:SetHeight(TOPROW + n * ROW + (n > 0 and 3 or 0))
end

-- ---------------------------------------------------------------- the play bar

local SPEEDS = { 1, 2, 4, 0.5 }

function R:Bar(on)
  local f = self.bar
  if not on then
    if f then
      f:Hide()
      f.caption:Hide()
    end
    if self.names then self.names:Hide() end
    return
  end
  if f then
    f:Show()
    return
  end
  local parent = B.Scene3D.frame
  f = CreateFrame("Frame", nil, parent)
  f:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 3, 2)
  f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -3, 2)
  f:SetHeight(40)
  self.bar = f
  f.caption = U.Text(B.Scene3D.over, 14)
  f.caption:SetPoint("TOP", B.Scene3D.over, "TOP", 0, -8)
  local function Button(w, x, fn)
    local b = CreateFrame("Button", nil, f)
    b:SetWidth(w)
    b:SetHeight(20)
    b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
    b.text = U.Text(b, 11)
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:SetScript("OnClick", fn)
    return b
  end
  local Tip = B.W.Tip
  f.play = Button(42, 0, function() R:Pause() end)
  f.speed = Button(32, 42, function() R:Speed() end)
  f.prev = Button(24, 78, function() R:Jump(-1) end)
  f.prev.text:SetText("<<")
  f.next = Button(24, 102, function() R:Jump(1) end)
  f.next.text:SetText(">>")
  f.mode = Button(66, 128, function() R:Mode() end)
  Tip(f.play, "Play / pause", "Stops the match and goes on.")
  Tip(f.speed, "Speed", "How fast the match plays. Click for the next speed.")
  Tip(f.prev, "Back", "To the flag or death before this one.")
  Tip(f.next, "Next", "To the next flag or death.")
  Tip(f.mode, "What to jump to", "What the two arrows and the marks on the line show: flags, deaths or both.")
  f.time = U.Text(f, 10)
  f.time:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 5)
  local track = CreateFrame("Frame", nil, f)
  track:SetPoint("TOPLEFT", f, "TOPLEFT", 4, 0)
  track:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, 0)
  track:SetHeight(18)
  track:EnableMouse(true)
  Tip(track, "The match", "Click or drag to go to a moment. The marks are flags and deaths.")
  track.back = U.Tex(track, U.WHITE, "BACKGROUND")
  track.back:SetPoint("LEFT", track, "LEFT", 0, 0)
  track.back:SetPoint("RIGHT", track, "RIGHT", 0, 0)
  track.back:SetHeight(6)
  track.back:SetVertexColor(0.2, 0.2, 0.24, 1)
  track.fill = U.Tex(track, U.WHITE, "ARTWORK")
  track.fill:SetPoint("LEFT", track, "LEFT", 0, 0)
  track.fill:SetHeight(6)
  track.fill:SetVertexColor(0.2, 0.7, 1, 1)
  track.marks = {}
  track:SetScript("OnMouseDown", function() if P then P.drag = true end end)
  track:SetScript("OnMouseUp", function()
    if P and P.drag then
      R:DragTo()
      P.drag = nil
      R:Seek(P.t)
      if P.t < P.len then P.paused = P.held end
    end
  end)
  track:SetScript("OnUpdate", function() if P and P.drag then R:DragTo() end end)
  f.track = track
end

function R:DragTo()
  local tr = self.bar.track
  local w = tr:GetWidth()
  if w <= 0 then return end
  local x = GetCursorPosition()
  P.t = math.max(0, math.min(1, (x / tr:GetEffectiveScale() - (tr:GetLeft() or 0)) / w)) * P.len
end

function R:Pause()
  if not P then return end
  if P.t >= P.len then self:Seek(0) end      -- at the end: once more
  P.paused = not P.paused or nil
  P.held = P.paused
  self:Refresh()
end

function R:Speed()
  if not P then return end
  P.sp = math.mod(P.sp or 1, getn(SPEEDS)) + 1
  P.speed = SPEEDS[P.sp]
  self:Refresh()
end

function R:Refresh()
  local f = self.bar
  if not f or not P then return end
  f.play.text:SetText(P.paused and "Play" or "Pause")
  f.speed.text:SetText(P.speed .. "x")
  f.mode.text:SetText(MODES[P.mode or 1])
  self:Caption()
  self:Names()
  local s = LastAt(P.rec.scores)
  f.time:SetText((s and ("|cff6aa9ff" .. s.a .. "|r : |cffff6a5a" .. s.h .. "|r   ") or "") .. Clock(P.t) .. " / " .. Clock(P.len))
  local tr = f.track
  local w = tr:GetWidth()
  tr.fill:SetWidth(math.max(1, w * P.t / math.max(P.len, 1)))
  if tr.w == w and tr.rec == P.rec then return end
  -- the moments the jump buttons go to: flags tall (theirs gold, ours red), deaths short
  tr.w, tr.rec = w, P.rec
  local n = 0
  for _, e in ipairs(P.moments) do
    if n < 200 and Fits(e) then
      n = n + 1
      local m = tr.marks[n]
      if not m then
        m = U.Tex(tr, U.WHITE, "OVERLAY")
        tr.marks[n] = m
      end
      m:SetWidth(e.cap and 4 or (e.k == "flag" and 2 or 1))
      m:SetHeight(e.k == "flag" and 16 or (e.me and 14 or 9))
      m:SetVertexColor(MomentColor(e))
      m:ClearAllPoints()
      m:SetPoint("CENTER", tr, "LEFT", w * e.t / math.max(P.len, 1), 0)
      m:Show()
    end
  end
  for i = n + 1, getn(tr.marks) do tr.marks[i]:Hide() end
end

function R:List()
  local out = {}
  for i, rec in ipairs(self:Store()) do
    local s = rec.scores[getn(rec.scores)]
    local won = rec.winner and ((rec.winner == 0 and "Horde") or (rec.winner == 1 and "Alliance")) or nil
    out[i] = i .. ". " .. (ZONES[rec.zone] or rec.zone) .. ", " .. (rec.day or "") .. ", " .. Clock(rec.len)
      .. (s and (", " .. s.a .. " : " .. s.h) or "") .. (won and (won == rec.side and ", won" or ", lost") or "") .. (rec == self.rec and " (recording now)" or "")
  end
  return out
end

B:Command("replay", "play the last recorded battleground ('replay 2' = the one before, 'replay list')", function(rest)
  rest = string.lower(rest or "")
  if string.find(rest, "list") then
    local l = R:List()
    if not l[1] then B:Print("no match recorded yet") end
    for i = 1, getn(l) do B:Print(l[i]) end
    return
  end
  local _, _, n = string.find(rest, "(%d+)")
  R:Play(tonumber(n) or 1)
end)
