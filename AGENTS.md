# 源枢（DST-Arknights-Nexus）AI 编程指南

## 项目定位

「源枢」（Arknights: Nexus）是系列依赖模组，提供公共 API、组件扩展与 UI/网络工具，同时包含装备与玩法扩展（GitHub：`DST-Arknights/DST-Arknights-Nexus`，工坊 ID：`3677284770`）。

- **共享规范**：通用 DST Lua、Prefab、动画、音效、Shader、i18n 与工坊规范按需查阅 `DST-Arknights-AICoding`（本文件不写死本机路径）。
- **改动边界**：新增功能或修复时优先复用已有扩展，不要直接覆写底层组件字段（尤其是战斗、生命、防御属性）。

## 近期开发模块与待验收资产

- **可露希尔特效缓存**：五个 `ark_closure_s3_*` 编译包位于 `anim/`（缓速复用 `common_slow_01` 片段），原 PNG 与 `source.json`/IR 及专用构建脚本保留在 `temp/closure_fx_scale_test/`（由 `workflow-headless-dst-animation` 编译；120PPU 原像素采样、`animation_scale=1`，显示尺寸在 Lua 调）。接缝表现待实机验收。
- **λ 指挥中心**：建筑 `ark_lambda_command_center`（预览 `*_placer`）为无 health 建筑，仅允许玩家来源 `HAMMER` 拆除（4 锤），配方含犀牛角/铥矿/齿轮/电子元件/黄宝石（`TECH.MAGIC_THREE`，`ARK_TECHNOLOGY` 分类）。本体使用 `anim/closure_command_native.zip`，战斗特效在 `scripts/prefabs/ark_lambda_fx.lua`，参数集中在 `modmain/ark_lambda_command_center.lua`，服务端防卫在 `ark_lambda_defense`（睡眠/苏醒管理扫描、3 秒战斗记忆、最多 7 目标、`ark_lambda_no_stagger` 仅拦截常见受击硬直、龙门币平摊扣费与资源不足黄灯阻断）。
  - 客户端范围圈位于 `scripts/ark_lambda_visuals.lua`，使用 `anim/ark_lambda_range.zip`（外半径 150 动画单位 = 世界半径 1；`SetAttackRange` 同步半径，淡蓝警戒 / 柔和珊瑚红攻击 / 琥珀黄资源不足平滑过渡，预览固定淡蓝）。程序化源与离线预览保留在 `temp/lambda_command_center/range/`。以上动画接缝与常驻视觉默认为设计初值，待实机验收。
- **神奇的小袋子与斯卡蒂小玩偶**：
  - `ark_pocket`（`modmain/ark_pocket.lua`、`scripts/prefabs/ark_pocket.lua`）：6 格 0 倍腐败纯食物便携保鲜容器（`portablestorage` + `droponopen = true`，放行 `preparedfood` 与可腐败 `edible_*`，拦截容器/`smallcreature` 且不含 `icebox_valid`，复用 `images/inventoryimages/ark_pocket.xml` 作小地图图标）。
  - `ark_skadi_doll`（`modmain/ark_skadi_doll.lua`、`scripts/prefabs/ark_skadi_doll.lua`）：手持安神玩偶，含即时音乐开关 `ARK_SKADI_DOLL_TOGGLE`（`ark_skadi_doll/music/undertide`，`set_music/soundtrack` Linear 3D 衰减，客户端 `net_bool` 呼吸泛光）、专属 `USEITEM` 步行手杖移速升级动作 `ARK_SKADI_DOLL_UPGRADE`（已移除 `trader`）以及基于 `skinner` Hook + `CLOTHING` 表重放的 `swap_object`/`hand` 图层交换恢复。
  - 下游角色模组（含舞女迁移与联动）的完整接口契约、避坑要点与待实机验收清单见 `docs/ark_pocket_and_skadi_doll.md`。

## 资源、工坊与发布

