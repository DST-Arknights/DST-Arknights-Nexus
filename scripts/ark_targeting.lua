local Ally = require("ark_ally_utils")

local Targeting = {}
local COMBAT_TAGS = { "_combat" }
local BLOCKED_TAGS = {
    "INLIMBO", "notarget", "noattack", "debugnoattack", "invisible", "playerghost", "flight", "spawnprotection",
}

local function IsServer()
    return TheWorld ~= nil and TheWorld.ismastersim
end

local function IsValid(inst)
    return inst ~= nil and inst:IsValid() and not inst:IsInLimbo()
end

local function HasUserId(userid)
    return type(userid) == "string" and userid ~= ""
end

-- Only follow stable ownership. Kill attribution can vary by victim and nearby players.
local function GetAffiliation(inst)
    local player_side, visited = false, nil
    local root = inst
    while inst ~= nil and inst:IsValid() do
        local is_player = inst:HasTag("player")
        local userid = is_player and inst.userid or inst.ark_targeting_owner_userid
        if HasUserId(userid) then
            return true, userid, inst
        end
        root = inst
        local components = inst.components
        player_side = player_side or is_player or inst.bedazzled or inst:HasTag("pet_hound")
            or Ally.HasPlayerAllyTag(inst) or components.ark_lambda_defense ~= nil

        local leader = components.follower ~= nil and components.follower:GetLeader() or nil
        if leader ~= nil and leader.components.inventoryitem ~= nil then
            player_side = true
        end
        leader = leader or (components.inventoryitem ~= nil and components.inventoryitem:GetGrandOwner()) or nil
        if leader == nil or leader == inst or (visited ~= nil and visited[leader]) then
            break
        end
        visited = visited or {}
        visited[inst] = true
        inst = leader
    end
    return player_side, nil, root
end

local function IsProtected(source, target, opts)
    local source_side, source_userid, source_root = GetAffiliation(source)
    local target_side, target_userid, target_root = GetAffiliation(target)
    if source_userid == nil and opts ~= nil and HasUserId(opts.ownerUserId) then
        source_side, source_userid = true, opts.ownerUserId
    end
    if source_root == target_root or (source_userid ~= nil and source_userid == target_userid) then
        return true
    end
    if source_side and target_side and (not TheNet:GetPVPEnabled() or source_userid == nil or target_userid == nil) then
        return true
    end
    local combat = source.replica.combat
    return combat ~= nil and combat:CanBeAlly(target)
end

local function IsDefeatedOrDeadState(target)
    if target.defeated == true then
        return true
    end
    local sg = target.sg
    return sg ~= nil and (sg:HasStateTag("dead") or sg:HasStateTag("death") or sg:HasStateTag("defeated"))
end

local function CanHit(source, target, opts)
    if target == source or not IsValid(target) or target.Transform == nil
        or not target.entity:IsVisible() or target:HasAnyTag(unpack(BLOCKED_TAGS))
        or IsDefeatedOrDeadState(target) then
        return false
    end
    local health = target.components.health
    local combat = target.components.combat
    return combat ~= nil and (health == nil or not health:IsDead()) and combat:CanBeAttacked(source)
        and not IsProtected(source, target, opts)
        and (opts == nil or opts.filter == nil or not not opts.filter(source, target))
end

function Targeting.CanHit(source, target, opts)
    return not not (IsServer() and IsValid(source) and CanHit(source, target, opts))
end

function Targeting.CanAutoTarget(actor, target, opts)
    return not not (IsServer() and IsValid(actor) and actor.replica.combat ~= nil
        and opts ~= nil and type(opts.threat) == "function"
        and CanHit(actor, target, opts) and actor.replica.combat:CanTarget(target) and opts.threat(actor, target))
end

local function RanksBefore(a, b)
    if a.priority ~= b.priority then
        return a.priority > b.priority
    end
    if a.distance ~= b.distance then
        return a.distance < b.distance
    end
    return a.target.GUID < b.target.GUID
end

local function MakeRank(source, target, center, priorityfn)
    local x, _, z = target.Transform:GetWorldPosition()
    local priority = priorityfn ~= nil and priorityfn(source, target) or 0
    if type(priority) ~= "number" or priority ~= priority then
        priority = 0
    end
    local dx, dz = x - center.x, z - center.z
    return { target = target, priority = priority, distance = dx * dx + dz * dz }
end

local function GetCenter(source, center)
    if center == nil then
        return source:GetPosition()
    end
    if type(center) ~= "table" then
        return nil
    end
    if center.Transform ~= nil then
        return IsValid(center) and center:GetPosition() or nil
    end
    if type(center.x) == "number" and type(center.y) == "number" and type(center.z) == "number" then
        return center
    end
end

local function Query(source, query, auto, first)
    local results = not first and {} or nil
    if not IsServer() or not IsValid(source) or type(query) ~= "table"
        or (auto and (type(query.threat) ~= "function" or source.replica.combat == nil)) then
        return results
    end

    local limit = query.limit
    if limit ~= nil and (type(limit) ~= "number" or limit < 1 or limit % 1 ~= 0) then
        return results
    end

    local ranked = auto or limit ~= nil or query.priority ~= nil
    local candidates, radius = query.candidates, query.radius
    local center
    if ranked or candidates == nil then
        center = GetCenter(source, query.center)
        if center == nil then
            return results
        end
    end
    if candidates == nil then
        if type(radius) ~= "number" or radius <= 0 or radius >= math.huge or radius ~= radius then
            return results
        end
        candidates = TheSim:FindEntities(center.x, center.y, center.z, radius, COMBAT_TAGS, BLOCKED_TAGS)
    elseif type(candidates) ~= "table" or radius ~= nil then
        return results
    end
    local actor_combat = auto and source.replica.combat or nil
    local seen = query.candidates ~= nil and {} or nil
    local best
    for _, target in ipairs(candidates) do
        if seen == nil or not seen[target] then
            if seen ~= nil then
                seen[target] = true
            end
            if CanHit(source, target, query) and (not auto
                or (actor_combat:CanTarget(target) and query.threat(source, target))) then
                if ranked then
                    local rank = MakeRank(source, target, center, query.priority)
                    if first then
                        if best == nil or RanksBefore(rank, best) then
                            best = rank
                        end
                    else
                        results[#results + 1] = rank
                    end
                else
                    results[#results + 1] = target
                end
            end
        end
    end

    if first then
        return best ~= nil and best.target or nil
    end
    if ranked then
        table.sort(results, RanksBefore)
        for i = #results, 1, -1 do
            results[i] = (limit == nil or i <= limit) and results[i].target or nil
        end
    end
    return results
end

function Targeting.FindHitTargets(source, query)
    return Query(source, query, false, false)
end

function Targeting.FindAutoTarget(actor, query)
    return Query(actor, query, true, true)
end

function Targeting.FindAutoTargets(actor, query)
    return Query(actor, query, true, false)
end

return Targeting
