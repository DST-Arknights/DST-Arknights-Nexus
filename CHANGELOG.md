# 版本更新记录
## v2.14.1 (2026-12-27)

- 允许「神奇的小袋子」放入活鱼等可腐败活体小生物并永久保鲜。
---
- Allowed Festival Goldfish Pouch to store perishable small live creatures (such as live fish) and keep them fresh indefinitely.

## v2.14.0 (2026-12-27)

- 新增「神奇的小袋子」6 格便携食物永久保鲜容器与「斯卡蒂小玩偶」手持安神玩偶（支持开关深海旋律、柔和呼吸微光与步行手杖移速升级）。
- 修复雇佣的高普尼克在玩家死亡复活后丢失跟随关系的问题。
- 修复控制效果可打断不可中断或过场状态，以及范围索敌可能命中战败或死亡过场目标的问题。
- 扩展技能框架，支持角色专属技能隐藏学习配方与按需隐藏 Buff 持续时间显示。
---
- Added the Festival Goldfish Pouch (6-slot portable container that keeps food fresh indefinitely) and Skadi Plush Doll (handheld sanity plush with toggleable abyssal melody, soft breathing glow, and Walking Cane speed upgrade).
- Fixed hired Gopnik losing its leader and failing to follow after the player dies and revives.
- Fixed crowd-control effects interrupting uninterruptible or cutscene states, and excluded defeated or dying-cutscene targets from area targeting.
- Extended the skill framework to support non-learnable character-exclusive skills and optional hiding of buff duration display.

## v2.13.5 (2026-12-14)

- 修复鸭爵、高普尼克、表情气泡及 λ 指挥中心音效不受游戏“音效”滑块与暂停静音控制的问题。
- 优化角色语音播放逻辑，默认同一角色一次只播放一条语音，自动中断上一句语音与日常说话，避免语音重叠。
- 优化可露希尔三技能特效动画资源体积与背景连续性。
---
- Fixed Duck Lord, Gopnik, emoticon bubble, and Lambda Command Center sound effects ignoring the in-game SFX volume slider and pause muting.
- Updated character voice playback to allow only one active voice line per character by default, automatically stopping previous lines and default talk sounds to prevent overlap.
- Optimized Closure Skill 3 VFX animation asset size and background continuity.

## v2.13.4 (2026-12-07)

- 精简鸭爵商店读档时的商品兼容性处理。
---
- Simplified Duck Lord shop save-load handling for removed wares.

## v2.13.3 (2026-12-07)

- 移除鸭爵商店与赠礼中的内置方舟养成材料，并兼容清理旧存档中残留的对应商品。
---
- Removed built-in Arknights upgrade materials from the Duck Lord's shop and gift list, with cleanup for legacy saves.

## v2.13.2 (2026-12-07)

- 修复开启延迟补偿时，飞行经过卵石路、蛛网、蜂蜜或船只等地形时出现移速不同步、位置回退或异常吸附的问题。
- 修复飞行时在击退、传送、坐下等状态后碰撞失效，以及静止降落到海面或虚空时不触发落水的问题。
- 调整鸭爵在记仇状态下的回访间隔（按两轮返场周期顺延），并修复接受赔礼后关系重置时机的问题。
---
- Fixed movement speed desync, rubberbanding, and unintended boat attachment while flying over cobblestone roads, webbing, honey trails, or boats with lag compensation enabled.
- Fixed flight collision being overwritten after states such as knockback, teleporting, or sitting, and fixed landing while stationary over ocean or void not triggering drowning.
- Extended the Duck Lord's return interval while holding a grudge to two return cycles, and fixed relationship reset timing when accepting an apology.

## v2.13.1 (2026-12-01)

- 修复持武器时左键误打鸭爵的问题。商店开放时普通左键优先交易，仍可强制攻击。
- 鸭爵的普通商品售罄后，等当前交易结束，最多再停留 15 秒。
- 鸭爵首次来访改为 4.5–7.5 个游戏日后，之后每隔 6–12 个游戏日回访。
---
- Left-clicking the Duck Lord with a weapon equipped now opens his shop when he is trading. You can still force an attack.
- After the Duck Lord sells out of regular goods, he waits for any ongoing trade to finish and leaves within 15 seconds.
- The Duck Lord first visits after 4.5–7.5 in-game days and returns every 6–12 in-game days.

