local CONSTANTS = require "ark_constants"

local function getHotkeyName(inst, id)
  return 'ark_skill_' .. id
end

local CONFIG_PATCH_FIELD_DEFS = {
  activationMode = {
    normalize = function(value)
      assert(type(value) == "string", "config patch field activationMode must be a string")
      assert(table.contains(CONSTANTS.ACTIVATION_MODE, value), "invalid activationMode")
      return value
    end,
  },
  energyRecoveryMode = {
    normalize = function(value)
      assert(type(value) == "string", "config patch field energyRecoveryMode must be a string")
      assert(table.contains(CONSTANTS.ENERGY_RECOVERY_MODE, value), "invalid energyRecoveryMode")
      return value
    end,
  },
  hotkey = {
    normalize = function(value)
      assert(type(value) == "number" or type(value) == "string", "config patch field hotkey must be a number or string")
      return value
    end,
  },
  lockedDesc = {
    normalize = function(value)
      assert(type(value) == "string", "config patch field lockedDesc must be a string")
      return value
    end,
  },
  name = {
    normalize = function(value)
      assert(type(value) == "string", "config patch field name must be a string")
      return value
    end,
  },
}

local function ShallowCopyMap(source)
  local copy = {}
  for key, value in pairs(source or {}) do
    copy[key] = value
  end
  return copy
end

local function NormalizeConfigPatch(configPatch)
  local normalized = {}
  for key, value in pairs(configPatch or {}) do
    local fieldDef = CONFIG_PATCH_FIELD_DEFS[key]
    if fieldDef ~= nil and value ~= nil then
      local ok, normalizedValue = pcall(fieldDef.normalize, value)
      if ok then
        normalized[key] = normalizedValue
      else
        ArkLogger:Warn("ark_skill_replica: invalid config patch field " .. tostring(key) .. ": " .. tostring(normalizedValue))
      end
    end
  end
  return normalized
end

local function DeserializeConfigPatch(configPatchString)
  if configPatchString == nil or configPatchString == "" then
    return {}
  end

  local chunk, err = loadstring("return " .. configPatchString)
  if chunk == nil then
    ArkLogger:Warn("ark_skill_replica: failed to deserialize config patch: " .. tostring(err))
    return {}
  end

  local ok, configPatch = pcall(chunk)
  if not ok or type(configPatch) ~= "table" then
    ArkLogger:Warn("ark_skill_replica: invalid deserialized config patch")
    return {}
  end

  return NormalizeConfigPatch(configPatch)
end

local function MergeSkillConfig(baseConfig, configPatch)
  local merged = ShallowCopyMap(baseConfig)
  for key, value in pairs(configPatch or {}) do
    merged[key] = value
  end
  return merged
end

local function ShouldRegisterManualHotkey(config)
  return config.activationMode == CONSTANTS.ACTIVATION_MODE.MANUAL and config.hotkey ~= nil
end


local SafeGetArkExtendUi = GenSafeCall(function(inst)
  return inst and inst.HUD and inst.HUD.controls and inst.HUD.controls.arkExtendUi
end)

local SafeGetSkillsUI = GenSafeCall(function(inst)
  return SafeGetArkExtendUi(inst).skills
end)

local MAX_SKILL_COUNT = 5

-- Replica 端单技能对象：与 server 端 SingleSkill 保持接口一致，数据源来自 ArkSkillReplica 的 NetState 与 configPatch 缓存。
local ReplicaSingleSkill = Class(function(self, manager, id)
  self.manager = manager
  self.inst = manager.inst
  self.id = id
end)

-- 获取该技能的 NetState 同步对象（status/level/energyProgress 等网络状态）
function ReplicaSingleSkill:GetNetState()
  return self.manager:GetNetState(self.id)
end

function ReplicaSingleSkill:IsActivating()
  local state = self:GetNetState()
  return state ~= nil and (state.status == CONSTANTS.SKILL_STATUS.BUFFING or state.status == CONSTANTS.SKILL_STATUS.BULLETING)
