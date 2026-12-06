-------------------------------------------------------------------
-- ark_flyer 组件副本 (replica)
--
-- 网络变量唯一安装点：net_mode / net_percent / net_height_suspended。
-- 主机端 AddComponent 时同样会创建 replica（ReplicateComponent），
-- 因此组件不重复定义网络变量，直接通过 inst.replica.ark_flyer 读写。
-------------------------------------------------------------------

local MODES = require("ark_flyer_modes")
local FLY_HEIGHT = 0.5
local MOTOR_K = 32

local function IsPredictionEnabled(inst)
    local locomotor = inst.components and inst.components.locomotor
    return locomotor ~= nil and locomotor.is_prediction_enabled == true
end

local function IsGhost(inst)
    return inst:HasTag("playerghost")
        or (inst.player_classified ~= nil
            and inst.player_classified.isghostmode ~= nil
            and inst.player_classified.isghostmode:value() == true)
end

local function RefreshClientState(inst)
    local replica = inst.replica and inst.replica.ark_flyer
    if replica ~= nil then
        replica:RefreshClientUpdate()
    end
end

local function OnNetStateDirty(inst)
    RefreshClientState(inst)
end

local function NotifyModeChanged(replica, mode)
    local inst = replica.inst
    local oldmode = replica._lastmode
    replica._lastmode = mode
    if oldmode ~= mode and inst.sg ~= nil and IsPredictionEnabled(inst) then
        inst:PushEvent("ark_flyer_modechanged", { oldmode = oldmode, mode = mode })
    end
end

local function OnModeDirty(inst)
    local replica = inst.replica and inst.replica.ark_flyer
    if replica ~= nil then
        replica:RefreshClientUpdate()
        NotifyModeChanged(replica, replica:GetMode())
    end
end

local function OnMovementPrediction(inst, enable)
    local replica = inst.replica and inst.replica.ark_flyer
    if replica == nil then
        return
    end

    if enable then
        -- player_common 在推送事件后才创建 locomotor，延后一帧再检查。
        inst:DoTaskInTime(0, RefreshClientState)
    else
        replica:StopClientUpdate()
        replica:RestoreGroundPhysics()
    end
end

local ArkFlyerReplica = Class(function(self, inst)
    self.inst = inst
    self.updating = false
    self.physics_flying = false
    self._lastmode = MODES.GROUND

    -- 0 地面、1 飞行、2 近地悬浮；飞行高度由 net_percent 驱动，近地悬浮高度为 0。
    self.net_mode = net_tinybyte(inst.GUID, "ark_flyer_mode", "ark_flyer_mode_dirty")
    self.net_percent = net_float(inst.GUID, "ark_flyer_percent", "ark_flyer_percent_dirty")
    self.net_height_suspended = net_bool(inst.GUID, "ark_flyer_height_suspended", "ark_flyer_height_suspended_dirty")
    self.net_physics_flying = net_bool(inst.GUID, "ark_flyer_physics_flying", "ark_flyer_physics_flying_dirty")

    if not TheWorld.ismastersim then
        inst:ListenForEvent("ark_flyer_mode_dirty", OnModeDirty)
        inst:ListenForEvent("ark_flyer_percent_dirty", OnNetStateDirty)
        inst:ListenForEvent("ark_flyer_height_suspended_dirty", OnNetStateDirty)
        inst:ListenForEvent("ark_flyer_physics_flying_dirty", OnNetStateDirty)
        inst:ListenForEvent("enablemovementprediction", OnMovementPrediction)
    end
end)

function ArkFlyerReplica:GetMode()
    return self.net_mode:value()
end

function ArkFlyerReplica:IsFlying()
    return self:GetMode() == MODES.FLYING
end

function ArkFlyerReplica:IsHovering()
    return self:GetMode() == MODES.HOVERING
end

function ArkFlyerReplica:IsAirborne()
    return self:GetMode() ~= MODES.GROUND
end

function ArkFlyerReplica:GetPercent()
    return self.net_percent:value()
end

function ArkFlyerReplica:IsHeightSuspended()
    return self.net_height_suspended:value()
end

function ArkFlyerReplica:HasFlyingPhysics()
    return self.net_physics_flying:value() == true
end

