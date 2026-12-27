-- [Wiki / 文档编排说明] 面向 Wiki 维护者与自动文档整理工具的官方编排指引见项目根目录 WIKI_GUIDE.md
GLOBAL.setmetatable(env, {
  __index = function(t, k) return GLOBAL.rawget(GLOBAL, k) end
})

-- Install native crash reporting before other Nexus modules load.
modimport('modmain/ark_crash_report')

PrefabFiles = { "ark_item", "ark_workshop", 'ark_training_room',
  'ark_portable_supply', 'ark_portable_supply_range', 'ark_supply_charge_number', "area_target_selector", "map_target_selector", "ark_reticules", "sympathetic_pendant", "sympathetic_pendant_light", "ark_buff",
  "armor_construct", 'ark_craft_callback', 'ark_lambda_command_center', 'ark_lambda_fx', 'ark_duck_lord', 'ark_gopnik',
  'ark_pocket', 'ark_skadi_doll' }

Assets = {
  Asset("SHADER", "shaders/border_radius.ksh"),
  Asset("ATLAS", "images/ark_workshop.xml"),
  Asset("ATLAS", "images/ark_workshop_prototyper.xml"),
  Asset("ATLAS", "images/ark_crafting_menu_icons.xml"),
  Asset("ATLAS", "images/ark_skill.xml"),
  Asset("ATLAS", "images/ark_training_room.xml"),
  Asset("ATLAS", "images/inventoryimages/ark_lambda_command_center.xml"),
  Asset("ATLAS", "images/ark_training_room_prototyper.xml"),
  Asset("ATLAS", "images/map_icons/ark_training_room.xml"),
  Asset("ATLAS", "images/ark_duck_lord_prototyper.xml"),
  Asset("ATLAS", "images/map_icons/ark_duck_lord.xml"),
  Asset("ATLAS", "images/ark_gopnik_icon.xml"),
  Asset("ATLAS", "images/map_icons/ark_gopnik.xml"),
  Asset("ATLAS", "images/emoticon_btn.xml"),
  Asset("ATLAS", "images/ark_emoticon.xml"),
  Asset("ATLAS", "images/ark_elite.xml"),
  Asset("ATLAS", "images/inventoryimages/sympathetic_pendants.xml"),
  Asset("ANIM", "anim/ark_fly.zip"),
  Asset("ANIM", "anim/ark_reticules.zip"),
  Asset("SOUNDPACKAGE", "sound/ark_item.fev"),
  Asset("FILE", "sound/ark_item.fsb"),
  Asset("SOUNDPACKAGE", "sound/ark_lambda.fev"),
  Asset("FILE", "sound/ark_lambda.fsb"),
  Asset("SOUNDPACKAGE", "sound/ark_duck_lord.fev"),
  Asset("FILE", "sound/ark_duck_lord.fsb"),
  Asset("SOUNDPACKAGE", "sound/ark_gopnik.fev"),
  Asset("FILE", "sound/ark_gopnik.fsb"),
  Asset("SOUNDPACKAGE", "sound/ark_skadi_doll.fev"),
  Asset("FILE", "sound/ark_skadi_doll.fsb"),
  Asset("ATLAS", "images/inventoryimages/ark_pocket.xml"),
  Asset("IMAGE", "images/inventoryimages/ark_pocket.tex"),
  Asset("ATLAS", "images/inventoryimages/ark_skadi_doll.xml"),
  Asset("IMAGE", "images/inventoryimages/ark_skadi_doll.tex"),
}

AddMinimapAtlas("images/map_icons/ark_duck_lord.xml")
AddMinimapAtlas("images/map_icons/ark_gopnik.xml")
AddMinimapAtlas("images/inventoryimages/ark_pocket.xml")

AddReplicableComponent("ark_skill")
AddReplicableComponent("ark_currency")
AddReplicableComponent("ark_elite")
AddReplicableComponent("ark_buff_icon")
AddReplicableComponent("ark_talent")
AddReplicableComponent("ark_flyer")

TUNING.ARK_CONFIG = {}

-- 阻止滚轮缩放游戏视角，仅让面板滚动生效
function GLOBAL.PreventScrollZoom()
  if ThePlayer and ThePlayer.components.playercontroller then
    local currentTime = GetStaticTime()
    ThePlayer.components.playercontroller.lastzoomtime = currentTime
  end
end

