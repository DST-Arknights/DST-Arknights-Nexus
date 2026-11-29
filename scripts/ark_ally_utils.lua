local Ally = {
    PLAYER_ALLY_TAGS = {
        "companion", "pet", "critter", "player_aligned", "domesticated", "saltlicker_salted", "engineering", "eyeturret",
    },
}

function Ally.HasPlayerAllyTag(target)
    return target:HasAnyTag(unpack(Ally.PLAYER_ALLY_TAGS))
end

function Ally.IsPlayerAlly(target)
    if target.bedazzled then
        return true
    end
    local visited = {}
    local leader = target.components.follower ~= nil and target.components.follower:GetLeader() or nil
    while leader ~= nil and not visited[leader] do
        if leader:HasTag("player") or leader:HasTag("companion") or leader.components.inventoryitem ~= nil then
            return true
        end
        visited[leader] = true
        leader = leader.components.follower ~= nil and leader.components.follower:GetLeader() or nil
    end
    return false
end

function Ally.IsPlayerSide(target, victim)
    return target ~= nil and target:IsValid() and (target:HasAnyTag("player", "pet_hound")
        or Ally.HasPlayerAllyTag(target) or Ally.IsPlayerAlly(target)
        or target.components.ark_lambda_defense ~= nil
        or ((target.components.ark_kill_transfer ~= nil or target.components.inventoryitem ~= nil)
            and Ally.ResolvePlayer(target, victim) ~= nil))
end

function Ally.ResolvePlayer(source, victim)
    local visited = {}
    while source ~= nil and source:IsValid() and not visited[source] do
        if source:HasTag("player") then
            return source
        end
        visited[source] = true
        local components = source.components
        if components.ark_lambda_defense ~= nil then
            local best, bestscore
            for _, player in ipairs(AllPlayers) do
                if player:IsValid() and not player:IsInLimbo() and not IsEntityDeadOrGhost(player, true)
                    and source:IsNear(player, 2 * components.ark_lambda_defense:GetRange()) then
                    local combat = player.components.combat
                    local score = combat ~= nil and victim ~= nil and combat.target == victim and -1
                        or source:GetDistanceSqToInst(player)
                    if bestscore == nil or score < bestscore then
                        best, bestscore = player, score
                    end
                end
            end
            return best
        end
        source = components.ark_kill_transfer ~= nil and components.ark_kill_transfer:GetCreditTarget(victim)
            or components.follower ~= nil and components.follower:GetLeader()
            or components.inventoryitem ~= nil and components.inventoryitem:GetGrandOwner()
            or nil
    end
end

return Ally
