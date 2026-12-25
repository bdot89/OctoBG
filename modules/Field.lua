-- OctoBG :: who is where, in the 3D battlefield window
-- Nothing in this list hops about (user, 24 Dec 2026: "this jumps around
-- ALOT"). On top the places in a fixed order, your side against theirs; below
-- them everybody on a row of their own for the whole match: you, your raid,
-- then the enemies in the order they were first seen. Only the words in a row
-- change: where they are, health, dead, seconds since an enemy was last seen.
-- Click a player = target them and the camera follows; click a place = light up
-- who is there; wheel = scroll. With db.scene.group the names stand under their
-- place instead: moves are then shown together every BATCH seconds, and never
-- while the mouse is over the list.
-- During a replay Replay.lua's own list stands there instead.

local B = OctoBG
local U = B.U
local M = B.Map
local FL = { fold = {}, lines = {}, scroll = 0 }
B.Field = FL

local ROW, TOPROW, WIDTH = 14, 18, 184
local KEEP = 20            -- seconds an enemy counts after last seen
local FORGET = 300         -- seconds until an unseen enemy loses their row
local EVERY = 0.5          -- seconds between two looks
local HOLD = 2             -- seconds somebody must be at a new place before it counts
local BATCH = 3            -- grouped: names change place at most this often
local floor, getn = math.floor, table.getn

-- The places that always have a row, and their short names.
local FIXED = {
  AB = { "Stables", "Gold Mine", "Blacksmith", "Lumber Mill", "Farm" },
  WSG = { "Alliance flag room", "Alliance base", "Alliance half", "Midfield", "Horde half", "Horde base", "Horde flag room" },
}
local SHORT = { ["Stables"] = "ST", ["Gold Mine"] = "GM", ["Blacksmith"] = "BS", ["Lumber Mill"] = "LM", ["Farm"] = "FM",
  ["Alliance flag room"] = "A flag", ["Alliance base"] = "A base", ["Alliance half"] = "A half", ["Midfield"] = "Mid",
  ["Horde half"] = "H half", ["Horde base"] = "H base", ["Horde flag room"] = "H flag", ["Elsewhere"] = "" }

-- One name for a place: levels, sides, tunnels and the way there count with it.
function FL.Place(x, y, z)
  local p = x and M:Describe(x, y, z)
  if not p then return "Elsewhere" end
  p = string.gsub(p, " %- .*$", "")
  p = string.gsub(p, " %([we][ea]st%)$", "")
  p = string.gsub(p, "^at ", "")
  p = string.gsub(p, "^near ", "")
  if B.zone == "WSG" then
    local _, _, side = string.find(p, "(%a+) side%)$")
    if side then p = side .. " half" end
    p = string.gsub(p, "^(%a+) tunnel$", "%1 base")
    p = string.gsub(p, "^(%a+) graveyard$", "%1 base")
    p = string.gsub(p, "^(%a+) speed buff$", "%1 base")
  end
  return string.upper(string.sub(p, 1, 1)) .. string.sub(p, 2)
end

-- places: as things are this moment (Watch.lua picks its fights from it).
-- rec: a row for everybody; team, foes: those rows in their fixed order;
-- spots: the rows of the places, in their fixed order.
local places, rec, team, foes, spots, spotOf = {}, {}, {}, {}, {}, {}
local gen, batchAt = 0, -99

local function Clear()
  places, rec, team, foes, spots, spotOf = {}, {}, {}, {}, {}, {}
  batchAt = -99
end

local function Spot(key)
  local s = spotOf[key]
  if not s then
    s = { key = key, us = 0, them = 0 }
    spotOf[key] = s
    table.insert(spots, s)
  end
  return s
end

local function FlagOf(name)
  for f, c in pairs(B.Flags.carriers) do
    if not c.dropped and c.name == name then return f end
  end
  return nil
end

local function Percent(hp, max)
  return hp and max and max > 0 and floor(hp / max * 100 + 0.5) or nil
end

local new = {}

-- One living or dead player as seen now -> their row and the place's count.
local function See(guid, unit, side, name, class, x, y, z, dead, hp, ago, now)
  local key = FL.Place(x, y, z)
  local pl = places[key]
  if not pl then
    pl = { key = key, list = {}, us = 0, them = 0 }
    places[key] = pl
  end
  if not dead then
    if side == "enemy" then pl.them = pl.them + 1 else pl.us = pl.us + 1 end
  end
  local r = rec[guid]
  if not r then
    r = { guid = guid }
    rec[guid] = r
    table.insert(new, r)
  end
  r.unit, r.side, r.name, r.class, r.x, r.y, r.z = unit, side, name, class, x or r.x, y or r.y, x and z or r.z
  r.dead, r.hp, r.ago, r.flag, r.gen, r.off = dead, hp, ago, FlagOf(name), gen, nil
  -- a new place counts once they have stayed; the dead stay where they fell
  if not r.at then r.at = key
  elseif r.at == key or not x or dead then r.to = nil
  elseif r.to ~= key then r.to, r.toAt = key, now
  elseif now - r.toAt >= HOLD then r.at, r.to = key, nil end
  table.insert(pl.list, r)
  return r
end

local function ByName(a, b)
  if (a.side == "me") ~= (b.side == "me") then return a.side == "me" end
  return (a.name or "") < (b.name or "")
end

local function Drop(list, gone)
  for i = getn(list), 1, -1 do
    if gone(list[i]) then
      rec[list[i].guid] = nil
      table.remove(list, i)
    end
  end
end

-- Everybody, by place. us, them = the living on both sides.
function FL:Look(now)
  places, new = {}, {}
  gen = gen + 1
  local us, them = 0, 0
  local mine = U.GuidOf("player")
  for i = 0, GetNumRaidMembers() do
    local unit = i == 0 and "player" or "raid" .. i
    local guid = U.GuidOf(unit) or unit
    if i == 0 or (UnitExists(unit) and guid ~= mine and not UnitIsUnit(unit, "player")) then
      if i == 0 or UnitIsConnected(unit) then
        local x, y, z = M:UnitWorld(unit)
        local dead = UnitIsDeadOrGhost(unit) and true or nil
        local _, class = UnitClass(unit)
        if not dead then us = us + 1 end
        See(guid, unit, i == 0 and "me" or "friend", UnitName(unit), class, x, y, z, dead,
            Percent(UnitHealth(unit), UnitHealthMax(unit)), nil, now)
      elseif rec[guid] then
        rec[guid].gen, rec[guid].off = gen, true
      end
    end
  end
  for guid, u in pairs(B.Tracker.units) do
    local ago = now - (u.posAt or 0)
    if u.name and u.x and not u.fake and ago <= KEEP then
      if not u.dead then them = them + 1 end
      See(guid, guid, "enemy", u.name, u.class, u.x, u.y, u.z, u.dead and true or nil,
          Percent(u.hp, u.hpmax), not u.visible and ago > 2 and floor(ago) or nil, now).seenAt = u.posAt
    end
  end
  self.us, self.them = us, them
  -- new players go below the others of their side, nobody else moves
  table.sort(new, ByName)
  for i = 1, getn(new) do table.insert(new[i].side == "enemy" and foes or team, new[i]) end
  for i = 1, getn(foes) do
    local r = foes[i]
    if r.gen ~= gen then r.ago, r.flag, r.dead = math.max(0, floor(now - r.seenAt)), nil, nil end
  end
  Drop(team, function(r) return r.gen ~= gen end)
  Drop(foes, function(r) return now - r.seenAt > FORGET end)
  self:Count(now)
end

local function CountOne(r, group, regroup)
  local here = not r.off and (r.side ~= "enemy" or r.gen == gen)
  if regroup then r.group = here and r.at or nil end
  local key = here and r.at
  if group then key = r.group end
  if not key then return end
  local s = Spot(key)
  if not r.dead then
    if r.side == "enemy" then s.them = s.them + 1 else s.us = s.us + 1 end
  end
end

-- The numbers behind the places, then the lines.
function FL:Count(now)
  local fixed = FIXED[B.zone or ""]
  if fixed then for i = 1, getn(fixed) do Spot(fixed[i]) end end
  for i = 1, getn(spots) do spots[i].us, spots[i].them, spots[i].coming = 0, 0, nil end
  local group = B.db.scene.group
  local over = self.frame and self.frame:IsShown() and MouseIsOver and MouseIsOver(self.frame)
  local regroup = now - batchAt >= BATCH and not over
  if regroup then batchAt = now end
  for i = 1, getn(team) do CountOne(team[i], group, regroup) end
  for i = 1, getn(foes) do CountOne(foes[i], group, regroup) end
  if B.zone == "AB" then          -- enemies on the run to a base
    for i = 1, getn(B.Incoming.bases) do
      local b = B.Incoming.bases[i]
      local s = spotOf[b.name]
      if s and b.x then
        local _, coming = B.Incoming:Counts(b)
        s.coming = coming > 0 and coming or nil
      end
    end
  end
  self:Lines()
end

function FL:Lines()
  local lines = {}
  local group = B.db.scene.group
  for i = 1, getn(spots) do
    local s = spots[i]
    table.insert(lines, s)
    if group and not self.fold[s.key] then
      for j = 1, getn(team) do if team[j].group == s.key then table.insert(lines, team[j]) end end
      for j = 1, getn(foes) do if foes[j].group == s.key then table.insert(lines, foes[j]) end end
    end
  end
  if not group then
    for j = 1, getn(team) do table.insert(lines, team[j]) end
    for j = 1, getn(foes) do table.insert(lines, foes[j]) end
  end
  self.lines = lines
end

-- The option changed: lay the list out again at once.
function FL:Regroup()
  batchAt = -99
  self.fold, self.mark, self.scroll = {}, nil, 0
  if self.frame and self.frame:IsShown() then
    self:Look(GetTime())
    self:Show()
  end
end

function FL:Click(l)
  if not l then return end
  if l.key then
    if B.db.scene.group then self.fold[l.key] = not self.fold[l.key] or nil
    else self.mark = self.mark ~= l.key and l.key or nil end
    self:Lines()
    self:Show()
    return
  end
  local S = B.Scene3D
  B.Watch:Manual()
  if l.side == "me" then
    S:Watch(nil)
    return
  end
  if l.unit and UnitExists(l.unit) then TargetUnit(l.unit) end
  if S.actors[l.guid] then S:Watch(l.guid, l.name, l.class) end
end

function FL:Create()
  local over = B.Scene3D.over
  local f = CreateFrame("Frame", nil, over)
  f:SetFrameLevel(over:GetFrameLevel() + 3)
  f:SetPoint("TOPLEFT", over, "TOPLEFT", 0, 0)
  f:SetWidth(WIDTH)
  U.Backdrop(f, 0.8)
  f:EnableMouse(true)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function()
    FL.scroll = FL.scroll - arg1 * 3
    FL:Show()
  end)
  f.top = CreateFrame("Button", nil, f)
  f.top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  f.top:SetWidth(WIDTH)
  f.top:SetHeight(TOPROW)
  f.top.text = U.Text(f.top, 11)
  f.top.text:SetPoint("LEFT", f.top, "LEFT", 5, 0)
  f.top:SetScript("OnClick", function()
    B.db.scene.list = not B.db.scene.list
    FL:Show()
  end)
  B.W.Tip(f.top, "Players", "The places first, your side against theirs, then everybody with where they are. Every row keeps its spot. Enemies count while your game has seen them in the last 20 seconds. Click to fold the list, wheel to scroll.")
  f.rows = {}
  self.frame = f
