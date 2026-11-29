local Ally = require("ark_ally_utils")
local cfg = TUNING.ARK_DUCK_LORD
local Relations = {}

local gift_tiers = {}
for index, tier in ipairs(cfg.GIFT_TIERS) do
    for _, name in ipairs(tier.items) do
        gift_tiers[name] = index
    end
end

local paid_rescues = setmetatable({}, { __mode = "k" })

function Relations.GetWorld()
    return TheWorld.components.ark_duck_relationship
end

local function IsActivePlayer(player)
    return player ~= nil and player:IsValid() and player:HasTag("player") and not player:IsInLimbo()
        and not IsEntityDeadOrGhost(player, true)
end

local function PayGold(player, range)
    local wallet = IsActivePlayer(player) and player.components.ark_currency or nil
    if wallet ~= nil and range ~= nil then
        wallet:AddArkGold(math.random(range[1], range[2]))
    end
end

function Relations.OnPurchase(inst, doer, price)
    local relationship = Relations.GetWorld()
    if relationship.grudge or price <= 0 then
        return
    end
    local state = inst._duck_relations
    local old = math.floor(state.spending / cfg.BUY_AFFINITY_COST)
    state.spending = state.spending + price
    local earned = math.max(1, math.floor(state.spending / cfg.BUY_AFFINITY_COST) - old)
    earned = math.min(earned, cfg.BUY_AFFINITY_CAP - state.buy_points)
    if earned > 0 then
        state.buy_points = state.buy_points + earned
        relationship:AddAffinity(earned)
    end
end

local function GetGiftRejection(inst, item, giver, count)
    if Relations.GetWorld().grudge then
        return "GIFT_GRUDGE"
    elseif inst._duck_relations.gift_points >= cfg.GIFT_AFFINITY_CAP then
        return "GIFT_FULL"
    elseif inst:GetShopMode() ~= "normal" or (count ~= nil and count ~= 1) or not IsActivePlayer(giver)
        or giver.components.ark_currency == nil or item == nil or gift_tiers[item.prefab] == nil then
        return "GIFT_REFUSED"
    end
end

local function CanAcceptGift(inst, item, giver, count)
    return GetGiftRejection(inst, item, giver, count) == nil
end

local function OnGiftRefused(inst, giver, item)
    inst:SayDuckLine(GetGiftRejection(inst, item, giver) or "GIFT_REFUSED")
end

local function OnGiftAccepted(inst, giver, item)
    local state = inst._duck_relations
    local index = gift_tiers[item.prefab]
    local tier = cfg.GIFT_TIERS[index]
    local points = math.min(tier.points, cfg.GIFT_AFFINITY_CAP - state.gift_points)
    state.gift_points = state.gift_points + points
    Relations.GetWorld():AddAffinity(points)
    PayGold(giver, tier.gold)
    inst:SayDuckLine("GIFT_T" .. index)
end

local function IsEligibleHelper(inst, player)
    return IsActivePlayer(player) and inst:IsNear(player, cfg.PLAYER_RESCUE_RADIUS)
end

local function AwardRescue(inst, kind, player)
    local state = inst._duck_relations
    local relationship = Relations.GetWorld()
    if relationship.grudge or inst._duck.terminal or inst._duck.escaping or not IsEligibleHelper(inst, player) then
        return false
    end
    local reward = cfg.RESCUE[kind]
    local points = math.min(reward.points, cfg.RESCUE_AFFINITY_CAP - state.rescue_points)
    if kind == "NORMAL" then
        points = math.min(points, cfg.RESCUE_NORMAL_CAP - state.normal_rescue_points)
    end
    if points <= 0 or (kind == "FIRE" and not relationship:ClaimFireReward()) then
        return false
    end
    if kind == "NORMAL" then
        state.normal_rescue_points = state.normal_rescue_points + points
    end
    state.rescue_points = state.rescue_points + points
    relationship:AddAffinity(points)
    PayGold(player, reward.gold)
    local now = GetTime()
    if now >= state.next_thanks then
        state.next_thanks = now + cfg.TALK_COOLDOWN
        inst:SayDuckLine("RESCUE_" .. kind, true)
    end
    return true
end

local function UnlistenThreat(inst, target)
    local state = inst._duck_relations
    inst:RemoveEventCallback("death", state.on_threat_dead, target)
    inst:RemoveEventCallback("healthdelta", state.on_threat_damaged, target)
    state.threats[target] = nil
end

local function ResolveHelper(inst, source, victim)
    local player = Ally.ResolvePlayer(source, victim)
    return IsEligibleHelper(inst, player) and player or nil
end

local function OnThreatDamaged(inst, target, data)
    local entry = inst._duck_relations.threats[target]
    if entry ~= nil and data ~= nil and data.newpercent < data.oldpercent then
        local player = ResolveHelper(inst, data.afflicter, target)
        if player ~= nil then
            entry.helpers[player] = GetTime()
        end
    end
