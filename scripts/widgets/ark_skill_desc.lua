local Widget = require "widgets/widget"
local Image = require "widgets/image"
local Text = require "widgets/text"
local BorderWidget = require "widgets/border_widget"
local CONSTANTS = require "ark_constants"
local TextButton = require "widgets/textbutton"

local PADDING = 24
local TAG_PADDING = 4

local ENERGY_RECOVERY_MODE_TO_TAG_BG_TEX = {
  [CONSTANTS.ENERGY_RECOVERY_MODE.AUTO] = "skill_desc_bg1.tex",
  [CONSTANTS.ENERGY_RECOVERY_MODE.DEFENSIVE] = "skill_desc_bg3.tex",
  [CONSTANTS.ENERGY_RECOVERY_MODE.ATTACK] = "skill_desc_bg3.tex",
}

local function GetEnergyRecoveryTagBgTex(energyRecoveryMode)
  return ENERGY_RECOVERY_MODE_TO_TAG_BG_TEX[energyRecoveryMode] or "skill_desc_bg1.tex"
end

local function ClearWidgetChildren(widget)
  local children = widget:GetChildren()
  for _, child in pairs(children) do
    widget:RemoveChild(child)
    child:Hide()
    child:Kill()
  end
end

local ArkSkillDescText = Class(Widget, function(self, text, maxWidth)
  Widget._ctor(self, "ArkSkillDescText")
  self.h = 0
  self.w = 0
  self.maxWidth = maxWidth or 400
  local fontSize = 32
  local maxLines = 20
  local lineHeight = fontSize * 1.0

  local textWidget = self:AddChild(Text(FALLBACK_FONT_FULL, fontSize, ""))
  local numLines = textWidget:SetMultilineTruncatedString(
    text or "",
    maxLines,
    self.maxWidth,
    nil,
    true,
    true,
    fontSize
  )

  numLines = math.max(1, numLines or 1)
  self.h = numLines * lineHeight
  self.w = self.maxWidth

  textWidget:SetRegionSize(self.maxWidth, self.h)
  textWidget:SetHAlign(ANCHOR_LEFT)
  textWidget:SetVAlign(ANCHOR_TOP)
  textWidget:SetPosition(0, -self.h / 2, 0)
end)

function ArkSkillDescText:GetSize()
  return self.maxWidth, self.h
end

local ArkSkillDescTag = Class(Widget, function(self, cfg) 
  Widget._ctor(self, "ArkSkillDescTag")
  self.size = {80, 20}
  self.fontSize = 28
  -- 统一tag图标尺寸（不再区分大小）
  self.iconSize = {18, 18}
  self.gap = 5
  self:AddChild(Image(cfg.bg.atlas, cfg.bg.tex)):SetSize(self.size)
  
  local icon
  if cfg.icon then
    icon = self:AddChild(Image(cfg.icon.atlas, cfg.icon.tex))
    icon:SetSize(self.iconSize)
  end
  
  local text = self:AddChild(Text(FALLBACK_FONT_FULL, self.fontSize, cfg.text))
  local textW, textH = text:GetRegionSize()
  
  -- 计算icon和text的总宽度
  local totalWidth = textW
  if icon then
    totalWidth = totalWidth + self.iconSize[1] + self.gap
  end

  -- 设置位置
  local startX = -totalWidth / 2
  if icon then
    icon:SetPosition(startX + self.iconSize[1] / 2, 0, 0)
    startX = startX + self.iconSize[1] + self.gap
  end
  text:SetPosition(startX + textW / 2, 0, 0)
end)

function ArkSkillDescTag:GetSize()
  return self.size[1], self.size[2]
end


local ArkSkillDesc = Class(Widget, function(self, owner, descConfig, id)
  Widget._ctor(self, "ArkSkillDesc")
  self.owner = owner
  self.id = id
  self.size = {400, 0}
  self:RefreshConfig(descConfig)
end)