end

-- What the line under the mouse is, and what a click does.
function FL.Tip(r)
  local l = r.line
  if not l then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  if l.key then
    GameTooltip:AddLine(l.key)
    GameTooltip:AddLine(l.us .. " of yours, " .. l.them .. " enemies alive here", 1, 1, 1, 1)
    if l.coming then GameTooltip:AddLine(l.coming .. " more enemies running here", 1, 0.69, 0.19, 1) end
    GameTooltip:AddLine(B.db.scene.group and (FL.fold[l.key] and "Click: show the players" or "Click: fold")
      or (FL.mark == l.key and "Click: stop lighting them up" or "Click: light up who is here"), 0.6, 0.8, 1)
  else
    GameTooltip:AddLine(l.name or "?", U.ClassColor(l.class))
    GameTooltip:AddLine((l.side == "enemy" and "Enemy" or l.side == "me" and "You" or "Your team") .. ", " .. (l.x and M:Describe(l.x, l.y, l.z) or "place not known"), 1, 1, 1, 1)
    if l.off then GameTooltip:AddLine("Offline", 0.6, 0.6, 0.6)
    elseif l.dead then GameTooltip:AddLine("Dead", 0.6, 0.6, 0.6)
    elseif l.ago then GameTooltip:AddLine("Last seen " .. l.ago .. " s ago", 0.7, 0.7, 0.7)
    elseif l.hp then GameTooltip:AddLine("Health " .. l.hp .. "%", 1, 1, 1) end
    if l.flag then GameTooltip:AddLine("Carries the " .. l.flag .. " flag", 1, 0.82, 0) end
    if l.side == "me" then GameTooltip:AddLine("Click: the camera comes back to you", 0.6, 0.8, 1)
    elseif B.Scene3D.actors[l.guid] then GameTooltip:AddLine("Click: target and follow them", 0.6, 0.8, 1)
    else GameTooltip:AddLine("Too far away for the 3D view", 0.7, 0.7, 0.7) end
  end
  GameTooltip:Show()
