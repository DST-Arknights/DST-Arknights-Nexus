local cfg = TUNING.ARK_GOPNIK

local function UpdateMovement(inst)
    if inst.sg:HasStateTag("busy") then
        return
    end
    local locomotor = inst.components.locomotor
    local state = not locomotor:WantsToMoveForward() and "idle"
        or locomotor:WantsToRun() and "run" or "walk"
    if inst.sg.currentstate.name ~= state then
        inst.sg:GoToState(state)
    end
end

local function Stop(inst)
    inst.components.locomotor:StopMoving()
end

local function PlayCast(inst)
    inst.SoundEmitter:PlaySound(cfg.SOUNDS.CAST)
end

local function FinishAttack(inst)
    inst.sg:GoToState("idle")
    UpdateMovement(inst)
end

local function FinishDeath(inst)
    inst:DropGopnikLoot()
    inst:Remove()
end

local function HideAfterDeathAnimation(inst)
    inst:DropGopnikLoot()
    inst.AnimState:SetMultColour(1, 1, 1, 0)
end

local function FinishDeparture(inst)
    inst:PlayGopnikPuff()
    inst:Remove()
end

local function TakeRetreatStep(inst)
    local origin = inst:GetPosition()
    local direction = inst.Transform:GetRotation() * DEGREES
    local offset = FindWalkableOffset(origin, direction, cfg.RETREAT_STEP_DISTANCE, 6, true, false)
    if offset ~= nil then
        inst:ForceFacePoint((origin + offset):Get())
        inst.AnimState:PlayAnimation("Move", true)
        inst.sg:AddStateTag("moving")
        inst.components.locomotor:WalkForward(true)
    else
        inst.AnimState:PlayAnimation("Idle", true)
    end
end

local states = {
    State {
        name = "idle",
        tags = { "idle", "canrotate" },
        onenter = function(inst)
            Stop(inst)
            inst.AnimState:PlayAnimation("Idle", true)
        end,
    },
    State {
        name = "walk",
        tags = { "moving", "canrotate" },
        onenter = function(inst)
            inst.AnimState:PlayAnimation("Move", true)
            inst.components.locomotor:WalkForward()
        end,
        onupdate = function(inst) inst.components.locomotor:WalkForward() end,
    },
    State {
        name = "run",
        tags = { "moving", "running", "canrotate" },
        onenter = function(inst)
            inst.AnimState:PlayAnimation("Move", true)
            inst.components.locomotor:RunForward()
        end,
        onupdate = function(inst) inst.components.locomotor:RunForward() end,
    },
    State {
        name = "attack",
        tags = { "busy", "attack", "abouttoattack", "longattack" },
        onenter = function(inst, target)
            inst.components.locomotor:Stop()
            inst.components.combat:StartAttack()
            inst:ForceFacePoint(target.Transform:GetWorldPosition())
            inst.AnimState:PlayAnimation("Attack")
            inst.AnimState:SetDeltaTimeMultiplier(cfg.ATTACK_ANIMATION_SPEED)
            PlayCast(inst)
            inst.sg:SetTimeout(cfg.ATTACK_DURATION + FRAMES)
        end,
        timeline = {
            TimeEvent(cfg.ATTACK_HIT_TIME, function(inst)
                inst.sg:RemoveStateTag("abouttoattack")
                inst:DoGopnikPunch()
            end),
        },
        events = { EventHandler("animover", FinishAttack) },
        onexit = function(inst) inst.AnimState:SetDeltaTimeMultiplier(1) end,
        ontimeout = FinishAttack,
    },
    State {
        name = "frozen",
        tags = { "busy", "frozen" },
        onenter = function(inst)
            Stop(inst)
            inst.AnimState:PlayAnimation("Idle", true)
            inst.AnimState:Pause()
        end,
        onexit = function(inst) inst.AnimState:Resume() end,
    },
    State {
        name = "death",
        tags = { "busy", "dead", "nointerrupt" },
        onenter = function(inst)
            Stop(inst)
            RemovePhysicsColliders(inst)
            inst.AnimState:PlayAnimation("Die")
            inst.SoundEmitter:PlaySound(cfg.SOUNDS.DIE)
            inst.sg:SetTimeout(math.max(cfg.DIE_DURATION + FRAMES, cfg.DIE_SOUND_DURATION))
        end,
        timeline = {
            TimeEvent(cfg.DIE_LOOT_TIME, function(inst) inst:DropGopnikLoot() end),
            TimeEvent(cfg.DIE_DURATION + FRAMES, HideAfterDeathAnimation),
        },
        events = { EventHandler("animover", HideAfterDeathAnimation) },
        ontimeout = FinishDeath,
    },
    State {
        name = "retreat",
        tags = { "busy", "nointerrupt" },
        onenter = function(inst)
            Stop(inst)
            inst:SayGopnikLine("RETREAT")
            inst.SoundEmitter:PlaySound(cfg.SOUNDS.DIE)
            TakeRetreatStep(inst)
            inst.sg:SetTimeout(cfg.DEPART_DURATION)
        end,
        timeline = { TimeEvent(cfg.RETREAT_STEP_TIME, function(inst)
            inst.components.locomotor:Stop()
            inst.sg:RemoveStateTag("moving")
            inst.AnimState:PlayAnimation("Idle", true)
        end) },
        ontimeout = FinishDeparture,
    },
    State {
        name = "depart",
        tags = { "busy", "nointerrupt" },
        onenter = function(inst)
            Stop(inst)
            inst.AnimState:PlayAnimation("Idle", true)
            inst.sg:SetTimeout(cfg.DEPART_DURATION)
        end,
        ontimeout = FinishDeparture,
    },
}

local events = {
    EventHandler("locomote", UpdateMovement),
    EventHandler("doattack", function(inst, data)
        local target = data ~= nil and data.target or inst.components.combat.target
        if not inst.sg:HasStateTag("busy") and inst:CanPunch(target) then
            inst.sg:GoToState("attack", target)
        end
    end),
    EventHandler("freeze", function(inst)
        if not inst._gopnik.terminal then
            inst.sg:GoToState("frozen")
        end
    end),
    EventHandler("unfreeze", function(inst)
        if inst.sg.currentstate.name == "frozen" then
            inst.sg:GoToState("idle")
        end
    end),
}

return StateGraph("ark_gopnik", states, events, "idle")
