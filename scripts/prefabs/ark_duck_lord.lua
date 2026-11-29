local Ally = require("ark_ally_utils")
local Shop = require("ark_duck_lord_shop")
local Relations = require("ark_duck_lord_relations")
local DuckLordBrain = require("brains/ark_duck_lordbrain")
local cfg = TUNING.ARK_DUCK_LORD

local assets = { Asset("ANIM", "anim/ark_duck_lord.zip") }
local prefabs = {
    "ark_duck_lord_purse", "ark_item_gold1", "ark_item_gold2", "small_puff", "ark_gopnik",
}
local COMBAT_TAGS = { "_combat", "_health" }
local IGNORE_TAGS = { "INLIMBO", "invisible", "notarget", "debugnoattack", "player", "playerghost", "NOCLICK" }
local FIRE_TAGS = { "fire" }
local SAFE_FIRE_TAGS = { "INLIMBO", "campfire" }
local ESCAPE_TIMER = "ark_duck_escape"
local COIN_TIMER = "ark_duck_idle_coin"
local FAREWELL_TIMER = "ark_duck_hire_farewell"
local FLASH_KEY = "ark_duck_hit_flash"
local GOLD_BUNDLE_VALUE = 10000 -- Matches ark_item_gold2 in ark_item_declare.lua.

local function RandomIn(range)
    return math.random(range[1], range[2])
end

local function IsVisibleEntity(target)
    return target ~= nil and target:IsValid() and target.Transform ~= nil
        and not target:IsInLimbo() and target.entity:IsVisible()
end

local function IsThreatSource(target)
    return IsVisibleEntity(target) and not IsEntityDeadOrGhost(target)
end

local function GetBodyguard(inst)
    local bear = inst._duck.bodyguard
    return bear ~= nil and bear:IsValid() and bear:CanJoinConvoy() and bear or nil
end

local function SpeakDuckLine(inst, key, variant)
    inst._duck.next_line = GetTime() + cfg.TALK_COOLDOWN
    inst.components.talker:Chatter("ARK_DUCK_LORD.LINES." .. key, variant, cfg.TALK_DURATION, true)
end

local function CancelLostCoinLine(inst)
    local state = inst._duck
    if state.lost_coin_line_task ~= nil then
        state.lost_coin_line_task:Cancel()
        state.lost_coin_line_task = nil
    end
end