## v2.13.0 (2026-11-29)

- 新增流动商人鸭爵，可用龙门币购买限量物资。交易、赠礼或救援能积累信任。
- 取得鸭爵信任后，可雇佣高普尼克协战。他的捶地攻击可震晕附近的敌人。
- 鸭爵和高普尼克的小地图头像分别使用金色和红色描边。
- 统一友军判定，避免高普尼克的范围攻击和 λ 指挥中心的协防误伤玩家友方单位。
---
- Meet the Duck Lord, a traveling merchant who sells limited supplies for LMD. Earn his trust by trading, giving gifts, or coming to his aid.
- Earn the Duck Lord's trust to hire Gopnik, whose ground slam can stun nearby enemies.
- The Duck Lord and Gopnik have gold- and red-bordered map icons, respectively.
- Updated ally detection for Gopnik's area attacks and the Lambda Command Center's defense.

## v2.12.7 (2026-11-28)

- 优化 λ 指挥中心的范围圈，为警戒、攻击和资源不足状态加上不同的显示效果与平滑过渡。
- 修复联机时区域和地图目标选择的确认与取消问题，以及与其他范围技能的冲突。
- 修复技能说明、默认快捷键、精英化配方解锁和经验条动画的问题。
- 修复增益图标分组与刷新、共感项坠效果残留，以及无效材料触发装备强化的问题。
- 修复聊天历史中文本与表情的混排，以及专用服务器上的表情音效问题。
---
- The λ Command Center's range indicator now has distinct visuals for standby, attack, and insufficient resources, with smooth transitions.
- Fixed multiplayer confirmation and cancellation for area and map targeting, as well as conflicts with other area abilities.
- Fixed issues with skill descriptions, default hotkeys, elite promotion recipe unlocks, and experience bar animations.
- Fixed buff icon grouping and refreshes, lingering Sympathetic Pendant effects, and equipment enhancement accepting invalid materials.
- Fixed mixed text and emotes in chat history, and emote sound issues on dedicated servers.

## v2.12.6 (2026-11-24)

- λ 指挥中心现可在建筑与魔法制作分类中找到。
- 修复技能与天赋在读档、容量变化和移除时的状态恢复与清理问题。
- 修复玩家间攻速相互影响，以及飞行结束后碰撞与移动状态恢复异常的问题。
- 修复 M3茧甲生命交换结算，以及情绪徽章的情绪和共鸣保存问题。
- 修复快捷键录制、目标选择、聊天表情及界面动画的交互与显示问题。
---
- The λ Command Center is now listed in the Structures and Magic crafting categories.
- Fixed skill and talent state restoration and cleanup when loading saves, changing slot capacity, or removing them.
- Fixed attack speed changes affecting other players and incorrect collision and movement restoration after flight.
- Fixed M3 Cocoon Armor health exchange calculations and Sympathetic Pendant emotion and resonance saving.
- Fixed interaction and display issues with hotkey capture, target selection, chat emoticons, and UI animations.

## v2.12.5 (2026-11-08)

- 新增 λ 指挥中心与协同防御机制。
---
- Added the λ Command Center and coordinated defense mechanism.

## v2.12.4 (2026-11-02)

- 关闭制造站的配方入口，保留已有建筑功能。
---
- Disabled the Crafting Station recipe entry while retaining existing building functionality.

## v2.12.3 (2026-11-01)

- 新增悬浮模式，并改进地面、飞行与近地悬浮之间的切换。
- 修复近地悬浮时无法保持地面高度的问题。
- 部分动作可临时接管角色高度，动作结束后平滑恢复。
---
- Added a hover mode and improved switching between ground, flight, and near-ground hover.
- Fixed near-ground hover failing to maintain ground height.
- Some actions can temporarily take over the character's height, then smoothly restore it when they end.

