local cfg = TUNING.ARK_DUCK_LORD

local function ChooseMovement(inst)
    if inst.sg:HasStateTag("busy") or inst:HasTag("controlled") then
        return
    end

    local locomotor = inst.components.locomotor
    local state = not locomotor:WantsToMoveForward() and "idle"
        or locomotor:WantsToRun() and "run"
        or "walk"
    if inst.sg.currentstate.name ~= state then
        inst.sg:GoToState(state)
    end
end

local function Stop(inst)
    inst.components.locomotor:StopMoving()
end

local function Walk(inst)
    inst.components.locomotor:WalkForward()
end

local function Run(inst)
    inst.components.locomotor:RunForward()
end

local function FinishDeathAnimation(inst)
    inst:DropDuckLoot()
    -- Keep the entity as the talker anchor until the line ends.
    inst.AnimState:SetMultColour(1, 1, 1, 0)
    inst.Physics:SetActive(false)
end

local function FinishDeath(inst)
    inst:DropDuckLoot()
    inst:Remove()
end

local function FinishDeparture(inst)
    local fx = SpawnPrefab("small_puff")
    if fx ~= nil then
        fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    end
    inst:Remove()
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
            Walk(inst)
        end,
        onupdate = Walk,
    },
    State {
        name = "run",
        tags = { "moving", "running", "canrotate" },
        onenter = function(inst)
            inst.AnimState:PlayAnimation("Run", true)
            Run(inst)
        end,
        onupdate = Run,
    },
    State {
        name = "frozen",
        tags = { "busy", "frozen" },
        onenter = function(inst)
            Stop(inst)
            inst.AnimState:PlayAnimation("Idle", true)
            inst.AnimState:Pause()
        end,
        onexit = function(inst)
            inst.AnimState:Resume()
        end,
    },
    State {
        name = "death",
        tags = { "busy", "dead", "nointerrupt" },
        onenter = function(inst)
            Stop(inst)
            inst.AnimState:PlayAnimation("Die")
            inst.SoundEmitter:PlaySound(cfg.SOUNDS.DIE)
            inst:SayDuckLine("DEATH", true)
            inst.sg:SetTimeout(math.max(cfg.DIE_DURATION + FRAMES, cfg.TALK_DURATION) + FRAMES)
        end,
        timeline = {
            TimeEvent(cfg.DIE_BURST_TIME, function(inst)
                inst:DropDuckLoot()
            end),
            TimeEvent(cfg.DIE_DURATION + FRAMES, FinishDeathAnimation),
        },
        events = {
            EventHandler("animover", FinishDeathAnimation),
        },
        ontimeout = FinishDeath,
    },
    State {
        name = "depart",
        tags = { "busy", "nointerrupt" },
        onenter = function(inst, data)
            Stop(inst)
            inst.AnimState:PlayAnimation("Idle", true)
            if data.immediate then
                inst.sg:SetTimeout(FRAMES)
            else
                inst:SayDuckLine(data.line, true)
                inst.sg:SetTimeout(cfg.TALK_DURATION + FRAMES)
            end
        end,
        ontimeout = FinishDeparture,
    },
}

local events = {
    EventHandler("locomote", ChooseMovement),
    EventHandler("freeze", function(inst)
        if not inst._duck.terminal then
            inst.sg:GoToState("frozen")
        end
    end),
    EventHandler("unfreeze", function(inst)
        if inst.sg.currentstate.name == "frozen" then
            inst.sg:GoToState("idle")
        end
    end),
}

return StateGraph("ark_duck_lord", states, events, "idle")
