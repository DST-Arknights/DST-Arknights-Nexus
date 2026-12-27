-- [Wiki / 文档编排说明] 面向 Wiki 维护者与自动文档整理工具的官方编排指引见项目根目录 WIKI_GUIDE.md
-- 对不支持的语言兜底到英文（DST 原版 ChooseTranslationTable 只回退到 tbl[1]，
-- 但我们用字典键值而非数字索引，非 en/zh 语言会返回 nil 导致崩溃）
local function T(tbl)
    return ChooseTranslationTable(tbl) or tbl["en"]
end

name = T({
    en = "Arknights: Nexus",
    zh = "源枢"
})
version = "2.14.0"

-- 版本更新说明（由发布脚本自动维护，请勿手动编辑）
local UPDATE_EN = [[
v2.14.0 (2026-12-27)
- Added the Festival Goldfish Pouch (6-slot portable container that keeps food fresh indefinitely) and Skadi Plush Doll (handheld sanity plush with toggleable abyssal melody, soft breathing glow, and Walking Cane speed upgrade).
- Fixed hired Gopnik losing its leader and failing to follow after the player dies and revives.
- Fixed crowd-control effects interrupting uninterruptible or cutscene states, and excluded defeated or dying-cutscene targets from area targeting.
- Extended the skill framework to support non-learnable character-exclusive skills and optional hiding of buff duration display.
---
v2.13.5 (2026-12-14)
- Fixed Duck Lord, Gopnik, emoticon bubble, and Lambda Command Center sound effects ignoring the in-game SFX volume slider and pause muting.
- Updated character voice playback to allow only one active voice line per character by default, automatically stopping previous lines and default talk sounds to prevent overlap.
- Optimized Closure Skill 3 VFX animation asset size and background continuity.
]]

local UPDATE_ZH = [[
v2.14.0 (2026-12-27)
- 新增「神奇的小袋子」6 格便携食物永久保鲜容器与「斯卡蒂小玩偶」手持安神玩偶（支持开关深海旋律、柔和呼吸微光与步行手杖移速升级）。
- 修复雇佣的高普尼克在玩家死亡复活后丢失跟随关系的问题。
- 修复控制效果可打断不可中断或过场状态，以及范围索敌可能命中战败或死亡过场目标的问题。
- 扩展技能框架，支持角色专属技能隐藏学习配方与按需隐藏 Buff 持续时间显示。
---
v2.13.5 (2026-12-14)
- 修复鸭爵、高普尼克、表情气泡及 λ 指挥中心音效不受游戏“音效”滑块与暂停静音控制的问题。
- 优化角色语音播放逻辑，默认同一角色一次只播放一条语音，自动中断上一句语音与日常说话，避免语音重叠。
- 优化可露希尔三技能特效动画资源体积与背景连续性。
]]

description = T({
    en = [[Arknights: Nexus is an Arknights-themed expansion and shared framework for Don't Starve Together.
Includes materials, currencies, crafting stations, elite progression, skills, talents, buff icons, and emoticons.

Current version: ]] .. version .. "\n" .. UPDATE_EN .. [[

Issues & Suggestions Feedback Channels:
Issues: https://github.com/DST-Arknights/DST-Arknights-Nexus/issues
Email: tohsakakuro@outlook.com
QQ Group: 666511586
]],
    zh = [[「源枢」是饥荒联机版的明日方舟主题扩展，为系列角色模组提供通用基础机制，并扩展装备与玩法。
包含材料掉落、货币、加工站与训练站、精英化养成、技能、天赋、Buff图标和表情等内容。

当前版本: ]] .. version .. "\n" .. UPDATE_ZH .. [[

需求与建议反馈渠道:
Issues: https://github.com/DST-Arknights/DST-Arknights-Nexus/issues
Email: tohsakakuro@outlook.com
QQ群: 666511586

欢迎大家积极参与!]]
})
author = "让 望月心灵"
forumthread = "https://steamcommunity.com/sharedfiles/filedetails/?id=3677284770"

api_version = 10

dont_starve_compatible = false
reign_of_giants_compatible = false

dst_compatible = true
all_clients_require_mod = true

icon_atlas = "modicon.xml"
icon = "modicon.tex"

priority = 1

server_filter_tags = {"arknights", "明日方舟", "nexus", "源枢", "item", "物品"}

local function Title(opt)
    opt.options = {{ description = "", data = 0 }}
    opt.default = 0
    return opt
end

configuration_options = {{
    name = "language",
    label = T({
        en = "Choose Language",
        zh = "选择语言"
    }),
    hover = T({
        en = "Choose the language of the mod",
        zh = "选择mod的语言"
    }),
    options = {{
        description = T({
            en = "Chinese",
            zh = "中文"
        }),
        data = "zh"
    }, {
        description = T({
            en = "Auto",
            zh = "自动"
        }),
        data = "auto"
    }},
    default = "auto"
}, {
    name = "hand_base_scale",
    label = T({
        en = "Skill Bar Size",
        zh = "技能栏大小"
    }),
    hover = T({
        en = "Adjust the overall skill bar UI scale. 1.2 matches the current standard size.",
        zh = "调整 技能栏 整体缩放。1.2 为当前标准大小"
    }),
    options = {{
        description = T({
            en = "Small (1.0)",
            zh = "较小 (1.0)"
        }),
        data = 1.0
    }, {
        description = T({
            en = "Standard (1.2)",
            zh = "标准 (1.2)"
        }),
        data = 1.2
    }, {
        description = T({
            en = "Large (1.4)",
            zh = "较大 (1.4)"
        }),
        data = 1.4
    }, {
        description = T({
            en = "Extra Large (1.6)",
            zh = "超大 (1.6)"
        }),
        data = 1.6
    }},
    default = 1.2
}, Title({
    name = "mods_compatibility",
    label = T({
        en = "Other Mods Compatibility",
        zh = "其他模组选项"
    }),
}), {
    name = 'amiya_hecheng_collect',
    label = T({
        en = "Amiya Diamond Optimization",
        zh = "阿米娅合成玉 优化"
    }),
    hover = T({
        en = "When enabled, the modded Amiya will no longer occupy extra inventory space when she drops the diamond.",
        zh = "开启后, 模组阿米娅掉落的合成玉不再额外占用背包空间"
    }),
    options = {{
        description = T({
            en = "Enable",
            zh = "开启"
        }),
        data = true
    }, {
        description = T({
            en = "Disable",
            zh = "关闭"
        }),
        data = false
    }},
    default = false
}}