## v2.12.2 (2026-10-25)

- 崩溃上报不再受 Lua 门控影响，并会附带更多诊断信息。
---
- Crash reporting is no longer affected by Lua gating and now includes more diagnostic information.

## v2.12.1 (2026-10-24)

- 修复角色比例 true damage 转换在普通攻击和范围攻击中可能失效的问题。
- 新增固定伤害转换支持，并保留比例开关、多来源叠加和武器固有 true damage。
---
- Fixed an issue where character proportional true damage conversion could fail on normal and area attacks.
- Added fixed damage conversion support while retaining the proportional toggle, multi-source stacking, and weapon innate true damage.

## v2.12.0 (2026-10-22)

- 新增原生崩溃日志上报：默认开启，遵守游戏数据收集设置，并附带模组版本、运行端、世界及玩家快照；本地开发副本不会上报。
---
- Added native crash log reporting: enabled by default, respects the game's data collection settings, and includes mod version, runtime side, world, and player snapshot; local development copies are not reported.

## v2.11.0 (2026-10-19)

- 完成 Empathy Amulet 的满共振援助能力。
---
- Completed the full resonance assistance ability for Empathy Amulet.

## v2.10.2 (2026-10-18)

- 修复交互式悬浮提示在 keep_on_hover 开启且未指定 attach_to_parent 时鼠标离开后仍显示的问题，并自动挂载到所属屏幕。
- 改进共享悬浮提示的焦点与切换管理，隐藏时释放焦点，支持 Mon3tr 描述卡与按键设置交互。
- 调整技能快捷键底部留白、Nexus 品牌展示与技能界面对比度。
- Supply Charger 启动扫描改为错峰执行。
---
- Fixed interactive hover tooltips remaining visible after the mouse leaves when keep_on_hover is enabled without attach_to_parent, and they now attach to the correct screen automatically.
- Improved shared tooltip focus and switching, releasing focus when hidden, with support for the Mon3tr description card and keybind settings interaction.
- Adjusted skill hotkey footer padding, Nexus branding, and skill UI contrast.
- Supply Charger startup scans are now staggered.

## v2.10.1 (2026-10-08)

- 修复 M3茧甲在满耐久时回档后耐久被清零的问题。
---
- Fixed M3 Cocoon Armor durability being reset to zero after a rollback when at full durability.

## v2.10.0 (2026-10-08)

- 补给站充能现在会在目标处显示实际接受量的飘字，并同步给其他客户端；飘字会跟随目标，目标失效后保留最后位置淡出，同时调整了字号与斜体数字字体。
- 充能站现在按目标实际总用量扣除燃料，并只显示一次累计充能数值；默认技能充能仅在进度或层数实际变化时消耗燃料。
- 选人界面和玩家资料卡支持动态大立绘：可注册并顺序播放动画，自动循环最后一段，兼容静态立绘降级。
- 新增“构造护甲”治疗充能；调整 M3茧甲生命交换机制为固定 20 点生命平衡线，限制单次交换向边界靠拢，并让 Mon3tr 链式治疗按理论治疗量的 25% 为已装备茧甲充能。
- 新增表情图标与 Mon3tr 表情组，移除多余表情并调整 AutoChess 组图标顺序；修复实体销毁时的 RemoveSkill failed / ID mismatch 误报，并优化便携式补给站的动画、燃料管理、特效颜色和标签。
---
- Supply Station recharge now shows the actual accepted amount as a popup at the target and syncs it to other clients; the popup follows the target, stays at its last position to fade out if the target is gone, and uses adjusted font size and italic number font.
- Supply Stations now consume fuel based on each target's actual total usage and show only one cumulative recharge number; default skill recharge consumes fuel only when skill progress or charges actually change.
- Character select and player profile cards now support animated big portraits: they can be registered, play animations in sequence, automatically loop the last segment, and fall back to static portraits.
- Added healing recharge for Construct Armor; adjusted M3 Cocoon Armor's health exchange to a fixed 20 Health balance line, limited each exchange to move toward the boundary, and made Mon3tr chain healing charge equipped Cocoon Armor at 25% of theoretical healing.
- Added new emote icons and the Mon3tr emote group, removed extra emotes, adjusted AutoChess group icon order; fixed false RemoveSkill failed / ID mismatch errors on entity destruction, and improved Portable Supply Station animation, fuel management, VFX color, and label settings.

