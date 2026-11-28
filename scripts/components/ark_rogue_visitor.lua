local ENCOUNTERS = {
    {
        id = "ark_duck_lord",
        prefabs = { "ark_duck_lord" },
        GetSettings = function() return TUNING.ARK_DUCK_LORD.VISITOR end,
    },
}

local UPDATE_PERIOD = 1

local function RandomBetween(range)
    return range[1] + (range[2] - range[1]) * math.random()
end

local function IsActivePlayer(player)
    return player:IsValid() and not player:IsInLimbo() and not IsEntityDeadOrGhost(player, true)
end

local function FindSpawnPosition(map, origin, radius, positions)
    local function IsClear(point)
        if map:IsPointNearHole(point) or not map:CanCastAtPoint(point, false, false, 1) then
            return false
        end
        for _, other in ipairs(positions) do
            if distsq(point, other) < 4 then
                return false
            end
        end
        return true
    end

    for _ = 1, 4 do
        local offset = FindWalkableOffset(origin, math.random() * TWOPI, RandomBetween(radius),
            12, true, false, IsClear, false, false)
        if offset ~= nil then
            return origin + offset
        end
    end
end

local function Tick(_, self)
    local now = GetTime()
    local elapsed = now - self.lastupdate
    self.lastupdate = now
    self:Update(elapsed)
end

local ArkRogueVisitor = Class(function(self, inst)
    self.inst = inst
    self.visitors = {}
    self.lastupdate = GetTime()
    self.onvisitorremoved = function(visitor) self:OnVisitorRemoved(visitor) end
    self:ScheduleNext(true)
    self.task = inst:DoPeriodicTask(UPDATE_PERIOD, Tick, UPDATE_PERIOD, self)
end)

