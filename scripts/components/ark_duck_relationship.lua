local cfg = TUNING.ARK_DUCK_LORD

local Relationship = Class(function(self, inst)
    self.inst = inst
    self.affinity = 0
    self.grudge = false
    self.next_fire_reward = 0
end)

function Relationship:SetRelationship(affinity, grudge)
    affinity = grudge and 0 or math.clamp(math.floor(affinity), 0, 100)
    grudge = grudge == true
    if self.affinity ~= affinity or self.grudge ~= grudge then
        self.affinity = affinity
        self.grudge = grudge
        self.inst:PushEvent("ark_duck_relationship_changed")
    end
end

function Relationship:AddAffinity(points)
    if not self.grudge then
        self:SetRelationship(self.affinity + points, false)
    end
end

function Relationship:GetStatus()
    return self.grudge and "GRUDGE"
        or self.affinity >= cfg.TRUSTED_THRESHOLD and "TRUSTED"
        or self.affinity >= cfg.REGULAR_THRESHOLD and "REGULAR"
        or "STRANGER"
end

function Relationship:ClaimFireReward()
    local now = GetTime()
    if self.grudge or now < self.next_fire_reward then
        return false
    end
    self.next_fire_reward = now + cfg.RESCUE_FIRE_COOLDOWN
    return true
end

function Relationship:OnSave()
    return { affinity = self.affinity, grudge = self.grudge,
        fire_cooldown = math.max(0, self.next_fire_reward - GetTime()) }
end

function Relationship:OnLoad(data)
    self.grudge = data.grudge == true
    self.affinity = self.grudge and 0 or math.clamp(math.floor(data.affinity or 0), 0, 100)
    self.next_fire_reward = GetTime() + (data.fire_cooldown or 0)
end

return Relationship