## v2.9.1 (2026-10-05)

- 移除了全模组材料掉落配置选项。
---
- Removed the mod-wide material drop configuration option.

## v2.9.0 (2026-10-05)

- 新增击杀归属与参与经验系统，击杀经验与货币奖励可在参与者之间共享。
- 击杀货币与 wallet 掉落现在可配置。
- 修复 Epic 击杀战利品无法重复掉落的问题。
- 改进飞行状态的动画表现。
---
- Added kill attribution and participation experience, with kill experience and currency rewards shared among participants.
- Kill currency and wallet drops are now configurable.
- Fixed Epic kill loot not dropping repeatedly.
- Improved flying state animations.

## v2.8.3 (2026-10-03)

- 添加技能锁定状态阴影效果，优化技能图标显示。
---
- Added a shadow effect for locked skills and improved skill icon display.

## v2.8.2 (2026-10-03)

- 调整飞行时滑倒行为，并优化技能图标阴影透明度。
- 多人游戏中同步技能状态，并新增网络 FX ping。
- 最大技能数量提升至 5。
---
- Adjusted slipping behavior while flying and tweaked skill icon shadow transparency.
- Synced skill states in multiplayer and added networked FX ping.
- Increased the maximum number of skills to 5.

## v2.8.1 (2026-10-01)

- 修正选择器法术编号返回逻辑，避免 Myth 将其误识别为角色技能。
---
- Fixed selector spell number return logic so Myth no longer mistakes it for a character skill.

## v2.8.0 (2026-09-29)

- 支持动态天赋描述。
- 修复升级后技能充能状态不同步的问题。
- 修复护甲最低生命值保护，生命值不会低于 0.9。
- 支持远程地图目标选择，并扩展区域选择器的网格吸附。
- 显示当前精英生命加成，并优化音频优先级与播放效果。
---
- Added dynamic talent descriptions.
- Fixed skill charge state not syncing across level changes.
- Fixed armor minimum health protection so health does not fall below 0.9.
- Added remote map target selection and expanded grid snapping for the area selector.
- Exposed the current elite health bonus and tuned audio priority and playback for better sound.

## v2.7.1 (2026-09-24)

- 调整发布脚本参数位置并优化黑名单机制。
- 添加首次发布模式，优化发布流程中的 changelog 生成与校验。
- 添加将 Steam 介绍 Markdown 转换为 BBCode 的功能。
- 更新可携带物品配方，调整所需材料与科技分类。
- 简化发布脚本的项目配置管理，并支持生成本地内测版本。
- 添加语音播放通道选项，优化语音播放管理。
- 修复启用延时补偿时飞行高度异常的问题。
- 更新 PowerShell 脚本以支持 UTF-8 编码，确保中文输出正常。
---
- Reposition publish script parameters and improve the blacklist mechanism.
- Add first-release mode and improve changelog generation and validation in the publishing workflow.
- Add support for converting Steam description Markdown to BBCode.
- Update carryable item recipes, adjusting required materials and technology categories.
- Simplify project configuration in the publish scripts and support generating local test builds.
- Add voice playback channel options and improve voice playback management.
- Fix abnormal flight height when lag compensation is enabled.
- Update PowerShell scripts to support UTF-8 encoding and ensure Chinese output displays correctly.

## v2.7.0 (2026-09-11)