function ArkFlyerReplica:DriveHeight()
    local inst = self.inst
    if not inst.Physics or self:IsHeightSuspended() then
        return
    end

    local vx, _, vz = inst.Physics:GetMotorVel()
    local _, y = inst.Transform:GetWorldPosition()
    local height = self:IsHovering() and 0 or FLY_HEIGHT * self:GetPercent()
    inst.Physics:SetMotorVel(vx, (height - y) * MOTOR_K, vz)
end

function ArkFlyerReplica:ApplyFlyingPhysics()
    local inst = self.inst
    local locomotor = inst.components and inst.components.locomotor
    if IsGhost(inst) or not inst.Physics then
        return
    end
    if self.physics_flying and self._groundsettings ~= nil and self._groundsettings.locomotor == locomotor then
        return
    end

    if self._groundsettings == nil then
        self._groundsettings = {
            collisionmask = inst.Physics:GetCollisionMask(),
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

    RemovePhysicsColliders(inst)
    if locomotor ~= nil then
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
        end
    end
    self.physics_flying = true
    if inst == ThePlayer and inst.components.walkableplatformplayer ~= nil then
        inst.components.walkableplatformplayer:TestForPlatform()
    end
end

function ArkFlyerReplica:RestoreGroundPhysics()
    if not self.physics_flying and self._groundsettings == nil then
        return
    end

    local settings = self._groundsettings
    self._groundsettings = nil
    self.physics_flying = false

    local inst = self.inst
    if settings ~= nil and not IsGhost(inst) then
        if inst.Physics ~= nil and settings.collisionmask ~= nil then
            inst.Physics:SetCollisionMask(settings.collisionmask)
        end
        local locomotor = inst.components and inst.components.locomotor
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
    if inst == ThePlayer and inst.components.walkableplatformplayer ~= nil then
        inst.components.walkableplatformplayer:TestForPlatform()
    end
end

function ArkFlyerReplica:StartClientUpdate()
    if not self.updating then
        self.updating = true
        self.inst:StartUpdatingComponent(self)
    end
end

function ArkFlyerReplica:StopClientUpdate()
    if self.updating then
        self.updating = false
        self.inst:StopUpdatingComponent(self)
        if self.inst.Physics ~= nil and IsPredictionEnabled(self.inst) and not self:IsHeightSuspended() then
            local vx, vy, vz = self.inst.Physics:GetMotorVel()
            if vy ~= 0 then
                self.inst.Physics:SetMotorVel(vx, 0, vz)
            end
        end
    end
end

function ArkFlyerReplica:RefreshClientUpdate()
    if TheWorld.ismastersim then
        return
    end

    local prediction = IsPredictionEnabled(self.inst)
    local ghost = IsGhost(self.inst)
    if prediction and not ghost and self:HasFlyingPhysics() then
        self:ApplyFlyingPhysics()
    else
        self:RestoreGroundPhysics()
    end

    if prediction and not ghost and self:IsAirborne() then
        self:StartClientUpdate()
        self:DriveHeight()
    else
        self:StopClientUpdate()
    end
end

function ArkFlyerReplica:OnUpdate()
    local inst = self.inst
    -- 组件标记可能比模式 dirty 先同步，但旧 replica 仍注册在更新列表里。
    local attached = inst.replica ~= nil and inst.replica.ark_flyer == self
    if not attached or not IsPredictionEnabled(inst) or IsGhost(inst) then
        self:StopClientUpdate()
        self:RestoreGroundPhysics()
        if not attached then
            NotifyModeChanged(self, MODES.GROUND)
        end
        return
    end

    if self:HasFlyingPhysics() then
        self:ApplyFlyingPhysics()
    else
        self:RestoreGroundPhysics()
    end

    if not self:IsAirborne() then
        self:StopClientUpdate()
        return
    end

    self:DriveHeight()
end

function ArkFlyerReplica:OnRemoveFromEntity()
    if not TheWorld.ismastersim then
        self.inst:RemoveEventCallback("ark_flyer_mode_dirty", OnModeDirty)
        self.inst:RemoveEventCallback("ark_flyer_percent_dirty", OnNetStateDirty)
        self.inst:RemoveEventCallback("ark_flyer_height_suspended_dirty", OnNetStateDirty)
        self.inst:RemoveEventCallback("ark_flyer_physics_flying_dirty", OnNetStateDirty)
        self.inst:RemoveEventCallback("enablemovementprediction", OnMovementPrediction)
    end

    self:StopClientUpdate()
    self:RestoreGroundPhysics()
end

return ArkFlyerReplica