end

function ReplicaSingleSkill:IsUnlocked()
  local state = self:GetNetState()
  return state ~= nil and state.status ~= CONSTANTS.SKILL_STATUS.LOCKED
end

function ReplicaSingleSkill:GetConfig()
  return self.manager:GetResolvedConfigById(self.id)
end

function ReplicaSingleSkill:GetLevelConfig()
  local config = self:GetConfig()
  local state = self:GetNetState()
  if config == nil or state == nil then return nil end
  return config.levels[state.level]
end

function ReplicaSingleSkill:GetLevelParams()
  local levelConfig = self:GetLevelConfig()
  return levelConfig and levelConfig.params or {}
end

local function OnPlayerActivated(inst)
  local replica = inst == ThePlayer and inst.replica.ark_skill or nil
  if replica == nil then
    return
  end
  for id in pairs(replica.skillIdToIndex) do
    replica:RefreshHotkeyRegistration(id, replica:GetResolvedConfigById(id))
  end
end

local ArkSkillReplica = Class(function(self, inst)
  self.inst = inst
  self.states = {}           -- 索引 -> state
  self.skillIds = {}          -- 索引 -> 技能id
  self.skillIdToIndex = {}    -- 技能id -> 索引
  self.configPatchStrings = {}
  self.configPatches = {}
  self.replicaSkills = {}     -- 技能id -> ReplicaSingleSkill 缓存
  self.maxSkillCount = MAX_SKILL_COUNT
  if not TheNet:IsDedicated() then
    inst:ListenForEvent("playeractivated", OnPlayerActivated)
  end
  -- 预制 4 个 state，用于同步状态数据
  for i = 1, MAX_SKILL_COUNT do
    local state = NetState(self.inst, "ark_skill")
    self.states[i] = state
    state:Attach(self.inst)
    state:Watch({ "id", "configPatch", "status", "level", "energyProgress", "buffProgress", "bulletCount", "activationStacks", "isTemporary", "limitTimeInitial", "limitRemaining" }, function()
      self:SkillDataDirty(i)
    end)
    state:Watch({ "id", "status", "level"}, function ()
      if self.inst.HUD then
        self.inst:PushEvent("refreshcrafting")
      end
    end)
  end
end)

function ArkSkillReplica:GetConfigById(id)
  return GetArkSkillConfigById(id)
end

function ArkSkillReplica:GetConfigPatch(id)
  return ShallowCopyMap(self.configPatches[id])
end

function ArkSkillReplica:GetResolvedConfigById(id)
  return MergeSkillConfig(self:GetConfigById(id), self.configPatches[id])
end

function ArkSkillReplica:AddSkill(id)
  local cfg = self:GetConfigById(id)
  assert(cfg, "No config found for skill id: " .. tostring(id))
  -- 找到一个空插槽, 设置id, 后续安装交给dirty
  for i, state in pairs(self.states) do
    if state.id == "" then
      state.configPatch = ""
      state.id = id
      self.skillIdToIndex[id] = i
      return
    end
  end
  assert(false, "No empty slot found for skill id: " .. tostring(id))
end

function ArkSkillReplica:RemoveSkill(id)
  local index = self.skillIdToIndex[id]
  if not index then
    ArkLogger:Error("ark_skill_replica: RemoveSkill failed, skill id not found " .. tostring(id))
    return
  end
  local state = self.states[index]
  if state.id ~= id then
    ArkLogger:Error("ark_skill_replica: RemoveSkill failed, skill id mismatch " .. tostring(id))
    return
  end
  state.configPatch = ""
  state.id = ""
end

function ArkSkillReplica:DoUninstallSkill(id)
  if not id or id == "" then
    return
  end
  self:UnregisterHotkey(id)
  SafeGetSkillsUI(self.inst):RemoveSkill(id)
  self.skillIdToIndex[id] = nil
  self.configPatchStrings[id] = nil
  self.configPatches[id] = nil
  self.replicaSkills[id] = nil
