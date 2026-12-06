-------------------------------------------------------------------
-- ark_flyer 飞行组件
--
-- 参考伊蕾娜模组 (elenaflyer) 的实现思路：
--   - 用物理马达速度 SetMotorVel 控制垂直高度，而非直接改 y 坐标
--   - 飞行目标高度 = FLY_HEIGHT * percent，近地悬浮目标高度为 0
--   - 每帧把垂直马达速度设为 (目标高度 - 当前y) * MOTOR_K，平滑趋近
--
-- 网络变量装在 replica（inst.replica.ark_flyer）上，本组件不重复定义，
-- 写入时通过 inst.replica.ark_flyer.net_xxx:set() 完成同步。
-------------------------------------------------------------------

local MODES = require("ark_flyer_modes")
local FLY_HEIGHT = 0.5       -- 最高飞行高度
local FLY_SPEED   = 10     -- 飞行移动速度
local RISE_RATE   = 1.4    -- 起飞快照每秒 percent 增量
local FALL_RATE   = 2.0    -- 降落每秒 percent 减量
local MOTOR_K     = 32     -- 垂直马达比例系数

local function GetReplica(inst)
    return inst.replica and inst.replica.ark_flyer
end

------------------------------------------------------------------------

local PHYSICS_RESTORE_STATES = {
    jumpin = true,
    jumpout = true,
    climb = true,
    entertownportal = true,
    exittownportal_pre = true,
    exittownportal = true,
    wortox_teleport_reviver_pst = true,
    portal_jumpout = true,
    pocketwatch_warpback_pst = true,
    knockback = true,
    devoured = true,
    suspended = true,
    combat_leap = true,
    combat_superjump = true,
    combat_superjump_pst = true,
    sit_jumpon = true,
    sitting = true,
    stop_sitting = true,
    sit_jumpoff = true,
    dash_woby_shadow = true,
    pouncecapture = true,
    divegrab = true,
    soakin_jump = true,
    soakin = true,
    soakin_jumpout = true,
    soakin_cancel = true,
}

local function ApplyFlyingPhysics(self)
    local inst = self.inst
    local locomotor = inst.components.locomotor
    if self._groundsettings == nil then
        self._groundsettings = {
            collisionmask = inst.Physics ~= nil and inst.Physics:GetCollisionMask() or nil,
            drownable = inst.components.drownable,
            -- The native constructor enables nil after setup, so preserve that intent.
            drownable_enabled = inst.components.drownable ~= nil and inst.components.drownable.enabled ~= false,
            flyingtag = inst:HasTag("flying"),
        }
    end
    if locomotor ~= nil and self._groundsettings.locomotor ~= locomotor then
        self._groundsettings.locomotor = locomotor
        self._groundsettings.pathcaps = locomotor.pathcaps
        self._groundsettings.fasteronroad = locomotor.fasteronroad
        self._groundsettings.triggerscreep = locomotor.triggerscreep
        self._groundsettings.allow_platform_hopping = locomotor.allow_platform_hopping
        self._groundsettings.enablegroundspeedmultiplier = locomotor.enablegroundspeedmultiplier
    end
    if inst.Physics then
        RemovePhysicsColliders(inst)
    end
    if locomotor then
        locomotor.pathcaps = shallowcopy(locomotor.pathcaps or {})
        locomotor.pathcaps.player = true
        locomotor.pathcaps.ignorecreep = true
        locomotor.pathcaps.allowocean = true
        locomotor.pathcaps.ignoreLand = nil
        locomotor.fasteronroad = false
        locomotor:SetTriggersCreep(false)
        locomotor:SetAllowPlatformHopping(false)
        locomotor:EnableGroundSpeedMultiplier(false)
        if locomotor.wasoncreep then
            locomotor.wasoncreep = false
            inst:PushEvent("walkoffcreep")
        end
    end
    if inst.components.slipperyfeet ~= nil then
        inst.components.slipperyfeet:SetCurrent(0)
    end
    if inst.components.carefulwalker ~= nil then
        inst.components.carefulwalker:ToggleCareful(false)
    end
    if inst.components.drownable ~= nil then
        inst.components.drownable.enabled = false
    end
    local r = GetReplica(inst)
    if r ~= nil then
        r.net_physics_flying:set(true)
    end
end

local function RestoreGroundPhysics(self)
    local inst = self.inst
    local r = GetReplica(inst)
    if r ~= nil then
        r.net_physics_flying:set(false)
    end

    local settings = self._groundsettings
    if settings == nil then
        return
    end
    self._groundsettings = nil
    if not inst:HasTag("playerghost") then
        if inst.Physics and settings.collisionmask ~= nil then
            inst.Physics:SetCollisionMask(settings.collisionmask)
        end
        local locomotor = inst.components.locomotor
        if locomotor ~= nil and locomotor == settings.locomotor then
            locomotor.pathcaps = settings.pathcaps
            locomotor.fasteronroad = settings.fasteronroad
            locomotor:SetTriggersCreep(settings.triggerscreep)
            locomotor:SetAllowPlatformHopping(settings.allow_platform_hopping)
            if settings.enablegroundspeedmultiplier ~= nil then
                locomotor:EnableGroundSpeedMultiplier(settings.enablegroundspeedmultiplier)
                if settings.enablegroundspeedmultiplier then
                    locomotor.lastpos = {}
                    locomotor:UpdateGroundSpeedMultiplier()
                end
            end
        end
    end
    if inst.components.drownable ~= nil and inst.components.drownable == settings.drownable then
        inst.components.drownable.enabled = settings.drownable_enabled
    end
    if not settings.flyingtag then
        inst:RemoveTag("flying")
    end
