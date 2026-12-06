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
version = "2.13.2"

-- 版本更新说明（由发布脚本自动维护，请勿手动编辑）
local UPDATE_EN = [[
v2.13.2 (2026-12-07)
- Fixed movement speed desync, rubberbanding, and unintended boat attachment while flying over cobblestone roads, webbing, honey trails, or boats with lag compensation enabled.
- Fixed flight collision being overwritten after states such as knockback, teleporting, or sitting, and fixed landing while stationary over ocean or void not triggering drowning.
- Extended the Duck Lord's return interval while holding a grudge to two return cycles, and fixed relationship reset timing when accepting an apology.
---
v2.13.1 (2026-12-01)
- Left-clicking the Duck Lord with a weapon equipped now opens his shop when he is trading. You can still force an attack.
- After the Duck Lord sells out of regular goods, he waits for any ongoing trade to finish and leaves within 15 seconds.
- The Duck Lord first visits after 4.5–7.5 in-game days and returns every 6–12 in-game days.
]]

local UPDATE_ZH = [[
v2.13.2 (2026-12-07)
- 修复开启延迟补偿时，飞行经过卵石路、蛛网、蜂蜜或船只等地形时出现移速不同步、位置回退或异常吸附的问题。
- 修复飞行时在击退、传送、坐下等状态后碰撞失效，以及静止降落到海面或虚空时不触发落水的问题。
- 调整鸭爵在记仇状态下的回访间隔（按两轮返场周期顺延），并修复接受赔礼后关系重置时机的问题。
---
v2.13.1 (2026-12-01)
- 修复持武器时左键误打鸭爵的问题。商店开放时普通左键优先交易，仍可强制攻击。
- 鸭爵的普通商品售罄后，等当前交易结束，最多再停留 15 秒。
- 鸭爵首次来访改为 4.5–7.5 个游戏日后，之后每隔 6–12 个游戏日回访。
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