- 注释掉 ark_backpack 配方
- 更新盔甲构造与同情挂坠的配方材料数量
- 更新制作菜单图标及相关配置文件
- 新增 crafting menu icons XML 配置：创建新的 XML 文件，定义 crafting menu 纹理与元素
- 添加 technology recipe filter 与 diamond currency display
- 为 target selector 添加地图选择器支持的目标过滤与焦点动画配置
- 添加 fly anim 飞行动画资源
- 重构目标选择器与热键管理器，调整文件路径以优化模块导入
- 重构目标选择器，新增地图坐标选择器支持并更新文档
- 再次更新 fly anim 动画资源
- 更新 README 与文档，补充目标选择器与技能回调语义说明
- 新增 ArkLoadLuaFile 函数，用于加载 Lua 文件并返回其值
- 重构配音系统，新增语音注册、绑定与播放功能
- 新增技能选择器支持，优化技能激活逻辑
- 优化技能描述处理，支持多个级别共用描述
- 引入目标选择器框架，替代 AOE 选择器并优化技能激活逻辑
- changelog 改为中英分组格式（中文在前、英文在后）：AI prompt 输出中文 bullet 组 + --- + 英文 bullet 组，Get-ChangelogVersionEntries 返回 ZhItems/EnItems 并兼容旧 en|zh 格式，modinfo.ps1 直接用 ZhItems/EnItems 生成 UPDATE_ZH/UPDATE_EN
- 过滤 AI CLI 诊断日志行，避免混入 changelog：claude CLI 向 stderr 输出的 [claude-code:unrecognized_model] 等诊断行被 2>&1 合并后写入 CHANGELOG.md，现过滤以 [claude-code: 开头的日志行
---
- Comment out the ark_backpack recipe
- Update the recipe material amounts for 盔甲构造 and 同情挂坠
- Update crafting menu icons and related configuration files
- Add crafting menu icons XML configuration: create a new XML file defining the texture and elements for the crafting menu
- Add technology recipe filter and diamond currency display
- Add target filtering and focus animation configuration supported by the map selector to the target selector
- Add the fly anim flight animation resource
- Refactor the target selector and hotkey manager, and update file paths to improve module imports
- Refactor the target selector, add map coordinate selector support, and update the docs
- Update the fly anim animation resource again
- Update the README and docs, adding explanations of the target selector and skill callback semantics
- Add the ArkLoadLuaFile function to load Lua files and return their value
- Refactor the voice system, adding voice registration, binding, and playback features
- Add skill selector support and optimize skill activation logic
- Optimize skill description handling to support a shared description across multiple levels
- Introduce the target selector framework, replacing the AOE selector and optimizing skill activation logic
- Change changelog to a Chinese/English grouped format (all Chinese first, English after): AI prompt outputs a Chinese bullet group + --- + an English bullet group; Get-ChangelogVersionEntries returns ZhItems/EnItems and stays compatible with the old en|zh format; modinfo.ps1 uses ZhItems/EnItems directly to generate UPDATE_ZH/UPDATE_EN
- Filter AI CLI diagnostic log lines so they don't leak into the changelog: diagnostic lines such as [claude-code:unrecognized_model] that claude CLI writes to stderr were merged via 2>&1 and written into CHANGELOG.md; lines starting with [claude-code: are now filtered out

## v2.6.0 (2026-08-18)

[claude-code:unrecognized_model] {"model":"deepseek-v4-flash","query_source":"generate_session_title"}
- Optimized elite stage name display, using Chinese number words instead of Arabic numerals for stages 1-10 | 优化精英阶段名称显示，1至10阶段使用数字词替代阿拉伯数字
- Introduced the invisible prefab ark_craft_callback for recipes that only trigger callbacks without producing items | 引入隐形预制体 ark_craft_callback，用于仅触发回调无需实际产物的配方
- Refactored elite upgrade and skill install craft callback logic and adjusted related recipe tech requirements | 重构精英升级与技能安装的制造回调逻辑，调整相关配方的科技需求
- Fixed Chinese/English prompt text shown when elite level is insufficient | 修复精英等级不足时的中英文提示文本
- Reworked the flying component to control altitude with a physical motor instead of directly modifying the y coordinate, re-driving height when moving, and adjusted flight/landing collision | 重构飞行组件，改用物理马达控制垂直高度而非直接修改 y 坐标，移动时重新驱动高度，并调整飞行与降落碰撞
- Completed flyer network sync by mounting state to the replica for prediction compensation and auto-adding the component on player init | 完善飞行组件网络同步，将状态挂载到 replica 支持预测补偿，并在玩家初始化时自动添加组件
- Optimized emotion buff application while a badge is equipped to avoid wrongly restoring emotion state after unequipping | 优化徽章装备状态下的情绪 buff 应用逻辑，避免脱装后错误恢复情绪状态
- Optimized entity serialization/deserialization to support skill state management | 优化实体序列化与反序列化逻辑，支持技能状态管理
- Added item enhancement component and feature, including CN/EN translations for enhancement limit prompts | 新增物品强化组件与功能，更新强化上限提示的中英文翻译
- Optimized armor structure event listening with a priority mechanism for min-HP events and cleaned up redundant description text | 优化盔甲构造的事件监听，使用优先级机制处理最小生命值事件，并移除多余的描述文本

## v2.5.12 (2026-08-12)

- Updated M3 Cocoon Armor data and renamed its prefab | 修改M3茧甲数据, 预制体重命名
- Added armor_construct resource | 新增 armor_construct 资源

## v2.5.11 (2026-08-11)

- Changed the Construct Armor's tag from "body" to "armor" | 将构造盔甲的标签从 "body" 更改为 "armor"

## v2.5.10 (2026-08-11)

- Added "body" tag to Construct Armor (compatibility with 4/5/6 equipment slots) | 为构造盔甲添加 "body" 标签（兼容四五六格装备槽）
- Added "amulet" tag to Sympathetic Pendant (compatibility with 4/5/6 equipment slots) | 为同情挂件添加 "amulet" 标签（兼容四五六格装备槽）

## v2.5.9 (2026-08-11)

- Updated the sympathetic pendant atlas element coordinates and texture layout | 更新同情挂件的元素坐标和纹理信息

## v2.5.8 (2026-08-11)

- Updated Construct Armor description to note its durability loss ratio | 更新构造盔甲描述，添加耐久损失比例说明
- Added Construct Armor image resource | 添加构造盔甲图片资源

## v2.5.7 (2026-08-07)

- Added M3 Cocoon Armor and related item descriptions | 添加 M3 Cocoon Armor 及相关物品说明
- Updated the player gameplay guide | 更新玩家游玩指南
- Added construct armor resources | 添加构建护甲相关资源
- Updated development tools | 更新开发工具


## v2.5.6 (2026-07-28)

Based on the single commit, here's the changelog entry:

- Refactored language selection logic: non-English and Chinese languages now safely fall back to English instead of crashing | 重构语言选择逻辑：非英文和中文语言现在安全回退到英文，不再导致崩溃

## v2.5.5 (2026-07-28)

The commit is HEAD (sole change in v2.5.5). Based on the diff:

- **changelog.ps1**: Now checks `git status --porcelain` before generating changelog; if there are uncommitted changes but no commits since the last tag, it warns and throws instead of silently writing a placeholder entry.
- **CHANGELOG.md**: Replaced the v2.5.4 placeholder (`- 版本发布`) with three proper bilingual entries.

```
- Publish script now detects uncommitted changes before changelog generation, preventing placeholder entries from being written against a dirty working tree | 发布脚本在生成 changelog 前检测未提交改动，避免脏工作区写入占位条目
- Backfilled v2.5.4 changelog with detailed bilingual descriptions | 补填 v2.5.4 双语详细 changelog
```

## v2.5.4 (2026-07-28)

- Refactored modinfo description to use Lua variables (UPDATE_EN/UPDATE_ZH) for version notes, eliminating anchor-drift and cross-block regex bugs | 重构 modinfo description 使用 Lua 变量管理版本说明，根除锚点漂移和跨语言块串改问题
- Added automatic local-to-workshop dependency conversion in publish pipeline | 发布流程新增本地依赖自动转 workshop 依赖
- Fixed AI changelog summarization: fuller git log format, removed lazy fallback rule | 修复 AI changelog 总结：更完整的 git log 格式，移除偷懒 fallback 规则

## v2.5.3 (2026-07-28)

- Internal tooling and pipeline updates | 内部工具链更新

## v2.5.2 (2026-07-28)

- 版本发布

## v2.5.1 (2026-07-28)

- 版本发布


## v2.4.3 (Unreleased)

- 新增英文国际化支持（ark_english.po，273 条翻译）
- 简化 modmain.lua 语言加载逻辑

## v2.4.2 (2026-07-21)

- 修复 buff 图标同步导致的崩溃问题
- 添加朋友共鸣效果，优化共鸣相关的 buff 逻辑与描述
- 更新共鸣机制，增加共鸣层级阈值和乘数
- 添加玩家有效性检查，优化远离玩家处理逻辑
- 添加共鸣挂件效果，优化状态修改逻辑
- 添加共鸣机制，优化共享增益效果的计算与更新
- 添加同情挂件数据组件，支持玩家间共鸣数据的存储与获取

## v2.4.1 (2026-07-11)

- 优化 Talker 类 Play 方法，合并 talk_params 和 sound_params
- 重构 Talker 类语音数据解析逻辑，简化代码结构
- 修正情绪徽章描述，简化为"情绪徽章"

## v2.4.0 (2026-07-04)

- 添加共情项坠，支持动态颜色变化
- 更新情绪徽章描述，添加部分功能测试体验并调整配方
- 添加战斗事件管理与情感评估功能
- 更新 ark_workshop 原型定义，修正资源路径并添加制造站属性
- 添加共情项坠光效能及相关状态管理

## v2.3.1 (2026-07-01)

- 优化语言文件合并逻辑，支持按需覆盖翻译键
- 添加共情项坠组件及相关状态和增益效果
- 添加 group 字段到 ark_buff_icon 组件，支持按组显示 buff 图标
- 修复未挂载的 netstate 意外触发 ondetached 回调

## v2.3.0 (2026-06-20)

- 添加技能重铸功能，优化技能使用逻辑
- 添加 reticule AOE 功能，注册相关特效和动画
- 添加 AOE 选择器，支持技能激活和目标选择
- 增强角色材料系统，添加阶梯等级计算和 UI 通知
- 优化热键管理器，使用弱引用存储实例
- 添加 buff 生成器和前置模块加载标识

## v2.2.0 (2026-06-01)

- 添加属性修改器实现，整合战斗、生命、建筑、饥饿和理智组件
- 添加科技树工具，支持科技分支和原型树的管理
- 添加精英化相关提示信息和升级条件检查
- 重构覆盖等级管理，新增覆盖等级设置和恢复功能
- 优化 HookFunction 参数验证和 upvalue 处理逻辑

## v2.1.0 (2026-05-15)

- 添加天赋 OnActivate 和 OnDeactivate 回调，增强天赋状态管理
- 添加组件属性修改器，优化伤害、生命值和攻击范围的计算
- 添加 ArkUpValue 功能，支持获取和设置函数的 upvalue
- 添加徽章管理器，优化徽章显示与管理逻辑
- 添加自定义配方材料注册系统，支持与 DST 制作系统对接
- 添加全局函数 Hook 工具，优化技能和天赋的中间件管理
- 添加飞行支持及相关动画
- 重构攻击力和攻击范围的计算逻辑，添加新的修饰符支持

## v2.0.0 (2026-04-20)

- 技能系统大改版，支持热插拔技能
- 添加便携式补给站及其充能器功能
- 添加精英化图标资源
- 添加技能栏大小配置选项及 UI 缩放
- 支持角色私有技能限制声明
- 添加选择角色界面聊天框表情支持
- 添加 AI 编程指南和存档/读档处理方案文档

## v1.2.0 (2025-12-01)

- 添加全模组材料掉落选项，允许用户启用或禁用材料掉落
- 添加脚本扩展和技能组件的预移除处理
- 更新发布目录生成脚本，改用黑名单过滤

## v1.1.0 (2025-11-01)

- 添加内置表情支持及音效
- 添加聊天表情支持
- 添加护甲、生命值和事件回调优先级扩展
- 重构攻击速度更新逻辑，优化性能

## v1.0.12 (2025-10-01)

- 首次公开发布