end

local function RestoreFlyingColliders(inst)
    local flyer = inst.components.ark_flyer
    if flyer ~= nil and flyer:IsAirborne() and flyer._target > 0
        and not inst:HasTag("playerghost")
        and not (inst.components.health and inst.components.health:IsDead()) then
        RemovePhysicsColliders(inst)
    end
end

local function OnNewState(inst)
    local laststate = inst.sg and inst.sg.laststate
    if laststate ~= nil and PHYSICS_RESTORE_STATES[laststate.name] then
        -- 部分原生状态退出或时间线会调用 ToggleOnPhysics；newstate 在旧状态 onexit 后触发。
        RestoreFlyingColliders(inst)
    end
end

local function OnRespawnedFromGhost(inst)
    inst.components.ark_flyer:Land()
end

local function OnBecameGhost(inst)
    local flyer = inst.components.ark_flyer
    if flyer == nil then
        return
    end
    flyer._target = 0
    if flyer._groundsettings ~= nil then
        if not flyer._groundsettings.flyingtag then
            inst:RemoveTag("flying")
        end
        flyer._groundsettings = nil
    end
    inst:StopUpdatingComponent(flyer)

    local r = GetReplica(inst)
    if r ~= nil then
        local oldmode = r:GetMode()
        r.net_physics_flying:set(false)
        r.net_percent:set(0)
        r.net_height_suspended:set(false)
        if oldmode ~= MODES.GROUND then
            r.net_mode:set(MODES.GROUND)
            inst:PushEvent("ark_flyer_modechanged", { oldmode = oldmode, mode = MODES.GROUND })
            inst:PushEvent("ark_land")
        end
    end
end

------------------------------------------------------------------------

local ArkFlyer = Class(function(self, inst)
    self.inst    = inst
    self.speed   = FLY_SPEED
    self.height  = 0
    self._target = 0

    inst:ListenForEvent("newstate", OnNewState)
    inst:ListenForEvent("ms_respawnedfromghost", OnRespawnedFromGhost)
    inst:ListenForEvent("ms_becameghost", OnBecameGhost)
end)

------------------------------------------------------------------------
-- 高度 (percent) 读写：网络变量在 replica 上

function ArkFlyer:GetPercent()
    local r = GetReplica(self.inst)
    return r ~= nil and r:GetPercent() or 0
end

function ArkFlyer:SetPercent(v)
    local r = GetReplica(self.inst)
    if r then r.net_percent:set(v) end
end

function ArkFlyer:GetMode()
    local r = GetReplica(self.inst)
    return r ~= nil and r:GetMode() or MODES.GROUND
end

function ArkFlyer:IsFlying()
    return self:GetMode() == MODES.FLYING
end

function ArkFlyer:IsHovering()
    return self:GetMode() == MODES.HOVERING
end

function ArkFlyer:IsAirborne()
    return self:GetMode() ~= MODES.GROUND
end

-- 跳跃等状态临时接管马达时，只暂停高度驱动，保留飞行物理和开关。
-- 这是瞬时动作状态，不写入存档。
function ArkFlyer:SetHeightSuspended(suspended)
    local r = GetReplica(self.inst)
    if r then r.net_height_suspended:set(suspended == true) end
    if not suspended and self:IsAirborne() then
        self:DriveHeight()
    end
end

function ArkFlyer:GetFlyTargetHeight()
    self.height = self:IsHovering() and 0 or FLY_HEIGHT * self:GetPercent()
    return self.height
end

-- 把角色物理驱动到目标高度（保留水平分量，避免覆盖移动马达）。
-- 移动会重新设置 SetMotorVel 覆盖垂直分量，故 locomotor.RunForward 后需再次调用。
function ArkFlyer:DriveHeight()
    local inst = self.inst
    local r = GetReplica(inst)
    if not inst.Physics or (r and r:IsHeightSuspended()) then return end
    local vx, vy, vz = inst.Physics:GetMotorVel()
    local _, y = inst.Transform:GetWorldPosition()
    inst.Physics:SetMotorVel(vx, (self:GetFlyTargetHeight() - y) * MOTOR_K, vz)
end

function ArkFlyer:OnUpdate(dt)
    if not self:IsAirborne() then
        self.inst:StopUpdatingComponent(self)
        return
    end

    -- percent 渐变到目标
    local percent = self:GetPercent()
    if self._target > percent then
        self:SetPercent(math.min(percent + RISE_RATE * dt, self._target))
    elseif self._target < percent then
        self:SetPercent(math.max(percent - FALL_RATE * dt, self._target))
    end

    self:DriveHeight()

    -- 降落完成才切回地面模式，保留原有等待 IsFlying() 结束的时序。
    if self._target <= 0 and self:GetPercent() <= 0 then
        self:FinishLand()
    end
