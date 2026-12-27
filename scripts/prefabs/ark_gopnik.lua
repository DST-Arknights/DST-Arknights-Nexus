local Ally = require("ark_ally_utils")
local Targeting = require("ark_targeting")
local GopnikBrain = require("brains/ark_gopnikbrain")

local cfg = TUNING.ARK_GOPNIK
local assets = { Asset("ANIM", "anim/ark_gopnik.zip") }
local prefabs = { "small_puff", "groundpoundring_fx" }
for _, item in ipairs(cfg.LOOT) do
    if not table.contains(prefabs, item) then
        prefabs[#prefabs + 1] = item
    end
end
for _, item in ipairs(cfg.GEM_LOOT) do
    prefabs[#prefabs + 1] = item
end

local COMBAT_TAGS = { "_combat", "_health" }
local IGNORE_TAGS = { "INLIMBO", "invisible", "notarget", "debugnoattack", "playerghost", "NOCLICK" }
local IGNORED_TARGET_TAGS = { "ark_duck_lord", "ark_gopnik" }
local STUN_KEY = "ark_gopnik_stun"
local FLASH_KEY = "ark_gopnik_hit_flash"
local HIRE_FLOOR_KEY = "ark_gopnik_hired"
local ABSORB_KEY = "ark_gopnik_absorb"

-- Runtime only. Every bear respects the same per-target cooldown.
local stun_cooldowns = setmetatable({}, { __mode = "k" })

local function IsAlive(target)
    return target ~= nil and target:IsValid() and not target:IsInLimbo()
        and not IsEntityDeadOrGhost(target, true)
end

local function CanJoinConvoy(inst)
    return IsAlive(inst) and not inst._gopnik.terminal
end

local function IsHired(inst)
    return inst._gopnik.hired
end

local function GetEmployer(inst)
    local leader = inst:IsHired() and inst.components.follower:GetLeader() or nil
    return leader ~= nil and leader:IsValid() and leader:HasTag("player") and leader or nil
end

local function GetDuck(inst)
    local duck = inst._gopnik.duck
    return duck ~= nil and duck:IsValid() and duck or nil
end

local function GetFollowTarget(inst)
    local target
    if inst:IsHired() then
        target = inst:GetEmployer()
    else
        target = inst:GetDuck()
    end
    return IsAlive(target) and target or nil
end

local function IsReturningToDuck(inst)
    return inst._gopnik.return_deadline ~= nil
end

local function SayGopnikLine(inst, key)
    inst.components.talker:Chatter("ARK_GOPNIK." .. key, 0, cfg.TALK_DURATION, true)
end

local function PlayGopnikPuff(inst)
    local fx = SpawnPrefab("small_puff")
    if fx ~= nil then
        fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    end
end

local enemy_opts = {
    threat = function(_, target)
        return not target:HasAnyTag(unpack(IGNORE_TAGS)) and not target:HasAnyTag(unpack(IGNORED_TARGET_TAGS))
    end,
}

local function IsEnemyCandidate(inst, target)
    return Targeting.CanAutoTarget(inst, target, enemy_opts)
end

local function IsRevengeTarget(inst, target)
    return IsEnemyCandidate(inst, target) and target:HasTag("player")
        and inst._gopnik.revenge[target] and inst:IsNear(target, cfg.REVENGE_RADIUS)
end

local function GetChaseThreatForEmployer(inst, target, employer)
    if not IsEnemyCandidate(inst, target) or Ally.IsPlayerSide(target)
        or not employer:IsNear(target, cfg.CHASE_RADIUS) then
        return false
    end

    local combat = target.components.combat
    local employer_combat = employer.components.combat
    local group = target.components.grouptargeter
    return combat.target == employer or combat.target == inst
        or (group ~= nil and group:IsTargeting(employer))
        or (employer_combat ~= nil and (employer_combat.target == target
            or (employer_combat.lastattacker == target and employer_combat:GetLastAttackedTime() > GetTime() - cfg.OUT_OF_COMBAT_TIME)))
        or (target:HasTag("hostile") and inst:IsNear(target, cfg.CLOSE_ENEMY_RADIUS))
end

local function FindEmployerThreat(inst, employer)
    local combat = employer.components.combat
    if not inst:IsNear(employer, cfg.CHASE_RADIUS) then
        return nil
    end
    if combat ~= nil then
        if GetChaseThreatForEmployer(inst, combat.lastattacker, employer) then
            return combat.lastattacker
        elseif GetChaseThreatForEmployer(inst, combat.target, employer) then
            return combat.target
        end
    end
    return FindEntity(inst, cfg.SIGHT_RADIUS, function(target)
        return GetChaseThreatForEmployer(inst, target, employer)
    end, COMBAT_TAGS, IGNORE_TAGS)
end

local function FindGuardThreat(inst)
    local nearest, closest
    for player in pairs(inst._gopnik.revenge) do
        if IsRevengeTarget(inst, player) then
            local dist = inst:GetDistanceSqToInst(player)
            if nearest == nil or dist < closest then
                nearest, closest = player, dist
            end
        else
            inst._gopnik.revenge[player] = nil
        end
    end
    if nearest ~= nil then
        return nearest
    end

    local duck = inst:GetDuck()
    if IsAlive(duck) then
        local danger = duck:GetBodyguardThreat()
        if IsEnemyCandidate(inst, danger) and not Ally.IsPlayerSide(danger)
            and inst:IsNear(danger, cfg.CHASE_RADIUS) then
            return danger
        end
    end
end

local function FindCombatTarget(inst)
    if inst._gopnik.terminal or inst:IsReturningToDuck() then
        return nil
    end
    if inst:IsHired() then
        local employer = inst:GetEmployer()
        return IsAlive(employer) and FindEmployerThreat(inst, employer) or nil
    end
    return FindGuardThreat(inst)
end

local function MayStrike(inst, target)
    if inst._gopnik.terminal or inst:IsReturningToDuck() or not IsEnemyCandidate(inst, target) then
        return false
    end
    if target:HasTag("player") then
        return not inst:IsHired() and IsRevengeTarget(inst, target)
    end
    return not Ally.IsPlayerSide(target) and inst.components.combat.target == target
end

local function CanPunch(inst, target)
    return MayStrike(inst, target) and inst.components.combat:CanAttack(target)
end

local function IsPunchTarget(inst, target, pvp)
    if not target:HasTag("_health") or target:HasAnyTag(unpack(IGNORE_TAGS)) or target:HasTag("ark_duck_lord")
        or (target:HasTag("ark_gopnik") and not target:HasTag("player_aligned")) then
        return false
    end
    if target:HasTag("player") then
        if inst:IsHired() then
            return pvp
        end
        return IsRevengeTarget(inst, target)
    end
    return pvp or not Ally.IsPlayerSide(target, inst)
end

local function DoGopnikPunch(inst)
    local state = inst._gopnik
    if state.terminal or inst:IsReturningToDuck() then
        return
    end
    local combat = inst.components.combat
    state.last_combat = GetTime()

    local x, _, z = inst.Transform:GetWorldPosition()
    local angle = inst.Transform:GetRotation() * DEGREES
    local offset = cfg.PUNCH_IMPACT_OFFSET
    local impact = Vector3(x + offset * math.cos(angle), 0, z - offset * math.sin(angle))

    local wave = SpawnPrefab("groundpoundring_fx")
    if wave ~= nil then
        -- Match groundpounder: the radius-12 ring proxy applies scale twice.
        local scale = math.sqrt(cfg.CLEAVE_RADIUS / 12)
        wave.Transform:SetPosition(impact:Get())
        wave.Transform:SetScale(scale, scale, scale)
    end

    local pvp = TheNet:GetPVPEnabled()
    local hit = false
    local targets = Targeting.FindHitTargets(inst, {
        center = impact,
        radius = cfg.CLEAVE_RADIUS,
        filter = function(source, target)
            return IsPunchTarget(source, target, pvp)
        end,
    })
    for _, target in ipairs(targets) do
        if not inst:IsValid() or state.terminal then
            break
        end
        if Targeting.CanHit(inst, target) then
            if not hit then
                hit = true
                inst.SoundEmitter:PlaySound(cfg.SOUNDS.HIT)
                ShakeAllCameras(CAMERASHAKE.VERTICAL, .25, .025, .45, inst, 16)
            end
            state.punching = target
            combat:DoAttack(target, nil, nil, nil, nil, cfg.CLEAVE_RADIUS, impact)
            state.punching = nil
        end
    end
end

local function OnHitOther(inst, data)
    local target = data ~= nil and data.target or nil
    if target ~= inst._gopnik.punching or not Targeting.CanHit(inst, target) or (data.damageresolved or 0) <= 0 then
        return
    end

    if target:HasTag("player") then
        target:PushEvent("knockback", { knocker = inst, radius = cfg.PLAYER_KNOCKBACK_RADIUS,
            strengthmult = cfg.PLAYER_KNOCKBACK_MULT, forcelanded = true })
    elseif (stun_cooldowns[target] or 0) <= GetTime() then
        local duration = target:HasTag("epic") and cfg.EPIC_STUN_DURATION or cfg.STUN_DURATION
        if ApplyControl(target, STUN_KEY, duration) ~= nil then
            stun_cooldowns[target] = GetTime() + cfg.STUN_COOLDOWN
        end
    end
end

local function PierceGopnikArmor(next, combat, attacker, damage, weapon, stimuli, spdamage, from_doattack)
    if spdamage ~= nil and (spdamage.true_damage or 0) > 0 then
        local multiplier = 1 - combat.inst.components.health.externalabsorbmodifiers:Get()
        if multiplier > 0 then
            -- The native hit still combines the damage types, applies remaining absorb/limits,
            -- and emits a single health delta. Undo just this prefab's armor on true damage.
            spdamage = shallowcopy(spdamage)
            spdamage.true_damage = spdamage.true_damage * (multiplier + cfg.ABSORB) / multiplier
        end
    end
    return next(combat, attacker, damage, weapon, stimuli, spdamage, from_doattack)
end

local function SetHired(inst, hired)
    inst._gopnik.hired = hired
    local floors = inst.components.health.minhealthmodifiers
    if hired then
        floors:SetModifier(inst, cfg.RETREAT_HEALTH, HIRE_FLOOR_KEY)
        inst:AddTag("player_aligned")
    else
        floors:RemoveModifier(inst, HIRE_FLOOR_KEY)
        inst:RemoveTag("player_aligned")
    end
end

local function ResetChase(inst)
    local state = inst._gopnik
    state.revenge = {}
    state.leave_deadline = nil
    inst.components.combat:DropTarget()
    inst.components.locomotor:Stop()
    if inst.sg:HasStateTag("attack") then
        inst.sg:GoToState("idle")
    end
end

local function Hire(inst, player)
    if not inst:CanJoinConvoy() or not IsAlive(player) or not player:HasTag("player")
        or player == inst:GetEmployer() then
        return false
    end

    local replacing = inst:IsHired()
    ResetChase(inst)
    local state = inst._gopnik
    state.return_deadline = nil
    state.employer_userid = player.userid
    SetHired(inst, true)
    inst.components.follower:SetLeader(player)
    inst:SayGopnikLine(replacing and "REHIRED" or "HIRED")
    return true
end

local function IsSuitableReturnPoint(point)
    local map = TheWorld.Map
    return not map:IsPointNearHole(point) and map:CanCastAtPoint(point, false, false, .65)
end

local function TeleportToDuck(inst, duck)
    local origin = duck:GetPosition()
    local offset = FindWalkableOffset(origin, math.random() * TWOPI, cfg.FOLLOW_TARGET, 12,
        true, false, IsSuitableReturnPoint, false, false)
    if offset == nil then
        offset = FindWalkableOffset(origin, math.random() * TWOPI, cfg.FOLLOW_MAX + 1, 12,
            false, false, IsSuitableReturnPoint, false, false)
    end
    local position = offset ~= nil and origin + offset or origin
    inst.components.locomotor:Stop()
    inst:PlayGopnikPuff()
    inst.Physics:Teleport(position:Get())
    inst:PlayGopnikPuff()
    inst._gopnik.return_deadline = nil
end

local function BindDuck(inst, duck, returning)
    if not inst:CanJoinConvoy() or not IsAlive(duck) then
        return false
    end

    local was_hired = inst:IsHired()
    local state = inst._gopnik
    ResetChase(inst)
    state.duck = duck
    state.employer_userid = nil
    state.return_deadline = nil
    inst.visitor_managed = duck.visitor_managed == true
    SetHired(inst, false)
    inst.components.follower:SetLeader(duck)
    if returning then
        if inst:IsAsleep() or not inst:IsNear(duck, cfg.RETURN_RADIUS) then
            TeleportToDuck(inst, duck)
        elseif not inst:IsNear(duck, cfg.FOLLOW_MAX) then
            state.return_deadline = GetTime() + cfg.RETURN_TIMEOUT
        end
        if was_hired then
            inst:SayGopnikLine("RECALLED")
        end
    end
    return true
end

local function Provoke(inst, source)
    if not inst:CanJoinConvoy() or inst:IsHired() then
        return false
    end

    local player = Ally.ResolvePlayer(source, inst)
    if IsEnemyCandidate(inst, player) and inst:IsNear(player, cfg.REVENGE_RADIUS) then
        inst._gopnik.revenge[player] = true
        inst._gopnik.return_deadline = nil
        inst.components.combat:SetTarget(player)
        return true
    end
    return false
end

local function FlashHit(inst)
    local state = inst._gopnik
    if state.flash_task ~= nil then
        state.flash_task:Cancel()
    end
    inst.components.colouradder:PushColour(FLASH_KEY, .3, .3, .3, 0)
    state.flash_task = inst:DoTaskInTime(cfg.HIT_FLASH_TIME, function(inst)
        inst.components.colouradder:PopColour(FLASH_KEY)
        inst._gopnik.flash_task = nil
    end)
end

local function ReportAggression(inst, source)
    if not inst:IsHired() and Ally.IsPlayerSide(source, inst) then
        local duck = inst:GetDuck()
        if IsAlive(duck) then
            duck:OnBodyguardAttacked(Ally.ResolvePlayer(source, inst) or source)
        else
            inst:Provoke(source)
        end
    end
end

local function OnHealthDelta(inst, data)
    local state = inst._gopnik
    if data == nil or data.newpercent >= data.oldpercent or state.loading or state.terminal then
        return
    end
    state.last_combat = GetTime()
    FlashHit(inst)
    ReportAggression(inst, data.afflicter)
end

local function OnAttacked(inst, data)
    if data ~= nil and data.from_doattack and (data.damageresolved or 0) <= 0
        and not inst._gopnik.loading and not inst._gopnik.terminal then
        ReportAggression(inst, data.attacker)
    end
end

local function BeginTerminal(inst, mode)
    local state = inst._gopnik
    state.terminal = mode
    state.return_deadline = nil
    state.employer_userid = nil
    state.duck = nil
    inst.components.combat:DropTarget()
    inst.components.follower:SetLeader(nil)
    inst.components.follower:ClearCachedPlayerLeader()
    inst.components.locomotor:Stop()
    inst.components.freezable:Reset()
    inst:StopBrain("ark_gopnik_terminal")
    inst:AddTag("NOCLICK")
end

local function Depart(inst, mode)
    if inst._gopnik.terminal then
        return
    end

    BeginTerminal(inst, mode)
    inst.persists = false
    inst.components.health:SetInvincible(true)
    if mode == "retreat" and inst.visitor_managed then
        TheWorld:PushEvent("ark_gopnik_injured", { bear = inst })
    end
    if inst:IsAsleep() then
        inst:DoTaskInTime(0, inst.Remove)
    else
        inst.entity:SetCanSleep(false)
        inst.sg:GoToState(mode)
    end
end

local function OnMinHealth(inst, data)
    local state = inst._gopnik
    if state.hired and not state.loading and not state.terminal
        and (data == nil or data.cause ~= "file_load")
        and inst.components.health.currenthealth <= cfg.RETREAT_HEALTH then
        Depart(inst, "retreat")
    end
end

local function LeaveWithDuck(inst)
    if not inst:IsHired() then
        Depart(inst, "depart")
    end
end

local function OnDuckRemoved(inst, aggressive)
    local state = inst._gopnik
    state.duck = nil
    state.return_deadline = nil
    if inst:IsHired() or state.terminal then
        return
    end

    inst.components.follower:SetLeader(nil)
    if aggressive and FindGuardThreat(inst) ~= nil then
        state.leave_deadline = GetTime() + cfg.AFTER_DUCK_CHASE_TIME
    else
        inst:LeaveWithDuck()
    end
end

local function DropGopnikLoot(inst)
    if inst._gopnik.loot_dropped then
        return
    end
    inst._gopnik.loot_dropped = true
    inst.persists = false
    local lootdropper = inst.components.lootdropper
    for _, item in ipairs(cfg.LOOT) do
        lootdropper:SpawnLootPrefab(item)
    end
    lootdropper:SpawnLootPrefab(cfg.GEM_LOOT[math.random(#cfg.GEM_LOOT)])
end

local function OnDeath(inst, data)
    local state = inst._gopnik
    if state.loading or state.terminal then
        return
    end
    ReportAggression(inst, data ~= nil and data.afflicter or nil)
    BeginTerminal(inst, "death")
    if inst:IsAsleep() then
        inst:DropGopnikLoot()
        inst:DoTaskInTime(0, inst.Remove)
    else
        inst.entity:SetCanSleep(false)
        inst.sg:GoToState("death")
    end
end

local function Tick(inst)
    local state = inst._gopnik
    if state.terminal or state.loading then
        return
    end
    local now = GetTime()
    if state.return_deadline ~= nil then
        local duck = inst:GetDuck()
        if not IsAlive(duck) then
            inst:OnDuckRemoved(false)
            return
        elseif inst:IsNear(duck, cfg.FOLLOW_MAX) then
            state.return_deadline = nil
        elseif inst:IsAsleep() or now >= state.return_deadline then
            TeleportToDuck(inst, duck)
        end
    end

    local combat = inst.components.combat
    local target = not inst:IsAsleep() and FindCombatTarget(inst) or nil
    if state.leave_deadline ~= nil and (target == nil or now >= state.leave_deadline) then
        inst:LeaveWithDuck()
        return
    end
    if target ~= combat.target and not inst.sg:HasStateTag("attack") then
        combat:SetTarget(target)
    end
    if target == nil and now >= state.last_combat + cfg.OUT_OF_COMBAT_TIME then
        local health = inst.components.health
        if health:IsHurt() then
            health:DoDelta(cfg.HEAL_PER_SECOND * cfg.SCAN_INTERVAL, true, "ark_gopnik_recovery")
        end
    end
end

local function OnPlayerJoined(inst, player)
    local state = inst._gopnik
    if not state.terminal and state.hired and state.employer_userid ~= nil
        and player ~= nil and player.userid == state.employer_userid then
        inst.components.follower:SetLeader(player)
    end
end

local function OnSave(inst, data)
    local state = inst._gopnik
    local duck = inst:GetDuck()
    local employer = inst:GetEmployer()
    local now = GetTime()
    local refs = {}
    data.gopnik = {
        visitor_managed = inst.visitor_managed or nil,
        hired = state.hired or nil,
        duck = duck ~= nil and duck.GUID or nil,
        employer = employer ~= nil and employer.GUID or nil,
        employer_userid = state.employer_userid,
        return_left = state.return_deadline ~= nil and math.max(0, state.return_deadline - now) or nil,
        leave_left = state.leave_deadline ~= nil and math.max(0, state.leave_deadline - now) or nil,
        revenge = {},
    }
    for _, guid in pairs({ data.gopnik.duck, data.gopnik.employer }) do
        refs[#refs + 1] = guid
    end
    for player in pairs(state.revenge) do
        if IsRevengeTarget(inst, player) then
            data.gopnik.revenge[#data.gopnik.revenge + 1] = { guid = player.GUID, userid = player.userid }
            refs[#refs + 1] = player.GUID
        end
    end
    return #refs > 0 and refs or nil
end

local function GetSavedEntity(newents, guid)
    local entry = guid ~= nil and newents[guid] or nil
    return entry ~= nil and entry.entity or nil
end

local function FindPlayerByUserID(userid)
    if userid ~= nil then
        for _, player in ipairs(AllPlayers) do
            if player.userid == userid then
                return player
            end
        end
    end
end

local function OnPreLoad(inst, data)
    inst._gopnik.loading = data ~= nil
    local saved = data ~= nil and data.gopnik or nil
    if saved ~= nil then
        inst.visitor_managed = saved.visitor_managed == true
        SetHired(inst, saved.hired == true)
    end
end

local function OnLoadPostPass(inst, newents, data)
    local state = inst._gopnik
    state.loading = false
    if inst.components.health:IsDead() then
        OnDeath(inst)
        return
    end
    local saved = data ~= nil and data.gopnik or nil
    if saved == nil then
        return
    end
    if state.duck == nil then
        state.duck = GetSavedEntity(newents, saved.duck)
    end
    if inst:IsHired() then
        state.employer_userid = state.employer_userid or saved.employer_userid
        local employer = inst:GetEmployer() or GetSavedEntity(newents, saved.employer)
            or FindPlayerByUserID(state.employer_userid)
        if employer ~= nil then
            inst.components.follower:SetLeader(employer)
        end
    elseif state.duck ~= nil then
        inst.components.follower:SetLeader(state.duck)
    end

    local now = GetTime()
    if state.return_deadline == nil and saved.return_left ~= nil then
        state.return_deadline = now + saved.return_left
    end
    if state.leave_deadline == nil and saved.leave_left ~= nil then
        state.leave_deadline = now + saved.leave_left
    end
    for _, attacker in ipairs(saved.revenge or {}) do
        local player = GetSavedEntity(newents, attacker.guid) or FindPlayerByUserID(attacker.userid)
        if player ~= nil then
            state.revenge[player] = true
        end
    end
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()
    MakeCharacterPhysics(inst, cfg.MASS, cfg.PHYSICS_RADIUS)
    inst.Transform:SetTwoFaced()
    inst.Transform:SetScale(cfg.SCALE, cfg.SCALE, cfg.SCALE)
    inst.AnimState:SetBank("ark_gopnik")
    inst.AnimState:SetBuild("ark_gopnik")
    inst.AnimState:PlayAnimation("Idle", true)
    inst.MiniMapEntity:SetIcon("ark_gopnik.tex")
    inst.MiniMapEntity:SetCanUseCache(false)
    inst:AddTag("character")
    inst:AddTag("ark_gopnik")

    local talker = inst:AddComponent("talker")
    talker.offset = Vector3(0, -600, 0)
    talker:MakeChatter()
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        return inst
    end

    inst._gopnik = { hired = false, revenge = {}, last_combat = GetTime() }
    inst.visitor_managed = false
    inst.CanJoinConvoy = CanJoinConvoy
    inst.GetEmployer = GetEmployer
    inst.IsHired = IsHired
    inst.GetDuck = GetDuck
    inst.GetFollowTarget = GetFollowTarget
    inst.IsReturningToDuck = IsReturningToDuck
    inst.BindDuck = BindDuck
    inst.Hire = Hire
    inst.Provoke = Provoke
    inst.LeaveWithDuck = LeaveWithDuck
    inst.OnDuckRemoved = OnDuckRemoved
    inst.CanPunch = CanPunch
    inst.DoGopnikPunch = DoGopnikPunch
    inst.DropGopnikLoot = DropGopnikLoot
    inst.PlayGopnikPuff = PlayGopnikPuff
    inst.SayGopnikLine = SayGopnikLine
    inst.OnSave = OnSave
    inst.OnPreLoad = OnPreLoad
    inst.OnLoadPostPass = OnLoadPostPass

    inst:AddComponent("inspectable")
    inst:AddComponent("colouradder")
    inst:AddComponent("lootdropper")
    local follower = inst:AddComponent("follower")
    follower:KeepLeaderOnAttacked()
    follower.keepdeadleader = true
    local locomotor = inst:AddComponent("locomotor")
    locomotor.walkspeed = cfg.WALK_SPEED
    locomotor.runspeed = cfg.RUN_SPEED
    locomotor:SetAllowPlatformHopping(false)

    local health = inst:AddComponent("health")
    health:SetMaxHealth(cfg.HEALTH)
    health.externalabsorbmodifiers:SetModifier(inst, cfg.ABSORB, ABSORB_KEY)
    health.nofadeout = true

    local combat = inst:AddComponent("combat")
    combat:SetDefaultDamage(cfg.DAMAGE)
    combat.playerdamagepercent = cfg.PLAYER_DAMAGE_MULT
    combat:SetPlayerStunlock(PLAYERSTUNLOCK.RARELY)
    combat:SetAttackPeriod(cfg.ATTACK_DURATION)
    combat:SetRange(cfg.ATTACK_RANGE, cfg.HIT_RANGE)
    ArkHookFunction(combat, "GetAttacked_Internal", PierceGopnikArmor)

    local freezable = MakeLargeFreezableCharacter(inst)
    freezable:SetResistance(cfg.FREEZE_RESISTANCE)
    freezable:SetDefaultWearOffTime(cfg.FREEZE_DURATION)
    freezable.diminishingreturns = true
    ArkHookFunction(freezable, "Freeze", function(next, component, duration)
        if not component:IsFrozen() then
            return next(component, math.min(duration or cfg.FREEZE_DURATION, cfg.FREEZE_DURATION))
        end
    end)

    inst:SetStateGraph("SGark_gopnik")
    inst:SetBrain(GopnikBrain)
    inst:ListenForEvent("death", OnDeath)
    inst:ListenForEvent("minhealth", OnMinHealth)
    inst:ListenForEvent("healthdelta", OnHealthDelta)
    inst:ListenForEvent("attacked", OnAttacked)
    inst:ListenForEvent("onhitother", OnHitOther)
    inst:ListenForEvent("ms_playerjoined", function(_, player)
        OnPlayerJoined(inst, player)
    end, TheWorld)
    inst:DoPeriodicTask(cfg.SCAN_INTERVAL, Tick)

    return inst
end

return Prefab("ark_gopnik", fn, assets, prefabs)