end

local function NewRow(f, k)
  local r = CreateFrame("Button", nil, f)
  r:SetWidth(WIDTH - 4)
  r:SetHeight(ROW)
  r:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -TOPROW - (k - 1) * ROW)
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture(U.WHITE)
  hl:SetAllPoints(r)
  hl:SetVertexColor(0.3, 0.7, 1, 0.25)
  r.back = U.Tex(r, U.WHITE, "BACKGROUND")
  r.back:SetAllPoints(r)
  r.side = U.Tex(r, U.WHITE, "ARTWORK")
  r.side:SetWidth(3)
  r.side:SetHeight(ROW - 4)
  r.side:SetPoint("LEFT", r, "LEFT", 4, 0)
  r.text = U.Text(r, 10)
  r.text:SetHeight(ROW)
  r.text:SetJustifyH("LEFT")
  r.right = U.Text(r, 10)
  r.right:SetPoint("RIGHT", r, "RIGHT", -3, 0)
  r.where = U.Text(r, 10)
  r.where:SetWidth(44)
  r.where:SetHeight(ROW)
  r.where:SetJustifyH("LEFT")
  r.where:SetPoint("LEFT", r, "LEFT", 104, 0)
  r.where:SetTextColor(0.7, 0.8, 0.95)
  r.flag = U.Tex(r, U.FLAG.Alliance, "ARTWORK")
  r.flag:SetWidth(12)
  r.flag:SetHeight(12)
  r.flag:SetPoint("LEFT", r, "LEFT", 90, 0)
  r:SetScript("OnClick", function() FL:Click(this.line) end)
  r:SetScript("OnEnter", function() FL.Tip(this) end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.rows[k] = r
  return r
end

local function PaintPlace(r, pl)
  r.side:Hide()
  r.text:ClearAllPoints()
  r.text:SetPoint("LEFT", r, "LEFT", 3, 0)
  r.text:SetWidth(116)
  r.where:SetText("")
  r.text:SetText((B.db.scene.group and (FL.fold[pl.key] and "+ " or "- ") or "") .. pl.key)
  r.text:SetTextColor(0.85, 0.9, 1)
  r.right:SetText("|cff55ee66" .. pl.us .. "|r v |cffff5548" .. pl.them .. "|r" .. (pl.coming and (" |cffffb030+" .. pl.coming .. "|r") or ""))
  r.back:Show()
  -- the bar tells who has more there: green we, red they, yellow even, grey nobody
  if pl.us > pl.them then r.back:SetVertexColor(0.1, 0.5, 0.15, 0.45)
  elseif pl.them > pl.us then r.back:SetVertexColor(0.6, 0.1, 0.08, 0.45)
  elseif pl.us > 0 then r.back:SetVertexColor(0.5, 0.42, 0.05, 0.4)
  else r.back:SetVertexColor(0.3, 0.3, 0.35, 0.25) end
  if FL.mark == pl.key then r.back:SetVertexColor(0.2, 0.55, 1, 0.5) end
  r:SetAlpha(1)
end

local function Ago(s)
  return s < 100 and s .. " s" or floor(s / 60) .. " min"
end

local function PaintPlayer(r, p, watched)
  local lost = p.ago and p.ago > KEEP
  r.side:Show()
  if p.side == "enemy" then r.side:SetVertexColor(1, 0.2, 0.15, 1)
  elseif p.side == "me" then r.side:SetVertexColor(1, 0.82, 0, 1)
  else r.side:SetVertexColor(0.2, 0.9, 0.3, 1) end
  r.text:ClearAllPoints()
  r.text:SetPoint("LEFT", r, "LEFT", 11, 0)
  r.text:SetWidth(p.flag and 78 or 91)
  r.text:SetText(p.name or "?")
  r.where:SetText((B.db.scene.group or lost or p.off) and "" or SHORT[p.at] or string.sub(p.at or "", 1, 8))
  if p.dead or p.off then r.text:SetTextColor(0.55, 0.55, 0.55) else r.text:SetTextColor(U.ClassColor(p.class)) end
  if p.off then r.right:SetText("|cff999999off|r")
  elseif p.dead then r.right:SetText("|cff999999dead|r")
  elseif p.ago then r.right:SetText("|cffaaaaaa" .. Ago(p.ago) .. "|r")
  elseif p.hp and p.hp < 100 then r.right:SetText((p.hp <= 35 and "|cffff5548" or "|cffdddddd") .. p.hp .. "%|r")
  else r.right:SetText("") end
  if p.flag then
    r.flag:SetTexture(U.FLAG[p.flag])
    r.flag:Show()
  end
  if watched then
    r.back:SetVertexColor(1, 0.82, 0, 0.25)
    r.back:Show()
  elseif FL.mark and FL.mark == p.at and not lost and not p.off then
    r.back:SetVertexColor(0.2, 0.55, 1, 0.3)
    r.back:Show()
  else
    r.back:Hide()
  end
  r:SetAlpha(((lost or p.off) and 0.4) or (p.ago and 0.65) or 1)
end

function FL:Show()
  local S = B.Scene3D
  if not self.frame then self:Create() end
  local f = self.frame
  f:Show()
  local open = B.db.scene.list
  f.top.text:SetText((open and "- " or "+ ") .. "Players  |cff55ee66" .. (self.us or 0) .. "|r v |cffff5548" .. (self.them or 0) .. "|r seen")
  local n = 0
  if open then
    local total = getn(self.lines)
    n = math.max(1, math.min(total, floor(((S.over:GetHeight() or 0) - TOPROW - 6) / ROW)))
    if total == 0 then n = 0 end
    self.scroll = math.max(0, math.min(total - n, self.scroll))
    for k = 1, n do
      local r = f.rows[k] or NewRow(f, k)
      local l = self.lines[k + self.scroll]
      r.line = l
      r.flag:Hide()
      if l.key then PaintPlace(r, l)
      else PaintPlayer(r, l, S.watch and S.watch == l.guid or (not S.watch and not S.fly and l.side == "me")) end
      r:Show()
    end
  end
  for k = n + 1, getn(f.rows) do f.rows[k]:Hide() end
  f:SetHeight(TOPROW + n * ROW + (n > 0 and 3 or 0))
end

function FL:Places() return places end

function FL:Hide()
  if self.frame then self.frame:Hide() end
end

-- Called by Scene3D's ticker while the window is open.
local lookAt = -99
-- Looks at the field unless that was done a moment ago (Watch.lua asks too).
function FL:Fresh(now)
  if now - lookAt < EVERY and now >= lookAt then return false end
  lookAt = now
  self:Look(now)
  return true
end

local shownAt = -99
function FL:Tick(now)
  if B.Scene3D.replay then
    self:Hide()
    return
  end
  if now - shownAt < EVERY and now >= shownAt then return end
  shownAt = now
  self:Fresh(now)
  self:Show()
end

function FL:Reset()
  Clear()
  lookAt, shownAt = -99, -99
  FL.lines, FL.fold, FL.scroll, FL.mark = {}, {}, 0, nil
end
B:On("OBG_ZONE", function() FL:Reset() end)