end

function ArkSkillReplica:DoInstallSkill(id, index)
  if not id or id == "" then
    return
  end
  local cfg = self:GetResolvedConfigById(id)
  if ShouldRegisterManualHotkey(cfg) then
    self:RegisterHotkey(id, cfg.hotkey)
  end
  SafeGetSkillsUI(self.inst):AddSkill(id, index)
  self.skillIdToIndex[id] = index
end

function ArkSkillReplica:RefreshHotkeyRegistration(id, config)
  if TheNet:IsDedicated() then
    return
  end

  if ShouldRegisterManualHotkey(config) then
    -- 初始化/读档时只注册 handler，不覆盖用户已保存的按键映射
    self:RegisterHotkey(id, config.hotkey)
  else
    self:UnregisterHotkey(id)
  end
end

function ArkSkillReplica:SyncConfigPatch(id, configPatchString)
  if not id or id == "" then
    return
  end

  configPatchString = configPatchString or ""
  if self.configPatchStrings[id] == configPatchString then
    return
  end

  local configPatch = DeserializeConfigPatch(configPatchString)
  self.configPatchStrings[id] = configPatchString
  self.configPatches[id] = configPatch

  local resolvedConfig = self:GetResolvedConfigById(id)
  self:RefreshHotkeyRegistration(id, resolvedConfig)

  local skillsUi = SafeGetSkillsUI(self.inst)
  if skillsUi == nil then
    return
  end
  local skillWidget = skillsUi:GetSkillById(id)
  if skillWidget ~= nil then
    skillWidget:SyncConfigPatch(configPatch)
  end
end

function ArkSkillReplica:TrySyncSkillData(id, state)
  if not id or id == "" then
    return
  end
  self:SyncConfigPatch(id, state.configPatch)

  local skillsUi = SafeGetSkillsUI(self.inst)
  if skillsUi == nil then
    return
  end

  local skillWidget = skillsUi:GetSkillById(id)
  if skillWidget == nil then
    return
  end

  skillWidget:SyncSkillStatus(
    state.status,
    state.level,
    state.energyProgress,
    state.buffProgress,
    state.bulletCount,
    state.activationStacks,
    state.isTemporary == 1,
    state.limitTimeInitial,
    state.limitRemaining
  )
end

function ArkSkillReplica:SkillDataDirty(index)
  local oldId = self.skillIds[index]
  local state = self.states[index]
  local newId = state.id
  local hasOldId = oldId ~= nil and oldId ~= ""
  local hasNewId = newId ~= nil and newId ~= ""

  if hasOldId and not hasNewId then
    self:DoUninstallSkill(oldId)
    self.skillIds[index] = nil
    return
  end

  if not hasOldId and hasNewId then
    self:DoInstallSkill(newId, index)
    self.skillIds[index] = newId
    self:TrySyncSkillData(newId, state)
    return
  end

  if hasOldId and hasNewId and oldId ~= newId then
    self:DoUninstallSkill(oldId)
    self:DoInstallSkill(newId, index)
    self.skillIds[index] = newId
    self:TrySyncSkillData(newId, state)
    return
  end

  if hasNewId then
    self:TrySyncSkillData(newId, state)
  end
end

-- 主机端同步状态到客机
function ArkSkillReplica:SyncSkillStatus(id, data)
  local index = self.skillIdToIndex[id]
  if not index then
    ArkLogger:Error("ark_skill_replica: 未注册的技能 " .. id)
    return
  end
  local state = self.states[index]
  if not state then
    ArkLogger:Error("ark_skill_replica: 未找到技能状态 " .. id)
    return
  end
  state.status = data.status
  state.level = data.level
  state.energyProgress = data.energyProgress
  state.buffProgress = data.buffProgress
  state.bulletCount = data.bulletCount
  state.activationStacks = data.activationStacks
  state.configPatch = data.configPatch or ""
  state.isTemporary = data.isTemporary or 0
  state.limitTimeInitial = data.limitTimeInitial or 0
  state.limitRemaining = data.limitRemaining or 0
