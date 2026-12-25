-- OctoBG :: spoken alerts
-- Says what happens so you needn't look: flags, bases, enemies at the base you
-- guard, crowd control being cast at you. ClassicAPI's C_VoiceChat speaks
-- through Windows' own voices, on this computer only; nobody else hears it.
-- Speech queues in the DLL, so a new line is dropped while more than MAX_WAIT
-- seconds are waiting; urgent ones cut off what is being said.

local B = OctoBG
local U = B.U
local M = B.Map
local SP = {}
B.Speech = SP

-- Everything the voice can say: key, name, an example, where it can happen
-- (WORLD = the open world and arenas). Each place has its own switches,
-- db.speech.say[place][key]; the Voice page is built from these lists.
SP.PLACES = { { "WSG", "Warsong Gulch" }, { "AB", "Arathi Basin" }, { "AV", "Alterac Valley" }, { "TG", "Thorn Gorge" },
              { "WORLD", "Open world and arenas" } }
local ALL = { WSG = 1, AB = 1, AV = 1, TG = 1, WORLD = 1 }
local BGS = { WSG = 1, AB = 1, AV = 1, TG = 1 }
SP.CALLS = {
  { "start", "Start countdown", "30 seconds", { WSG = 1, AB = 1, AV = 1 } },
  { "flagup", "Enemy takes our flag", "Enemy has our flag", { WSG = 1 } },
  { "flagours", "We take their flag", "We have their flag", { WSG = 1 } },
  { "flagdrop", "Flag dropped", "Our flag is on the ground", { WSG = 1 } },
  { "flagback", "Flag returned", "Our flag is back", { WSG = 1 } },
  { "score", "Flag captured", "They scored", { WSG = 1 } },
  { "efclow", "Enemy carrier low", "Enemy carrier is low", { WSG = 1 } },
  { "cap", "Enemy starts capping", "Rogue capping, Stables", { AB = 1, AV = 1, TG = 1 } },
  { "attack", "Base attacked", "Stables under attack", { AB = 1, AV = 1 } },
  { "lost", "Base lost", "We lost the Stables", { AB = 1 } },
  { "won", "Base taken by us", "We have the Stables", { AB = 1 } },
  { "near", "Near victory", "They are near victory", { AB = 1 } },
  { "inc", "Enemies at my base", "2 incoming, Stables", BGS },
  { "stealth", "Enemy goes into stealth", "Rogue stealthed, behind you", ALL },
  { "close", "Stealthed enemy close", "Rogue close, on your left", ALL },
  { "team", "Stealth seen by a teammate", "Stealthed rogue near you, ahead", BGS },
  { "cc", "Crowd control cast at me", "Polymorph", ALL },
  { "big", "Big hits cast at me", "Pyroblast", ALL },
  { "kos", "Kill On Sight nearby", "Kill on sight, Bazzalan", ALL },
}

B.DEFAULTS.speech = { enabled = true, volume = 100, rate = 1, say = {} }
for i = 1, table.getn(SP.PLACES) do
  local place, t = SP.PLACES[i][1], {}
  for j = 1, table.getn(SP.CALLS) do
    if SP.CALLS[j][4][place] then t[SP.CALLS[j][1]] = true end
  end
  B.DEFAULTS.speech.say[place] = t
end

function SP:Place()
  return B.zone and BGS[B.zone] and B.zone or "WORLD"
end

function SP:SetAll(place, on)
  local t = B.db.speech.say[place]
  for k in pairs(t) do t[k] = on end
end

-- The choices of one place for every call the others have too.
function SP:CopyFrom(place)
  local from = B.db.speech.say[place]
  for other, t in pairs(B.db.speech.say) do
    for k in pairs(t) do
      if other ~= place and from[k] ~= nil then t[k] = from[k] end
    end
  end
end

-- One switch per kind for everywhere, before there were places.
local OLD = { flags = { "flagup", "flagours", "flagdrop", "flagback", "score", "efclow" },
              bases = { "cap", "attack", "lost", "won", "near" }, inc = { "inc" }, danger = { "cc", "big" } }
B:On("OBG_INIT", function()
  local db = B.db.speech
  for k, calls in pairs(OLD) do
    if db[k] == false then
      for _, t in pairs(db.say) do
        for i = 1, table.getn(calls) do
          if t[calls[i]] ~= nil then t[calls[i]] = false end
        end
      end
    end
    db[k] = nil
  end
end)