- **资源**：动画与纹理直接编辑原生格式并输出 `anim/*.zip` / `images/`，临时处理与构建缓存放 `temp/`（不再维护 `animSource/`、`imageSource/` 与 `SCML`）；`soundSource/` 对应 `sound/`，`shaderSource/` 对应 `shaders/`。
- **Steam 工坊介绍**：直接编辑手排 Steam BBCode `docs/workshop_description_zh-steam.txt` 与 `docs/workshop_description_en-steam.txt`，保持双语同步；不再经 Markdown 转换。
- **委托当前 Agent 发布（源枢及共用本入口的各子模组通用）**：
  - 由当前 Agent 结合会话与上次 tag 后的提交/待发布变更亲自撰写 UTF-8 双语摘要，保存至项目 `temp/`，执行：
    `pwsh ./tools/publish.ps1 -Bump <patch|minor|major> -ChangelogFile <摘要文件路径>`（建议先加 `-DryRun` 试运行）。
  - 摘要格式仅含：中文 `- ` 要点、独行 `---`、同顺序英文 `- ` 要点（不写版本标题或日期），只概括玩家可感知的变化。
  - 传入 `-ChangelogFile` 会跳过外部 AI 调用；格式有误应修正文件而非去掉参数回退外部 AI。`-New` 与 `-DistOnly` 不使用摘要文件。

## 公共扩展接口契约（核心摘要）

详细实现以对应源文件为准，严禁绕过框架直接篡改底层数值：

- **总原则**：临时/装备/Buff 加成一律用 `modifier`（稳定唯一 key，成对 `SetModifier`/`RemoveModifier`），仅基础值才写原始字段；函数 Hook 统一用 `modmain/ark_function_hook.lua` 的 `ArkHookFunction` / `ArkUnhookFunction` 中间件链，不要直接覆盖目标函数。
- **Combat（`modmain/combat_extension.lua`）**：
  - 攻击力：`combat.defaultdamageaddmodifiers`（默认 0）与 `defaultdamagemultmodifiers`（默认 1），计算顺序 `(base + 加法) * 乘法`；禁止直改 `combat.defaultdamage`。
  - 攻速：`combat:SetAttackSpeed(speed)` / `GetAttackSpeed()`（写入 `ark_attack_speed` 并自动同步动画时间轴与 replica）；多来源叠加用 `combat.attackspeedmodifiers`，禁止直改 `min_attack_period` 或在外部重复缩放动作时长。
  - 真实伤害：`combat.truedamagemultipliers`（`EnableTrueDamage(0..1)` / `DisableTrueDamage()`，多来源按剩余非真伤比例合并，独立技能请用各自 key 做 `SetModifier`/`RemoveModifier`），转换在 `CalcDamage` 返回后发生；绕开 `CalcDamage` 的固定伤害可用 `combat:ConvertToTrueDamage(dmg)` 再传给 `GetAttacked`（**严禁对 `CalcDamage` 结果重复调用**；武器固有 `true_damage` 与显式 `spdamage.true_damage` 无需再转；仍受原版抗性/减伤/上限影响）。
- **Health（`modmain/health_extension.lua`）**：
  - 最大生命：`health.maxhealthaddmodifiers` 与 `maxhealthmultmodifiers`（变化时自动 `ForceUpdateHUD(true)`，禁止直接写 `maxhealth`）。
  - 最小生命：`health.minhealthmodifiers`（按最大值合并，用于不低于 X 血的下限保护）。
- **Armor（`modmain/armor_extension.lua`）**：
  - 仅提供免受击硬直 `armor:SetImmuneStun(true)` / `IsImmuneStun()`；**减伤比例/防御加成仍走 `health.externalabsorbmodifiers`**，不要假设存在 `armor.defensemodifiers`。
- **Upvalue（`modmain/ark_upvalue.lua`）**：
  - 公开接口：`ArkFindUpvalue`（返回支持 `:Get()`/`:Set()`/`:Replace()` 与来源信息的 `slot`）、`ArkGetUpvalue`（一次性读取 `found, value, slot`）、`ArkSetUpvalue`、`ArkReplaceUpvalue`（保留函数包装链，支持按 `{ file = "..." }` 过滤来源）。需要多次读写同一 upvalue 时先 `Find` 再操作。
- **技能 State 持久化（`scripts/components/ark_skill.lua`）**：
  - 运行时状态必须用 `skill:SetState` / `GetState` / `HasState` / `RemoveState` / `ClearState` / `GetAllState`（随存档自动恢复，`Lock()` 与移除时自动清空），**禁止用闭包局部变量或直接读写 `skill.data.state`**；激活型技能应在 `OnActivate` 开头调用 `skill:ClearState()`。
