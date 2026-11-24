local CONSTANTS = require "ark_constants"
local common = require "ark_common"
local builtinProfile = require "ark_builtin_profile"
local utils = require "ark_utils"
local hooks = require "ark_entity_hooks"

local ArkSkill = Class(function(self, inst)
  self.inst = inst
  self.inst:AddTag("ark_skill")
  self.skillsById = {}
  self.installedSkills = {}
  -- 超出当前插槽容量的旧档先完整保留，释放插槽后再恢复。
  self._pendingSkills = { installedSkills = {}, skills = {} }
  self.builtinSkillProfilesById = {}
  self._onBuiltinEliteChanged = function()
    self:_SyncBuiltinSkills()
  end
  self.inst:ListenForEvent("ark_elite_changed", self._onBuiltinEliteChanged)
end)


-- 配置回调字段与事件名映射（模块级常量，避免每次实例化重建）
local CONFIG_CALLBACK_EVENT_MAP = {
  OnActivate         = "ark_skill_activate",
  OnDeactivate       = "ark_skill_deactivate",
  OnLocked           = "ark_skill_locked",
  OnUnlocked         = "ark_skill_unlocked",
  OnEnergyRecovering = "ark_skill_energy_recovering",
  OnActivateReady    = "ark_skill_activate_ready",
  OnActivateEffect   = "ark_skill_activate_effect",
  OnBulletCut        = "ark_skill_bullet_cut",
  OnLevelChange      = "ark_skill_level_change",
  OnRecast           = "ark_skill_recast",
}

local CopySaveData = hooks.CopySaveData

-- state 中的实体以 GetSaveRecord 内联嵌套存档（参考 player_common.lua 的 wormlight）：
-- 玩家存档不适用 save references（SerializeUserSession 丢弃 refs），实体数据须自包含。
-- 序列化：实体 → { _ark_entity_save = record }；读档：SpawnSaveRecord 还原。
local function SerializeState(state, refs)
  if type(state) ~= "table" then return state end
  local copy = {}
  for k, v in pairs(state) do
    if EntityScript.is_instance(v) then
      if v:IsValid() then
        local record, innerRefs = v:GetSaveRecord()
        copy[k] = { _ark_entity_save = record }
        -- 嵌套实体自身的 references 一并上抛（对世界实体存档可用于解析）
        if innerRefs then
          for _, guid in ipairs(innerRefs) do
            table.insert(refs, guid)
          end
        end
      end
      -- 无效实体不保留（skill 侧应在实体销毁时自行清理 state）
    elseif type(v) == "table" then
      copy[k] = SerializeState(v, refs)
    else
      copy[k] = v
    end
  end
  return copy
end

-- 读档：把 state 中的 { _ark_entity_save = record } 还原为实体。
-- 恢复的实体记录到 skill._restoredEntities，供 skill 移除时兜底清理（防重复/残留）。
local function DeserializeState(state, skill)
  if type(state) ~= "table" then return end
  for k, v in pairs(state) do
    if type(v) == "table" and v._ark_entity_save then
      local ent = SpawnSaveRecord(v._ark_entity_save)
      if ent ~= nil then
        ent.persists = false -- 继续由技能接管，不回到世界存档
        state[k] = ent
        if skill then
          skill._restoredEntities = skill._restoredEntities or {}
          table.insert(skill._restoredEntities, ent)
        end
      else
        state[k] = nil
      end
    elseif type(v) == "table" then
      DeserializeState(v, skill)
    end
  end
end

