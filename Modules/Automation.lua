-- Class helpers and opt-in buff management for Vanilla 1.12.1.
local M = {}
local class
local lastAura = 0

local salvationTextures = {
  "Spell_Holy_SealOfSalvation",
  "Spell_Holy_GreaterBlessingofSalvation",
}
local manaTextures = {
  "Spell_Holy_SealOfWisdom",
  "Spell_Holy_GreaterBlessingofWisdom",
  "Spell_Holy_ArcaneIntellect",
  "Spell_Holy_MagicalSentry",
  "Spell_Holy_PrayerofSpirit",
  "Spell_Holy_DivineSpirit",
}

local salvationIDs = { [1038] = true, [25895] = true }
local manaIDs = {
  [19742] = true, [19850] = true, [19852] = true, [19853] = true,
  [19854] = true, [25290] = true, [25894] = true, [25918] = true,
  [1459] = true, [1460] = true, [1461] = true, [10156] = true,
  [10157] = true, [23028] = true, [14752] = true, [14818] = true,
  [14819] = true, [27841] = true, [27681] = true,
}

local function TextureMatches(texture, textures)
  if not texture then return false end
  for _, needle in ipairs(textures) do
    if string.find(texture, needle, 1, true) then return true end
  end
  return false
end

local function IsBattleground()
  local inside, kind = IsInInstance()
  return inside and kind == "pvp"
end

local function HasShield()
  local link = GetInventoryItemLink("player", 17)
  if not link then return false end
  local _, _, _, _, _, _, _, equip = GetItemInfo(link)
  return equip == "INVTYPE_SHIELD"
end

local function IsBear()
  if class ~= "DRUID" then return false end
  for i = 1, GetNumShapeshiftForms() do
    local _, name, active = GetShapeshiftFormInfo(i)
    if active and (name == "Bear Form" or name == "Dire Bear Form") then
      return true
    end
  end
  return false
end

local function HasRighteousFury()
  if class ~= "PALADIN" then return false end
  if LWAPI then
    for i = 1, 48 do
      local data, available = LWAPI.PlayerBuff(i)
      if not available then break end
      if not data then return false end
      if data.spellId == 25780 or TextureMatches(data.icon, { "Spell_Holy_SealOfFury" }) then
        return true
      end
    end
  end
  for i = 0, 31 do
    local buff = GetPlayerBuff(i)
    if not buff or buff < 0 then break end
    local texture = GetPlayerBuffTexture(buff)
    if texture and string.find(texture, "Spell_Holy_SealOfFury", 1, true) then
      return true
    end
  end
  return false
end

local function SmartTank()
  if class == "WARRIOR" then return HasShield() end
  if class == "DRUID" then return IsBear() end
  if class == "PALADIN" then return HasRighteousFury() end
  if class == "SHAMAN" then
    local _, _, _, _, rank = GetTalentInfo(2, 11)
    return HasShield() and (rank or 0) >= 2
  end
  return false
end

local function RemoveFirstMatching(ids, textures, message)
  if LWAPI then
    for i = 1, 48 do
      local data, available = LWAPI.PlayerBuff(i)
      if not available then break end
      if not data then return end
      -- Keep the existing exclusion for permanent buffs. Texture matching is
      -- retained for additional server ranks whose IDs are not in the base set.
      if type(data.duration) == "number" and data.duration > 0
          and (ids[data.spellId] or TextureMatches(data.icon, textures)) then
        if LWAPI.CancelBuff(i, data.spellId) then
          LWExtra:Print(message)
          return
        end
        break
      end
    end
  end
  for i = 0, 31 do
    local buff, untilCancelled = GetPlayerBuff(i)
    if not buff or buff < 0 then return end
    if untilCancelled ~= 1 then
      local texture = GetPlayerBuffTexture(buff)
      if texture then
        for _, needle in ipairs(textures) do
          if string.find(texture, needle, 1, true) then
            CancelPlayerBuff(buff)
            LWExtra:Print(message)
            return
          end
        end
      end
    end
  end
end

local function CheckBuffs()
  local salvation = LWExtra:Value("salvation_mode")
  if salvation == "always" or (salvation == "smart" and SmartTank()) then
    RemoveFirstMatching(salvationIDs, salvationTextures, "Blessing of Salvation removed.")
  end
  if LWExtra:Enabled("mana_buff_remover") and not IsBattleground() then
    RemoveFirstMatching(manaIDs, manaTextures, "Mana-related buff removed.")
  end
end

local function AutoStance(message)
  if not LWExtra:Enabled("auto_stance") then return end
  if class ~= "WARRIOR" and class ~= "DRUID" then return end
  if not message or not SPELL_FAILED_ONLY_SHAPESHIFT then return end
  local pattern = string.gsub(SPELL_FAILED_ONLY_SHAPESHIFT, "%%s", "(.+)")
  local _, _, available = string.find(message, pattern)
  if not available then return end
  -- First matching form only. Never repeatedly cast every listed form.
  for stance in string.gfind(available, "[^,]+") do
    local name = string.gsub(stance, "^%s*(.-)%s*$", "%1")
    if name ~= "" then
      CastSpellByName(name)
      return
    end
  end
end

-- Nearby corpse looting: configurable keybind, LW filters and request timeouts.
-- Opt-in action: visit nearby corpses through the normal filtered loot flow.
-- ClassicAPI's bulk scan suppresses loot events; DucielPerf's global
-- LootAllCorpses forces client autoloot. Neither preserves LW's filtered flow.
local run

local function AutoLootAllowed()
  local settings = LazyWeirdoDB and LazyWeirdoDB.settings
  if not settings then return false end
  local shift = IsShiftKeyDown()
  return (settings.shift_to_loot and shift) or (not settings.shift_to_loot and not shift)