local MAX_WAIT = 4
local SAME = 6           -- seconds before the same words are said again
local busyUntil = 0
local said, nsaid = {}, 0

function SP:Voices()
  if type(C_VoiceChat) ~= "table" or not C_VoiceChat.SpeakText or not C_VoiceChat.GetTtsVoices then return nil end
  local ok, list = pcall(C_VoiceChat.GetTtsVoices)
  if ok and type(list) == "table" and list[1] then return list end
  return nil
end

function SP:Available()
  if self.found == nil then self.found = self:Voices() and true or false end
  return self.found
end

function SP:VoiceID()
  local v = B.db.speech.voice
  if v then return v end
  if type(C_TTSSettings) == "table" and C_TTSSettings.GetSpeechVoiceID then
    local ok, id = pcall(C_TTSSettings.GetSpeechVoiceID)
    if ok and type(id) == "number" then return id end
  end
  return 0
end

-- kind: a key of SP.CALLS, or nil = always.
function SP:Say(kind, text, urgent)
  local db = B.db and B.db.speech
  if not db or not db.enabled or (kind and not db.say[self:Place()][kind]) or not self:Available() then return false end
  local now = GetTime()
  if said[text] and now - said[text] < SAME then return false end
  if urgent then
    if busyUntil > now then pcall(C_VoiceChat.StopSpeakingText) end
    busyUntil = now
  elseif busyUntil - now > MAX_WAIT then
    return false
  end
  if nsaid > 60 then said, nsaid = {}, 0 end
  if not said[text] then nsaid = nsaid + 1 end
  said[text] = now
  busyUntil = math.max(now, busyUntil) + 0.4 + string.len(text) * 0.07
  local ok = pcall(C_VoiceChat.SpeakText, self:VoiceID(), text, 1, db.rate, db.volume)
  return ok
end

function SP:Test()
  if not self:Available() then
    B:Print("spoken alerts need ClassicAPI and a Windows voice (Windows settings - Time and language - Speech)")
    return false
  end
  said, nsaid = {}, 0
  return self:Say(nil, "Enemy has our flag", true)
end

function SP:NextVoice()
  self.found = nil
  local list = self:Voices()
  if not list then return self:Test() end
  local cur, pick = self:VoiceID(), list[1].voiceID
  for i = 1, table.getn(list) do
    if list[i].voiceID == cur and list[i + 1] then pick = list[i + 1].voiceID end
  end
  B.db.speech.voice = pick
  return self:Test()
end

function SP:VoiceName()
  local list, id = self:Voices(), self:VoiceID()
  for i = 1, list and table.getn(list) or 0 do
    if list[i].voiceID == id then return list[i].name end
  end
  return nil
end

-- ---------------------------------------------------------------- what is said

local FAC = { alliance = "Alliance", horde = "Horde" }

local function OnSystem(ev, msg)
  if not msg then return end
  local low = string.lower(msg)
  if string.find(low, "battle for", 1, true) then
    if string.find(low, "1 minute", 1, true) then SP:Say("start", "One minute")
    elseif string.find(low, "30 seconds", 1, true) then SP:Say("start", "30 seconds")
    elseif string.find(low, "begun", 1, true) or string.find(low, "begin!$") then SP:Say("start", "Go", true) end
    return
  end
  if B.zone == "WSG" then
    local _, _, flag, what = string.find(low, "the (%a+) flag was (%a+)")
    flag = flag and FAC[flag]
    if flag then
      local ours = flag == B.faction
      if what == "picked" then SP:Say(ours and "flagup" or "flagours", ours and "Enemy has our flag" or "We have their flag")
      elseif what == "dropped" then SP:Say("flagdrop", ours and "Our flag is on the ground" or "Their flag is on the ground")
      elseif what == "returned" then SP:Say("flagback", ours and "Our flag is back" or "Their flag was returned") end
      return
    end
    _, _, flag = string.find(low, "captured the (%a+) flag")
    flag = flag and FAC[flag]
    if flag then SP:Say("score", flag == B.faction and "They scored" or "We scored") end
    return
  end
  if B.zone ~= "AB" then return end
  local _, _, near = string.find(low, "the (%a+) has gathered .* near victory")
  if near and FAC[near] then
    SP:Say("near", FAC[near] == B.faction and "We are near victory" or "They are near victory")
    return
  end
  local by = (ev == "CHAT_MSG_BG_SYSTEM_ALLIANCE" and "Alliance") or (ev == "CHAT_MSG_BG_SYSTEM_HORDE" and "Horde") or nil
  local _, _, base = string.find(low, "has assaulted the ([^!]+)")
  if base then
    if by == B.enemy then SP:Say("attack", base .. " under attack") end
    return
  end
  _, _, base = string.find(low, "claims the ([^!]+)")
  if base then
    if by == B.enemy then SP:Say("attack", "They are taking the " .. base) end
    return
  end
  local _, _, fw, tb = string.find(low, "the (%a+) has taken the ([^!]+)")
  if fw and FAC[fw] then SP:Say(FAC[fw] == B.faction and "won" or "lost", (FAC[fw] == B.faction and "We have the " or "We lost the ") .. tb) end
