require("behaviours/chaseandattack")
require("behaviours/follow")
require("behaviours/standstill")

local GopnikBrain = Class(Brain, function(self, inst)
    Brain._ctor(self, inst)
end)

local function FollowTarget(inst)
    return inst:GetFollowTarget()
end

function GopnikBrain:OnStart()
    local inst = self.inst
    local cfg = TUNING.ARK_GOPNIK
    self.bt = BT(inst, PriorityNode({
        WhileNode(function() return inst:IsReturningToDuck() end, "Return to duck",
            Follow(inst, FollowTarget, cfg.FOLLOW_MIN, cfg.FOLLOW_TARGET, cfg.FOLLOW_MAX, false)),
        WhileNode(function() return not inst:IsReturningToDuck() end, "Protect caravan or employer",
            PriorityNode({
                ChaseAndAttack(inst, nil, cfg.REVENGE_RADIUS),
                Follow(inst, FollowTarget, cfg.FOLLOW_MIN, cfg.FOLLOW_TARGET, cfg.FOLLOW_MAX),
            }, .25)),
        StandStill(inst),
    }, .25))
end

return GopnikBrain