local function SayDuckLine(inst, key, force)
    local state = inst._duck
    CancelLostCoinLine(inst)
    if not force and GetTime() < state.next_line then
        return false
    end

    local variant = math.random(#STRINGS.ARK_DUCK_LORD.LINES[key])
    if key == "IDLE" and variant == 1 then -- The line about noticing the missing coin.
        state.lost_coin_line_task = inst:DoTaskInTime(cfg.LOST_COIN_LINE_DELAY, function(inst)
            state.lost_coin_line_task = nil
            if not inst:IsAsleep() and inst:CanLeaveNaturally() then
                SpeakDuckLine(inst, key, variant)
            end
        end)
    else
        SpeakDuckLine(inst, key, variant)
    end
    return true
end

local function Quack(inst, force)
    local now = GetTime()
    if not inst.sg:HasStateTag("running") and (force or now >= inst._duck.next_quack) then
        inst._duck.next_quack = now + cfg.QUACK_COOLDOWN
        inst.SoundEmitter:PlaySound(cfg.SOUNDS.RUN)
    end
end

local function CanTrade(inst)
    local state = inst._duck
    local panicking = state.panicking and (not inst:IsAsleep() or GetTime() < state.danger_until)
    return not (state.escaping or panicking or state.terminal or inst.components.health:IsDead()
        or inst.components.controllable:IsControlled() or inst.components.freezable:IsFrozen())
end

local function RefreshTrading(inst)
    Shop.Refresh(inst)
end

local function GetRelationshipStatus(inst)
    return Relations.GetWorld():GetStatus()
end

local function GetShopMode(inst)
    local state = inst._duck
    if state.apology_visit == nil or not CanTrade(inst) then
        return nil
    end
    local grudge = Relations.GetWorld().grudge
    if state.apology_visit then
        return grudge and "apology" or nil
    elseif not grudge then
        return state.farewell and "farewell" or "normal"
    end
end

local function CanHireGopnik(inst, doer)
    local mode = GetShopMode(inst)
    if (mode ~= "normal" and mode ~= "farewell") or Relations.GetWorld().affinity < cfg.TRUSTED_THRESHOLD then
        return false
    end
    local bear = GetBodyguard(inst)
    return bear ~= nil and (bear:GetDuck() == inst or (inst._duck.farewell and bear:IsHired()))
        and (doer == nil or (not bear:IsHired() or bear:GetEmployer() ~= doer))
end

local function HireGopnik(inst, doer)
    if doer == nil or not inst:CanHireGopnik(doer) or not GetBodyguard(inst):Hire(doer) then
        return false
    end
    local state = inst._duck
    if not state.farewell then
        state.farewell = true
        inst.components.locomotor:Stop()
        inst.components.timer:StartTimer(FAREWELL_TIMER, cfg.HIRE_FAREWELL_TIME)
        inst:SayDuckLine("FAREWELL", true)
    end
    Shop.Refresh(inst, true)
    return true
end

local function OnBodyguardRemoved(inst, bear)
    if inst._duck.bodyguard == bear then
        inst:SetBodyguard(nil)
    end
end

local function SetBodyguard(inst, bear)
    local state = inst._duck
    local previous = state.bodyguard
    if previous ~= bear then
        if previous ~= nil then
            inst:RemoveEventCallback("death", state.on_bodyguard_removed, previous)
            inst:RemoveEventCallback("onremove", state.on_bodyguard_removed, previous)
        end
        state.bodyguard = bear
        if bear ~= nil then
            state.bodyguard_issued = true
            inst:ListenForEvent("death", state.on_bodyguard_removed, bear)
            inst:ListenForEvent("onremove", state.on_bodyguard_removed, bear)
        end
        Shop.Refresh(inst, true)
    end
end

local function SpawnBodyguard(inst)
    local bear = SpawnPrefab("ark_gopnik")
    if bear ~= nil then
        local position = inst:GetPosition()
        local offset = FindWalkableOffset(position, math.random() * TWOPI, 3 + math.random(), 12, true, false,
            function(point)
                return not TheWorld.Map:IsPointNearHole(point) and TheWorld.Map:CanCastAtPoint(point, false, false, 1)
            end, false, false)
        bear.Physics:Teleport((offset ~= nil and position + offset or position):Get())
        bear.visitor_managed = inst.visitor_managed
        bear:BindDuck(inst, false)
    end
    return bear
end

local function IsChasingNearbyPlayer(inst, hunter, target)
    return IsVisibleEntity(target) and target:HasTag("player") and not IsEntityDeadOrGhost(target, true)
        and inst:IsNear(target, cfg.DANGER_ENTER)
        and hunter:IsNear(target, cfg.DANGER_ENTER)
end

local function FindCombatDanger(inst, radius, boss_radius)
    local closest
    local guard = GetBodyguard(inst)
    if guard ~= nil and guard:IsHired() then
        guard = nil
    end
    local x, y, z = inst.Transform:GetWorldPosition()
    for _, hunter in ipairs(TheSim:FindEntities(x, y, z, radius, COMBAT_TAGS, IGNORE_TAGS)) do
        local combat = hunter.components.combat
        if hunter ~= inst and hunter ~= inst._duck.bodyguard and combat ~= nil
            and IsThreatSource(hunter) and not Ally.IsPlayerSide(hunter) then
            local target = combat.target
            local group = hunter.components.grouptargeter
            if target == inst or (guard ~= nil and target == guard)
                or (group ~= nil and group:IsTargeting(inst))
                or IsChasingNearbyPlayer(inst, hunter, target)
                or hunter:HasTag("hound")
                or (hunter:HasTag("epic") and hunter:HasTag("hostile") and inst:IsNear(hunter, boss_radius)) then
                closest = closest or hunter
                Relations.TrackThreat(inst, hunter)
            end
        end
    end
    return closest
end

local function FindFire(inst, radius)
    local closest
    local x, y, z = inst.Transform:GetWorldPosition()
    for _, source in ipairs(TheSim:FindEntities(x, y, z, radius, FIRE_TAGS, SAFE_FIRE_TAGS)) do
        local burnable = source.components.burnable
        if source ~= inst and IsVisibleEntity(source) and burnable ~= nil and burnable:IsBurning() then
            Relations.TrackFire(inst, source)
            closest = closest or source
        end
    end
    return closest
end

local function IsInFire(inst)
    local health = inst.components.health
    local burnable = inst.components.burnable
    return health.takingfiredamage or health:GetLunarBurnFlags() ~= 0 or burnable:IsBurning()
end

local function SetPanicking(inst, panicking)
    local state = inst._duck
    if state.panicking ~= panicking then
        state.panicking = panicking
        RefreshTrading(inst)
        if panicking then
            Quack(inst)
            inst:SayDuckLine("PANIC")
        else
            inst.components.locomotor:Stop()
        end
    end
end

local function RememberDanger(inst, source, duration)
    local state = inst._duck
    if not (state.escaping or state.terminal) then
        local expires = GetTime() + duration
        state.danger_until = math.max(state.danger_until, expires)
        if source ~= inst and IsThreatSource(source) then
            Relations.TrackThreat(inst, source)
            state.event_source = source
            state.event_until = expires
            state.threat = source
        end
        SetPanicking(inst, true)
    end
end

local function ScanDanger(inst)
    local state = inst._duck
    if state.terminal or state.escaping or inst.components.health:IsDead() then
        return
    end

    local now = GetTime()
    local keeping_distance = state.panicking and now < state.danger_until
    local radius = keeping_distance and cfg.DANGER_LEAVE or cfg.DANGER_ENTER
    local boss_radius = keeping_distance and cfg.BOSS_LEAVE or cfg.BOSS_ENTER
    local fire = FindFire(inst, keeping_distance and cfg.FIRE_LEAVE or cfg.FIRE_ENTER)
    local combat_threat = FindCombatDanger(inst, radius, boss_radius)
    local threat = fire or combat_threat
    Relations.Prune(inst)
    if threat ~= nil or IsInFire(inst) then
        state.danger_until = math.max(state.danger_until, now + cfg.PANIC_MEMORY)
    end
    if inst.components.burnable:IsBurning() then
        Relations.TrackFire(inst, inst)
    end

    if now >= state.event_until or not IsThreatSource(state.event_source)
        or not inst:IsNear(state.event_source, cfg.SCARE_TRACK_DISTANCE) then
        state.event_source = nil
    end
    state.threat = threat or state.event_source
    state.combat_threat = combat_threat or state.event_source
    SetPanicking(inst, now < state.danger_until)
end

local function StopScan(inst)
    local state = inst._duck
    CancelLostCoinLine(inst)
    if state.scan_task ~= nil then
        state.scan_task:Cancel()
        state.scan_task = nil
    end
end

local function StartScan(inst)
    local state = inst._duck
    if state.scan_task == nil and not inst:IsAsleep() and not state.terminal and not state.escaping then
        state.scan_task = inst:DoPeriodicTask(cfg.SENSOR_INTERVAL, ScanDanger, 0)
    end
end

local function GetDuckHunter(inst)
    local state = inst._duck
    local source = state.escaping and state.attacker or state.threat
    if state.escaping and not IsThreatSource(source) and state.attacker_userid ~= nil then
        for _, player in ipairs(AllPlayers) do
            if player.userid == state.attacker_userid then
                source = player
                state.attacker = player
                break
            end
        end
    end
    local distance = state.escaping and cfg.ESCAPE_TRACK_DISTANCE or cfg.SCARE_TRACK_DISTANCE
    return IsThreatSource(source) and inst:IsNear(source, distance) and source or nil
end

local function GetBodyguardThreat(inst)
    local state = inst._duck
    local source = state.combat_threat or state.event_source
    return state.panicking and IsThreatSource(source) and source.components.combat ~= nil and source or nil
end

local function DropStack(inst, prefab, count)
    while count > 0 do
        local loot = inst.components.lootdropper:SpawnLootPrefab(prefab)
        if loot == nil then
            return
        end
        local stackable = loot.components.stackable
        local size = 1
        if stackable ~= nil then
            size = math.min(count, loot.replica.stackable:MaxSize())
            stackable:SetStackSize(size)
        end
        count = count - size
    end
end

local function ShedCoins(inst, percent, play_sound)
    local state = inst._duck
    local threshold = cfg.COIN_THRESHOLDS[state.coin_stage + 1]
    local dropped = false
    while threshold ~= nil and percent <= threshold do
        state.coin_stage = state.coin_stage + 1
        DropStack(inst, "ark_item_gold1", RandomIn(cfg.COINS_PER_THRESHOLD))
        dropped = true
        threshold = cfg.COIN_THRESHOLDS[state.coin_stage + 1]
    end
    if dropped and play_sound then
        Quack(inst)
    end
end

local function DropDuckLoot(inst)
    local state = inst._duck
    if state.loot_dropped then
        return
    end
    state.loot_dropped = true
    inst.persists = false

    for _, item in ipairs(Shop.GetRemaining(inst)) do
        DropStack(inst, item.product, item.count)
    end

    local refund = math.floor(Shop.GetSpent(inst) * cfg.REFUND_FRACTION)
    DropStack(inst, "ark_item_gold2", RandomIn(cfg.BASE_PAYOUT) + math.floor(refund / GOLD_BUNDLE_VALUE))
    local remainder = refund % GOLD_BUNDLE_VALUE
    if remainder > 0 then
        local purse = inst.components.lootdropper:SpawnLootPrefab("ark_duck_lord_purse")
        if purse ~= nil then
            purse:SetRefundAmount(remainder)
        end
    end
end

local function ProvokeConvoy(inst, source)
    local attacker = Ally.ResolvePlayer(source, inst)
    local bear = GetBodyguard(inst)
    if bear ~= nil and not bear:IsHired() and bear:GetDuck() == inst then
        bear:Provoke(attacker or source)
    end
    Relations.GetWorld():SetRelationship(0, true)
    return attacker or source
end

local function StartEscape(inst, source)
    local state = inst._duck
    if not state.escaping then
        state.escaping = true
        state.farewell = false
        inst.components.timer:StopTimer(FAREWELL_TIMER)
        state.panicking = false
        state.threat = nil
        StopScan(inst)
        Relations.Prune(inst, true)
        RefreshTrading(inst)
        inst.components.timer:StartTimer(ESCAPE_TIMER, cfg.ESCAPE_TIME)
        Quack(inst, true)
        inst:SayDuckLine("ROBBED", true)
    end
    state.attacker = ProvokeConvoy(inst, source)
    state.attacker_userid = state.attacker.userid
end

local function OnBodyguardAttacked(inst, source)
    if source ~= nil and not (inst._duck.loading or inst._duck.terminal) and Ally.IsPlayerSide(source, inst) then
        StartEscape(inst, source)
    end
end

local function ClearHitFlash(inst)
    inst._duck.flash_task = nil
    inst.components.colouradder:PopColour(FLASH_KEY)
end

local function FlashHit(inst)
    local state = inst._duck
    if state.flash_task ~= nil then
        state.flash_task:Cancel()
    end
    inst.components.colouradder:PushColour(FLASH_KEY, .3, .3, .3, 0)
    state.flash_task = inst:DoTaskInTime(cfg.HIT_FLASH_TIME, ClearHitFlash)
end

local function OnHealthDelta(inst, data)
    local state = inst._duck
    if state.loading or state.terminal or data.newpercent >= data.oldpercent then
        return
    end

    local source = data.afflicter
    if source ~= inst and Ally.IsPlayerSide(source, inst) then
        StartEscape(inst, source)
    else
        RememberDanger(inst, source, cfg.PANIC_MEMORY)
    end
    if state.escaping then
        ShedCoins(inst, data.newpercent, true)
    end
    FlashHit(inst)
end

local function OnAttacked(inst, data)
    local state = inst._duck
    if data ~= nil and not (state.loading or state.terminal) and data.attacker ~= inst and Ally.IsPlayerSide(data.attacker, inst)
        and (data.from_doattack or (data.damageresolved or 0) > 0) then
        StartEscape(inst, data.attacker)
    end
end

local function OnEpicScare(inst, data)
    if data ~= nil and not Ally.IsPlayerSide(data.scarer) then
        RememberDanger(inst, data.scarer, data.duration or cfg.PANIC_MEMORY)
    end
end

local function OnFireDamage(inst)
    RememberDanger(inst, nil, cfg.PANIC_MEMORY)
end

local function OnIgnite(inst)
    if not (inst._duck.escaping or inst._duck.terminal) then
        Relations.TrackFire(inst, inst)
        OnFireDamage(inst)
    end
end

local function ReleaseBodyguard(inst, aggressive)
    local bear = GetBodyguard(inst)
    if bear ~= nil and bear:GetDuck() == inst then
        if aggressive or bear:IsHired() then
            bear:OnDuckRemoved(aggressive)
        else
            bear:LeaveWithDuck()
        end
    end
end

local function OnRemove(inst)
    ReleaseBodyguard(inst, inst._duck.escaping)
end

local function BeginTerminal(inst, state)
    inst._duck.terminal = state
    StopScan(inst)
    Relations.Prune(inst, true)
    RefreshTrading(inst)
    inst.components.locomotor:Stop()
    inst.components.freezable:Reset()
    inst.components.burnable:Extinguish()
    inst.components.timer:StopTimer(ESCAPE_TIMER)
    inst.components.timer:StopTimer(COIN_TIMER)
    inst.components.timer:StopTimer(FAREWELL_TIMER)
    inst:StopBrain("ark_duck_terminal")
    inst:AddTag("NOCLICK")
end

local function OnDeath(inst, data)
    local state = inst._duck
    if state.loading or state.terminal then
        return
    end
    local attacked_by_player = data ~= nil and Ally.IsPlayerSide(data.afflicter, inst)
    if state.escaping or attacked_by_player then
        ShedCoins(inst, 0, false)
    end
    BeginTerminal(inst, "death")
    if attacked_by_player then
        ProvokeConvoy(inst, data.afflicter)
    end
    ReleaseBodyguard(inst, state.escaping or attacked_by_player)
    if inst:IsAsleep() then
        inst:DropDuckLoot()
        inst:Remove()
        return
    end
    -- Keep a pre-burst corpse saveable. After the burst only the dropped items persist.
    inst.entity:SetCanSleep(false)
    inst.sg:GoToState("death")
end

local function Depart(inst, escaped, line, immediate)
    if inst._duck.terminal then
        return
    end
    BeginTerminal(inst, "depart")
    ReleaseBodyguard(inst, escaped)
    inst.components.health:SetInvincible(true)
    inst.persists = false
    if inst:IsAsleep() then
        inst:Remove()
    else
        inst.entity:SetCanSleep(false)
        inst.sg:GoToState("depart", { line = line or (escaped and "ESCAPE" or "DEPARTURE"), immediate = immediate })
    end
end

local function AcceptApology(inst)
    if GetShopMode(inst) ~= "apology" then
        return false
    end
    Depart(inst, false, "FORGIVEN")
    Relations.GetWorld():SetRelationship(0, false)
    return true
end

local function CanLeaveNaturally(inst)
    return not inst._duck.farewell and CanTrade(inst) and Shop.GetTrader(inst) == nil
end

local function LeaveNaturally(inst)
    Depart(inst, false)
end

local function OnTimerDone(inst, data)
    if data.name == ESCAPE_TIMER then
        Depart(inst, true)
    elseif data.name == FAREWELL_TIMER then
        Depart(inst, false, nil, true)
    elseif data.name == COIN_TIMER then
        local state = inst._duck
        if state.terminal or state.escaping or state.idle_coins >= cfg.IDLE_COIN_CAP then
            return
        end
        if not inst:IsAsleep() and GetShopMode(inst) == "normal" and inst:CanLeaveNaturally() then
            state.idle_coins = state.idle_coins + 1
            DropStack(inst, "ark_item_gold1", 1)
            inst:SayDuckLine("IDLE")
        end
        if state.idle_coins < cfg.IDLE_COIN_CAP then
            inst.components.timer:StartTimer(COIN_TIMER, RandomIn(cfg.IDLE_COIN_INTERVAL))
        end
    end
end

local function OnSave(inst, data)
    local state = inst._duck
    local attacker = IsVisibleEntity(state.attacker) and state.attacker.GUID or nil
    local bear = GetBodyguard(inst)
    local bear_guid = bear ~= nil and bear.persists and bear.GUID or nil
    local now = GetTime()
    data.ark_duck = {
        escaping = state.escaping,
        attacker = attacker,
        attacker_userid = state.attacker_userid,
        coin_stage = state.coin_stage,
        idle_coins = state.idle_coins,
        danger_left = math.max(0, state.danger_until - now),
        quack_left = math.max(0, state.next_quack - now),
        home = state.home ~= nil and { state.home:Get() } or nil,
        bodyguard = bear_guid,
        bodyguard_issued = state.bodyguard_issued,
        visitor_managed = inst.visitor_managed,
        farewell = state.farewell,
        apology_visit = state.apology_visit,
        relations = Relations.OnSave(inst),
    }
    Shop.OnSave(inst, data)
    local refs = {}
    if attacker ~= nil then
        refs[#refs + 1] = attacker
    end
    if bear_guid ~= nil then
        refs[#refs + 1] = bear_guid
    end
    return refs
end

local function OnPreLoad(inst, data)
    inst._duck.loading = data ~= nil
end

local function OnLoad(inst, data)
    local state = inst._duck
    local saved = data ~= nil and data.ark_duck or nil
    if saved ~= nil then
        local now = GetTime()
        state.escaping = saved.escaping == true
        state.attacker_userid = saved.attacker_userid
        state.coin_stage = saved.coin_stage or 0
        state.idle_coins = saved.idle_coins or 0
        state.danger_until = now + (saved.danger_left or 0)
        state.next_quack = now + (saved.quack_left or 0)
        state.panicking = not state.escaping and state.danger_until > now
        state.home = saved.home ~= nil and Vector3(unpack(saved.home)) or nil
        state.bodyguard_issued = saved.bodyguard_issued or saved.bodyguard ~= nil
        state.farewell = saved.farewell == true
        state.apology_visit = saved.apology_visit
        inst.visitor_managed = saved.visitor_managed == true
        Relations.OnLoad(inst, saved.relations)
    end
    Shop.OnLoad(inst, data)
    state.loading = false
    if inst.components.health:IsDead() then
        OnDeath(inst)
    else
        if state.escaping then
            StopScan(inst)
        end
        RefreshTrading(inst)
    end
end

local function OnLoadPostPass(inst, newents, data)
    local saved = data ~= nil and data.ark_duck or nil
    local entry = saved ~= nil and saved.attacker ~= nil and newents[saved.attacker] or nil
    inst._duck.attacker = entry ~= nil and entry.entity or nil
    local bear_entry = saved ~= nil and saved.bodyguard ~= nil and newents[saved.bodyguard] or nil
    local bear = bear_entry ~= nil and bear_entry.entity or nil
    if not inst.visitor_managed and bear ~= nil and bear:IsValid() and bear.prefab == "ark_gopnik" then
        inst._duck.loaded_bodyguard = bear
    end
end

local function BeginVisit(inst)
    local state = inst._duck
    if state.apology_visit == nil then
        state.apology_visit = Relations.GetWorld().grudge
    end
    Shop.BeginVisit(inst, state.apology_visit)
    if state.terminal then
        return
    end
    if inst.visitor_managed then
        local visitor = TheWorld.components.ark_rogue_visitor
        if visitor ~= nil and visitor.active_duck == inst and state.bodyguard == nil then
            visitor:AttachBodyguard(inst, false)
        end
    else
        local bear = state.loaded_bodyguard
        state.loaded_bodyguard = nil
        if bear ~= nil and bear:IsValid() and not bear.visitor_managed and bear:CanJoinConvoy() then
            if not bear:IsHired() and bear:GetDuck() ~= inst then
                bear:BindDuck(inst, false)
            end
            SetBodyguard(inst, bear)
        elseif not state.bodyguard_issued then
            SetBodyguard(inst, SpawnBodyguard(inst))
        end
    end
    RefreshTrading(inst)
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
    inst.AnimState:SetBank("ark_duck_lord")
    inst.AnimState:SetBuild("ark_duck_lord")
    inst.AnimState:PlayAnimation("Idle", true)
    inst.MiniMapEntity:SetIcon("ark_duck_lord.tex")
    inst.MiniMapEntity:SetCanUseCache(false)
    inst:AddTag("character")
    inst:AddTag("ark_duck_lord")

    local talker = inst:AddComponent("talker")
    talker.offset = Vector3(0, -550, 0)
    talker.colour = Vector3(1, 216 / 255, 128 / 255)
    talker:MakeChatter()
    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst._duck = {
        escaping = false, panicking = false, danger_until = 0, event_until = 0,
        next_line = 0, next_quack = 0, coin_stage = 0, idle_coins = 0,
        apology_visit = Relations.GetWorld().grudge,
    }
    inst._duck.on_bodyguard_removed = function(bear) OnBodyguardRemoved(inst, bear) end
    inst.visitor_managed = false
    inst.SayDuckLine = SayDuckLine
    inst.GetDuckHunter = GetDuckHunter
    inst.GetBodyguardThreat = GetBodyguardThreat
    inst.GetBodyguard = GetBodyguard
    inst.SetBodyguard = SetBodyguard
    inst.SpawnBodyguard = SpawnBodyguard
    inst.OnBodyguardAttacked = OnBodyguardAttacked
    inst.GetRelationshipStatus = GetRelationshipStatus
    inst.GetShopMode = GetShopMode
    inst.CanHireGopnik = CanHireGopnik
    inst.HireGopnik = HireGopnik
    inst.AcceptApology = AcceptApology
    inst.OnWaresPurchased = Relations.OnPurchase
    inst.DropDuckLoot = DropDuckLoot
    inst.CanLeaveNaturally = CanLeaveNaturally
    inst.LeaveNaturally = LeaveNaturally
    inst.OnSave = OnSave
    inst.OnPreLoad = OnPreLoad
    inst.OnLoad = OnLoad
    inst.OnLoadPostPass = OnLoadPostPass
    inst.OnEntitySleep = StopScan
    inst.OnEntityWake = StartScan

    inst:AddComponent("inspectable").getstatus = GetRelationshipStatus
    inst:AddComponent("colouradder")
    inst:AddComponent("lootdropper")
    local locomotor = inst:AddComponent("locomotor")
    locomotor.walkspeed = cfg.WALK_SPEED
    locomotor.runspeed = cfg.RUN_SPEED
    locomotor:SetAllowPlatformHopping(false)
    local health = inst:AddComponent("health")
    health:SetMaxHealth(cfg.HEALTH)
    health.externalabsorbmodifiers:SetModifier(inst, cfg.ABSORB, "ark_duck_lord")
    health.nofadeout = true
    inst:AddComponent("combat").canattack = false

    inst:AddComponent("controllable")
    local freezable = MakeMediumFreezableCharacter(inst)
    freezable:SetResistance(cfg.FREEZE_RESISTANCE)
    freezable:SetDefaultWearOffTime(cfg.FREEZE_DURATION)
    freezable.diminishingreturns = true
    local burnable, propagator = MakeMediumBurnableCharacter(inst)
    burnable.canlight = true
    propagator.acceptsheat = true

    inst:AddComponent("timer"):StartTimer(COIN_TIMER, RandomIn(cfg.IDLE_COIN_INTERVAL))
    Relations.Init(inst)
    inst:DoTaskInTime(0, BeginVisit)
    Shop.Init(inst)
    inst:SetStateGraph("SGark_duck_lord")
    inst:SetBrain(DuckLordBrain)

    inst:ListenForEvent("healthdelta", OnHealthDelta)
    inst:ListenForEvent("attacked", OnAttacked)
    inst:ListenForEvent("epicscare", OnEpicScare)
    inst:ListenForEvent("startfiredamage", OnFireDamage)
    inst:ListenForEvent("onignite", OnIgnite)
    inst:ListenForEvent("death", OnDeath)
    inst:ListenForEvent("onremove", OnRemove)
    inst:ListenForEvent("ark_duck_relationship_changed", function() RefreshTrading(inst) end, TheWorld)
    inst:ListenForEvent("timerdone", OnTimerDone)
    inst:ListenForEvent("controlstart", RefreshTrading)
    inst:ListenForEvent("controlend", RefreshTrading)
    inst:ListenForEvent("freeze", RefreshTrading)
    inst:ListenForEvent("unfreeze", RefreshTrading)

    StartScan(inst)
    return inst
end

local purse_asset = require("ark_common").getPrefabAssetsCode("ark_item_gold2", false)
local function SavePurse(inst, data)
    data.amount = inst._duck_refund.value
end

local function SetRefundAmount(inst, amount)
    inst._duck_refund.value = math.max(0, math.floor(amount))
end

local function LoadPurse(inst, data)
    if data ~= nil and data.amount ~= nil then
        inst:SetRefundAmount(data.amount)
    end
end

local function PurseFn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    MakeInventoryFloatable(inst)
    inst.AnimState:SetBank(purse_asset.animBank)
    inst.AnimState:SetBuild(purse_asset.animBuild)
    inst.AnimState:PlayAnimation("ark_item_gold2")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")
    local item = inst:AddComponent("inventoryitem")
    item.atlasname = purse_asset.atlas
    item.imagename = purse_asset.image
    inst._duck_refund = { currencyType = "ark_gold", value = 0 }
    inst:AddComponent("ark_currency_item"):AddPrice(inst._duck_refund)
    inst.SetRefundAmount = SetRefundAmount
    inst.OnSave = SavePurse
    inst.OnLoad = LoadPurse
    return inst
end

return Prefab("ark_duck_lord", fn, assets, prefabs),
    Prefab("ark_duck_lord_purse", PurseFn, {
        Asset("ANIM", purse_asset.anim), Asset("ATLAS", purse_asset.atlas),
    })
