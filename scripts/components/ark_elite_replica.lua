local EXP_CONFIG = require("ark_constants").EXP_CONFIG

local SafeCallArkExtendUI = GenSafeCall(function (inst)
  return inst and inst.HUD and inst.HUD.controls and inst.HUD.controls.arkExtendUi or nil
end)
local SafeCallArkEliteUI = GenSafeCall(function (inst)
  return SafeCallArkExtendUI(inst).elite
end)
local SafeCallArkExpBarUI = GenSafeCall(function (inst)
  return SafeCallArkExtendUI(inst).expBar
end)
local ArkElite = Class(function(self, inst)
  self.inst = inst

  -- NetState 使用预定义的 "ark_elite" schema
  -- 注意：levelUpExp 不再通过网络同步，改为本地计算
  self.state = NetState(self.inst, "ark_elite")
  self.state:Attach(self.inst)

  if not TheNet:IsDedicated() then
    SafeCallArkExtendUI(self.inst):SetupElite()
    -- 监听核心字段变化，驱动 ArkEliteUI（包括多级连升与减速逻辑）
    self.state:Watch("potential", function (state)
      ArkLogger:Debug("ark_elite_replica Watch potential", state.potential)
      SafeCallArkEliteUI(self.inst):SetPotential(state.potential)
    end)
    -- 等级交给 expBar 动画处理
    local force = true
    self.state:Watch({"elite", "level", "currentExp"}, function (state)
      SafeCallArkEliteUI(self.inst):SetElite(state.elite)
      SafeCallArkExpBarUI(self.inst):SetRealData(state.elite, state.level, state.currentExp, force)
      force = false
    end)
  end
end)

-- 计算下一级所需经验：不走网络，直接根据当前（或指定）等级计算
function ArkElite:GetLevelUpExp(level)
  local elite = self.state.elite or 1
  local lvl = level or self.state.level or 1
  local need = EXP_CONFIG.exp[elite] and EXP_CONFIG.exp[elite][lvl] and EXP_CONFIG.exp[elite][lvl][1] or 1
  return need
end

-- 是否已达当前精英化阶段的封顶等级
function ArkElite:IsAtLevelCap()
  return self.state.level >= self:GetLevelCap()
end

-- 当前精英化阶段的封顶等级
function ArkElite:GetLevelCap()
  local elite = self.state.elite or 1
  local rarity = self.state.rarity
  -- rarity 可能是 0 或 nil，都视为无效，默认 1
  if not rarity or rarity < 1 then
    rarity = 1
  end
  return EXP_CONFIG.maxLevel[rarity] and EXP_CONFIG.maxLevel[rarity][elite] or 1
end
return ArkElite