end

-- 获取技能的 NetState 同步对象（网络状态：status/level/energyProgress 等）
-- 注意：与 Server 端 SingleSkill:GetState(key) 语义不同，后者是开发者自定义的持久化 key-value 存储
function ArkSkillReplica:GetNetState(id)
  local index = self.skillIdToIndex[id]
  return index and self.states[index] or nil
end

function ArkSkillReplica:GetSkill(id)
  if not id or id == "" then return nil end
  local cached = self.replicaSkills[id]
  if not cached then
    -- 技能未安装时不创建缓存对象
    if not self.skillIdToIndex[id] then return nil end
    cached = ReplicaSingleSkill(self, id)
    self.replicaSkills[id] = cached
  end
  return cached
end

function ArkSkillReplica:RestoreDefaultHotkey(id)
  if TheNet:IsDedicated() then return end
  local manager = GetHotKeyManager(self.inst)
  if manager ~= nil then
    manager:RestoreDefaultHotkey(getHotkeyName(self.inst, id))
  end
end

function ArkSkillReplica:GetHotkey(id)
  if TheNet:IsDedicated() then return end
  local manager = GetHotKeyManager(self.inst)
  return manager and manager:GetHotkey(getHotkeyName(self.inst, id))
end

function ArkSkillReplica:UnregisterHotkey(id)
  if TheNet:IsDedicated() then return end
  local manager = GetHotKeyManager(self.inst)
  if manager ~= nil then
    manager:Unregister(getHotkeyName(self.inst, id))
  end
end

function ArkSkillReplica:RegisterHotkey(id, hotkey)
  if TheNet:IsDedicated() then return end
  local manager = GetHotKeyManager(self.inst)
  if manager == nil then return end
  local name = getHotkeyName(self.inst, id)
  manager:Register(name, function()
    self:UseSkill(id)
  end, hotkey)
end

function ArkSkillReplica:SetHotkey(id, hotkey)
  ArkLogger:Info("Setting hotkey for skill " .. id .. ": " .. tostring(hotkey))
  if not hotkey then return end
  if TheNet:IsDedicated() then return end
  local manager = GetHotKeyManager(self.inst)
  if manager == nil then return end
  local name = getHotkeyName(self.inst, id)
  local config = self:GetResolvedConfigById(id)
  local defaultHotkey = config and config.hotkey or nil
  -- 先注册 handler（如果尚未注册），保留默认按键（含 nil 未绑定）以便还原
  manager:Register(name, function()
    self:UseSkill(id)
  end, defaultHotkey)
  -- 持久化用户设置的新按键值
  manager:SetHotkey(name, hotkey)
end

function ArkSkillReplica:TryActivateSkill(id)
  local config = self:GetResolvedConfigById(id)
  if config.activationMode ~= CONSTANTS.ACTIVATION_MODE.MANUAL then
    return false
  end

  local hasTargeting = config.targetSelector ~= nil

  local target = TheInput:GetWorldEntityUnderMouse()
  local force = TheInput:IsKeyDown(KEY_CTRL) or TheInput:IsKeyDown(KEY_RCTRL)

  if self.inst.components.ark_skill then
    -- 主机端：有选择器走 TrySelect（启动选择器），无选择器走 TryActivate（直接激活）
    local skill = self.inst.components.ark_skill:GetSkill(id)
    if skill == nil then
      return false
    end
    if hasTargeting then
      skill:TrySelect({ target = target, force = force })
    else
      skill:TryActivate({ target = target, targetPos = TheInput:GetWorldPosition(), force = force })
    end
  else
    -- 客机端：有选择器走选择器 RPC，无选择器走直接激活 RPC
    if hasTargeting then
      SendModRPCToServer(GetModRPC("arkSkill", "ManualSelectSkill"), id, target, force)
    else
      local targetPos = TheInput:GetWorldPosition()
      local serializedPos = targetPos and string.format("%.2f,%.2f,%.2f", targetPos.x, targetPos.y, targetPos.z) or ""
      SendModRPCToServer(GetModRPC("arkSkill", "ManualActivateSkill"), id, target, serializedPos, force)
    end
  end
  return true