end

local function OnThreatDead(inst, target, data)
    local entry = inst._duck_relations.threats[target]
    UnlistenThreat(inst, target)
    local now = GetTime()
    if entry == nil or entry.expires < now or paid_rescues[target] or Ally.IsPlayerSide(target) then
        return
    end
    local player = ResolveHelper(inst, data ~= nil and data.afflicter or nil, target)
    if player == nil then
        local latest = now - cfg.RESCUE_TRACK_TIME
        for helper, time in pairs(entry.helpers) do
            if time >= latest and IsEligibleHelper(inst, helper) then
                player, latest = helper, time
            end
        end
    end
    local health = target.components.health
    local kind = target:HasTag("epic") and "EPIC"
        or health ~= nil and health:GetMaxWithPenalty() >= cfg.RESCUE_STRONG_HEALTH and "STRONG"
        or "NORMAL"
    if AwardRescue(inst, kind, player) then
        paid_rescues[target] = true
    end
end

function Relations.TrackThreat(inst, target)
    if target == nil or target.components.health == nil or target.components.combat == nil
        or target == inst or target == inst._duck.bodyguard or Ally.IsPlayerSide(target) then
        return
    end
    local state = inst._duck_relations
    local now = GetTime()
    if now >= state.crisis_end then
        state.normal_rescue_points = 0
    end
    state.crisis_end = now + cfg.RESCUE_TRACK_TIME
    local entry = state.threats[target]
    if entry == nil then
        entry = { helpers = setmetatable({}, { __mode = "k" }) }
        state.threats[target] = entry
        local combat = target.components.combat
        if combat.lastattacker ~= nil then
            local attacked_at = combat:GetLastAttackedTime()
            local helper = ResolveHelper(inst, combat.lastattacker, target)
            if helper ~= nil and attacked_at >= now - cfg.RESCUE_TRACK_TIME then
                entry.helpers[helper] = attacked_at
            end
        end
        inst:ListenForEvent("healthdelta", state.on_threat_damaged, target)
        inst:ListenForEvent("death", state.on_threat_dead, target)
    end
    entry.expires = state.crisis_end
end

local function UnlistenFire(inst, source)
    local state = inst._duck_relations
    inst:RemoveEventCallback("onextinguish", state.on_fire_out, source)
    state.fires[source] = nil
end

local function OnFireOut(inst, source)
    local state = inst._duck_relations
    local expires = state.fires[source]
    UnlistenFire(inst, source)
    local player = Relations.GetWorld().extinguisher
    if expires ~= nil and expires >= GetTime() and inst:IsNear(source, cfg.SCARE_TRACK_DISTANCE) then
        AwardRescue(inst, "FIRE", player)
    end
end

function Relations.TrackFire(inst, source)
    local state = inst._duck_relations
    if state.fires[source] == nil then
        inst:ListenForEvent("onextinguish", state.on_fire_out, source)
    end
    state.fires[source] = GetTime() + cfg.RESCUE_TRACK_TIME
end

function Relations.Prune(inst, all)
    local state = inst._duck_relations
    local now = GetTime()
    for target, entry in pairs(state.threats) do
        if all or not target:IsValid() or entry.expires < now then
            UnlistenThreat(inst, target)
        end
    end
    for source, expires in pairs(state.fires) do
        if all or not source:IsValid() or expires < now then
            UnlistenFire(inst, source)
        end
    end
end

function Relations.Init(inst)
    inst._duck_relations = {
        threats = setmetatable({}, { __mode = "k" }),
        fires = setmetatable({}, { __mode = "k" }),
        crisis_end = 0, next_thanks = 0, normal_rescue_points = 0,
        spending = 0, buy_points = 0, gift_points = 0, rescue_points = 0,
        on_threat_damaged = function(target, data) OnThreatDamaged(inst, target, data) end,
        on_threat_dead = function(target, data) OnThreatDead(inst, target, data) end,
        on_fire_out = function(source) OnFireOut(inst, source) end,
    }
    local trader = inst:AddComponent("trader")
    trader.acceptnontradable = true
    trader:SetAcceptTest(CanAcceptGift)
    trader:SetOnAccept(OnGiftAccepted)
    trader:SetOnRefuse(OnGiftRefused)
end

function Relations.OnSave(inst)
    local state = inst._duck_relations
    return { spending = state.spending, buy_points = state.buy_points,
        gift_points = state.gift_points, rescue_points = state.rescue_points }
end

function Relations.OnLoad(inst, data)
    if data ~= nil then
        local state = inst._duck_relations
        state.spending = data.spending or 0
        state.buy_points = data.buy_points or 0
        state.gift_points = data.gift_points or 0
        state.rescue_points = data.rescue_points or 0
    end
end

return Relations
