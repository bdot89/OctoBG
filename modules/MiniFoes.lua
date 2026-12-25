-- OctoBG :: enemies on the game's minimap
-- The enemies OctoBG knows (seen by you, or reported by a teammate's OctoBG)
-- as small class-coloured triangles where they are on the round minimap, for
-- those who play without the enemy map. Flag carriers get a flag. The map's
-- scale comes from ClassicAPI (C_Minimap.GetViewRadius), else from its zoom.
-- Seen in Warsong Gulch on a square minimap (24 Dec 2026).

local B = OctoBG
local U = B.U
local M = B.Map
local MF = { dots = {} }
B.MiniFoes = MF

B.DEFAULTS.mini = { enabled = true, dot = 20, edge = false, seen = 5 }

local MAX = 30
local OUTDOORS = { 233.3, 200, 166.7, 133.3, 100, 66.7 }

function MF.Radius()
  if type(C_Minimap) == "table" and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    if ok and type(r) == "number" and r > 0 then return r end
  end
  return OUTDOORS[(Minimap:GetZoom() or 0) + 1] or 233.3
end

-- pfUI's minimap is square; other addons tell through GetMinimapShape.
local function Square()
  if type(GetMinimapShape) == "function" then
    local ok, s = pcall(GetMinimapShape)
    if ok then return s == "SQUARE" end
  end
  return pfUI ~= nil and pfUI.minimap ~= nil
end

function MF:Dot(i)
  local d = self.dots[i]
  if d then return d end
  if not self.layer then
    self.layer = CreateFrame("Frame", nil, Minimap)
    self.layer:SetAllPoints(Minimap)
    self.layer:SetFrameLevel(Minimap:GetFrameLevel() + 3)
    self.layer:EnableMouse(false)
  end
  d = U.Tex(self.layer, U.MEDIA .. "tri", "ARTWORK")
  self.dots[i] = d
  return d
end

-- a new picture only when it changes: this runs 20 times a second
local DART, TRI = U.MEDIA .. "dart", U.MEDIA .. "tri"
local function Look(d, file)
  if d.file ~= file then
    d.file = file
    d:SetTexture(file)
  end
end

function MF:HideFrom(n)
  for i = n, table.getn(self.dots) do self.dots[i]:Hide() end
end

function MF:Draw()
  local db = B.db.mini
  if not db.enabled or not Minimap:IsVisible() then
    self:HideFrom(1)
    return 0
  end
  local px, py = M:PlayerWorld()
  if not px then
    self:HideFrom(1)
    return 0
  end
  local now, half = GetTime(), Minimap:GetWidth() / 2
  local scale, square = half / MF.Radius(), Square()
  local rim = half - db.dot / 2
  local efc = B.Flags:Enemy()
  local n = 0
  for guid, u in pairs(B.Tracker.units) do
    local age = now - (u.posAt or 0)
    if u.x and not u.dead and age < db.seen and n < MAX then
      local x, y = M.Relative(px, py, 0, u.x, u.y, false)
      x, y = x * scale, y * scale
      local far = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
      local off = far > rim
      if not off or db.edge then
        if off then x, y = x * rim / far, y * rim / far end
        n = n + 1
        local d = self:Dot(n)
        local flag = efc and not efc.dropped and efc.guid == guid
        local size = flag and db.dot * 1.4 or (off and db.dot * 0.7 or db.dot)
        if flag then
          Look(d, U.FLAG[B.faction or "Alliance"])
          d:SetVertexColor(1, 1, 1)
          d:SetTexCoord(0, 1, 0, 1)
        else
          local turn = B.Tracker.Moving(u, now) and u.head or nil
          Look(d, turn and DART or TRI)
          d:SetVertexColor(U.ClassColor(u.class))
          if turn then U.Rotate(d, turn) else d:SetTexCoord(0, 1, 0, 1) end
        end
        d:SetWidth(size)
        d:SetHeight(size)
        d:SetAlpha(1 - 0.5 * math.min(age / db.seen, 1))
        d:ClearAllPoints()
        d:SetPoint("CENTER", Minimap, "CENTER", x, y)
        d:Show()
      end
    end
  end
  self:HideFrom(n + 1)
  return n
end

B:Every(0.05, function() MF:Draw() end, true)
B:On("OBG_ZONE", function() MF:HideFrom(1) end)
B:On("OBG_ACTIVE", function(ev, on) if not on then MF:HideFrom(1) end end)
