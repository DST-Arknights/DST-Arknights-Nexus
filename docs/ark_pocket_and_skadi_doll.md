# 神奇的小袋子与斯卡蒂小玩偶适配指南

`ark_pocket`（神奇的小袋子）与 `ark_skadi_doll`（斯卡蒂小玩偶）已内置于源枢（`DST-Arknights-Nexus`），其 Prefab、配方、动画、图标、音频与默认中英文文案均由源枢统一注册与维护。

下游角色模组（如舞女等）**无需自带重复 Prefab、配方或音画资产**；按需做角色专属检视语、配方/状态联动与旧档迁移即可。

---

## 一、神奇的小袋子（`ark_pocket`）技术契约

### 1.1 基础信息与资产注册

- **核心文件**：`modmain/ark_pocket.lua`、`scripts/prefabs/ark_pocket.lua`、`modmain.lua`
- **Prefab 名**：`ark_pocket`（已加入 `PrefabFiles`）
- **常驻标签（pristine）**：`ark_pocket`、`portablestorage`
- **配置项（`TUNING.ARK_POCKET`）**：
  - `PERISH_MULT = 0`（挂载 `preserver` 组件，内部食物 0 倍腐败速率；未带 `nocool` 标签，热食仍按原版速率缓冷）
- **配方**：`AddRecipe2("ark_pocket", { opalpreciousgem×1, tentaclespots×4, beeswax×2, nightmarefuel×4 }, TECH.MAGIC_THREE, { force_hint = true }, { "ARK_TECHNOLOGY", "CONTAINERS", "COOKING" })`
- **资产与小地图**：
  - 动画：`anim/ark_pocket.zip`（bank/build 均为 `ark_pocket`，动画含 `open`、`opend`、`close`、`closed`，`scrapbook_anim = "closed"`；容器界面复用原版 `anim/ui_icepack_2x3.zip`）
  - 图标与小地图：`images/inventoryimages/ark_pocket.{xml,tex}` 已通过 `RegisterInventoryItemAtlas` 与 `AddMinimapAtlas` 注册，prefab pristine 阶段已 `AddMiniMapEntity()` 并 `SetIcon("ark_pocket.tex")`
  - 其他特性：`MakeInventoryFloatable(inst, "med", nil, 0.75)`、`MakeHauntableLaunchAndDropFirstItem`

### 1.2 容器参数与交互行为

- **注册入口**：`containers.params.ark_pocket`（6 格 2×3 布局，`type = "chest"`，`ui_icepack_2x3`，`pos = Vector3(75, 195, 0)`，`side_align_tip = 160`，`slotbg` 使用 `images/hud2.xml` 的 `preparedfood_slot.tex`）
- **便携容器语义**：带 `portablestorage` 标签且服务端设 `container.droponopen = true`（贴合原版熊皮袋）：
  - 在玩家物品栏/骑乘中右键打开走 `start_pocket_rummage`，移动或被打断自动关闭；
  - 在箱子/切斯特等外部容器中右键打开会自动落地后展开；
  - 关闭状态可豁免毒菌蟾蜍孢子云腐蚀，且不会被 W.O.B.O.T./沃比误当作地面箱子存取。
- **开合动画与多人音效**：`skipopensnd = true`、`skipclosesnd = true`；`onopenfn`/`onclosefn` 负责首次打开/全部关闭时的开合动画，`onanyopenfn`/`onanyclosefn` 负责按 `data.doer`（兜底 `inst`）向每位操作者播放 `dontstarve/wilson/backpack_open` / `backpack_close`。

### 1.3 `itemtestfn` 过滤边界

`containers.params.ark_pocket.itemtestfn(container, item, slot)` 判定顺序：

1. **拦截**：`item == nil`、带 `ark_pocket` 标签、带 `replica.container` 或 `components.container` 的任意容器。
2. **放行**：带 `preparedfood` 标签的料理（位于新鲜度判断之前，支持无腐败料理如糖豆 `jellybean`）。
3. **放行**：带 `fresh` / `stale` / `spoiled` 标签之一，且带 `smallcreature` 标签（含活鱼、兔子等可腐败活体小生物）或任意 `edible_<FOODTYPE>` 标签的物品。
4. **其余一律拒绝**：明确**不包含** `icebox_valid` 分支（火腿棒、冰帽、西瓜帽、暖石、腐烂物等非食物/非可腐败活物不可放入）。

