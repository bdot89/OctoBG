-- OctoBG :: util
-- Shared helpers: GUIDs, DLL wrappers (SuperWoW / nampower / UnitXP_SP3),
-- colours, time formatting, movable panels, texture rotation, the /bg sender
-- and the on-screen alert.

local B = OctoBG
local U = {}
B.U = U

U.MEDIA = "Interface\\AddOns\\OctoBG\\media\\"
U.FONT = "Fonts\\FRIZQT__.TTF"
U.NARROW = "Fonts\\ARIALN.TTF"
U.WHITE = "Interface\\ChatFrame\\ChatFrameBackground"
U.FLAG = { Alliance = "Interface\\WorldStateFrame\\AllianceFlag", Horde = "Interface\\WorldStateFrame\\HordeFlag" }
U.FACTION = { Alliance = { 0.3, 0.6, 1.0 }, Horde = { 1.0, 0.25, 0.2 } }
U.STEALTH = { 0.8, 0.4, 1.0 }   -- purple: where an enemy went into stealth
U.PI = 3.14159265358979

-- ---------------------------------------------------------------- GUIDs

-- GUID of a unit token. nampower's GetUnitGUID covers player, target,
-- mouseover, party/raid and raw GUIDs; SuperWoW's UnitExists returns the GUID
-- as its second value for every token (e.g. "raid5target").
function U.GuidOf(unit)
  if not unit then return nil end
  if GetUnitGUID then
    local g = GetUnitGUID(unit)
    if g then return g end
  end
  local _, g = UnitExists(unit)
  if type(g) == "string" then return g end
  return nil
end

-- A real GUID string ("0x" + hex digits). OctoBG's sample data uses names like
-- "sample1" / "0xSAMPLE", which Unit* functions reject with "Unknown unit name".
function U.IsGuid(g)
  return type(g) == "string" and string.find(g, "^0[xX]%x+$") ~= nil
end

