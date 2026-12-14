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

local function RememberQuest(title)
  if not Active() or not title or title == "" then return end
  if not recorded or recorded.title ~= title then
    recorded = { title = title }
    LWExtra:Print("Quest recording: " .. title)
  end
end

local function Hook(name, callback, before)
  local old = getglobal(name)
  if type(old) ~= "function" then return end
  hooks[name] = old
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
  if title ~= recorded.title then return end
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
  if not recorded or title ~= recorded.title then return end
  if QuestFrameCompleteButton and QuestFrameCompleteButton:IsEnabled() then
    busy = true
    QuestFrameCompleteButton:Click()
    busy = false
  end
end

local function OnGreetingShow()
  if not Active() or busy then return end
  if not recorded then return end
  local limit = MAX_NUM_QUESTS or 20
  ClickMatchingButtons("QuestTitleButton", limit)
end

local function OnGossip()
  if not Active() or busy then return end
  if recorded then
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
local selectionTimeout = 10
local verificationTimeout = 5
local pending, verifying
local checkingLog = false

local function Allowed()
  return LWExtra:Enabled("auto_weeklies") and not IsControlKeyDown()
      and not (LWExtra:Enabled("quest_repeat") and IsAltKeyDown())
end

local function QuestInLog(title)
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
  local accepted = QuestInLog(verifying.title)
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

local function BeginSelection(title)
  if not supported[title] then return false end
  local npc = UnitName("npc")
  if not npc or npc == "" or QuestInLog(title) then return false end
  pending = { title = title, npc = npc, expires = GetTime() + selectionTimeout }
  return true
end

function LWExtra:TryWeeklyGossip()
  pending = nil
  CheckVerification()
  if not Allowed() or verifying then return false end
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
    for i = 1, GetNumAvailableQuests() do
      if BeginSelection(GetAvailableTitle(i)) then
        SelectAvailableQuest(i)
        return
      end
    end
  elseif ev == "QUEST_DETAIL" then
    local selection = pending
    pending = nil
    if not selection or not Allowed() or verifying
        or GetTime() >= selection.expires or GetTitleText() ~= selection.title
        or UnitName("npc") ~= selection.npc then return end
    if QuestInLog(selection.title) then return end
    -- Record the attempt before calling the API: log updates may be synchronous.
    verifying = { title = selection.title, expires = GetTime() + verificationTimeout, nextCheck = 0 }
    AcceptQuest()
    CheckVerification()
  elseif ev == "GOSSIP_CLOSED" then
    -- Showing the matching quest details can itself close the gossip panel.
    -- Keep only that legitimate transition; other closes cancel the selection.
    if pending and not (GetTitleText() == pending.title
        and QuestFrameDetailPanel and QuestFrameDetailPanel:IsVisible()) then
      pending = nil
    end
  elseif ev == "QUEST_FINISHED" or ev == "QUEST_PROGRESS" or ev == "QUEST_COMPLETE" then
    pending = nil
  elseif ev == "QUEST_LOG_UPDATE" then
    CheckVerification()
  elseif ev == "PLAYER_ENTERING_WORLD" then
    pending = nil
    verifying = nil
  end
end

function weeklies:OnUpdate()
  if pending and (not Allowed() or GetTime() >= pending.expires
      or UnitName("npc") ~= pending.npc) then pending = nil end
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

LWExtra:Register("Quests", M, {
  "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "GOSSIP_CLOSED",
  "QUEST_FINISHED", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_LOG_UPDATE",
  "PLAYER_ENTERING_WORLD"
})
