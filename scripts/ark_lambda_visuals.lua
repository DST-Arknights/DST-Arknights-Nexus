local Visuals = {}
-- Conservative defaults for a persistent ground cue, using more than hue alone.
local RANGE_STYLES = {
    [1] = { colour = { 0.55, 0.80, 1.00 }, rotation_speed = 360 / 30, alpha_min = 0.10, alpha_max = 0.16 }, -- alert
    [2] = { colour = { 1.00, 0.55, 0.48 }, rotation_speed = 360 / 10, alpha_min = 0.34, alpha_max = 0.42 }, -- attacking
    [3] = { colour = { 1.00, 0.72, 0.30 }, rotation_speed = 360 / 18, alpha_min = 0.20, alpha_max = 0.26 }, -- resource blocked
}
local PLACEMENT_STYLE = { colour = RANGE_STYLES[1].colour, rotation_speed = 0, alpha_min = 0.28, alpha_max = 0.28 }
local PULSE_PERIOD = 6
local STYLE_RESPONSE_TIME = 0.10 -- About 95% of a state change is shown within 0.3 seconds.

local function SmoothValue(current, target, blend)
    return current ~= nil and current + (target - current) * blend or target
end

local function RemoveRange(fx)
    if fx ~= nil and fx:IsValid() then
        fx:Remove()
    end
end

-- The mesh is white. State tint, rotation and breathing are applied locally.
local function CreateRange()
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx.entity:SetCanSleep(false)
    fx:AddTag("DECOR")
    fx:AddTag("NOCLICK")
    fx.persists = false
    -- Keep multiple towers from breathing in unison without using gameplay RNG.
    fx._rangepulsephase = (fx.GUID % 16) * 2 * math.pi / 16
    fx.AnimState:SetBank("ark_lambda_range")
    fx.AnimState:SetBuild("ark_lambda_range")
    fx.AnimState:PlayAnimation("idle", true)
    fx.AnimState:SetLightOverride(0)
    fx.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    fx.AnimState:SetLayer(LAYER_WORLD_BACKGROUND)
    fx.AnimState:SetSortOrder(3)
    return fx
end

local function UpdateStyle(fx, style)
    local time = GetTime()
    local dt = fx._rangeupdatetime ~= nil and time - fx._rangeupdatetime or 0
    fx._rangeupdatetime = time
    local blend = 1 - math.exp(-dt / STYLE_RESPONSE_TIME)
    local colour = fx._rangecolour
    if colour == nil then
        colour = { style.colour[1], style.colour[2], style.colour[3] }
        fx._rangecolour = colour
    end
    for i = 1, 3 do
        colour[i] = SmoothValue(colour[i], style.colour[i], blend)
    end
    fx._rangespeed = SmoothValue(fx._rangespeed, style.rotation_speed, blend)
    -- Accumulate the angle so changing speed does not snap the ring's rotation.
    fx._rangeangle = ((fx._rangeangle or 0) + dt * fx._rangespeed) % 360
    local pulse = 0.5 + 0.5 * math.sin(time * 2 * math.pi / PULSE_PERIOD + fx._rangepulsephase)
    local alpha = style.alpha_min + (style.alpha_max - style.alpha_min) * pulse
    fx._rangealpha = SmoothValue(fx._rangealpha, alpha, blend)
    fx.AnimState:SetMultColour(colour[1], colour[2], colour[3], fx._rangealpha)
    fx.Transform:SetRotation(fx._rangeangle)
end

function Visuals.CreatePlacementRange(placer)
    local fx = CreateRange()
    local config = TUNING.ARK_LAMBDA_COMMAND_CENTER
    placer.AnimState:SetScale(config.BODY_SCALE, config.BODY_SCALE, config.BODY_SCALE)
    fx.AnimState:SetScale(config.RANGE, config.RANGE)
    fx.Transform:SetPosition(placer.Transform:GetWorldPosition())
    UpdateStyle(fx, PLACEMENT_STYLE)
    placer:ListenForEvent("onremove", function() RemoveRange(fx) end)
    placer:DoPeriodicTask(FRAMES, function()
        fx.Transform:SetPosition(placer.Transform:GetWorldPosition())
        UpdateStyle(fx, PLACEMENT_STYLE)
    end)
end

local function UpdateRange(inst)
    local style = RANGE_STYLES[inst._rangestate:value()]
    if style == nil then
        RemoveRange(inst._rangefx)
        inst._rangefx = nil
        return
    end
    if inst._rangefx == nil then
        inst._rangefx = CreateRange()
    end
    local fx = inst._rangefx
    UpdateStyle(fx, style)
    fx.AnimState:SetScale(inst._range:value(), inst._range:value())
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
end

local function PauseRange(inst)
    if inst._rangetask ~= nil then
        inst._rangetask:Cancel()
        inst._rangetask = nil
    end
    RemoveRange(inst._rangefx)
    inst._rangefx = nil
end

function Visuals.Cleanup(inst)
    inst._rangevisualsstopped = true
    PauseRange(inst)
end

local function ResumeRange(inst)
    if inst._rangetask == nil and not inst._rangevisualsstopped and not inst._dismantling
        and inst:IsValid() and not inst:IsAsleep() then
        inst._rangetask = inst:DoPeriodicTask(FRAMES, UpdateRange, 0)
    end
end

function Visuals.Attach(inst)
    if TheNet:IsDedicated() then
        return
    end
    inst:ListenForEvent("onremove", Visuals.Cleanup)
    inst:ListenForEvent("entitysleep", PauseRange)
    inst:ListenForEvent("entitywake", ResumeRange)
    ResumeRange(inst)
end

return Visuals
