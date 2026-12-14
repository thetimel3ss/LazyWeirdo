-- Weekly acceptance and QuestRepeat-style hold-Alt workflow for LazyWeirdo.
-- Repeat workflow inspired by MarcelineVQ/QuestRepeat (LGPL v2.1) and LazyPig.
-- Repetition is Alt-driven; quest selection APIs are not overwritten.
local M = {}
local recorded
local hooks = {}
local busy = false

local function Active()
  return LWExtra:Enabled("quest_repeat") and IsAltKeyDown() and not QuestHaste
end

local function Reset()
  recorded = nil
end

local function Dialog()
  return LWAPI and LWAPI.QuestDialog()
end

local function SameQuest(record, title, id)
  if record.id and id then return record.id == id end
  return record.title == title
end

local function RememberQuest(title)
  if not Active() or not title or title == "" then return end
  local dialog = Dialog()
  local id = dialog and dialog.questID
  if not recorded or not SameQuest(recorded, title, id) then
    recorded = { title = title, id = id }
    LWExtra:Print("Quest recording: " .. title)
  elseif id and not recorded.id then
    recorded.id = id
  end
end

local function Hook(name, callback, before)
  local old = getglobal(name)
  if type(old) ~= "function" then return end
  hooks[name] = old
  if not before and LWAPI and LWAPI.PostHook(name, callback) then return end
  setglobal(name, function(a1, a2, a3, a4, a5)
    if before then callback() end
    local result = old(a1, a2, a3, a4, a5)
    if not before then callback() end
    return result
  end)
end

local function ClickMatchingButtons(prefix, limit)
  if not recorded then return false end
  for i = 1, limit do
    local b = getglobal(prefix .. i)
    if b and b:IsVisible() and b:GetText() == recorded.title then
      b:Click()
      return true
    end
  end
  return false
end

local function SelectRecorded()
  if not recorded or not LWAPI then return false end
  for _, active in ipairs({ false, true }) do
    local quests = LWAPI.QuestList(active)
    if quests then
      for _, quest in ipairs(quests) do
        if SameQuest(recorded, quest.title, quest.questID)
            and LWAPI.SelectQuest(quest.questID, active) then return true end
      end
    end
  end
  return false
end

local function OnRewardClick()
  if not Active() then return end
  local title = QuestRewardTitleText and QuestRewardTitleText:GetText()
  if not title then return end
  RememberQuest(title)
  if recorded then
    local picked = QuestFrameRewardPanel.itemChoice
    if picked and picked > 0 then
      recorded.choice = picked
    end
  end
end

local function OnRewardShow()
  if not Active() or busy or not recorded then return end
  local title = QuestRewardTitleText and QuestRewardTitleText:GetText()
  local dialog = Dialog()
  if not SameQuest(recorded, title, dialog and dialog.questID) then return end
  local choices = GetNumQuestChoices()
  if choices and choices > 0 then
    if not recorded.choice or recorded.choice > choices then return end
    QuestFrameRewardPanel.itemChoice = recorded.choice
  else
    QuestFrameRewardPanel.itemChoice = 0
  end
  if QuestFrameCompleteQuestButton and QuestFrameCompleteQuestButton:IsEnabled() then
    busy = true
    QuestFrameCompleteQuestButton:Click()
    busy = false
  end
end

local function OnDetailShow()
  if not Active() or busy then return end
  local title = QuestTitleText and QuestTitleText:GetText()
  if title then
    RememberQuest(title)
    if AcceptQuest then AcceptQuest() end
  end
end

local function OnProgressShow()
  if not Active() or busy then return end
  local title = QuestProgressTitleText and QuestProgressTitleText:GetText()
  local dialog = Dialog()
  if not recorded or not SameQuest(recorded, title, dialog and dialog.questID) then return end
  if QuestFrameCompleteButton and QuestFrameCompleteButton:IsEnabled() then
    busy = true
    QuestFrameCompleteButton:Click()
    busy = false
  end
end

local function OnGreetingShow()
  if not Active() or busy then return end
  if not recorded then return end
  if SelectRecorded() then return end
  local limit = MAX_NUM_QUESTS or 20
  ClickMatchingButtons("QuestTitleButton", limit)