function ArkSkillDesc:RefreshConfig(descConfig)
  self.descConfig = descConfig
  self:_CancelHotkeyCapture()

  self.hotKeyText = nil
  self.hotKeyButton = nil
  self.cancelHotkeyButton = nil
  self.size = {400, 0}
  ClearWidgetChildren(self)

  local bg = self:AddChild(BorderWidget(self.size[1], 0, {
    borderWidth = 2,
    borderColor = { 0.45, 0.45, 0.45, 0.9 },
    backgroundColor = { 0.23, 0.23, 0.23, 0.7 },
  }))
  local leftOffset = -self.size[1] / 2 + PADDING
  local topOffset = -PADDING

  local skillName = self:AddChild(Text(FALLBACK_FONT_FULL, 40, descConfig.name))
  local skillNameSizeX, skillNameSizeY = skillName:GetRegionSize()
  skillName:SetPosition(leftOffset + skillNameSizeX / 2, topOffset - skillNameSizeY / 2, 0)
  topOffset = topOffset - skillNameSizeY

  topOffset = topOffset - PADDING
  local tagLeftOffset = leftOffset
  local tags = {}
  if descConfig.activationMode == CONSTANTS.ACTIVATION_MODE.PASSIVE then
    tags = {
      {
        bg = { atlas = "images/ark_skill.xml", tex = "skill_desc_bg4.tex" },
        text = STRINGS.UI.ARK_SKILL.ACTIVATION_MODE.PASSIVE,
      },
    }
  else
    local tagEnergyBgTex = GetEnergyRecoveryTagBgTex(descConfig.energyRecoveryMode)
    tags = {
      {
        bg = { atlas = "images/ark_skill.xml", tex = tagEnergyBgTex },
        text = STRINGS.UI.ARK_SKILL.ENERGY_RECOVERY_MODE[string.upper(descConfig.energyRecoveryMode)],
      },
      {
        bg = { atlas = "images/ark_skill.xml", tex = "skill_desc_bg2.tex" },
        text = STRINGS.UI.ARK_SKILL.ACTIVATION_MODE[string.upper(descConfig.activationMode)],
      },
      {
        bg = { atlas = "images/ark_skill.xml", tex = "skill_desc_bg4.tex" },
        icon = { atlas = "images/ark_skill.xml", tex = "skill_desc_icon_energy.tex" },
        text = tostring(descConfig.activationEnergy),
      },
    }

    if descConfig.buffDuration then
      table.insert(tags, {
        bg = { atlas = "images/ark_skill.xml", tex = "skill_desc_bg6.tex" },
        icon = { atlas = "images/ark_skill.xml", tex = "skill_desc_icon_clock.tex" },
        text = tostring(descConfig.buffDuration) .. STRINGS.UI.ARK_SKILL.SECONDS,
      })
    end
  end

  for _, tagCfg in ipairs(tags) do
    local tag = self:AddChild(ArkSkillDescTag(tagCfg))
    local tagW = select(1, tag:GetSize())
    tag:SetPosition(tagLeftOffset + tagW / 2, topOffset, 0)
    tagLeftOffset = tagLeftOffset + tagW + TAG_PADDING
  end

  topOffset = topOffset - PADDING

  -- level desc 为空时回退到 config 层 desc（多个 level 可共用同一 desc/函数）
  local levelDesc = descConfig.levelDesc
  if levelDesc == nil or levelDesc == '' then
    levelDesc = descConfig.desc
  end
  local desc = descConfig.locked and descConfig.lockedDesc or levelDesc
  if desc then
    local skillReplica = self.owner ~= nil and self.owner.replica ~= nil and self.owner.replica.ark_skill or nil
    desc = FunctionOrValue(desc, skillReplica and skillReplica:GetSkill(self.id) or nil)
    local descText = self:AddChild(ArkSkillDescText(desc, self.size[1] - PADDING * 2))
    local _, descTextSizeH = descText:GetSize()
    descText:SetPosition(0, topOffset, 0)
    topOffset = topOffset - descTextSizeH
  end

  topOffset = topOffset - PADDING
  local foot = self:AddChild(Widget("foot"))
  foot:SetPosition(0, topOffset, 0)
  local levelString = "LV: " .. (STRINGS.UI.ARK_SKILL.LEVEL[descConfig.level] or tostring(descConfig.level))
  local levelText = foot:AddChild(Text(FALLBACK_FONT_FULL, 32, levelString))
  local levelTextSizeX, levelTextSizeY = levelText:GetRegionSize()
  levelText:SetPosition(leftOffset + levelTextSizeX / 2, 0, 0)
  topOffset = topOffset - levelTextSizeY

  if descConfig.activationMode == CONSTANTS.ACTIVATION_MODE.MANUAL then
    local rightEdge = self.size[1] / 2 - PADDING
    local gap = 8
    local btnGap = 2

    -- [Reset] button (rightmost)
    local hotKeyResetButton = foot:AddChild(TextButton("hotkeyReset"))
    hotKeyResetButton:SetTextSize(32)
    hotKeyResetButton:SetText("[" .. STRINGS.UI.ARK_SKILL.RESET .. "]")
    hotKeyResetButton:SetFont(FALLBACK_FONT_FULL)
    local resetW, _ = hotKeyResetButton:GetSize()
    hotKeyResetButton:SetPosition(rightEdge - resetW / 2, 0, 0)
    hotKeyResetButton:SetOnClick(function()
      ThePlayer.replica.ark_skill:RestoreDefaultHotkey(self.id)
      self:RefreshHotKey()
    end)

    -- [Setting] / [Cancel] button (middle)
    local hotKeyButton = foot:AddChild(TextButton("hotkeySetting"))
    self.hotKeyButton = hotKeyButton
    hotKeyButton:SetTextSize(32)
    hotKeyButton:SetText("[" .. STRINGS.UI.ARK_SKILL.SETTING .. "]")
    hotKeyButton:SetFont(FALLBACK_FONT_FULL)
    local settingW, _ = hotKeyButton:GetSize()
    hotKeyButton:SetPosition(rightEdge - resetW - btnGap - settingW / 2, 0, 0)
    hotKeyButton:SetOnClick(function()
      self:SettingHotKey()
    end)

    local cancelHotkeyButton = foot:AddChild(TextButton("cancelHotkey"))
    self.cancelHotkeyButton = cancelHotkeyButton
    cancelHotkeyButton:SetTextSize(32)
    cancelHotkeyButton:SetText("[" .. STRINGS.UI.ARK_SKILL.CANCEL .. "]")
    cancelHotkeyButton:SetFont(FALLBACK_FONT_FULL)
    local cancelW, _ = cancelHotkeyButton:GetSize()
    cancelHotkeyButton:SetPosition(rightEdge - resetW - btnGap - cancelW / 2, 0, 0)
    cancelHotkeyButton:SetOnClick(function()
      self:CancelSettingHotKey()
    end)
    cancelHotkeyButton:Hide()

    -- Save button group left edge for adaptive positioning in RefreshHotKey
    self._btnGroupLeft = rightEdge - resetW - btnGap - settingW

    -- HotKey text (leftmost) -- position calculated adaptively in RefreshHotKey
    local hotKeyText = foot:AddChild(Text(FALLBACK_FONT_FULL, 32))
    self.hotKeyText = hotKeyText
    self:RefreshHotKey()
  end

  -- 临时技能：剩余时间 + 卸载按钮
  if descConfig.isTemporary then
    topOffset = topOffset - PADDING
    local tempFoot = self:AddChild(Widget("tempFoot"))
    tempFoot:SetPosition(0, topOffset, 0)

    local timeStr
    if (descConfig.limitTimeInitial or 0) > 0 then
      local remainingDays = (descConfig.limitRemaining or 0) / (8 * 60)
      timeStr = string.format("%.1f", remainingDays) .. STRINGS.UI.ARK_SKILL.DAYS
    else
      timeStr = STRINGS.UI.ARK_SKILL.UNLIMITED
    end
    local timeLabel = string.format(STRINGS.UI.ARK_SKILL.REMAINING_TIME_FMT, timeStr)
    local timeText = tempFoot:AddChild(Text(FALLBACK_FONT_FULL, 32, timeLabel))
    local timeTextW, timeTextH = timeText:GetRegionSize()
    timeText:SetPosition(leftOffset + timeTextW / 2, 0, 0)

    local uninstallBtn = tempFoot:AddChild(TextButton("uninstall"))
    uninstallBtn:SetTextSize(32)
    uninstallBtn:SetText("[" .. STRINGS.UI.ARK_SKILL.UNINSTALL .. "]")
    uninstallBtn:SetFont(FALLBACK_FONT_FULL)
    local uninstallBtnW, _ = uninstallBtn:GetSize()
    uninstallBtn:SetPosition(self.size[1] / 2 - uninstallBtnW / 2 - 18, 0, 0)
    local _skillId = self.id
    uninstallBtn:SetOnClick(function()
      if ThePlayer and ThePlayer.replica and ThePlayer.replica.ark_skill then
        ThePlayer.replica.ark_skill:UninstallSkill(_skillId)
      end
    end)

    topOffset = topOffset - timeTextH
  end

  self.size[2] = self.size[2] - topOffset
  bg:SetSize(self.size)
  bg:SetPosition(0, -self.size[2] / 2, 0)