end

local function Stop(message)
  run = nil
  if message then LWExtra:Print(message) end
end

local function LootWindowOpen()
  return (LootFrame and LootFrame:IsShown()) or (pfUI and pfUI.loot and pfUI.loot:IsShown())
end

function LWExtra:StartNearbyLoot()
  if run then return end
  local enumerate = LWAPI and LWAPI.Function("C_Loot", "GetNearbyLootableUnits")
  local open = LWAPI and LWAPI.Function("C_Loot", "LootUnit")
  if not enumerate or not open then
    self:Print("Nearby looting requires ClassicAPI with C_Loot support.")
    return
  end
  if not AutoLootAllowed() then
    self:Print("Nearby looting paused by your Shift-to-Loot setting.")
    return
  end
  if LootWindowOpen() then
    self:Print("Close the current loot window before looting nearby corpses.")
    return
  end
  local busy = LWAPI.Call(LWAPI.Function("C_Loot", "IsScanInProgress"))
  if busy then self:Print("Another ClassicAPI loot operation is in progress."); return end
  local units = LWAPI.Call(enumerate)
  if type(units) ~= "table" then self:Print("Nearby loot data is unavailable."); return end
  local queue, seen = {}, {}
  for _, unit in ipairs(units) do
    local guid = type(unit) == "table" and unit.guid
    if type(guid) == "string" and not seen[guid] then
      table.insert(queue, guid)
      seen[guid] = true
    end
  end
  if not next(queue) then self:Print("No nearby lootable corpses."); return end
  run = { queue = queue, index = 0, phase = "between", nextAction = GetTime() }
end

function LWExtra:StopNearbyLoot()
  if run then Stop("Nearby looting stopped.") end
end

function LWExtra:ToggleNearbyLoot()
  if run then self:StopNearbyLoot() else self:StartNearbyLoot() end
end


local function NearbyLootEvent(ev)
  if not run then return end
  if ev == "PLAYER_ENTERING_WORLD" then
    Stop()
  elseif ev == "LOOT_OPENED" then
    if run.phase ~= "opening" then Stop(); return end
    run.phase = "looting"
    -- Event delivery order is unspecified. The main pass may have already run;
    -- defer closing until the next update, after all LOOT_OPENED handlers.
    run.filtered = true
    run.settle = GetTime() + 0.75
    run.deadline = GetTime() + 5
  elseif ev == "LOOT_SLOT_CLEARED" and run.phase == "looting" then
    run.settle = GetTime() + 0.75
  elseif ev == "LOOT_CLOSED" then
    if run.phase ~= "looting" and run.phase ~= "closing" then Stop(); return end
    run.phase = "between"
    run.nextAction = GetTime() + 0.2
  end
end

function M:OnUpdate()
  if not run then return end
  if not AutoLootAllowed() then Stop("Nearby looting paused by your Shift-to-Loot setting."); return end
  local now = GetTime()
  if run.phase == "between" and now >= run.nextAction then
    if LootWindowOpen() then Stop(); return end
    local busy = LWAPI.Call(LWAPI.Function("C_Loot", "IsScanInProgress"))
    if busy then Stop("Another ClassicAPI loot operation is in progress."); return end
    run.index = run.index + 1
    local guid = run.queue[run.index]
    if not guid then Stop(); return end
    run.phase = "opening"
    run.deadline = now + 5
    local _, ok = LWAPI.Call(LWAPI.Function("C_Loot", "LootUnit"), guid)
    if not ok then Stop("Could not open a nearby corpse.") end
  elseif run.phase == "opening" and now >= run.deadline then
    -- Do not move to another corpse while a late response could still arrive.
    Stop("Timed out waiting for a corpse; nearby looting stopped.")
  elseif run.phase == "looting" then
    local pending = LWAPI.HasPendingLootRequests and LWAPI.HasPendingLootRequests()
    if pending and now >= run.deadline then
      Stop("Loot request did not finish; nearby looting stopped.")
    elseif run.filtered and not pending and now >= run.settle then
      -- Uncollected/filtered items stay in the corpse. Closing does not take them.
      CloseLoot()
      if run and run.phase == "looting" then
        run.phase = "closing"
        run.deadline = now + 2
      end
    end
  elseif run.phase == "closing" and now >= run.deadline then
    Stop("Timed out closing a corpse; nearby looting stopped.")
  end
end


function M:Init()
  local _, token = UnitClass("player")
  class = token
  CheckBuffs()
end

function M:OnEvent(ev, arg)
  NearbyLootEvent(ev)
  if ev == "UI_ERROR_MESSAGE" then
    AutoStance(arg)
  elseif ev == "PLAYER_AURAS_CHANGED" or ev == "UPDATE_BONUS_ACTIONBAR"
      or ev == "UNIT_INVENTORY_CHANGED" and arg == "player"
      or ev == "UNIT_AURA" and arg == "player" then
    if GetTime() - lastAura > 0.35 then
      lastAura = GetTime()
      CheckBuffs()
    end
  elseif ev == "PLAYER_ENTERING_WORLD" then
    CheckBuffs()
  end
end

function LWExtra:RefreshBuffAutomation()
  if self.ready then CheckBuffs() end
end

local events = {
  "UI_ERROR_MESSAGE", "PLAYER_AURAS_CHANGED", "UPDATE_BONUS_ACTIONBAR",
  "UNIT_INVENTORY_CHANGED", "PLAYER_ENTERING_WORLD",
  "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED"
}
if LWAPI and LWAPI.Function("C_UnitAuras", "GetAuraDataByIndex") then
  table.insert(events, "UNIT_AURA")
end
LWExtra:Register("Automation", M, events)