end

local function OnGossip()
  if not Active() or busy then return end
  if recorded then
    if SelectRecorded() then return end
    if ClickMatchingButtons("GossipTitleButton", NUMGOSSIPBUTTONS or 32) then return end
  end
  -- Start the first recording only if there is exactly one quest available.
  if not recorded and GetGossipAvailableQuests then
    local available = { GetGossipAvailableQuests() }
    local active = { GetGossipActiveQuests() }
    if table.getn(available) == 2 and table.getn(active) == 0 then
      SelectGossipAvailableQuest(1)
    end
  end
end

-- Accept only the supported weekly quest selected in the current interaction.
local weeklies = {}
local supported = {
  ["Call to Arms: Dungeon Delving"] = true,
  ["Call to Arms: Molten Assault"] = true,
  ["Call to Arms: Cleansing the Corruption"] = true,
}
-- Alliance/Horde variants in the Turtle/Octo lineage; titles remain the fallback.
local supportedIDs = { [41888] = true, [41889] = true, [41890] = true,
  [41891] = true, [41892] = true, [41897] = true }
local selectionTimeout = 10
local verificationTimeout = 5
local pending, verifying
local checkingLog = false

local function Allowed()
  return LWExtra:Enabled("auto_weeklies") and not IsControlKeyDown()
      and not (LWExtra:Enabled("quest_repeat") and IsAltKeyDown())
end

local function QuestInLog(title, id)
  if LWAPI then
    local found = LWAPI.QuestInLog(id)
    if found ~= nil then return found end
  end
  -- Collapsed headers hide their quests from the indexed Vanilla API. Expand
  -- them temporarily, then restore headers and the selected row before returning.
  local selected = GetQuestLogSelection()
  local selectedTitle, selectedHeader
  if selected and selected > 0 then
    local name, _, _, header = GetQuestLogTitle(selected)
    selectedTitle, selectedHeader = name, header
  end
  local expanded = {}
  local found = false
  local i = 1
  while i <= GetNumQuestLogEntries() do
    local name, _, _, header, collapsed = GetQuestLogTitle(i)
    if header and collapsed then
      table.insert(expanded, i)
      ExpandQuestHeader(i)
    elseif not header and name == title then
      found = true
    end
    i = i + 1
  end
  for j = table.getn(expanded), 1, -1 do CollapseQuestHeader(expanded[j]) end
  if selectedTitle then
    for j = 1, GetNumQuestLogEntries() do
      local name, _, _, header = GetQuestLogTitle(j)
      if name == selectedTitle and header == selectedHeader then
        SelectQuestLogEntry(j)
        break
      end
    end
  end
  return found
end

local function CheckVerification()
  if not verifying or checkingLog or GetTime() < verifying.nextCheck then return end
  -- Expanding/restoring headers may emit log updates. Bound polling and ignore
  -- those immediate updates rather than repeatedly rescanning the same log.
  verifying.nextCheck = GetTime() + 0.5
  checkingLog = true
  local accepted = QuestInLog(verifying.title, verifying.id)
  checkingLog = false
  if accepted then
    local title = verifying.title
    verifying = nil
    LWExtra:Print("Accepted weekly quest: " .. title)
  elseif GetTime() >= verifying.expires then
    local title = verifying.title
    verifying = nil
    LWExtra:Print("Could not confirm weekly acceptance: " .. title ..
      ". Check your quest log before trying again.")
  end
end

local function SourceGUID()
  local dialog = Dialog()
  return (dialog and dialog.questGiverGUID) or (LWAPI and LWAPI.NPCGUID())
end

local function SameSource(selection)
  local guid = SourceGUID()
  if selection.npcGUID and guid then return selection.npcGUID == guid end
  return selection.npc ~= nil and UnitName("npc") == selection.npc
end

local function BeginSelection(title, id)
  if not supported[title] and not supportedIDs[id] then return false end
  local npc, guid = UnitName("npc"), SourceGUID()
  if (not npc and not guid) or QuestInLog(title, id) then return false end
  pending = { title = title, id = id, npc = npc, npcGUID = guid,
    expires = GetTime() + selectionTimeout }
  return true