### 1.4 下游扩展点

- **角色检视语**：在子模组 PO 或 `STRINGS` 中提供 `STRINGS.CHARACTERS.<CHAR>.DESCRIBE.ARK_POCKET`（字符串）即可覆盖通用描述。
- **包装 `itemtestfn`**：若子模组需额外放行特定专属食物，请用 `ArkHookFunction(containers.params.ark_pocket, "itemtestfn", ...)` 包装而非直接覆盖，**且切勿破坏容器嵌套拦截（`ark_pocket` / `container`）**，同时注意 `itemtestfn` 在主客机双端均会执行（客户端只能访问 `replica` 与标签，禁止读取服务端 `components`）。
- **旧私有容器迁移**：见[第三节 3.4](#34-旧私有-prefab-存档迁移清单)。

---

## 二、斯卡蒂小玩偶（`ark_skadi_doll`）技术契约

### 2.1 基础信息、标签与配置

- **核心文件**：`modmain/ark_skadi_doll.lua`、`scripts/prefabs/ark_skadi_doll.lua`、`modmain.lua`
- **Prefab 名**：`ark_skadi_doll`（已加入 `PrefabFiles`）
- **标签**：
  - 常驻（pristine）：`ark_skadi_doll`
  - 动态（服务端维护、自动同步客机）：
    - `ark_skadi_doll_playing`：音乐正在播放
    - `ark_skadi_doll_upgraded`：已完成步行手杖移速升级（`OnLoad` 自动恢复）
- **配置项（`TUNING.ARK_SKADI_DOLL`）**：

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `DAPPERNESS` | `TUNING.DAPPERNESS_SMALL` | 手持回理智（`equippable.dapperness`） |
| `CANE_SPEED_MULT` | `TUNING.CANE_SPEED_MULT` | 手杖升级后的移速倍率（写入 `equippable.walkspeedmult`） |
| `MUSIC_EVENT` | `"ark_skadi_doll/music/undertide"` | FMOD 音乐事件路径 |
| `MUSIC_SOUND_NAME` | `"ark_skadi_doll_undertide"` | 挂在持有者 `SoundEmitter` 上的音轨名 |
| `MUSIC_VOLUME` | `0.4` | 播放音量系数 |
| `GLOW_PULSE_PERIOD` | `4.8` | 客户端深海呼吸泛光周期（秒） |

- **配方与资产**：
  - 配方：`AddRecipe2("ark_skadi_doll", { turf_shellbeach×2, beefalowool×2, silk×2 }, TECH.SCIENCE_TWO, { force_hint = true }, { "ARK_TECHNOLOGY", "TOOLS" })`
  - 动画：`anim/ark_skadi_doll.zip`（bank/build 为 `ark_skadi_doll`，symbol 含 `doll` 与 `swap_object`，动画 `idle`，`scrapbook_anim = "idle"`）
  - 图标：`images/inventoryimages/ark_skadi_doll.{xml,tex}`（`RegisterInventoryItemAtlas` 已注册；无小地图图标）
  - 音频：`sound/ark_skadi_doll.{fev,fsb}`（已在 `modmain.lua` 声明 `SOUNDPACKAGE` 与 `FILE`）
  - 其他特性：`MakeInventoryFloatable(inst, "med", nil, 0.75)`、`MakeHauntableLaunch`

### 2.2 动作机制（已移除 `trader`）

斯卡蒂小玩偶**不再挂载 `trader` 组件**，全部交互均通过专属动作完成，避免污染普通交易与背包整理：

1. **音乐开关动作 `ACTIONS.ARK_SKADI_DOLL_TOGGLE`**：
   - 属性：`priority = 1`、`instant = true`、`mount_valid = true`。
   - 挂接：`AddComponentAction("INVENTORY", "equippable", ...)`，仅在玩偶已装备且操作者物品栏打开时出现。
   - 动作文案：`stroverridefn` 按 `ark_skadi_doll_playing` 标签返回 `STRINGS.ARK_SKADI_DOLL.ACTION_STOP` / `STRINGS.ARK_SKADI_DOLL.ACTION_START`。
   - 服务端校验：检查 `IsEquipped()`、`GetGrandOwner() == doer`、`IsOpenedBy(doer)` 后调用 `item:ToggleSkadiMusic(doer)`。
2. **步行手杖升级动作 `ACTIONS.ARK_SKADI_DOLL_UPGRADE`**：
   - 属性：`priority = 10`、`mount_valid = true`，动作文案复用原版 `STRINGS.ACTIONS.UPGRADE.GENERIC`。
   - 挂接：`AddComponentAction("USEITEM", "inventoryitem", ...)`，仅当 `inst.prefab == "cane"`、目标带 `ark_skadi_doll` 且不带 `ark_skadi_doll_upgraded` 时触发（骑乘时仅允许升级自身持有的玩偶）；支持地上、背包、装备栏与容器内键鼠/手柄交互。
   - StateGraph：已为 `wilson` 与 `wilson_client` 注册 `ActionHandler(ACTIONS.ARK_SKADI_DOLL_UPGRADE, "doshortaction")`。
   - 服务端校验：检查实体有效、`inv:CanAccessItem(item)` 及持有中目标的可访问性，随后调用 `target:UpgradeWithCane(item, doer)`。

### 2.3 实体公开方法与存档格式

以下方法均挂载在服务端 `ark_skadi_doll` 实例上：

- `inst:ToggleSkadiMusic(doer)`：切换音乐播放状态。未装备时尝试开启返回 `false`；关闭时会停止持有者与自身音轨、移除 `ark_skadi_doll_playing` 并关闭泛光。
- `inst:SetUpgradedCane(enabled)`：直接设置是否已融合步行手杖（同步更新 `inst._upgrades.cane`、`ark_skadi_doll_upgraded` 标签与 `equippable.walkspeedmult`，后者自动同步至客机 `inventoryitem_replica`）。**旧档迁移请优先调用此方法**。
- `inst:UpgradeWithCane(item, doer)`：校验未升级且 `item.prefab == "cane"`，安全消耗 1 根手杖（兼容 `stackable`），调用 `SetUpgradedCane(true)`，并优先通过 `doer.SoundEmitter`（其次非 limbo 的 `inst.SoundEmitter`）播放 `dontstarve/common/telebase_gemplace`。
- **存档格式**：
  - `OnSave`：已升级时写入 `data.upgrades = { cane = true }`；未升级不写。
  - `OnLoad`：读取 `data.upgrades.cane == true` 并调用 `SetUpgradedCane`。
- **自动停播触发**：`OnUnequip`、`OnEquipToModel`、`SetOnDroppedFn`、`SetOnPutInInventoryFn`、`onremove`，以及持有者的 `death`、`ms_becameghost` 事件均会自动调用 `StopMusic`。

### 2.4 客户端呼吸泛光同步

- `AddPlayerPostInit` 在玩家实体上挂载 `inst._ark_skadi_doll_glowing`（`net_bool`，dirty 事件 `"ark_skadi_doll_glowing_dirty"`）。
- 非专服客户端监听 dirty 后以 `FRAMES` 本地驱动 `swap_object` 的 `SetSymbolBloom`、`SetSymbolLightOverride`、`SetSymbolAddColour`。
- **临时覆写保护**：每帧核对 `AnimState:GetSymbolOverride("swap_object") == hash("ark_skadi_doll")`；当玩家直接切换手持装备，或舞台剧/角色动作临时覆写 `swap_object` 时，客户端会立即清理已施加的 Bloom/自发光/叠色（不污染其他装备）。若仍处于播放态，定时任务保留，待 `swap_object` 恢复为 `ark_skadi_doll` 后自动继续呼吸泛光。

---

## 三、舞女适配关键联动点与避坑清单

### 3.1 音乐 / BGM 互斥与检测

- **音频属性**：`ark_skadi_doll/music/undertide` 归属 DST 标准分类 `set_music/soundtrack`（受音乐滑块及暂停/死亡/月风暴混音控制），3D World relative、Linear 衰减（`mindistance = 8`、`maxdistance = 28`）、`Stream` 音库（`maxstreams = 10`、`maxplaybacks = 8`）、无限循环、淡入/淡出时长为 `0`。
- **播放载体**：因装备中道具位于 `INLIMBO` 无实时坐标，音乐固定挂在**持有者 `owner.SoundEmitter`** 上，音轨名为 `TUNING.ARK_SKADI_DOLL.MUSIC_SOUND_NAME`（`"ark_skadi_doll_undertide"`）。
- **如何检测播放态**：
  ```lua
  local hand = player.components.inventory and player.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
  local is_playing = hand ~= nil and hand:HasTag("ark_skadi_doll") and hand:HasTag("ark_skadi_doll_playing")
  -- 客户端判断可用 replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) 配合上述标签
  ```
- **需要与角色专属演出/舞蹈 BGM 互斥时**：
  - **推荐（服务端）**：若演出需关闭玩偶音乐，直接调用 `hand:ToggleSkadiMusic(player)`（仅在 `hand:HasTag("ark_skadi_doll_playing")` 时调用），可一并同步清理音轨、标签与泛光状态；切勿仅手动 `KillSound("ark_skadi_doll_undertide")` 而不更新玩偶标签与 `_ark_skadi_doll_glowing`。
  - **禁止**：不要修改 `set_music/soundtrack` 分类音量来压低玩偶，以免连带静音原版 BGM 或破坏 `TheMixer`。
  - **注意**：当前玩偶与原版留声机一致，不会主动关闭 `components/dynamicmusic.lua`；若舞女自身有演出抑制原版 BGM 逻辑，可按上述方式同步决定是否关停玩偶。

### 3.2 图层交换（`swap_object` / `hand`）与自定义外观/舞蹈兼容

- **源枢实现方式**：
  - 装备玩偶时调用 `owner.AnimState:SetMultiSymbolExchange("swap_object", "hand")`，让玩偶显示在手掌前方；
  - 卸下玩偶时调用 `ClearSymbolExchanges()` 后，通过 `ReplaySkinnerSymbolExchanges(owner)` 依据 `owner.components.skinner` 与原版 `CLOTHING` 表重放皮肤交换；
  - 源枢**不再 Hook 全局 `SetSkinsOnAnim`**，改为通过 `ArkHookFunction` 挂接 `skinner` 的 `SetSkinMode`、`CopySkinsFromPlayer`、`SwapCopiedPlayerSkins`，在这些皮肤刷新清空交换后自动补回 `SetMultiSymbolExchange("swap_object", "hand")`。
- **下游角色避坑**：
  1. **非 `skinner` 路径清空交换**：如果舞女的面具、换装、变身或舞蹈状态机在 `skinner` 之外直接调用了 `inst.AnimState:ClearSymbolExchanges()`，会顺带清掉玩偶的 `swap_object`/`hand` 交换；请在清屏后检查手持物，若 `hand:HasTag("ark_skadi_doll")` 则补调 `inst.AnimState:SetMultiSymbolExchange("swap_object", "hand")`。
  2. **非 `CLOTHING` 表的自定义图层交换**：如果角色本体皮肤或特殊服饰依赖未登记在原版 `CLOTHING` / `BASE_TORSO_TUCK` / `BASE_LEGS_SIZE` / `BASE_FEET_SIZE` 中的自定义 `SetSymbolExchange` / `SetMultiSymbolExchange`，在卸下玩偶时会被 `ClearSymbolExchanges()` 清掉；建议监听 `unequip` 事件（当 `data.item` 含 `ark_skadi_doll` 标签时）在下一帧或回调尾部补回角色自身的非标准交换。
  3. **自定义舞蹈覆写 `swap_object`**：角色动作临时覆写 `swap_object` 不会导致泛光残留（见 2.4 节），但动作结束后请务必恢复 `ark_skadi_doll` 的 `swap_object` 覆写或重新应用当前手持物外观。

### 3.3 角色检视语结构

- `ark_pocket`：`STRINGS.CHARACTERS.<CHAR>.DESCRIBE.ARK_POCKET` 为**纯字符串**。
- `ark_skadi_doll`：`inspectable.getstatus` 返回 `"UPGRADED"` 或 `"GENERIC"`，因此角色专属检视语须为**表结构**，同时提供两个键：
  ```po
  msgctxt "STRINGS.CHARACTERS.<CHAR>.DESCRIBE.ARK_SKADI_DOLL.GENERIC"
  ...
  msgctxt "STRINGS.CHARACTERS.<CHAR>.DESCRIBE.ARK_SKADI_DOLL.UPGRADED"
  ...
  ```
  未配置时自动回退至源枢的 `STRINGS.CHARACTERS.GENERIC.DESCRIBE.ARK_SKADI_DOLL.{GENERIC,UPGRADED}`。

### 3.4 旧私有 Prefab 存档迁移清单

若下游模组历史版本曾内置过独立的「小袋子」或「斯卡蒂玩偶」Prefab，迁移至源枢内置版本时请遵循以下清单：

1. **禁止直接删除旧 Prefab 名**：老档读取不存在的 Prefab 会导致物品直接消失或报错。应保留轻量迁移 shim Prefab（仅注册旧 Prefab 名），在 `OnLoad` / `OnLoadPostPass` 或下一帧将其替换为 `SpawnPrefab("ark_pocket")` / `SpawnPrefab("ark_skadi_doll")`。
2. **容器内容完整转移（`ark_pocket`）**：迁移旧小袋子时，遍历旧容器全部槽位将内部物品（保留新鲜度/堆叠/存档数据）逐一移入新 `ark_pocket.components.container`，再把新袋子放回原容器槽位或原世界坐标；注意处理超额槽位（若旧袋格数大于 6 格，溢出物品安全掉落至持有者脚下或原坐标）及 `inventoryitem` 所有权归属。
3. **手杖升级状态恢复（`ark_skadi_doll`）**：迁移旧玩偶时，读取旧存档的手杖升级标记，对新生成的 `ark_skadi_doll` 调用 `new_doll:SetUpgradedCane(true)`（自动同步标签与移速，无需手动改 `equippable.walkspeedmult`）。
4. **原地替换位置**：按原实体所处位置（装备栏、背包/箱子槽位或地面坐标）原样放回，装备中旧玩偶替换后注意先移除旧实体再 `Equip` 新实体，避免 `OnUnequip` 顺序错乱。
5. **清理重复配方与重复资产**：
   - 移除下游模组中已迁移的重复配方（避免制作栏出现两份同名物品）；
   - 清理重复的 `.zip`、`.xml`/`.tex`、`.fev`/`.fsb` 与 `.fdp`/`.mp3`（尤其 `ark_skadi_doll.fsb` 约 1.9 MB），防止包体膨胀与 `RegisterInventoryItemAtlas` / `resolvefilepath` 同名路径冲突。

---

## 四、当前待实机验收项

以下项目目前仅完成静态代码、二进制结构与 PO 校验，合并或发布前建议在 DST 游戏内（含主机 + 客机联机）逐项实机验收：

1. **`ark_pocket` 便携容器与视觉**：
   - 物品栏/骑乘中右键触发 `start_pocket_rummage` 且移动自动关闭；普通箱子/切斯特/暗影切斯特内右键自动落地并正常播放 `open` → `opend` 动画；
   - 多人同时打开地面小袋子时，先开/后开/先关/后关均有开关音效；
   - 关闭状态下进入毒菌蟾蜍孢子云不腐败内部食物；丢在地上不被 W.O.B.O.T./沃比误存取；
   - `anim/ark_pocket.zip` 开合动画在边缘视口无裁剪闪烁（静态检测 `close` 第 0 帧存在轻微 `frameBounds` 越界）；
   - 落地后小地图正常显示 `ark_pocket.tex` 图标；糖豆可放入、火腿棒/冰帽/暖石/活鱼被拦截。
2. **`ark_skadi_doll` 升级、泛光与皮肤恢复**：
   - 手持步行手杖在地上、背包、装备栏、箱子内（键鼠及手柄）均可触发 `Upgrade` 升级并听到升级音效，升级后移速在主客机预测一致且读档保留；
   - 开启音乐播放中直接右键切换其他手持装备（房主与远程客机均测），以及舞台剧等临时覆写 `swap_object` 场景，新装备无蓝色泛光/Bloom 残留；
   - 穿戴裙摆/裤腿/鞋袜皮肤时装备与卸下玩偶，以及衣柜换装、复活、换身/复制皮肤后，玩偶手掌置前与皮肤原有层级均无错位。
3. **`ark_skadi_doll` 音频实听**：
   - 验证 `set_music/soundtrack` 受音乐滑块、暂停、死亡、月风暴控制；
   - 在近/中/远距离及双客户端互听下验证 `mindistance=8` / `maxdistance=28`（Linear）配合 `MUSIC_VOLUME=0.4` 的响度与衰减过渡，以及与原版 `dynamicmusic` 同时播放和启停无淡入淡出的实际听感；
   - 验证联机跨视野进入或中途加入房间时，持续循环音乐的同步表现。