end

function ArkSkillReplica:RecastSkill(id)
  local config = self:GetResolvedConfigById(id)
  if config.activationMode ~= CONSTANTS.ACTIVATION_MODE.MANUAL then
    return false
  end

  -- recastSkipTargeting 为 true 时，二段跳过指示器直接用鼠标位置
  local skipTargeting = config.recastSkipTargeting == true
  local hasTargeting = (not skipTargeting) and config.targetSelector ~= nil

  local target = TheInput:GetWorldEntityUnderMouse()
  local force = TheInput:IsKeyDown(KEY_CTRL) or TheInput:IsKeyDown(KEY_RCTRL)

  if self.inst.components.ark_skill then
    -- 主机端：如果有选择器，不传 targetPos
    local skill = self.inst.components.ark_skill:GetSkill(id)
    if skill == nil then
      return false
    end
    local params = {
      target = target,
      force = force,
    }
    if not hasTargeting then
      params.targetPos = TheInput:GetWorldPosition()
    end
    skill:Recast(params)
  else
    -- 客机端：如果有选择器，不传 targetPos
    local targetPos = hasTargeting and nil or TheInput:GetWorldPosition()
    local serializedPos = targetPos and string.format("%.2f,%.2f,%.2f", targetPos.x, targetPos.y, targetPos.z) or ""
    SendModRPCToServer(GetModRPC("arkSkill", "ManualRecastSkill"), id, target, serializedPos, force)
  end
  return true
end

-- 统一技能使用入口：根据当前状态自动路由
-- 未激活 -> TryActivate
-- 已激活 + BULLETING -> Cancel
-- 已激活 + BUFFING -> Recast
function ArkSkillReplica:UseSkill(id)
  local state = self:GetNetState(id)
  if not state then
    return false
  end

  local status = state.status

  -- 未激活状态：尝试激活
  if status ~= CONSTANTS.SKILL_STATUS.BUFFING and status ~= CONSTANTS.SKILL_STATUS.BULLETING then
    return self:TryActivateSkill(id)
  end

  -- 弹药模式：取消技能
  if status == CONSTANTS.SKILL_STATUS.BULLETING then
    return self:CancelSkill(id)
  end

  -- Buff 模式：触发二段/多段
  if status == CONSTANTS.SKILL_STATUS.BUFFING then
    return self:RecastSkill(id)
  end

  return false
end

function ArkSkillReplica:IsActivating(id)
  local state = self:GetNetState(id)
  return state ~= nil and (state.status == CONSTANTS.SKILL_STATUS.BUFFING or state.status == CONSTANTS.SKILL_STATUS.BULLETING)
end

function ArkSkillReplica:IsUnlocked(id)
  local state = self:GetNetState(id)
  return state ~= nil and state.status ~= CONSTANTS.SKILL_STATUS.LOCKED
end

function ArkSkillReplica:CancelSkill(id)
  if self.inst.components.ark_skill then
    local skill = self.inst.components.ark_skill:GetSkill(id)
    if skill ~= nil then
      skill:Cancel()
    end
  else
    SendModRPCToServer(GetModRPC("arkSkill", "ManualCancelSkill"), id)
  end
end

function ArkSkillReplica:UninstallSkill(id)
  if self.inst.components.ark_skill then
    local skill = self.inst.components.ark_skill:GetSkill(id)
    if skill and skill.data.isTemporary then
      self.inst.components.ark_skill:RemoveSkill(id)
    end
  else
    SendModRPCToServer(GetModRPC("arkSkill", "UninstallSkill"), id)
  end
end

return ArkSkillReplica
