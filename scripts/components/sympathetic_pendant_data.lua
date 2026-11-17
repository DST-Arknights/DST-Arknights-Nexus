local Rescue = require("sympathetic_pendant_rescue")

local function OnPlayerLeft(inst, player)
  inst.components.sympathetic_pendant_data:RemovePlayerData(player.GUID)
end

local SympatheticPendantData = Class(function(self, inst)
  self.inst = inst
  self.resonance_data = {}
  self.resonance_by_userid = {}
  inst:ListenForEvent("ms_playerleft", OnPlayerLeft)
  -- Central scheduling prevents every player's proximity task from charging
  -- the same donor independently. Only live players on this shard participate.
  self.rescue_task = inst:DoPeriodicTask(0.5, function() Rescue.Update(AllPlayers) end)
end)

function SympatheticPendantData:OnRemoveFromEntity()
  self.inst:RemoveEventCallback("ms_playerleft", OnPlayerLeft)
  if self.rescue_task ~= nil then
    self.rescue_task:Cancel()
    self.rescue_task = nil
  end
end

local function NormalizeGuidPair(guidA, guidB)
  if guidA < guidB then
    return guidA, guidB
  else
    return guidB, guidA
  end
end

local function StoreUserPair(self, useridA, useridB, data)
  local first, second = NormalizeGuidPair(useridA, useridB)
  local row = self.resonance_by_userid[first]
  local saved = row ~= nil and row[second] or nil
  if saved == nil then
    saved = data or { resonance = 0 }
    row = row or {}
    self.resonance_by_userid[first] = row
    row[second] = saved
  elseif data ~= nil then
    saved.resonance = math.max(saved.resonance, data.resonance)
  end
  saved.userid_first, saved.userid_second = first, second
  return saved
end

function SympatheticPendantData:GetPairData(guidA, guidB, useridA, useridB, create)
  local first, second = NormalizeGuidPair(guidA, guidB)
  local row = self.resonance_data[first]
  local data = row ~= nil and row[second] or nil
  if useridA ~= nil and useridB ~= nil then
    local userfirst, usersecond = NormalizeGuidPair(useridA, useridB)
    if data ~= nil and data.userid_first ~= nil and (data.userid_first ~= userfirst or data.userid_second ~= usersecond) then
      data = nil
    end
    local userrow = self.resonance_by_userid[userfirst]
    local saved = userrow ~= nil and userrow[usersecond] or nil
    if saved == nil and data == nil and create == false then
      return nil
    end
    data = StoreUserPair(self, userfirst, usersecond, data)
  elseif data == nil and create == false then
    return nil
  end
  data = data or { resonance = 0 }
  row = row or {}
  self.resonance_data[first] = row
  row[second] = data
  return data
end

function SympatheticPendantData:RemovePlayerData(guid)
  self.resonance_data[guid] = nil
  for first, row in pairs(self.resonance_data) do
    row[guid] = nil
    if next(row) == nil then
      self.resonance_data[first] = nil
    end
  end
end

function SympatheticPendantData:OnSave()
  local users, legacy = {}, {}
  for first, row in pairs(self.resonance_by_userid) do
    for second, data in pairs(row) do
      if data.resonance > 0 then
        users[first] = users[first] or {}
        users[first][second] = data
      end
    end
  end
  -- Unstamped saves predate userid relationships. Keep them until adopted.
  for first, row in pairs(self.resonance_data) do
    for second, data in pairs(row) do
      if data.userid_first == nil and data.resonance > 0 then
        legacy[first] = legacy[first] or {}
        legacy[first][second] = data
      end
    end
  end
  if next(users) == nil and next(legacy) == nil then return nil end
  return { resonance_by_userid = users, resonance_data = legacy }
end

function SympatheticPendantData:OnLoad(data)
  if data == nil then return end
  -- Loading the world can follow player setup. Merge into the live tables so
  -- active pair references and player-restored progress remain valid.
  for first, row in pairs(data.resonance_by_userid or {}) do
    for second, saved in pairs(row) do
      StoreUserPair(self, first, second, saved)
    end
  end
  for first, row in pairs(data.resonance_data or {}) do
    for second, saved in pairs(row) do
      if saved.userid_first ~= nil then
        StoreUserPair(self, saved.userid_first, saved.userid_second, saved)
      else
        local pair = self:GetPairData(first, second)
        pair.resonance = math.max(pair.resonance, saved.resonance)
      end
    end
  end
end

return SympatheticPendantData