local CONFIG_PATCH_FIELD_DEFS = {
  activationMode = {
    normalize = function(value, skillId)
      assert(type(value) == "string", "Skill " .. skillId .. " config patch field activationMode must be a string.")
      assert(table.contains(CONSTANTS.ACTIVATION_MODE, value), "Invalid activationMode for skill " .. skillId)
      return value
    end,
  },
  energyRecoveryMode = {
    normalize = function(value, skillId)
      assert(type(value) == "string", "Skill " .. skillId .. " config patch field energyRecoveryMode must be a string.")
      assert(table.contains(CONSTANTS.ENERGY_RECOVERY_MODE, value), "Invalid energyRecoveryMode for skill " .. skillId)
      return value
    end,
  },
  hotkey = {
    normalize = function(value, skillId)
      assert(type(value) == "number" or type(value) == "string",
        "Skill " .. skillId .. " config patch field hotkey must be a number or string.")
      return value
    end,
  },
  lockedDesc = {
    normalize = function(value, skillId)
      assert(type(value) == "string", "Skill " .. skillId .. " config patch field lockedDesc must be a string.")
      return value
    end,
  },
  name = {
    normalize = function(value, skillId)
      assert(type(value) == "string", "Skill " .. skillId .. " config patch field name must be a string.")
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

local function GetSortedMapKeys(source)
  local keys = {}
  for key in pairs(source or {}) do
    table.insert(keys, key)
  end
  table.sort(keys)
  return keys
end

local function NormalizeConfigPatch(configPatch, skillId)
  assert(type(configPatch) == "table", "Skill " .. skillId .. " config patch must be a table.")
  local normalized = {}
  for key, value in pairs(configPatch) do
    local fieldDef = CONFIG_PATCH_FIELD_DEFS[key]
    assert(fieldDef ~= nil, "Unsupported config patch field for skill " .. skillId .. ": " .. tostring(key))
    if value ~= nil then
      normalized[key] = fieldDef.normalize(value, skillId)
    end
  end
  return normalized
end

local function SerializeConfigPatch(configPatch)
  local keys = GetSortedMapKeys(configPatch)
  if #keys <= 0 then
    return ""
  end

  local serialized = {}
  for _, key in ipairs(keys) do
    local value = configPatch[key]
    local valueType = type(value)
    assert(valueType == "string" or valueType == "number" or valueType == "boolean",
      "Unsupported config patch value type for field " .. tostring(key) .. ": " .. valueType)
    local valueLiteral = valueType == "string" and string.format("%q", value) or tostring(value)
    table.insert(serialized, string.format("[%q]=%s", key, valueLiteral))
  end

  return "{" .. table.concat(serialized, ",") .. "}"
end

local function DeserializeConfigPatch(configPatchString, skillId)
  if configPatchString == nil or configPatchString == "" then
    return {}
  end

  local chunk, err = loadstring("return " .. configPatchString)
  if chunk == nil then
    ArkLogger:Warn("Failed to deserialize config patch for skill " .. tostring(skillId) .. ": " .. tostring(err))
    return {}
  end

  local ok, configPatch = pcall(chunk)
  if not ok or type(configPatch) ~= "table" then
    ArkLogger:Warn("Invalid deserialized config patch for skill " .. tostring(skillId))
    return {}
  end

  local okNormalize, normalized = pcall(NormalizeConfigPatch, configPatch, skillId)
  if not okNormalize then
    ArkLogger:Warn("Failed to normalize config patch for skill " .. tostring(skillId) .. ": " .. tostring(normalized))
    return {}
  end

  return normalized
end

local function MergeSkillConfig(baseConfig, configPatch)
  local merged = ShallowCopyMap(baseConfig)
  for key, value in pairs(configPatch or {}) do
    merged[key] = value
  end
  return merged
end

local function GetChangedConfigPatchKeys(previousPatch, nextPatch)
  local changedKeys = {}
  local keySet = {}
  for key in pairs(previousPatch or {}) do
    keySet[key] = true
  end
  for key in pairs(nextPatch or {}) do
    keySet[key] = true
  end
  for key in pairs(keySet) do
    if previousPatch[key] ~= nextPatch[key] then
      table.insert(changedKeys, key)
    end
  end
  table.sort(changedKeys)
  return changedKeys
end

-- 单技能对象（SingleSkill）：封装技能自身的运行态与行为
local SingleSkill = Class(function(self, manager, id)
  self.manager = manager
  self.inst = manager.inst
  self.id = id
  self.configPatch = {}
  self.configPatchString = ""
  self._lastActivateTime = nil
  self._lastDeactivateTime = nil
  self.cancelDebounceTime = 0.3
  -- 运行态数据（含定时器控制）
  self.data = {
    level = 1,
    status = CONSTANTS.SKILL_STATUS.LOCKED,
    energyProgress = 0,
    buffProgress = 0,
    bulletCount = 0,
    activationStacks = 0,
    force = false,
    tickEnergy = false,
    tickBuff = false,
    activateCount = 0,
    isTemporary = false,
    limitTimeInitial = 0,
    limitRemaining = 0,
    -- 技能运行时状态存储（随 data 一起序列化，读档自动恢复）
    state = {},
  }
  -- 注册事件回调（按事件名索引）
  self:_InitItemBase()
  self._activateTest = nil
  self._activateSelectorTest = nil
  -- 从配置中自动注册事件回调
  local cfg = GetArkSkillConfigById(id)
  for cfgKey, eventName in pairs(CONFIG_CALLBACK_EVENT_MAP) do
    if cfg[cfgKey] then
      local fn = cfg[cfgKey]
      self:_AddCallback(eventName, function(inst, payload)
        fn(self, payload)
      end)
    end
  end
  if cfg.ActivateTest then
    local fn = cfg.ActivateTest
    self._activateTest = function(inst, params)
      return fn(self, params)
    end
  end
  if cfg.ActivateSelectorTest then
    local fn = cfg.ActivateSelectorTest
    self._activateSelectorTest = function(inst, params)
      return fn(self, params)
    end
  end
  -- 生命周期钩子（不走事件系统）
  self._cfgOnStep    = cfg.OnStep
  self._cfgOnInstall = cfg.OnInstall
  self._cfgOnAdd     = cfg.OnAdd
  self._cfgOnRemove  = cfg.OnRemove
  self._cfgOnSave    = cfg.OnSave
  self._cfgOnLoad    = cfg.OnLoad
end)

function SingleSkill:GetBaseConfig()
  return GetArkSkillConfigById(self.id)
end

function SingleSkill:GetConfigPatch()
  return ShallowCopyMap(self.configPatch)
end

function SingleSkill:GetConfigPatchString()
  return self.configPatchString
end

function SingleSkill:GetResolvedConfig()
  return MergeSkillConfig(self:GetBaseConfig(), self.configPatch)
end

function SingleSkill:GetConfig()
  return self:GetResolvedConfig()
end

function SingleSkill:_ApplyConfigPatch(nextPatch, opts)
  opts = opts or {}
  nextPatch = NormalizeConfigPatch(nextPatch, self.id)
  local nextPatchString = SerializeConfigPatch(nextPatch)
  if nextPatchString == self.configPatchString then
    return false
  end

  local previousPatch = self:GetConfigPatch()
  self.configPatch = nextPatch
  self.configPatchString = nextPatchString

  if opts.sync ~= false then
    self.manager:SyncSkillStatus(self.id)
  end

  self.inst:PushEvent("ark_skill_config_patch", {
    skillId = self.id,
    previousPatch = previousPatch,
    patch = self:GetConfigPatch(),
    changedKeys = GetChangedConfigPatchKeys(previousPatch, self.configPatch),
    source = opts.source,
  })
  return true
end

function SingleSkill:PatchConfig(patch, opts)
  assert(type(patch) == "table", "Skill " .. self.id .. " PatchConfig patch must be a table.")
  local nextPatch = self:GetConfigPatch()
  for key, value in pairs(patch) do
    nextPatch[key] = value
  end
  return self:_ApplyConfigPatch(nextPatch, opts)
end

function SingleSkill:ClearConfigPatch(keys, opts)
  local nextPatch
  if keys == nil then
    nextPatch = {}
  else
    if type(keys) ~= "table" then
      keys = { keys }
    end
    nextPatch = self:GetConfigPatch()
    for _, key in ipairs(keys) do
      assert(CONFIG_PATCH_FIELD_DEFS[key] ~= nil,
        "Unsupported config patch field for skill " .. self.id .. ": " .. tostring(key))
      nextPatch[key] = nil
    end
  end
  return self:_ApplyConfigPatch(nextPatch, opts)
end

function SingleSkill:GetConfigLevels()
  return self:GetBaseConfig().levels
end

function SingleSkill:GetMaxLevel()
  return #self:GetConfigLevels()
end

function SingleSkill:GetLevelConfig()
  local levels = self:GetConfigLevels()
  return levels[self:GetLevel()]
end

function SingleSkill:GetLevelParams()
  return self:GetLevelConfig().params or {}
end

function SingleSkill:GetLastActivateTime()
  return self._lastActivateTime
end

function SingleSkill:GetLastDeactivateTime()
  return self._lastDeactivateTime
end

function SingleSkill:GetActivateCount()
  return self.data.activateCount
end

-- ── 技能状态存储（Persistent State）────────────────────────────────────────────
-- 用于在技能运行期间保存自定义数据，随 data 一起序列化，读档自动恢复。
-- 生命周期完全由开发者控制：Activate 时建议手动 ClearState，Deactivate 时可选择性读取。
-- 被动技能没有 Activate/Deactivate 边界，state 一直保留直到技能被移除。

function SingleSkill:SetState(key, value)
  -- 实体被技能接管：不再由世界系统存档（persists=false），
  -- 由 ArkSkill:OnSave 通过 GetSaveRecord 嵌套保存，读档 SpawnSaveRecord 恢复
  if EntityScript.is_instance(value) then
    value.persists = false
  end
  self.data.state[key] = value
end

function SingleSkill:GetState(key)
  return self.data.state[key]
end

function SingleSkill:HasState(key)
  return self.data.state[key] ~= nil
end

function SingleSkill:RemoveState(key)
  self.data.state[key] = nil
end

function SingleSkill:ClearState()
  self.data.state = {}
end

function SingleSkill:GetAllState()
  return ShallowCopyMap(self.data.state)
end

function SingleSkill:SyncStatus()
  self.manager:SyncSkillStatus(self.id)
end

-- 事件工具方法
function SingleSkill:_Emit(eventName, payload)
  if payload == nil then
    payload = {}
  end
  payload.skillId = payload.skillId or self.id
  payload.level = payload.level or self.data.level
  payload.status = payload.status or self.data.status
  local list = self._callbacks[eventName]
  if list then
    for _, cb in ipairs(list) do
      cb(self.inst, payload)
    end
  end
  self.inst:PushEvent(eventName, payload)
end

function SingleSkill:_EmitActivateEffect(payload)
  local data = self.data
  self:_Emit("ark_skill_activate_effect", {
    source = payload.source,
    target = payload.target,
    targetPos = payload.targetPos,
    force = data.force,
    energyProgress = data.energyProgress,
    buffProgress = data.buffProgress,
    bulletCount = data.bulletCount,
    activationStacks = data.activationStacks,
  })
end

-- 事件注册/反注册接口（相同函数不会重复添加）
function SingleSkill:SetOnLocked(fn)
  self:_AddCallback("ark_skill_locked", fn)
end

function SingleSkill:UnsetOnLocked(fn)
  self:_RemoveCallback("ark_skill_locked", fn)
end

function SingleSkill:SetOnUnlocked(fn)
  self:_AddCallback("ark_skill_unlocked", fn)
end

function SingleSkill:UnsetOnUnlocked(fn)
  self:_RemoveCallback("ark_skill_unlocked", fn)
end

function SingleSkill:SetOnEnergyRecovering(fn)
  self:_AddCallback("ark_skill_energy_recovering", fn)
end

function SingleSkill:UnsetOnEnergyRecovering(fn)
  self:_RemoveCallback("ark_skill_energy_recovering", fn)
end

function SingleSkill:SetOnActivateReady(fn)
  self:_AddCallback("ark_skill_activate_ready", fn)
end

function SingleSkill:UnsetOnActivateReady(fn)
  self:_RemoveCallback("ark_skill_activate_ready", fn)
end

-- 持续效果应用事件：正常激活时在 activate 之后触发，读档恢复时只触发此事件。
function SingleSkill:SetOnActivateEffect(fn)
  self:_AddCallback("ark_skill_activate_effect", fn)
end

function SingleSkill:UnsetOnActivateEffect(fn)
  self:_RemoveCallback("ark_skill_activate_effect", fn)
end

function SingleSkill:SetOnActivate(fn)
  self:_AddCallback("ark_skill_activate", fn)
end

function SingleSkill:UnsetOnActivate(fn)
  self:_RemoveCallback("ark_skill_activate", fn)
end

function SingleSkill:SetOnDeactivate(fn)
  self:_AddCallback("ark_skill_deactivate", fn)
end

function SingleSkill:UnsetOnDeactivate(fn)
  self:_RemoveCallback("ark_skill_deactivate", fn)
end

function SingleSkill:SetOnBulletCut(fn)
  self:_AddCallback("ark_skill_bullet_cut", fn)
end

function SingleSkill:UnsetOnBulletCut(fn)
  self:_RemoveCallback("ark_skill_bullet_cut", fn)
end

function SingleSkill:SetOnRecast(fn)
  self:_AddCallback("ark_skill_recast", fn)
end

function SingleSkill:UnsetOnRecast(fn)
  self:_RemoveCallback("ark_skill_recast", fn)
end

function SingleSkill:SetOnLevelChange(fn)
  self:_AddCallback("ark_skill_level_change", fn)
end

function SingleSkill:UnsetOnLevelChange(fn)
  self:_RemoveCallback("ark_skill_level_change", fn)
end

function SingleSkill:SetActivateTest(fn)
  self._activateTest = fn
end

-- ── Hook 系统（SingleSkill 层） ───────────────────────────────────────────────
-- HookFunction / UnhookFunction / ListenForEvent / RemoveEventCallback /
-- _CleanupOwnedHooks 由 hooks.InstallItemBase(SingleSkill) 注入（见文件末尾）。

-- 仅在激活期间（BUFFING/BULLETING）生效的 hook。
-- 激活时自动挂载，deactivate（含 Cancel）时自动清除，读档恢复时也会正确挂载。
-- fn 签名同 HookFunction。
function SingleSkill:HookFunctionWhileActivating(obj, funcName, fn)
  local active = false
  local function Attach()
    if not active and self:IsActivating() then
      self:HookFunction(obj, funcName, fn)
      active = true
    end
  end
  local function Detach()
    if active then
      self:UnhookFunction(obj, funcName, fn)
      active = false
    end
  end
  self:_AddCallback("ark_skill_activate_effect", Attach)
  self:_AddCallback("ark_skill_deactivate", Detach)
  Attach()
end

-- ── 事件监听系统（SingleSkill 层）─────────────────────────────────────────
-- ListenForEvent / RemoveEventCallback / _CleanupOwnedHooks 由共享模块注入。

-- 仅在激活期间（BUFFING/BULLETING）生效的事件监听。
-- 激活时自动注册，deactivate（含 Cancel）时自动移除，读档恢复时也会正确挂载。
-- 签名与 ListenForEvent 相同；无需手动管理生命周期。
function SingleSkill:ListenForEventWhileActivating(event, fn, source)
  local activeToken = nil
  self:_AddCallback("ark_skill_activate_effect", function()
    if not activeToken and self:IsActivating() then
      activeToken = self:ListenForEvent(event, fn, source)
    end
  end)
  self:_AddCallback("ark_skill_deactivate", function()
    if activeToken then
      self:RemoveEventCallback(activeToken)
      activeToken = nil
    end
  end)
  if self:IsActivating() then
    activeToken = self:ListenForEvent(event, fn, source)
  end
end

-- 仅在技能已解锁期间生效；充能、BUFF、弹药态都属于 Unlocked，只有 LOCKED 会卸载。
function SingleSkill:HookFunctionWhileUnlocked(obj, funcName, fn)
  local active = false
  local function Attach()
    if not active and self:IsUnlocked() then
      self:HookFunction(obj, funcName, fn)
      active = true
    end
  end
  local function Detach()
    if active then
      self:UnhookFunction(obj, funcName, fn)
      active = false
    end
  end
  self:_AddCallback("ark_skill_unlocked", Attach)
  self:_AddCallback("ark_skill_locked", Detach)
  Attach()
end

function SingleSkill:ListenForEventWhileUnlocked(event, fn, source)
  local activeToken = nil
  self:_AddCallback("ark_skill_unlocked", function()
    if not activeToken and self:IsUnlocked() then
      activeToken = self:ListenForEvent(event, fn, source)
    end
  end)
  self:_AddCallback("ark_skill_locked", function()
    if activeToken then
      self:RemoveEventCallback(activeToken)
      activeToken = nil
    end
  end)
  if self:IsUnlocked() then
    activeToken = self:ListenForEvent(event, fn, source)
  end
end

function SingleSkill:SetEnergyRecovering(force, suppressEvent)
  local data = self.data
  local cfg = self:GetConfig()
  local lvl = self:GetLevelConfig()
  local prevStatus = data.status
  force = force == true

  data.status = CONSTANTS.SKILL_STATUS.ENERGY_RECOVERING
  if cfg.energyRecoveryMode == CONSTANTS.ENERGY_RECOVERY_MODE.AUTO then
    if data.activationStacks >= lvl.maxActivationStacks then
      data.tickEnergy = false
      data.energyProgress = 0
    else
      data.tickEnergy = true
    end
  else
    data.tickEnergy = false
  end
  data.tickBuff = false
  self.manager:SyncSkillStatus(self.id)

  -- 从 BUFF/BULLET 状态回到充能，视为一次“结束激活”
  if prevStatus == CONSTANTS.SKILL_STATUS.BUFFING or prevStatus == CONSTANTS.SKILL_STATUS.BULLETING then
    self._lastDeactivateTime = GetTime()
    self:_Emit("ark_skill_deactivate", {
      fromStatus = prevStatus,
      force = force
    })
  end

  -- 进入充能状态事件。Unlock 会延后到 unlocked 生命周期挂载完成后再发。
  if not suppressEvent then
    self:_Emit("ark_skill_energy_recovering", {
      fromStatus = prevStatus,
      force = force
    })
  end
end

function SingleSkill:SetBuffing()
  local data = self.data
  data.status = CONSTANTS.SKILL_STATUS.BUFFING
  data.tickBuff = true
  data.tickEnergy = false
  self.manager:SyncSkillStatus(self.id)
end

function SingleSkill:SetBulleting()
  local data = self.data
  data.status = CONSTANTS.SKILL_STATUS.BULLETING
  self.manager:SyncSkillStatus(self.id)
  data.tickEnergy = false
  data.tickBuff = false
end

function SingleSkill:IsActivating()
  return self.data.status == CONSTANTS.SKILL_STATUS.BUFFING or self.data.status == CONSTANTS.SKILL_STATUS.BULLETING
end

function SingleSkill:IsUnlocked()
  return self.data.status ~= CONSTANTS.SKILL_STATUS.LOCKED
end

function SingleSkill:Lock()
  local data = self.data
  local prevStatus = data.status
  local wasActivating = prevStatus == CONSTANTS.SKILL_STATUS.BUFFING or prevStatus == CONSTANTS.SKILL_STATUS.BULLETING
  data.status = CONSTANTS.SKILL_STATUS.LOCKED
  data.tickEnergy = false
  data.tickBuff = false
  data.energyProgress = 0
  data.buffProgress = 0
  data.bulletCount = 0
  data.activationStacks = 0
  data.force = false
  self.manager:SyncSkillStatus(self.id)

  -- 保留 state 到 deactivate 回调完成，供回调清理锚点、特效等运行时实体。
  if wasActivating then
    self._lastDeactivateTime = GetTime()
    self:_Emit("ark_skill_deactivate", {
      fromStatus = prevStatus,
      force = false
    })
  end
  data.state = {}
  self:_Emit("ark_skill_locked", {
    fromStatus = prevStatus
  })
  self:RefreshTag()
end

function SingleSkill:Unlock()
  local data = self.data
  if data.status ~= CONSTANTS.SKILL_STATUS.LOCKED then
    return
  end
  local prevStatus = data.status
  self:SetEnergyRecovering(false, true)
  self:_Emit("ark_skill_unlocked", {
    fromStatus = prevStatus
  })
  self:_Emit("ark_skill_energy_recovering", {
    fromStatus = prevStatus,
    force = false
  })
  self:RefreshTag()
end

function SingleSkill:RefreshTag()
  -- task任务, 第一次prefab是没初始化的
  if self.refreshTagTask ~= nil then
    return
  end
  self.refreshTagTask = self.inst:DoTaskInTime(0, function()
    self.refreshTagTask = nil
    -- 实体可能已移除（如玩家下线/快照迁移临时玩家被 Remove 时 skill 清理触发），跳过
    if not self.inst:IsValid() then
      return
    end
    local levels = self:GetConfigLevels()
    for level in pairs(levels) do
      local builder_tag = common.genArkSkillLevelUpPrefabNameById(self.id, level)
      if level == self.data.level and self.data.status ~= CONSTANTS.SKILL_STATUS.LOCKED then
        self.inst:AddTag(builder_tag)
      else
        self.inst:RemoveTag(builder_tag)
      end
    end
  end)
end

function SingleSkill:GetLevel()
  return self.data.level
end

function SingleSkill:SetLevel(level)
  local maxLevel = self:GetMaxLevel()
  assert(level >= 1 and level <= maxLevel,
    "Invalid skill level: " .. tostring(level) .. ", max level is: " .. tostring(maxLevel))
  local oldLevel = self:GetLevel()
  if oldLevel == level then
    return
  end
  local oldLvl = self:GetLevelConfig()
  local oldEnergyProgress = self.data.energyProgress or 0
  self.data.level = level
  local cfg = self:GetConfig()
  local lvl = self:GetLevelConfig()
  self.data.activationStacks = math.min(self.data.activationStacks, lvl.maxActivationStacks)

  -- energyProgress 是“当前等级 activationEnergy 单位下的进度”，等级变化时不能直接沿用原始数值。
  -- 例如 5 SP/层 → 1 SP/层若保留 4.x，会在下一帧被结算成多层充能。按完成比例换算到新等级。
  if oldLvl ~= nil and oldLvl.activationEnergy ~= nil and oldLvl.activationEnergy > 0
      and lvl.activationEnergy ~= nil and lvl.activationEnergy > 0 then
    local progressRatio = math.max(0, math.min(1, oldEnergyProgress / oldLvl.activationEnergy))
    self.data.energyProgress = progressRatio * lvl.activationEnergy
  else
    self.data.energyProgress = 0
  end

  if self.data.status == CONSTANTS.SKILL_STATUS.ENERGY_RECOVERING then
    if cfg.energyRecoveryMode == CONSTANTS.ENERGY_RECOVERY_MODE.AUTO then
      self.data.tickEnergy = self.data.activationStacks < lvl.maxActivationStacks
      if not self.data.tickEnergy then
        self.data.energyProgress = 0
      end
    else
      self.data.tickEnergy = false
    end
  end
  self:_Emit("ark_skill_level_change", {
    oldLevel = oldLevel,
    newLevel = level
  })
  self.manager:SyncSkillStatus(self.id)
  -- self:SetEnergyRecovering()
  self:RefreshTag()
end

function SingleSkill:AddEnergyProgress(value)
  local data = self.data
  if data.status ~= CONSTANTS.SKILL_STATUS.ENERGY_RECOVERING and data.status ~= CONSTANTS.SKILL_STATUS.BUFFING then
    return 0
  end
  local energyRecoveryMode = self.configPatch.energyRecoveryMode or self:GetBaseConfig().energyRecoveryMode
  local lvl = self:GetLevelConfig()
  if data.activationStacks >= lvl.maxActivationStacks then
    return 0
  end
  local activationEnergy = lvl.activationEnergy or 0
  if activationEnergy <= 0 then
    data.tickEnergy = false
    return 0
  end
  local oldEnergyProgress = data.energyProgress
  local oldActivationStacks = data.activationStacks
  data.energyProgress = data.energyProgress + value
  while data.energyProgress >= activationEnergy do
    data.energyProgress = data.energyProgress - activationEnergy
    data.activationStacks = data.activationStacks + 1
    -- 每次可激活次数 +1 时触发
    self:_Emit("ark_skill_activate_ready", {
      activationStacks = data.activationStacks
    })
    if data.activationStacks >= lvl.maxActivationStacks then
      data.tickEnergy = false
      data.energyProgress = 0
      break
    end
  end
  -- 自动充能模式仅在“整数进度未变化且充能层数也未变化”时跳过同步。
  -- 层数跨阈值（尤其 activationEnergy = 1）时 energyProgress 可能回到同一整数区间，
  -- 若只比较进度会漏掉 activationStacks 的变化，导致客户端永远停在旧层数。
  local skipSync = energyRecoveryMode == CONSTANTS.ENERGY_RECOVERY_MODE.AUTO
      and oldActivationStacks == data.activationStacks
      and math.floor(oldEnergyProgress) == math.floor(data.energyProgress)
  if not skipSync then
    self.manager:SyncSkillStatus(self.id)
  end
  local leftEnergy = data.energyProgress - lvl.activationEnergy
  return leftEnergy
end

function SingleSkill:AddBuffProgress(value)
  local data = self.data
  if data.status ~= CONSTANTS.SKILL_STATUS.BUFFING then
    return 0
  end
  local lvl = self:GetLevelConfig()
  data.buffProgress = data.buffProgress + value
  local leftBuff = data.buffProgress - lvl.buffDuration
  if leftBuff >= 0 then
    data.buffProgress = leftBuff
    self:SetEnergyRecovering()
    data.tickBuff = false
  end
  return leftBuff
end

-- 基础可用性检查：锁定状态 + 充能次数（不涉及目标位置）
function SingleSkill:CanActivateBase(params)
  local data = self.data
  if data.status == CONSTANTS.SKILL_STATUS.LOCKED then
    return false
  end
  if data.activationStacks <= 0 then
    return false
  end
  return true
end

-- 完整激活检查：基础 + ActivateTest（有目标位置，可做实体/范围检查）
function SingleSkill:CanActivate(params)
  if not params then params = {} end
  local can, reason = self:CanActivateBase(params)
  if not can then
    return can, reason
  end
  if self._activateTest then
    return self._activateTest(self.inst, {
      target = params.target,
      targetPos = params.targetPos,
      force = params.force
    })
  end
  return true
end

function SingleSkill:Activate(params)
  -- 处于激活状态跳过
  if self:IsActivating() then
    return true
  end
  self._pendingLoadEffect = nil
  if not params then params = { target = nil, targetPos = nil, force = false } end
  local data = self.data
  data.activationStacks = data.activationStacks - 1
  data.activateCount = data.activateCount + 1
  local lvl = self:GetLevelConfig()
  if lvl.bulletCount then
    data.bulletCount = lvl.bulletCount
  else
    data.buffProgress = 0
  end
  data.force = params.force
  self._lastActivateTime = GetTime()
  if lvl.bulletCount then
    self:SetBulleting()
  else
    self:SetBuffing()
  end
  self:_Emit("ark_skill_activate", params)
  self:_EmitActivateEffect({
    source = "activate",
    target = params.target,
    targetPos = params.targetPos,
  })
  return true
end

function SingleSkill:Recast(params)
  -- 必须处于激活状态才能重铸
  if not self:IsActivating() then
    return false
  end
  if not params then params = { target = nil, targetPos = nil, force = false } end
  self:_Emit("ark_skill_recast", params)
  return true
end

-- 启动选择器前的检查：基础可用性 + ActivateSelectorTest（此时无目标位置）
function SingleSkill:CanSelect(params)
  if not params then params = {} end
  local can, reason = self:CanActivateBase(params)
  if not can then
    return can, reason
  end
  if self._activateSelectorTest then
    return self._activateSelectorTest(self.inst, {
      target = params.target,
      force = params.force
    })
  end
  return true
end

-- 直接激活入口（无选择器技能）：基础 + ActivateTest → 激活
function SingleSkill:TryActivate(params)
  if not params then params = {} end
  local can, reason = self:CanActivate(params)
  if not can then
    if reason then SayAndVoice(self.inst, reason) end
    return false
  end
  return self:Activate(params)
end

-- 启动目标选择器（有选择器技能）：ActivateSelectorTest → BeginSelecting → 确认后 ActivateTest → 激活
function SingleSkill:TrySelect(params)
  if not params then params = {} end
  local cfg = self:GetConfig()
  local selectorId = cfg.targetSelector
  if selectorId == nil then
    return false
  end
  local selector = GetTargetSelector(selectorId)
  if selector == nil then
    return false
  end

  local can, reason = self:CanSelect(params)
  if not can then
    if reason then SayAndVoice(self.inst, reason) end
    return false
  end

  selector:BeginSelecting(self.inst, function(doer, pos, target)
    params.target = target
    params.targetPos = pos
    local canAgain, reasonAgain = self:CanActivate(params)
    if not canAgain then
      if reasonAgain then SayAndVoice(self.inst, reasonAgain) end
      return
    end
    self:Activate(params)
  end)
  return true
end

function SingleSkill:Cancel(skipDebounce)
  if not skipDebounce and self._lastActivateTime ~= nil and GetTime() - self._lastActivateTime < self.cancelDebounceTime then
    return false
  end
  if not self:IsActivating() then
    return false
  end
  self.data.force = false
  self.data.tickBuff = false
  self:SetEnergyRecovering(true)
  return true
end

function SingleSkill:CutBullet(value)
  if value == nil then
    value = 1
  end
  local data = self.data
  data.bulletCount = data.bulletCount - value
  if data.bulletCount < 0 then
    data.bulletCount = 0
  end
  self:_Emit("ark_skill_bullet_cut", {
    cut = value,
    bulletCount = data.bulletCount
  })
  if data.bulletCount == 0 then
    self:SetEnergyRecovering()
  end
  self.manager:SyncSkillStatus(self.id)
end

function SingleSkill:Step(dt)
  local data = self.data
  -- buff 期间不自动时间充能；buff 多余的时间根据充能模式决定是否叠加到能量
  if data.tickBuff then
    local leftBuff = self:AddBuffProgress(dt)
    -- 如果状态流转到了 自动充能，且有剩余时间，则将剩余时间加到能量上
    if leftBuff > 0 and data.tickEnergy then
      self:AddEnergyProgress(leftBuff)
    end
  elseif data.tickEnergy then
    self:AddEnergyProgress(dt)
  end
  if self._cfgOnStep then
    self._cfgOnStep(self, dt)
  end
  -- 临时技能倒计时
  if data.isTemporary and data.limitTimeInitial > 0 then
    local oldRemaining = data.limitRemaining
    data.limitRemaining = math.max(0, data.limitRemaining - dt)
    if math.floor(oldRemaining) ~= math.floor(data.limitRemaining) then
      self.manager:SyncSkillStatus(self.id)
    end
    if data.limitRemaining <= 0 and not self._removingByTimeout then
      self._removingByTimeout = true
      self.inst:DoTaskInTime(0, function()
        self.manager:RemoveSkill(self.id)
      end)
    end
  end
end

function SingleSkill:OnLoad(saved)
  if not saved then
    return
  end
  local stateData = saved.data
  if not stateData then
    return
  end
  if not table.contains(CONSTANTS.SKILL_STATUS, stateData.status) then
    return
  end
  -- prefab 可能已解锁或激活技能，先撤销初始化效果，再应用存档状态。
  if self:IsUnlocked() then
    self:Lock()
  end
  self:_RemoveRestoredEntities()
  self.configPatch = DeserializeConfigPatch(saved.configPatch, self.id)
  self.configPatchString = SerializeConfigPatch(self.configPatch)
  self.data = MergeMaps(self.data, stateData)
  self.data.level = math.min(self.data.level or 1, self:GetMaxLevel())
  self.manager:SyncSkillStatus(self.id)
  self:RefreshTag()
  self._lastActivateTime = nil
  self._lastDeactivateTime = nil
  -- 读档恢复：重新发出 unlocked 生命周期事件，让 WhileUnlocked hook/listener 自动恢复。
  if self:IsUnlocked() then
    self:_Emit("ark_skill_unlocked", { fromStatus = CONSTANTS.SKILL_STATUS.LOCKED, source = "load" })
  end
end

function SingleSkill:Remove()
  if self._removing then
    return
  end
  self._removing = true
  if self.refreshTagTask then
    self.refreshTagTask:Cancel()
    self.refreshTagTask = nil
  end
  self:Cancel(true) -- 清理路径绕过防抖，确保 deactivate 能拿到 state 并清理实体
  self:Lock()
  if self._cfgOnRemove then
    self._cfgOnRemove(self, {})
  end
  self:_CleanupOwnedHooks() -- 兜底：清理所有未释放的 hook
  self.manager:RemoveSkill(self.id)
  -- 兜底：清理读档恢复的实体。
  -- 读档会经历"快照恢复 → SerializeUserSession → Remove"流程，临时玩家 v 恢复的
  -- 实体（如锚点A）若未被 deactivate 移除，此处统一清除，避免与新玩家的实体重复。
  self:_RemoveRestoredEntities()
end

function SingleSkill:_RemoveRestoredEntities()
  if self._restoredEntities then
    for _, ent in ipairs(self._restoredEntities) do
      if ent and ent:IsValid() then
        ent:Remove()
      end
    end
    self._restoredEntities = nil
  end
end

function ArkSkill:_GetCurrentElite()
  local elite = self.inst.components.ark_elite
  return elite and elite.elite or nil
end

function ArkSkill:CanAddSkill(id)
  assert(id, "Skill id is required")
  assert(GetArkSkillConfigById(id), "Config not found for skill id: " .. tostring(id))
  if self.skillsById[id] or self._pendingSkills.skills[id] then
    return false, "SKILL_ALREADY_LEARNED"
  end
  if #self.installedSkills >= self.inst.replica.ark_skill.maxSkillCount then
    return false, "SKILL_MAX_LIMIT"
  end
  return true, nil
end

function ArkSkill:CanUnlockSkill(id)
  assert(id, "Skill id is required")
  assert(GetArkSkillConfigById(id), "Config not found for skill id: " .. tostring(id))

  local profile = self.builtinSkillProfilesById[id]
  if not profile then
    return true, nil
  end

  local currentElite = self:_GetCurrentElite()
  if currentElite == nil or currentElite >= profile.requiredElite then
    return true, nil
  end

  return false, "elite_insufficient"
end

function ArkSkill:_GetBuiltinSkillTargetLevel(id)
  local profile = self.builtinSkillProfilesById[id]
  return builtinProfile.GetTargetLevelByElite(profile, self:_GetCurrentElite())
end

function ArkSkill:_SyncBuiltinSkillState(id)
  local profile = self.builtinSkillProfilesById[id]
  if not profile then
    return
  end

  local skill = self.skillsById[id]
  if not skill then
    return
  end

  local shouldUnlock = self:CanUnlockSkill(id)
  if shouldUnlock then
    if skill.data.status == CONSTANTS.SKILL_STATUS.LOCKED then
      skill:Unlock()
    end
    local targetLevel = self:_GetBuiltinSkillTargetLevel(id)
    if targetLevel ~= nil and skill:GetLevel() ~= targetLevel then
      skill:SetLevel(math.min(targetLevel, skill:GetMaxLevel()))
    end
  end
end

function ArkSkill:_SyncBuiltinSkills()
  for id in pairs(self.builtinSkillProfilesById) do
    self:_SyncBuiltinSkillState(id)
  end
end

function ArkSkill:DeclareBuiltin(id, profile)
  assert(id, "Skill id is required")
  assert(GetArkSkillConfigById(id), "Config not found for skill id: " .. tostring(id))

  self.builtinSkillProfilesById[id] = builtinProfile.NormalizeProfile(profile, { keepSlot = true })
  self:_SyncBuiltinSkillState(id)
end

function ArkSkill:GetBuiltinSkillProfile(id)
  return self.builtinSkillProfilesById[id]
end

-- 内部核心：创建并接入 SingleSkill，返回新建的 skill 对象
function ArkSkill:_InstallSkill(id)
  local skill = SingleSkill(self, id)
  self.skillsById[id] = skill
  table.insert(self.installedSkills, id)
  self.inst:StartUpdatingComponent(self)
  self.inst:AddTag(common.genArkSkillInstalledTagById(id))
  self.inst.replica.ark_skill:AddSkill(id)
  self:SyncSkillStatus(id)
  if skill._cfgOnInstall then
    skill._cfgOnInstall(skill, {})
  end
  return skill
end

-- OnLoad 读档恢复路径专用：会触发 OnInstall，但不触发 OnAdd 回调和 ark_skill_added 事件
-- 用 pcall 防御存档中记录的技能 id 已被 mod 移除的情况
function ArkSkill:_RestoreSkill(id)
  if self.skillsById[id] then
    -- prefab 已预装的技能也要恢复安装目录，供下一次 OnSave 使用。
    if not table.contains(self.installedSkills, id) then
      table.insert(self.installedSkills, id)
    end
    return self.skillsById[id]
  end
  local ok = pcall(GetArkSkillConfigById, id)
  if not ok then
    ArkLogger:Warn("Ark skill config not found, defer restore: " .. tostring(id))
    return
  end
  if #self.installedSkills >= self.inst.replica.ark_skill.maxSkillCount then
    return
  end
  return self:_InstallSkill(id)
end

function ArkSkill:_LoadSkillData(skill, saved)
  saved = utils.cloneTable(saved)
  skill:OnLoad(saved)
  -- 玩家快照可能在 LoadPostPass 前重存，实体与 cfg 必须同步恢复。
  DeserializeState(skill.data.state, skill)
  if skill._cfgOnLoad then
    skill._cfgOnLoad(skill, saved.cfg or {})
  end
  skill._pendingLoadEffect = skill:IsActivating()
end

function ArkSkill:_RestorePendingSkills()
  if self._loadingSkills or self._cleaningSkills or self._restoringPendingSkills then
    return
  end
  self._restoringPendingSkills = true
  local pending = self._pendingSkills
  -- OnInstall 可以卸载当前技能或取消其他待恢复项，按快照遍历并按 ID 清理。
  for _, id in ipairs(utils.cloneTable(pending.installedSkills)) do
    if self._cleaningSkills or #self.installedSkills >= self.inst.replica.ark_skill.maxSkillCount then
      break
    end
    local saved = pending.skills[id]
    local skill = saved and self:_RestoreSkill(id)
    if skill and not self._cleaningSkills and self.skillsById[id] == skill and pending.skills[id] == saved then
      table.removearrayvalue(pending.installedSkills, id)
      pending.skills[id] = nil
      self:_LoadSkillData(skill, saved)
      self:_SyncBuiltinSkillState(id)
      if skill._pendingLoadEffect and not self._cleaningSkills then
        self.inst:DoTaskInTime(0, function()
          if self.skillsById[id] == skill then
            self:LoadPostPass(nil, { skills = { [id] = true } })
          end
        end)
      end
    end
  end
  self._restoringPendingSkills = nil
end

function ArkSkill:AddSkill(id, limitTime)
  assert(id, "Skill id is required")
  assert(GetArkSkillConfigById(id), "Config not found for skill id: " .. tostring(id))
  if self.skillsById[id] or self._pendingSkills.skills[id] then
    ArkLogger:Warn("Ark skill already exists for id: " .. tostring(id))
    return nil, "SKILL_ALREADY_LEARNED"
  end
  local maxSkillCount = self.inst.replica.ark_skill.maxSkillCount
  if #self.installedSkills >= maxSkillCount then
    ArkLogger:Warn("Ark skill limit reached: " .. tostring(maxSkillCount))
    return nil, "SKILL_MAX_LIMIT"
  end
  local skill = self:_InstallSkill(id)
  if limitTime ~= nil then
    skill.data.isTemporary = true
    skill.data.limitTimeInitial = limitTime
    skill.data.limitRemaining = limitTime
    self:SyncSkillStatus(id)
  end
  if skill._cfgOnAdd then
    skill._cfgOnAdd(skill, {})
  end
  self:_SyncBuiltinSkillState(id)
  self.inst:PushEvent("ark_skill_added", { id = id })
  return skill
end

function ArkSkill:RemoveSkill(id)
  self._pendingSkills.skills[id] = nil
  table.removearrayvalue(self._pendingSkills.installedSkills, id)
  local skill = self.skillsById[id]
  if not skill then
    self:_RestorePendingSkills()
    return
  end
  if not skill._removing then
    skill:Remove()
    -- Remove 内部会回调本方法完成卸载；外层调用检测到已卸载后直接返回。
    if self.skillsById[id] ~= skill then
      return
    end
  end
  self.inst:RemoveTag(common.genArkSkillInstalledTagById(id))
  if not self._removingEntity then
    self.inst.replica.ark_skill:RemoveSkill(id)
  end
  self.skillsById[id] = nil
  table.removearrayvalue(self.installedSkills, id)
  if #self.installedSkills == 0 then
    self.inst:StopUpdatingComponent(self)
  end
  self.inst:PushEvent("ark_skill_status_changed", { skillId = id, removed = true })
  self:_RestorePendingSkills()
end

-- 便捷的几个方法（by-id）
function ArkSkill:GetSkill(id)
  return self.skillsById[id]
end

function ArkSkill:GetSkillLastActivateTime(id)
  local skill = self:GetSkill(id)
  return skill and skill:GetLastActivateTime() or nil
end

function ArkSkill:GetSkillLastDeactivateTime(id)
  local skill = self:GetSkill(id)
  return skill and skill:GetLastDeactivateTime() or nil
end

-- 获取全部技能
function ArkSkill:GetAllSkills()
  local res = {}
  for _, value in pairs(self.skillsById) do
    table.insert(res, value)
  end
  return res
end

function ArkSkill:SyncSkillStatus(id)
  local s = self:GetSkill(id)
  if not s then
    return
  end
  local data = {
    skillId = id,
    id = id,
    status = s.data.status,
    level = s.data.level,
    energyProgress = s.data.energyProgress,
    buffProgress = s.data.buffProgress,
    bulletCount = s.data.bulletCount,
    activationStacks = s.data.activationStacks,
    configPatch = s:GetConfigPatchString(),
    isTemporary = s.data.isTemporary and 1 or 0,
    limitTimeInitial = s.data.limitTimeInitial or 0,
    limitRemaining = s.data.limitRemaining or 0,
  }
  if not self._removingEntity then
    self.inst.replica.ark_skill:SyncSkillStatus(id, data)
  end
  -- 对外提供运行态；实体销毁期间仍保留生命周期事件。
  self.inst:PushEvent("ark_skill_status_changed", data)
end

function ArkSkill:OnUpdate(dt)
  for _, s in pairs(self.skillsById) do
    if s and s.Step then
      s:Step(dt)
    end
  end
end

function ArkSkill:OnSave()
  local data = {
    installedSkills = {},
    skills = {}
  }
  local refs = {}
  for _, id in ipairs(self.installedSkills) do
    local skill = self.skillsById[id]
    if skill then
      table.insert(data.installedSkills, id)
      local savedSkill = {
        data = CopySaveData(skill.data),
        configPatch = skill:GetConfigPatchString() ~= "" and skill:GetConfigPatchString() or nil,
        cfg = nil,
      }
      -- state 中的实体内联为 { _ark_entity_save = record }（GetSaveRecord 嵌套存档），
      -- state 本身自包含、可序列化；实体在 OnLoad 时同步 SpawnSaveRecord 恢复
      if savedSkill.data.state then
        savedSkill.data.state = SerializeState(savedSkill.data.state, refs)
      end
      if skill._cfgOnSave then
        local cfgData = {}
        cfgData = skill._cfgOnSave(skill, cfgData) or cfgData
        savedSkill.cfg = next(cfgData) and cfgData or nil
      end
      data.skills[id] = savedSkill
    end
  end
  for _, id in ipairs(self._pendingSkills.installedSkills) do
    if not data.skills[id] then
      table.insert(data.installedSkills, id)
      data.skills[id] = utils.cloneTable(self._pendingSkills.skills[id])
    end
  end
  return data, refs
end

function ArkSkill:OnLoad(data)
  if not data or self._cleaningSkills then
    return
  end
  self._loadingSkills = true
  -- 第一步：恢复技能插槽（会触发 OnInstall，但不触发 OnAdd/ark_skill_added，避免 elite 等组件重置存档数据）
  if data.installedSkills then
    for _, id in ipairs(data.installedSkills) do
      if self:_RestoreSkill(id) then
        self._pendingSkills.skills[id] = nil
        table.removearrayvalue(self._pendingSkills.installedSkills, id)
      else
        if not table.contains(self._pendingSkills.installedSkills, id) then
          table.insert(self._pendingSkills.installedSkills, id)
        end
        self._pendingSkills.skills[id] = utils.cloneTable(data.skills and data.skills[id] or {})
      end
    end
  end
  -- 第二步：恢复各技能的运行态数据
  if data.skills then
    for id, skillData in pairs(data.skills) do
      local s = self.skillsById[id]
      if s then
        self:_LoadSkillData(s, skillData)
      end
    end
  end
  self:_SyncBuiltinSkills()
  self._loadingSkills = nil
  self:_RestorePendingSkills()
  if self.inst:HasTag("player") and not self._cleaningSkills then
    self.inst:DoTaskInTime(0, function()
      self:LoadPostPass(Ents, data)
    end)
  end
end

function ArkSkill:LoadPostPass(newents, data)
  if self._cleaningSkills or not data or not data.skills then
    return
  end
  for id, _ in pairs(data.skills) do
    local s = self.skillsById[id]
    -- 实体与 cfg 已在 OnLoad 同步恢复，这里只在读档后补触发激活效果（缓冲一轮，等实体/世界稳定）
    if s and s._pendingLoadEffect then
      s._pendingLoadEffect = nil
      if s:IsActivating() then
        s:_EmitActivateEffect({ source = "load" })
      end
    end
  end
end

-- 清理所有技能（含读档恢复的实体）。
-- OnPreRemoveFromEntity（组件被 RemoveComponent 移除，ItemPackage entityscript_extension 调用）
-- 与 OnRemoveEntity（实体被 Remove 移除，EntityScript:Remove 调用，如玩家下线/快照迁移临时玩家）
-- 共用本清理，保证任何路径都释放技能及被接管的实体。
function ArkSkill:_CleanupSkills()
  self._cleaningSkills = true
  self.inst:RemoveEventCallback("ark_elite_changed", self._onBuiltinEliteChanged)
  -- RemoveSkill 会修改 skillsById/installedSkills，先复制快照避免 pairs 遍历跳项。
  local skills = {}
  for _, s in pairs(self.skillsById) do
    table.insert(skills, s)
  end
  for _, s in ipairs(skills) do
    if s then
      s:Remove()
    end
  end
end

function ArkSkill:OnPreRemoveFromEntity()
  self:_CleanupSkills()
end

function ArkSkill:OnRemoveEntity()
  -- onremove 已先让 NetState 脱离 classified，销毁清理不再写入 replica。
  self._removingEntity = true
  self:_CleanupSkills()
end

-- ── Hook 系统（ArkSkill manager 层） ─────────────────────────────────────────
-- SingleSkill 基础设施由共享模块注入：
-- _InitItemBase / _AddCallback / _RemoveCallback / HookFunction / UnhookFunction /
-- ListenForEvent / RemoveEventCallback / _CleanupOwnedHooks
hooks.InstallItemBase(SingleSkill)

return ArkSkill
