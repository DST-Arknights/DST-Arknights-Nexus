require("behaviours/faceentity")
require("behaviours/panic")
require("behaviours/runaway")
require("behaviours/standstill")
require("behaviours/wander")

local Shop = require("ark_duck_lord_shop")

local DuckLordBrain = Class(Brain, function(self, inst)
    Brain._ctor(self, inst)
end)

local function GetHunter(inst)
    return inst:GetDuckHunter()
end

local function EscapeFrom(inst, escaping, distance)
    local node = RunAway(inst, { getfn = GetHunter }, distance, distance, nil, nil, true)
    return WhileNode(function()
        local hunter = GetHunter(inst)
        return inst._duck.escaping == escaping and hunter ~= nil
            and (node.status ~= RUNNING or node.hunter == hunter)
    end, "Flee threat", node)
end

local function IsTradingWith(inst, trader)
    return Shop.GetTrader(inst) == trader
end

local function GetWanderCenter(inst)
    if inst._duck.home == nil then
        inst._duck.home = inst:GetPosition()
    end
    return inst._duck.home
end

function DuckLordBrain:OnStart()
    local inst = self.inst
    local cfg = TUNING.ARK_DUCK_LORD
    self.bt = BT(inst, PriorityNode({
        EscapeFrom(inst, true, cfg.ESCAPE_TRACK_DISTANCE),
        EscapeFrom(inst, false, cfg.SCARE_TRACK_DISTANCE),
        WhileNode(function()
            return inst._duck.escaping or inst._duck.panicking
        end, "Panic", Panic(inst)),
        FaceEntity(inst, Shop.GetTrader, IsTradingWith),
        WhileNode(function() return inst._duck.farewell end, "Say goodbye", StandStill(inst)),
        Wander(inst, GetWanderCenter, cfg.WANDER_RADIUS),
    }, cfg.SENSOR_INTERVAL))
end

return DuckLordBrain