end

------------------------------------------------------------------------

function ArkFlyer:SetMode(mode)
    if mode == MODES.GROUND then
        self:Land()
        return
    elseif mode ~= MODES.FLYING and mode ~= MODES.HOVERING then
        return
    end
    if self.inst:HasTag("playerghost") then
        return
    end

    local oldmode = self:GetMode()
    if oldmode == mode and self._target > 0 then return end
    self._target = 1

    local inst = self.inst
    ApplyFlyingPhysics(self)
    inst:AddTag("flying")

    -- 暂时保留飞行时的地面阴影
    -- if inst.DynamicShadow then
    --     inst.DynamicShadow:Enable(false)
    -- end

    -- mode 是唯一模式来源；两种空中模式共用物理，近地悬浮保持地面高度。
    local r = GetReplica(inst)
    if r then r.net_mode:set(mode) end
    inst:StartUpdatingComponent(self)
    if oldmode ~= mode then
        inst:PushEvent("ark_flyer_modechanged", { oldmode = oldmode, mode = mode })
    end
    inst:PushEvent("ark_takeoff")
end

function ArkFlyer:TakeOff()
    self:SetMode(MODES.FLYING)
end

-- 降落：恢复地面物理，percent 由 OnUpdate 渐降到 0 后关闭飞行
function ArkFlyer:Land()
    if not self:IsAirborne() or self._target <= 0 then return end
    self._target = 0

    RestoreGroundPhysics(self)

    -- 起飞时未关闭地面阴影，这里不需要恢复
    -- if inst.DynamicShadow then
    --     inst.DynamicShadow:Enable(true)
    -- end
end

function ArkFlyer:FinishLand()
    self.inst:StopUpdatingComponent(self)
    local r = GetReplica(self.inst)
    if self.inst.Physics ~= nil and not (r ~= nil and r:IsHeightSuspended()) then
        local vx, vy, vz = self.inst.Physics:GetMotorVel()
        if vy ~= 0 then
            self.inst.Physics:SetMotorVel(vx, 0, vz)
        end
    end

    local oldmode = self:GetMode()
    if r ~= nil then
        r.net_physics_flying:set(false)
        r.net_mode:set(MODES.GROUND)
    end
    self.inst:PushEvent("ark_flyer_modechanged", { oldmode = oldmode, mode = MODES.GROUND })
    self.inst:PushEvent("ark_land")

    if not self.inst:HasTag("playerghost") and not self.inst:IsInLimbo()
        and self.inst.components.drownable ~= nil then
        self.inst.components.drownable:CheckDrownable()
    end
end

function ArkFlyer:Toggle()
    if self:IsAirborne() then self:Land() else self:TakeOff() end
end

------------------------------------------------------------------------
-- 持久化

function ArkFlyer:OnSave()
    return { mode = self:GetMode() }
end

function ArkFlyer:OnLoad(data)
    local mode = data ~= nil and (data.mode or (data.flying and MODES.FLYING)) or nil
    if mode == MODES.FLYING or mode == MODES.HOVERING then
        self:SetMode(mode)
        -- 读档直接恢复满 percent，高度由当前模式决定
        self._target = 1
        self:SetPercent(1)
        self:DriveHeight()
    end

    -- inventory 读档装备也会起飞，组件加载顺序不固定。
    -- 等本轮读档结束后按当前飞行状态补一次碰撞，不能只依赖 data.flying。
    if self._loadtask ~= nil then
        self._loadtask:Cancel()
    end
    self._loadtask = self.inst:DoTaskInTime(0, function(inst)
        self._loadtask = nil
        RestoreFlyingColliders(inst)
    end)
end

function ArkFlyer:OnRemoveFromEntity()
    RestoreGroundPhysics(self)
    self.inst:StopUpdatingComponent(self)
    if self._loadtask ~= nil then
        self._loadtask:Cancel()
        self._loadtask = nil
    end
    self.inst:RemoveEventCallback("newstate", OnNewState)
    self.inst:RemoveEventCallback("ms_respawnedfromghost", OnRespawnedFromGhost)
    self.inst:RemoveEventCallback("ms_becameghost", OnBecameGhost)

    -- 组件卸载后 replica 会失效，须在这之前同步地面状态。
    local replica = GetReplica(self.inst)
    if replica ~= nil then
        local oldmode = replica:GetMode()
        replica.net_physics_flying:set(false)
        replica.net_percent:set(0)
        replica.net_height_suspended:set(false)
        if oldmode ~= MODES.GROUND then
            replica.net_mode:set(MODES.GROUND)
            self.inst:PushEvent("ark_flyer_modechanged", { oldmode = oldmode, mode = MODES.GROUND })
        end
    end
end

------------------------------------------------------------------------

return ArkFlyer
