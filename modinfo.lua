-- 对不支持的语言兜底到英文（DST 原版 ChooseTranslationTable 只回退到 tbl[1]，
-- 但我们用字典键值而非数字索引，非 en/zh 语言会返回 nil 导致崩溃）
local function T(tbl)
    return ChooseTranslationTable(tbl) or tbl["en"]
end

name = T({
    en = "Arknights: Nexus",
    zh = "源枢"
})
version = "2.12.7"

-- 版本更新说明（由发布脚本自动维护，请勿手动编辑）
local UPDATE_EN = [[
v2.12.7 (2026-11-28)
- The λ Command Center's range indicator now has distinct visuals for standby, attack, and insufficient resources, with smooth transitions.
- Fixed multiplayer confirmation and cancellation for area and map targeting, as well as conflicts with other area abilities.
- Fixed issues with skill descriptions, default hotkeys, elite promotion recipe unlocks, and experience bar animations.
- Fixed buff icon grouping and refreshes, lingering Sympathetic Pendant effects, and equipment enhancement accepting invalid materials.
- Fixed mixed text and emotes in chat history, and emote sound issues on dedicated servers.
---
v2.12.6 (2026-11-24)
- The λ Command Center is now listed in the Structures and Magic crafting categories.
- Fixed skill and talent state restoration and cleanup when loading saves, changing slot capacity, or removing them.
- Fixed attack speed changes affecting other players and incorrect collision and movement restoration after flight.
- Fixed M3 Cocoon Armor health exchange calculations and Sympathetic Pendant emotion and resonance saving.
- Fixed interaction and display issues with hotkey capture, target selection, chat emoticons, and UI animations.
]]

local UPDATE_ZH = [[
v2.12.7 (2026-11-28)
- 优化 λ 指挥中心的范围圈，为警戒、攻击和资源不足状态加上不同的显示效果与平滑过渡。
- 修复联机时区域和地图目标选择的确认与取消问题，以及与其他范围技能的冲突。
- 修复技能说明、默认快捷键、精英化配方解锁和经验条动画的问题。
- 修复增益图标分组与刷新、共感项坠效果残留，以及无效材料触发装备强化的问题。
- 修复聊天历史中文本与表情的混排，以及专用服务器上的表情音效问题。
---
v2.12.6 (2026-11-24)
- λ 指挥中心现可在建筑与魔法制作分类中找到。
- 修复技能与天赋在读档、容量变化和移除时的状态恢复与清理问题。
- 修复玩家间攻速相互影响，以及飞行结束后碰撞与移动状态恢复异常的问题。
- 修复 M3茧甲生命交换结算，以及情绪徽章的情绪和共鸣保存问题。
- 修复快捷键录制、目标选择、聊天表情及界面动画的交互与显示问题。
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
