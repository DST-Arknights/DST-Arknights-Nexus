local Ally = {
    PLAYER_ALLY_TAGS = {
        "companion", "pet", "critter", "player_aligned", "domesticated", "engineering", "eyeturret",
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

return Ally