-- True while the GUID is in the client's object list. GetUnitGUID keeps
-- working for Feign Death hunters, where UnitExists does not (Spy's finding).
function U.GuidExists(guid)
  if not U.IsGuid(guid) then return false end
  if GetUnitGUID then return GetUnitGUID(guid) ~= nil end
  return UnitExists(guid) and true or false
end

-- Creature entry of a vanilla creature GUID: 0xF130 EEEEEE LLLLLL.
function U.CreatureEntry(guid)
  if type(guid) ~= "string" then return nil end
  if string.upper(string.sub(guid, 1, 6)) ~= "0XF130" then return nil end
  return tonumber(string.sub(guid, 7, 12), 16)
end

-- ---------------------------------------------------------------- DLL wrappers

-- A DLL asked about a unit that is gone can crash the game where pcall can't
-- catch it (UpsiUI's finding, 1 Nov 2026): only units that are there are asked about.
local function There(u)
  if not B.env.safe or not u then return false end
  if string.sub(u, 1, 2) == "0x" then return U.GuidExists(u) end
  return UnitExists(u) and true or false
end

-- Yards between the player and a unit/GUID (UnitXP_SP3, else ClassicAPI), or nil.
function U.Distance(u)
  if not (B.env.unitxp or B.env.classicapi) or not There(u) then return nil end
  if B.env.unitxp then
    local ok, d = pcall(UnitXP, "distanceBetween", "player", u)
    if ok and type(d) == "number" then return d end
  end
  if B.env.classicapi and UnitDistanceSquared then
    local ok, sq, known = pcall(UnitDistanceSquared, u)
    -- 0 = "not known" for a raid member out of view
    if ok and known and type(sq) == "number" and (sq > 0 or UnitIsUnit(u, "player")) then return math.sqrt(sq) end
  end
  return nil
end

-- Which way a unit looks (ClassicAPI): radians from north towards west, the
-- convention of Map:Facing and the tracker's headings, or nil.
function U.UnitFacing(u)
  if not B.env.classicapi or not UnitFacing or not There(u) then return nil end
  local ok, f = pcall(UnitFacing, u)
  if ok and type(f) == "number" then return f end
  return nil
end

-- name, rank, icon of any spell id: SuperWoW's SpellInfo, else ClassicAPI's GetSpellInfo.
function U.SpellInfo(id)
  if not id then return nil end
  local fn = SpellInfo or (B.env.classicapi and GetSpellInfo)
  if not fn then return nil end
  local ok, name, rank, icon = pcall(fn, id)
  if ok and name then return name, rank, icon end
  return nil
end

-- Line of sight from the player to a unit/GUID (UnitXP_SP3, else ClassicAPI), or nil.
function U.InSight(u)
  if not (B.env.unitxp or B.env.classicapi) or not There(u) then return nil end
  local ok, v
  if B.env.unitxp then
    ok, v = pcall(UnitXP, "inSight", "player", u)
  elseif UnitInLineOfSight then
    ok, v = pcall(UnitInLineOfSight, u)
  end
  if not ok then return nil end
  if type(v) == "boolean" then return v end
  if type(v) == "number" then return v ~= 0 end
  return nil
end

-- World position x (north), y (west), z of a unit/GUID (SuperWoW / ClassicAPI), or nil.
-- Map.lua learns once whether this build hands the axes back swapped.
function U.Position(u)
  if not B.env.position or not B.env.safe or not u then return nil end
  local ok, x, y, z = pcall(UnitPosition, u)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  if x == 0 and y == 0 then return nil end
  if B.db and B.db.swapXY then return y, x, z end
  return x, y, z
end

-- Raw (never swapped) position for the calibration in Map.lua.
function U.RawPosition(u)
  if not B.env.position or not B.env.safe then return nil end
  local ok, x, y = pcall(UnitPosition, u)
  if ok and type(x) == "number" and type(y) == "number" and not (x == 0 and y == 0) then
    return x, y
  end
  return nil
end

-- Target a unit by GUID (any DLL that takes GUIDs as units) and fall back to the exact name.
function U.TargetGuidOrName(guid, name)
  if guid and (B.env.superwow or B.env.classicapi or B.env.nampower) and U.GuidExists(guid) then
    pcall(TargetUnit, guid)
    if not name or UnitName("target") == name then return true end
  end
  if name then
    TargetByName(name, true)
    return UnitName("target") == name
  end
  return false
end

-- ---------------------------------------------------------------- colours / text

function U.ClassColor(token)
  local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
  if c then return c.r, c.g, c.b end
  return 0.75, 0.75, 0.75
end

function U.Hex(r, g, b)
  return string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- Class token from a localised class name (the scoreboard returns those).
function U.ClassToken(name)
  if not name then return nil end
  local t = string.upper(name)
  if RAID_CLASS_COLORS and RAID_CLASS_COLORS[t] then return t end
  return nil
end

-- "45", "1:05" -- countdowns round up so 0 only shows when it is over.
-- Cached per whole second (under an hour: at most 3600 strings), since every
-- countdown asks many times a second.
local timeCache = {}
function U.Time(s)
  if not s or s < 0 then s = 0 end
  s = math.ceil(s - 0.05)
  if s <= 0 then s = 0 end   -- ceil gives -0 under 0.05, which prints as "-0"
  local t = timeCache[s]
  if t then return t end
  if s >= 60 then
    t = string.format("%d:%02d", math.floor(s / 60), math.mod(s, 60))
  else
    t = tostring(s)
  end
  if s < 3600 then timeCache[s] = t end
  return t
end

-- SetText only when the text changed (repainted panels call this a lot).
-- Only for font strings that are always written through here.
function U.SetText(fs, text)
  if fs.shown ~= text then
    fs.shown = text
    fs:SetText(text)
  end
end

-- "Name-NZ" -> "Name": cross-realm battlegrounds show a realm on some lists and not others.
function U.ShortName(n)
  if not n then return nil end
  local _, _, s = string.find(n, "^([^%-]+)%-")
  return s or n
end

function U.Text(parent, size, font, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFont(font or U.FONT, size or 11, "OUTLINE")
  return fs
end

function U.Tex(parent, file, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(file or U.WHITE)
  return t
end

function U.Backdrop(f, alpha)
  f:SetBackdrop({
    bgFile = U.WHITE, edgeFile = U.WHITE, tile = false, tileSize = 0, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
  })
  f:SetBackdropColor(0.04, 0.04, 0.05, alpha or 0.8)
  f:SetBackdropBorderColor(0.22, 0.22, 0.25, 1)
end

-- Rotate a square texture by angle a (radians, counter-clockwise on screen)
-- around its centre, using the 8-argument SetTexCoord.
function U.Rotate(tex, a)
  local s, c = math.sin(a) * 0.5, math.cos(a) * 0.5
  tex:SetTexCoord(0.5 - c + s, 0.5 - s - c,    -- upper left
                  0.5 - c - s, 0.5 - s + c,    -- lower left
                  0.5 + c + s, 0.5 + s - c,    -- upper right
                  0.5 + c - s, 0.5 + s + c)    -- lower right
end

-- ---------------------------------------------------------------- panels

-- Panels are placed by their TOPLEFT corner; positions live in B.db.pos[key].
-- In layout mode (/obg unlock) a blue handle covers each panel for dragging.
U.panels = {}

-- A panel with f.growUp set is pinned by its BOTTOMLEFT instead, so it grows upwards.
function U.SavePos(f)
  local x = f:GetLeft()
  local y = f.growUp and f:GetBottom() or f:GetTop()
  if not x or not y then return end
  B.db.pos[f.key] = { x = x, y = y, up = f.growUp and true or nil }
  f:ClearAllPoints()
  f:SetPoint(f.growUp and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  if f.afterMove then f.afterMove(f) end   -- e.g. combat text areas keep x / y from the centre
end

function U.RestorePos(f)
  f:ClearAllPoints()
  local p = B.db and B.db.pos[f.key]
  if p then
    f:SetPoint(p.up and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    -- saved the other way round: re-save in place with the current anchor
    if (p.up and true or false) ~= (f.growUp and true or false) then U.SavePos(f) end
  else
    f:SetPoint(f.defPoint, UIParent, f.defPoint, f.defX, f.defY)
  end
end

-- Size of a panel: OctoBG's panel scale times its own (db.panels[key].scale).
function U.PanelScale(f)
  if f.noScale then return 1 end
  local p = B.db.panels and B.db.panels[f.key]
  return (B.db.scale or 1) * ((p and p.scale) or 1)
end

function U.Panel(name, key, label, w, h, defPoint, defX, defY)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetWidth(w)
  f:SetHeight(h)
  f:SetFrameStrata("MEDIUM")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f.key, f.defPoint, f.defX, f.defY, f.label = key, defPoint, defX, defY, label or key
  f:SetScale(U.PanelScale(f))
  U.RestorePos(f)

  -- The blue move box lives on its own (not inside the panel), so it stays
  -- on screen to drag - and to switch back on - while the panel is hidden.
  local hd = CreateFrame("Frame", nil, UIParent)
  hd:SetAllPoints(f)
  hd:SetFrameStrata("HIGH")
  U.Backdrop(hd, 0.3)
  hd:SetBackdropColor(0.1, 0.45, 0.9, 0.3)
  hd:SetBackdropBorderColor(0.3, 0.7, 1, 1)
  hd:EnableMouse(true)
  hd:EnableMouseWheel(true)
  hd.text = U.Text(hd, 11)
  hd.text:SetPoint("BOTTOM", hd, "TOP", 0, 2)     -- above the box, never over what it holds
  hd.text:SetText(f.label)
  hd.panel = f
  hd:SetScript("OnMouseDown", function()
    if arg1 == "LeftButton" then f:StartMoving() end
  end)
  hd:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    U.SavePos(f)
    if arg1 == "RightButton" and U.TogglePanel then U.TogglePanel(f) end
  end)
  -- Layout.lua: the toolbar on hover, wheel = size, Shift + wheel = opacity
  hd:SetScript("OnEnter", function() if U.HoverPanel then U.HoverPanel(f) end end)
  hd:SetScript("OnMouseWheel", function() if U.WheelPanel then U.WheelPanel(f, arg1) end end)
  -- resize grip in the bottom right corner: drag it to make the panel
  -- bigger or smaller (Layout.lua: U.GripStart / U.GripStop)
  local gr = CreateFrame("Button", nil, hd)
  gr:SetWidth(18)
  gr:SetHeight(18)
  gr:SetPoint("BOTTOMRIGHT", hd, "BOTTOMRIGHT", -1, 1)
  gr:SetFrameLevel(hd:GetFrameLevel() + 2)
  local gt = gr:CreateTexture(nil, "ARTWORK")
  gt:SetTexture(U.MEDIA .. "resize-bottomright")
  gt:SetAllPoints(gr)
  gt:SetVertexColor(0.85, 0.95, 1, 1)
  local gh = gr:CreateTexture(nil, "HIGHLIGHT")
  gh:SetTexture(U.MEDIA .. "resize-bottomright")
  gh:SetAllPoints(gr)
  gh:SetBlendMode("ADD")
  gr:SetScript("OnMouseDown", function() if U.GripStart then U.GripStart(f) end end)
  gr:SetScript("OnMouseUp", function() if U.GripStop then U.GripStop() end end)
  gr:SetScript("OnEnter", function()
    if U.HoverPanel then U.HoverPanel(f) end
    GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Drag to resize")
    GameTooltip:Show()
  end)
  gr:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.grip = gr
  if B.db.locked then hd:Hide() end
  f.handle = hd

  table.insert(U.panels, f)
  return f
end

function U.SetLocked(locked)
  B.db.locked = locked and true or false
  for i = 1, table.getn(U.panels) do
    local f = U.panels[i]
    if B.db.locked then f.handle:Hide() else f.handle:Show() end
  end
  B.test = not B.db.locked
  B:RefreshActive()
  B:Fire("OBG_LAYOUT", B.test)
end

function U.ResetPositions()
  B.db.pos = {}
  for i = 1, table.getn(U.panels) do U.RestorePos(U.panels[i]) end
end

function U.ApplyScale()
  for i = 1, table.getn(U.panels) do
    local f = U.panels[i]
    f:SetScale(U.PanelScale(f))
  end
end

-- ---------------------------------------------------------------- chat

-- Posts to /bg. One line a second at most, the same text once per 4 seconds,
-- colour/link codes stripped, 255 bytes max. Outside a battleground the line
-- only goes to the player's own chat.
local lastSend, lastMsg, lastMsgAt = 0, nil, 0
function U.SendBG(msg)
  if not msg or msg == "" then return false end
  local now = GetTime()
  if now - lastSend < 1 then return false end
  if msg == lastMsg and now - lastMsgAt < 4 then return false end
  lastSend, lastMsg, lastMsgAt = now, msg, now
  msg = string.gsub(msg, "|", "")
  if string.len(msg) > 255 then msg = string.sub(msg, 1, 255) end
  if B:IsBG() then
    SendChatMessage(msg, "BATTLEGROUND")
  else
    B:Print("(not in a battleground, not sent) " .. msg)
  end
  return true
end

-- ---------------------------------------------------------------- alert

local alert
function U.Alert(msg, r, g, b, sound)
  if not alert then
    alert = CreateFrame("Frame", "OctoBGAlert", UIParent)
    alert:SetWidth(600)
    alert:SetHeight(30)
    alert:SetPoint("TOP", UIParent, "TOP", 0, -190)
    alert:SetFrameStrata("HIGH")
    alert.text = U.Text(alert, 20)
    alert.text:SetPoint("CENTER", alert, "CENTER", 0, 0)
    alert:SetScript("OnUpdate", function()
      this.t = this.t - arg1
      if this.t <= 0 then
        this:Hide()
      elseif this.t < 1 then
        this:SetAlpha(this.t)
      end
    end)
  end
  alert.text:SetText(msg)
  alert.text:SetTextColor(r or 1, g or 0.82, b or 0)
  alert.t = 3.5
  alert:SetAlpha(1)
  alert:Show()
  if sound then PlaySound("RaidWarning") end
end