end

local function SelectModernWeekly()
  local available = LWAPI and LWAPI.QuestList(false)
  if not available then return false end
  for _, quest in ipairs(available) do
    if BeginSelection(quest.title, quest.questID) then
      if LWAPI.SelectQuest(quest.questID, false) then return true end
      pending = nil
    end
  end
  return false
end

function LWExtra:TryWeeklyGossip()
  pending = nil
  CheckVerification()
  if not Allowed() or verifying then return false end
  if SelectModernWeekly() then return true end
  local available = { GetGossipAvailableQuests() }
  for i = 1, table.getn(available), 2 do
    if BeginSelection(available[i]) then
      SelectGossipAvailableQuest(math.floor(i / 2) + 1)
      return true
    end
  end
  return false
end

function weeklies:OnEvent(ev)
  if ev == "QUEST_GREETING" then
    pending = nil
    CheckVerification()
    if not Allowed() or verifying then return end
    if SelectModernWeekly() then return end
    for i = 1, GetNumAvailableQuests() do
      if BeginSelection(GetAvailableTitle(i)) then
        SelectAvailableQuest(i)
        return
      end
    end
  elseif ev == "QUEST_DETAIL" then
    local selection = pending
    pending = nil
    local dialog = Dialog()
    if not selection or not Allowed() or verifying
        or GetTime() >= selection.expires
        or not SameQuest(selection, GetTitleText(), dialog and dialog.questID)
        or not SameSource(selection) then return end
    if QuestInLog(selection.title, selection.id) then return end
    -- Record the attempt before calling the API: log updates may be synchronous.
    verifying = { title = selection.title, id = selection.id, expires = GetTime() + verificationTimeout, nextCheck = 0 }
    AcceptQuest()
    CheckVerification()
  elseif ev == "GOSSIP_CLOSED" then
    -- Showing the matching quest details can itself close the gossip panel.
    -- Keep only that legitimate transition; other closes cancel the selection.
    local dialog = Dialog()
    if pending and not (SameQuest(pending, GetTitleText(), dialog and dialog.questID)
        and ((dialog and dialog.panelType == 1)
          or (QuestFrameDetailPanel and QuestFrameDetailPanel:IsVisible()))) then
      pending = nil
    end
  elseif ev == "QUEST_FINISHED" or ev == "QUEST_PROGRESS" or ev == "QUEST_COMPLETE" then
    pending = nil
  elseif ev == "QUEST_LOG_UPDATE" then
    CheckVerification()
  elseif ev == "QUEST_ACCEPTED" then
    if verifying and verifying.id == arg2 then
      verifying.nextCheck = 0
      CheckVerification()
    end
  elseif ev == "PLAYER_ENTERING_WORLD" then
    pending = nil
    verifying = nil
  end
end

function weeklies:OnUpdate()
  if pending and (not Allowed() or GetTime() >= pending.expires
      or not SameSource(pending)) then pending = nil end
  CheckVerification()
end


function M:Init()
  Hook("QuestRewardCompleteButton_OnClick", OnRewardClick, true)
  Hook("QuestFrameRewardPanel_OnShow", OnRewardShow)
  Hook("QuestFrameDetailPanel_OnShow", OnDetailShow)
  Hook("QuestFrameProgressPanel_OnShow", OnProgressShow)
  Hook("QuestFrameGreetingPanel_OnShow", OnGreetingShow)
end

function M:OnEvent(ev)
  weeklies:OnEvent(ev)
  if ev == "GOSSIP_SHOW" then
    OnGossip()
  elseif ev == "QUEST_GREETING" then
    OnGreetingShow()
  end
end

function M:OnUpdate()
  weeklies:OnUpdate()
  if recorded and not Active() then Reset() end
end

local events = {
  "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "GOSSIP_CLOSED",
  "QUEST_FINISHED", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_LOG_UPDATE",
  "PLAYER_ENTERING_WORLD"
}
if LWAPI and LWAPI.Function("C_QuestLog", "IsOnQuest") then
  table.insert(events, "QUEST_ACCEPTED")
end
LWExtra:Register("Quests", M, events)