-- 加载日志
-- 导出全局变量ArkLogger
modimport('scripts/ark_logger')
ArkLogger:DeclareLogger('INFO', 'ARK-ITEM')
-- ArkUpValue
modimport('modmain/ark_upvalue')
-- tools
modimport('modmain/ark_tools')
-- 加载符号
modimport('modmain/symbol')
-- 函数 Hook 工具（依赖 Symbol，早于其他扩展加载）
modimport('modmain/ark_function_hook')
-- 自定义配方材料注册系统（依赖 ArkHookFunction）
modimport('modmain/ark_character_ingredient')
-- 加载 NetState
modimport('modmain/net_state')
-- 加载安全调用
modimport('modmain/safe_call')
-- 导出全局变量MergePOFile
-- 加载语言
modimport('modmain/ark_i18n')

-- 加载语言 (auto: 跟随玩家游戏语言, 仅加载对应一份 PO)
RegisterPOFile('auto', {
    zh = 'languages/ark_chinese_s.po',
    en = 'languages/ark_english.po',
})
-- 加载热键管理器
modimport('modmain/ark_hotkey')
-- 加载属性修改器安装器
modimport('modmain/modifier_installer')
-- 加载属性修改器实现
modimport('modmain/modifier_implement')
-- 脚本扩展
modimport('modmain/entityscript_extension')
-- 事件回调优先级
modimport('modmain/priority_event_callback')
-- 目标选择器框架（类 + 注册表 + 装配）
modimport('modmain/target_selector')
-- 武器扩展
modimport('modmain/combat_extension')
-- 护甲扩展
modimport('modmain/armor_extension')
-- 控制定义注册
modimport('modmain/control_definition')
-- 飞行组件
modimport('modmain/ark_flyer')
-- 强化组件
modimport('modmain/enhanceable')
-- 活fx
modimport('modmain/ark_alive_fx')
-- 特效生成器
modimport('modmain/ark_make_fx')
-- reticule aoe
modimport('modmain/ark_reticuleaoe')
-- buff生成器
modimport('modmain/ark_make_buff')
-- badge 管理
modimport('modmain/ark_badge')
-- 选人界面动态大立绘（保留原 Image）
modimport('modmain/ark_bigportrait')
-- widget 扩展
modimport('modmain/widget_extension')
-- 聊天表情
modimport('modmain/richchat_emoticons')
-- 扩展ui
modimport('modmain/ark_extend_ui')
-- 初始化配置
modimport('modmain/ark_config')
-- 加载字体
modimport('modmain/ark_fonts')
-- 科技树工具
modimport('modmain/ark_tech_tree')
-- 科技
modimport('modmain/ark_tech')
-- 货币
modimport('modmain/ark_currency')
-- 物品
modimport('modmain/ark_item')
-- 技能
-- 精英化
modimport('modmain/ark_elite')
-- 统一击杀归属与奖励（世界 / health 事件监听）
modimport('modmain/ark_kill_rewards')
-- 天赋
modimport('modmain/ark_talent')
-- 导出全局变量AddSkillLevelUpRecipes
modimport('modmain/ark_skill')
-- 充能器
modimport('modmain/ark_portable_supply')
-- 共感项坠
modimport('modmain/sympathetic_pendant')
-- M3茧甲
modimport('modmain/armor_construct')
-- 其他模组兼容
modimport('modmain/mods_compatibility/amiya')

-- 定义 elite NetState
DefineNetState("ark_elite", {
  rarity = "int:classified",
  potential = "int:classified",
  elite = "int:classified",
  level = "int:classified",
  currentExp = "int:classified",
  overflowExp = "int:classified",
})

DefineNetState("ark_skill", {
  id = "string:classified",
  configPatch = "string:classified",
  status = "int:classified",
  level = "int:classified",
  energyProgress = "float:classified",
  buffProgress = "float:classified",
  bulletCount = "int:classified",
  activationStacks = "int:classified",
  isTemporary = "int:classified",
  limitTimeInitial = "float:classified",
  limitRemaining = "float:classified",
})

-- 定义货币 NetState
DefineNetState("ark_currency", (function()
  local stateDef = {}
  for _, currencyType in ipairs(TUNING.ARK_CURRENCY_TYPES) do
    stateDef[currencyType] = "int:classified"
  end
  return stateDef
end)())

DefineNetState("ark_talent", {
  id     = "string:classified",
  status = "int:classified",
  level  = "int:classified",
})

DefineNetState("ark_buff_icon", {
  atlas = "string:classified",
  tex = "string:classified",
  totalTime = "float:classified",
  remainingTime = "float:classified",
  title = "string:classified",
  desc = "string:classified",
  group = "string:classified",
})
-- 声明前置模块已安装
GLOBAL.ARK_ITEM_PACKAGE_LOADED = true

modimport('modmain/ark_lambda_command_center')
modimport('modmain/ark_gopnik')
modimport('modmain/ark_duck_lord')
modimport('modmain/ark_duck_lord_shop')
modimport('modmain/ark_pocket')
modimport('modmain/ark_skadi_doll')
