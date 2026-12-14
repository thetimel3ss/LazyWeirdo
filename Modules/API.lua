-- Optional client extensions. Keep this file valid on the stock Lua 5.0 VM.
LWAPI = {}
local A = LWAPI
local requested = {}

function A.HasClassic()
  return tonumber(CLASSIC_API_VERSION) ~= nil and tonumber(CLASSIC_API_VERSION) > 0
end

function A.HasSuper()
  return (tonumber(SUPERWOW_VERSION) ~= nil and tonumber(SUPERWOW_VERSION) > 0) or type(SuperAPI) == "table"
end

function A.Provider()
  if A.HasClassic() then return "ClassicAPI" end
  if A.HasSuper() then return "SuperWoW" end
  return "Vanilla"
end

function A.Function(namespace, name)
  if not A.HasClassic() then return nil end
  local scope = namespace and getglobal(namespace) or _G
  if type(scope) == "table" and type(scope[name]) == "function" then return scope[name] end
end

local function Call(fn, a1, a2, a3, a4)
  if type(fn) ~= "function" then return nil, false end
  local ok, value
  if a4 ~= nil then ok, value = pcall(fn, a1, a2, a3, a4)
  elseif a3 ~= nil then ok, value = pcall(fn, a1, a2, a3)
  elseif a2 ~= nil then ok, value = pcall(fn, a1, a2)
  elseif a1 ~= nil then ok, value = pcall(fn, a1)
  else ok, value = pcall(fn) end
  if ok then return value, true end
  return nil, false
end
A.Call = Call

function A.ItemID(value)
  if type(value) == "number" and value > 0 and value == math.floor(value) then return value end
  if type(value) == "string" then
    local _, _, id = string.find(value, "item:(%d+)")
    if not id then _, _, id = string.find(value, "^%s*(%d+)%s*$") end
    if id and tonumber(id) > 0 then return tonumber(id) end
  end
end

function A.RequestItem(id)
  local fn = A.Function("C_Item", "RequestLoadItemDataByID")
  if not fn or not id then return end
  local now = GetTime()
  if requested[id] and now < requested[id] then return end
  -- Set before calling: a cached request can emit its result synchronously.
  requested[id] = now + 45
  local _, ok = Call(fn, id)
  if not ok then requested[id] = now + 10 end
end

function A.ItemData(id)
  if not id then return nil end
  local data = Call(A.Function("C_Item", "GetItemDataByID"), id)
  if type(data) == "table" then return data end
  A.RequestItem(id)
end

function A.ItemName(id)
  local name = Call(A.Function("C_Item", "GetItemNameByID"), id)
  if type(name) == "string" and name ~= "" then return name end
  local data = A.ItemData(id)
  if data and data.name then return data.name end
  return GetItemInfo("item:" .. id .. ":0:0:0")
end

function A.ItemCount(id, includeBank)
  local count, ok = Call(A.Function("C_Item", "GetItemCount"), id, includeBank or false, false)
  if ok and type(count) == "number" and count >= 0 then return count end
  -- nil means unavailable, not zero. The caller retains its Vanilla bag walk.
end

function A.RestockCount(id)
  local data = A.ItemData(id)
  if not data or (data.inventoryType and data.inventoryType ~= 0)
      or (data.equipLoc and data.equipLoc ~= "") then return nil end
  return A.ItemCount(id, false)
end

function A.SlotID(slot)
  return A.ItemID(Call(A.Function(nil, "GetLootSlotItemID"), slot))
      or A.ItemID(GetLootSlotLink(slot))
end

function A.RollID(roll)
  return A.ItemID(Call(A.Function(nil, "GetLootRollItemID"), roll))
      or A.ItemID(GetLootRollItemLink(roll))
end

function A.BagID(bag, slot)
  return A.ItemID(Call(A.Function("C_Container", "GetContainerItemID"), bag, slot))
      or A.ItemID(GetContainerItemLink(bag, slot))