end

function ArkSkillDesc:RefreshHotKey()
  if self.hotKeyText == nil then
    return
  end
  local replica = self.owner ~= nil and self.owner.replica ~= nil and self.owner.replica.ark_skill or nil
  local hotkey = replica and replica:GetHotkey(self.id)
  local hotKeyString = nil
  if hotkey ~= nil then
    hotKeyString = (STRINGS.UI.CONTROLSSCREEN.INPUTS[1] and STRINGS.UI.CONTROLSSCREEN.INPUTS[1][hotkey]) or tostring(hotkey)
  else
    hotKeyString = STRINGS.UI.ARK_SKILL.NONE
  end
  self.hotKeyText:SetString(STRINGS.UI.ARK_SKILL.HOT_KEY .. ": " .. hotKeyString)
  -- Adaptive positioning: right-align hotKeyText next to the button group
  if self._btnGroupLeft then
    local gap = 8
    local textW, _ = self.hotKeyText:GetRegionSize()
    self.hotKeyText:SetPosition(self._btnGroupLeft - gap - textW / 2, 0, 0)
  end

  local manager = hotkey ~= nil and GetHotKeyManager(self.owner)
  local isDuplicate = manager and manager:GetHotkeyHandlerCount(hotkey) > 1
  if isDuplicate then
    self.hotKeyText:SetColour(1, 0.2, 0.2, 1)
  else
    self.hotKeyText:SetColour(1, 1, 1, 1)
  end
