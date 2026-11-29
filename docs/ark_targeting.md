# ArkTargeting

源枢在服务端提供敌对选敌和命中判断。接口只读取战斗状态，伤害、控制、位移和目标切换由调用方执行。

| 接口 | 返回 |
| --- | --- |
| `CanHit(source, target, opts?)` | 目标当前符合受击和阵营规则时返回 `true`。 |
| `FindHitTargets(source, query)` | 返回符合条件的命中目标数组。 |
| `CanAutoTarget(actor, target, opts)` | 在命中资格基础上检查原版战斗体的 `CanTarget` 与 `threat`。 |
| `FindAutoTarget(actor, query)` | 返回排序后的最佳主动目标，没有目标时返回 `nil`。 |
| `FindAutoTargets(actor, query)` | 返回排序后的主动目标数组。 |

```lua
local targets = ArkTargeting.FindHitTargets(caster, { center = impact, radius = 4 })
local target = ArkTargeting.FindAutoTarget(guard, { radius = 8, threat = IsThreatToGuard })
```

- `source` 是实际效果来源，可以是无战斗组件的陷阱。主动索敌的 `actor` 使用自身战斗组件。
- 查询二选一。传 `radius` 搜索圆形范围，或传 `candidates` 筛选并去重已有实体数组。`center` 可为实体或 `Vector3`，默认取来源位置。已有候选模式的中心用于排序。
- `opts.filter(source, target)` 和 `query.filter(source, target)` 可进一步限制目标。主动索敌还必须提供 `threat(actor, target)`，用于护主、反击等行为判断。
- `priority(source, target)` 返回数值，越高越优先，再按水平距离和 GUID 排序。`limit` 在过滤和排序后截断。全量范围命中省略 `priority` 和 `limit` 时遍历顺序未定义。
- 归属跟随当前实体、随从与物品拥有者关系。需要持久归属的部署物可暴露 `ark_targeting_owner_userid`，或者通过来源选项 `ownerUserId` 提供稳定玩家 ID。在 PvP 中也保护同主单位，并保护归属不明的玩家阵营单位免受玩家阵营误伤。
- 延迟命中、持续伤害和逐目标控制在实际结算前再次调用 `CanHit`。技能自身负责效果免疫、主目标去重和治疗资格。