end

function A.MerchantInfo(index)
  local data = Call(A.Function("C_MerchantFrame", "GetItemInfo"), index)
  if type(data) == "table" and A.ItemID(data.itemID) then
    local name = A.ItemName(data.itemID)
    if not name then name = GetMerchantItemInfo(index) end
    return { id = data.itemID, name = name, price = data.price,
      stack = data.stackCount or 1, available = data.numAvailable }
  end
  local name, texture, price, stack, available = GetMerchantItemInfo(index)
  local id = Call(A.Function(nil, "GetMerchantItemID"), index)
  id = A.ItemID(id) or A.ItemID(GetMerchantItemLink(index))
  return { id = id, name = name or (id and A.ItemName(id)),
    price = price, stack = stack or 1, available = available }
end

function A.SellPrice(link)
  local id = A.ItemID(link)
  if id then
    local price = Call(A.Function("C_Item", "GetItemSellPriceByID"), id)
    if type(price) == "number" then return price end
    local data = A.ItemData(id)
    if data and type(data.sellPrice) == "number" then return data.sellPrice end
  end
  local _, _, _, _, _, _, _, _, _, price = GetItemInfo(link)
  return price or 0
end

function A.OwnsMaximum(id, data)
  data = data or A.ItemData(id)
  if not data or type(data.maxCount) ~= "number" or data.maxCount <= 0 then return false end
  local count = A.ItemCount(id, true)
  return count ~= nil and count >= data.maxCount
end

function A.NPCGUID()
  local guid = Call(A.Function(nil, "UnitGUID"), "npc")
  if type(guid) == "string" and guid ~= "" then return guid end
  if A.HasSuper() then
    local exists, superGUID = UnitExists("npc")
    if type(superGUID) == "string" then return superGUID end
    if type(exists) == "string" then return exists end
  end
end

function A.QuestDialog()
  local data = Call(A.Function("C_QuestLog", "GetQuestDialogInfo"))
  if type(data) == "table" then return data end
end

function A.QuestInLog(id)
  if not id then return nil end
  local value, ok = Call(A.Function("C_QuestLog", "IsOnQuest"), id)
  if ok and type(value) == "boolean" then return value end
end

function A.QuestList(active)
  local data = Call(A.Function("C_GossipInfo", active and "GetActiveQuests" or "GetAvailableQuests"))
  if type(data) == "table" then return data end
end

function A.SelectQuest(id, active)
  if not id then return false end
  local _, ok = Call(A.Function("C_GossipInfo", active and "SelectActiveQuest" or "SelectAvailableQuest"), id)
  return ok
end

function A.PostHook(name, callback)
  local _, ok = Call(A.Function(nil, "hooksecurefunc"), name, callback)
  return ok
end

function A.PlayerBuff(index)
  local fn = A.Function("C_UnitAuras", "GetBuffDataByIndex")
  if not fn then fn = A.Function("C_UnitAuras", "GetAuraDataByIndex") end
  local data, ok = Call(fn, "player", index, "HELPFUL")
  if not ok or (data ~= nil and type(data) ~= "table") then return nil, false end
  return data, true
end

function A.CancelBuff(index, spellID)
  local fn = A.Function(nil, "CancelUnitBuff")
  if fn then
    local _, ok = Call(fn, "player", index, "HELPFUL")
    return ok
  end
  local _, ok = Call(A.Function("C_Spell", "CancelSpellByID"), spellID)
  return ok
end

-- Only register extension events when the corresponding capability exists.
if A.Function("C_Item", "RequestLoadItemDataByID") then
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  frame:SetScript("OnEvent", function()
    local id, success = tonumber(arg1), arg2
    if not id then return end
    requested[id] = GetTime() + (success and 45 or 15)
    if success and A.ItemDataLoaded then A.ItemDataLoaded(id, A.ItemName(id)) end
  end)
end