end


function ArkSkillDesc:SettingHotKey()
  local manager = GetHotKeyManager(self.owner)
  if manager == nil then return end
  self:_CancelHotkeyCapture()
  self.cancelHotkeyButton:Show()
  self.hotKeyButton:Hide()
  self.hotKeyText:SetString(STRINGS.UI.ARK_SKILL.PRESS_ANY_KEY)
  self._onKey = function(key, down)
    if down then
      -- 不检查冲突, 注册为新的按键
      self.owner.replica.ark_skill:SetHotkey(self.id, key)
      self:RefreshHotKey()
      self.cancelHotkeyButton:Hide()
      self.hotKeyButton:Show()
      self._hotkeyManager = nil
      self._onKey = nil
      return true -- 返回true表示消费事件并移除监听器
    end
  end
  self._hotkeyManager = manager
  manager:ListenOnce(self._onKey)
end

function ArkSkillDesc:_CancelHotkeyCapture()
  if self._hotkeyManager then
    self._hotkeyManager:CancelListenOnce(self._onKey)
    self._hotkeyManager = nil
    self._onKey = nil
  end
end

function ArkSkillDesc:CancelSettingHotKey()
  self.cancelHotkeyButton:Hide()
  self.hotKeyButton:Show()
  self:_CancelHotkeyCapture()
  self:RefreshHotKey()
end

function ArkSkillDesc:GetSize()
  return Vector3(self.size[1], self.size[2], 0)
end

function ArkSkillDesc:Kill()
  self:_CancelHotkeyCapture()
  -- 调用基类的 Kill 方法
  ArkSkillDesc._base.Kill(self)
end

return ArkSkillDesc