function ArkRogueVisitor:ScheduleNext(first)
    self.staytime = nil
    self.departing = nil
    self.encounter = ENCOUNTERS[math.random(#ENCOUNTERS)]
    local settings = self.encounter.GetSettings()
    self.nexttime = RandomBetween(first and settings.FIRST_DAYS or settings.RETURN_DAYS) * TUNING.TOTAL_DAY_TIME
    self.lastupdate = GetTime()
end

function ArkRogueVisitor:TrackVisitor(visitor)
    self.visitors[visitor] = true
    self.inst:ListenForEvent("onremove", self.onvisitorremoved, visitor)
end

function ArkRogueVisitor:OnVisitorRemoved(visitor)
    self.visitors[visitor] = nil
    if next(self.visitors) == nil then
        self:ScheduleNext(false)
    end
end

function ArkRogueVisitor:TrySpawnEncounter()
    if self.nexttime == nil or not (self.inst.state.isday or self.inst.state.isdusk) then
        return
    end

    local map = self.inst.Map
    local players = {}
    for _, player in ipairs(AllPlayers) do
        if IsActivePlayer(player) and player:GetCurrentPlatform() == nil
            and map:IsAboveGroundAtPoint(player.Transform:GetWorldPosition()) then
            table.insert(players, player)
        end
    end
    if #players == 0 then
        return
    end

    local settings = self.encounter.GetSettings()
    local origin = players[math.random(#players)]:GetPosition()
    local positions = {}
    for _ in ipairs(self.encounter.prefabs) do
        local position = FindSpawnPosition(map, origin, settings.SPAWN_RADIUS, positions)
        if position == nil then
            return
        end
        table.insert(positions, position)
    end

    local spawned = {}
    for index, prefab in ipairs(self.encounter.prefabs) do
        local visitor = SpawnPrefab(prefab)
        if visitor == nil then
            for _, other in ipairs(spawned) do
                other:Remove()
            end
            return
        end
        local position = positions[index]
        if visitor.Physics ~= nil then
            visitor.Physics:Teleport(position:Get())
        else
            visitor.Transform:SetPosition(position:Get())
        end
        table.insert(spawned, visitor)
    end

    for _, visitor in ipairs(spawned) do
        self:TrackVisitor(visitor)
    end
    self.staytime = RandomBetween(settings.STAY_TIME)
    self.nexttime = nil

    local nearby = {}
    for _, player in ipairs(AllPlayers) do
        if IsActivePlayer(player) then
            for _, position in ipairs(positions) do
                if player:GetDistanceSqToPoint(position) <= settings.ANNOUNCE_RADIUS ^ 2 then
                    table.insert(nearby, player)
                    break
                end
            end
        end
    end
    self.inst:PushEvent("ark_rogue_visitor_arrived", { encounter = self.encounter.id, players = nearby })
end

function ArkRogueVisitor:CanLeave()
    if self.departing then
        return false
    end
    for visitor in pairs(self.visitors) do
        if not visitor:IsValid() or (visitor.CanLeaveNaturally ~= nil and not visitor:CanLeaveNaturally()) then
            return false
        end
    end
    return true
end

function ArkRogueVisitor:LongUpdate(dt)
    if self.nexttime ~= nil then
        self.nexttime = math.max(0, self.nexttime - dt)
    elseif self:CanLeave() then
        self.staytime = math.max(0, self.staytime - dt)
        return true
    end
    return false
end

function ArkRogueVisitor:Update(dt)
    local can_leave = self:LongUpdate(dt)
    if self.nexttime ~= nil then
        if self.nexttime <= 0 then
            self.nexttime = self.encounter.GetSettings().RETRY_TIME
            self:TrySpawnEncounter()
        end
    elseif can_leave and self.staytime <= 0 then
        self.departing = true
        for visitor in pairs(self.visitors) do
            if visitor.LeaveNaturally ~= nil then
                visitor:LeaveNaturally()
            else
                visitor:Remove()
            end
        end
    end
end

function ArkRogueVisitor:SpawnSoon(seconds)
    if self.nexttime == nil then
        return false
    end
    self.lastupdate = GetTime()
    self.nexttime = math.max(0, seconds or 0)
    return true
end

function ArkRogueVisitor:GetDebugString()
    if self.nexttime ~= nil then
        return string.format("%s arrives in %.1fs", self.encounter.id, self.nexttime)
    end
    return string.format("%s stays %.1fs%s", self.encounter.id, self.staytime,
        self:CanLeave() and "" or " (paused)")
end

function ArkRogueVisitor:OnSave()
    local data = { encounter = self.encounter.id, nexttime = self.nexttime, staytime = self.staytime }
    if self.staytime ~= nil then
        data.visitors = {}
        for visitor in pairs(self.visitors) do
            if visitor:IsValid() and visitor.persists then
                table.insert(data.visitors, visitor.GUID)
            end
        end
    end
    return data, data.visitors
end

function ArkRogueVisitor:OnLoad(data)
    self.lastupdate = GetTime()
    for _, encounter in ipairs(ENCOUNTERS) do
        if encounter.id == data.encounter then
            self.encounter = encounter
            break
        end
    end
    if data.nexttime ~= nil then
        self.nexttime = data.nexttime
    end
end

function ArkRogueVisitor:LoadPostPass(newents, data)
    if data.visitors == nil then
        return
    end
    for _, guid in ipairs(data.visitors) do
        local visitor = newents[guid] and newents[guid].entity
        if visitor ~= nil and visitor:IsValid() and visitor.persists
            and table.contains(self.encounter.prefabs, visitor.prefab) then
            self:TrackVisitor(visitor)
        end
    end
    if next(self.visitors) ~= nil then
        self.staytime = data.staytime or 0
        self.nexttime = nil
    else
        self:ScheduleNext(false)
    end
end

function ArkRogueVisitor:OnRemoveFromEntity()
    self.task:Cancel()
    for visitor in pairs(self.visitors) do
        self.inst:RemoveEventCallback("onremove", self.onvisitorremoved, visitor)
    end
end

return ArkRogueVisitor