end
B:On("CHAT_MSG_BG_SYSTEM_ALLIANCE", OnSystem, true)
B:On("CHAT_MSG_BG_SYSTEM_HORDE", OnSystem, true)
B:On("CHAT_MSG_BG_SYSTEM_NEUTRAL", OnSystem, true)

B:On("CHAT_MSG_MONSTER_YELL", function(ev, msg)
  if B.zone ~= "AV" or not msg then return end
  local _, _, what, fw = string.find(string.lower(msg), "^(.-) is under attack! if left unchecked, the (%a+) will")
  if fw and FAC[fw] == B.enemy then SP:Say("attack", what .. " under attack") end
end, true)

-- Which side of you a place is, counted from where you face; "" when unknown.
function SP:Side(x, y)
  local px, py = M:PlayerWorld()
  local a = x and B.Danger:Angle(nil, { x = x, y = y }, px, py, M:Facing())
  if not a then return "" end
  if math.abs(a) < 0.79 then return ", ahead" end
  if math.abs(a) > 2.36 then return ", behind you" end
  return a > 0 and ", on your left" or ", on your right"
end

local function ClassWord(class)
  if not class then return "Enemy" end
  return string.sub(class, 1, 1) .. string.lower(string.sub(class, 2))
end

-- Stealthed enemies (Nearby.lua decides whom to warn about).
local HOW = { Vanish = " vanished", Shadowmeld = " hiding" }
function SP:Stealth(u, kind, x, y)
  return self:Say("stealth", ClassWord(u.class) .. (HOW[kind or ""] or " stealthed") .. self:Side(x, y), true)
end
function SP:Close(u, x, y)
  return self:Say("close", ClassWord(u.class) .. " close" .. self:Side(x, y), true)
end
function SP:TeamStealth(u, x, y)
  return self:Say("team", "Stealthed " .. string.lower(ClassWord(u.class)) .. " near you" .. self:Side(x, y))
end

-- An enemy starts capping: the banners' lock is opened with a 10 s cast,
-- "Opening" (21651; lock 1479 of every AB and AV banner on the server). Only
-- casters this client is sent can be heard.
local CAP, CAP_RANGE = 21651, 45
local capAt = {}
B:On("UNIT_CASTEVENT", function(ev, caster, target, kind, spell, ms)
  if kind ~= "START" or spell ~= CAP or not caster or not ms or ms < 5000 then return end
  if B.zone ~= "AB" and B.zone ~= "AV" and B.zone ~= "TG" then return end
  if not B.env.safe or not B.Danger.Hostile(caster) then return end
  local u = B.Tracker.units[caster]
  local x, y = U.Position(caster)
  if not x and u then x, y = u.x, u.y end
  if not x then return end
  local base, d = M:NearestLandmark(x, y)
  if not base or d > CAP_RANGE then return end
  local now = GetTime()
  if capAt[base.name] and now - capAt[base.name] < SAME then return end
  capAt[base.name] = now
  local class = u and u.class
  if not class then _, class = UnitClass(caster) end
  SP:Say("cap", ClassWord(class) .. " capping, " .. base.name, true)
end, true)

B:On("OBG_CLIENT", function() SP.found = nil end)
B:On("OBG_ZONE", function() said, nsaid, capAt = {}, 0, {} end)

B:Command("say", "try the spoken alerts ('say next' = the next voice)", function(rest)
  if string.find(string.lower(rest or ""), "next") then SP:NextVoice() else SP:Test() end
end)
