local Shop = require("ark_duck_lord_shop")

local ENCOUNTERS = {
    {
        id = "ark_duck_lord",
        prefab = "ark_duck_lord",
        GetSettings = function() return TUNING.ARK_DUCK_LORD.VISITOR end,
    },
}

local UPDATE_PERIOD = 1

local function RandomBetween(range)
    return range[1] + (range[2] - range[1]) * math.random()
end

local function RollNextDays(settings, first, grudge)
    if first then
        return RandomBetween(settings.FIRST_DAYS)
    end
    local cycles = grudge and math.max(1, settings.GRUDGE_RETURN_CYCLES or 1) or 1
    local days = 0
    for _ = 1, cycles do
        days = days + RandomBetween(settings.RETURN_DAYS)
    end
    return days
end

local function IsActivePlayer(player)
    return player ~= nil and player:IsValid() and not player:IsInLimbo() and not IsEntityDeadOrGhost(player, true)
end

local function FindSpawnPosition(map, origin, radius)
    local function IsClear(point)
        return not map:IsPointNearHole(point) and map:CanCastAtPoint(point, false, false, 1)
    end

    for _ = 1, 4 do
        local offset = FindWalkableOffset(origin, math.random() * TWOPI, RandomBetween(radius),
            12, true, false, IsClear, false, false)
        if offset ~= nil then
            return origin + offset
        end
    end
end

local function CanHostVisit(map, player)
    return IsActivePlayer(player) and player:GetCurrentPlatform() == nil
        and map:IsAboveGroundAtPoint(player.Transform:GetWorldPosition())
end

local function Tick(_, self)
    local now = GetTime()
    local elapsed = now - self.lastupdate
    self.lastupdate = now
    self:Update(elapsed)
end

local ArkRogueVisitor = Class(function(self, inst)
    self.inst = inst
    self.lastupdate = GetTime()
    self.onvisitorremoved = function(visitor) self:OnVisitorRemoved(visitor) end
    self.onbearremoved = function(bear) self:OnBearRemoved(bear) end
    self.onbearinjured = function(_, data)
        if data ~= nil and self.natural_gopnik ~= nil and data.bear == self.natural_gopnik then
            self:SetNaturalGopnik(nil)
            self.inst.components.ark_duck_relationship:AddAffinity(-TUNING.ARK_DUCK_LORD.INJURED_AFFINITY_COST)
        end
    end
    inst:ListenForEvent("ark_gopnik_injured", self.onbearinjured)
    self:ScheduleNext(true)
    self.task = inst:DoPeriodicTask(UPDATE_PERIOD, Tick, UPDATE_PERIOD, self)
end)

function ArkRogueVisitor:ScheduleNext(first)
    self.staytime = nil
    self.departing = nil
    self.encounter = ENCOUNTERS[math.random(#ENCOUNTERS)]
    local settings = self.encounter.GetSettings()
    local relationship = self.inst.components.ark_duck_relationship
    local grudge = not first and relationship ~= nil and relationship.grudge == true
    self.nexttime = RollNextDays(settings, first, grudge) * TUNING.TOTAL_DAY_TIME
    self.lastupdate = GetTime()
end

function ArkRogueVisitor:TrackVisitor(visitor)
    self.active_duck = visitor
    visitor.visitor_managed = true
    self.inst:ListenForEvent("onremove", self.onvisitorremoved, visitor)
end

function ArkRogueVisitor:OnVisitorRemoved(visitor)
    if self.active_duck == visitor then
        self.active_duck = nil
        self:ScheduleNext(false)
    end
end

function ArkRogueVisitor:SetNaturalGopnik(bear)
    local previous = self.natural_gopnik
    if bear == previous then
        return
    end
    if previous ~= nil then
        self.inst:RemoveEventCallback("onremove", self.onbearremoved, previous)
    end
    self.natural_gopnik = bear
    if bear ~= nil then
        bear.visitor_managed = true
        self.inst:ListenForEvent("onremove", self.onbearremoved, bear)
    end
end

function ArkRogueVisitor:OnBearRemoved(bear)
    if self.natural_gopnik == bear then
        self:SetNaturalGopnik(nil)
    end
end

function ArkRogueVisitor:AttachBodyguard(duck, new_visit)
    local bear = self.natural_gopnik
    if bear ~= nil and (not bear:IsValid() or not bear:CanJoinConvoy()) then
        self:SetNaturalGopnik(nil)
        bear = nil
    end
    if bear == nil and (new_visit or not duck._duck.bodyguard_issued) then
        bear = duck:SpawnBodyguard()
        self:SetNaturalGopnik(bear)
    elseif bear ~= nil and (new_visit or (not bear:IsHired() and bear:GetDuck() ~= duck)) then
        bear:BindDuck(duck, new_visit)
    end
    duck:SetBodyguard(bear)
end

local function FindVisitPosition(self, map, radius)
    local bear = self.natural_gopnik
    local employer = bear ~= nil and bear:IsValid() and bear:GetEmployer() or nil
    if CanHostVisit(map, employer) then
        local position = FindSpawnPosition(map, employer:GetPosition(), radius)
        if position ~= nil then
            return position
        end
    end
    local players = {}
    for _, player in ipairs(AllPlayers) do
        if player ~= employer and CanHostVisit(map, player) then
            players[#players + 1] = player
        end
    end
    while #players > 0 do
        local player = table.remove(players, math.random(#players))
        local position = FindSpawnPosition(map, player:GetPosition(), radius)
        if position ~= nil then
            return position
        end
    end
end

function ArkRogueVisitor:TrySpawnEncounter()
    if self.nexttime == nil or not (self.inst.state.isday or self.inst.state.isdusk) then
        return
    end

    local settings = self.encounter.GetSettings()
    local position = FindVisitPosition(self, self.inst.Map, settings.SPAWN_RADIUS)
    if position == nil then
        return
    end
    local visitor = SpawnPrefab(self.encounter.prefab)
    if visitor == nil then
        return
    end
    visitor.Physics:Teleport(position:Get())
    self:TrackVisitor(visitor)
    self:AttachBodyguard(visitor, true)
    self.staytime = RandomBetween(settings.STAY_TIME)
    self.nexttime = nil

    local nearby = {}
    for _, player in ipairs(AllPlayers) do
        if IsActivePlayer(player) and player:GetDistanceSqToPoint(position) <= settings.ANNOUNCE_RADIUS ^ 2 then
            table.insert(nearby, player)
        end
    end
    self.inst:PushEvent("ark_rogue_visitor_arrived", { encounter = self.encounter.id, players = nearby })
end

function ArkRogueVisitor:CanLeave()
    local visitor = self.active_duck
    return not self.departing and visitor ~= nil and visitor:IsValid() and visitor:CanLeaveNaturally()
end

function ArkRogueVisitor:LongUpdate(dt)
    if self.nexttime ~= nil then
        self.nexttime = math.max(0, self.nexttime - dt)
    elseif self:CanLeave() then
        if Shop.IsSoldOut(self.active_duck) then
            self.staytime = math.min(self.staytime, self.encounter.GetSettings().SOLD_OUT_STAY_TIME)
        end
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
        self.active_duck:LeaveNaturally()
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
    local relationship = self.inst.components.ark_duck_relationship
    local bear = self.natural_gopnik
    local employer = bear ~= nil and bear:IsValid() and bear:GetEmployer() or nil
    local details = string.format(" affinity=%d grudge=%s bodyguard=%s employer=%s",
        relationship.affinity, tostring(relationship.grudge), tostring(bear), tostring(employer))
    if self.nexttime ~= nil then
        return string.format("%s arrives in %.1fs", self.encounter.id, self.nexttime) .. details
    end
    return string.format("%s stays %.1fs%s", self.encounter.id, self.staytime,
        self:CanLeave() and "" or " (paused)") .. details
end

local function PersistentGUID(inst)
    return inst ~= nil and inst:IsValid() and inst.persists and inst.GUID or nil
end

function ArkRogueVisitor:OnSave()
    local duck = PersistentGUID(self.active_duck)
    local bear = PersistentGUID(self.natural_gopnik)
    local refs = {}
    if duck ~= nil then
        refs[#refs + 1] = duck
    end
    if bear ~= nil then
        refs[#refs + 1] = bear
    end
    return { encounter = self.encounter.id, nexttime = self.nexttime, staytime = self.staytime,
        active_duck = duck, natural_gopnik = bear }, refs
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
    local bear_entry = data.natural_gopnik ~= nil and newents[data.natural_gopnik] or nil
    local bear = bear_entry ~= nil and bear_entry.entity or nil
    if bear ~= nil and bear:IsValid() and bear.prefab == "ark_gopnik" then
        self:SetNaturalGopnik(bear)
    end
    local guid = data.active_duck or (data.visitors ~= nil and data.visitors[1]) -- Step 1 save format.
    local entry = guid ~= nil and newents[guid] or nil
    local visitor = entry ~= nil and entry.entity or nil
    if visitor ~= nil and visitor:IsValid() and visitor.persists and visitor.prefab == self.encounter.prefab then
        self:TrackVisitor(visitor)
        self.staytime = data.staytime or 0
        self.nexttime = nil
    elseif data.staytime ~= nil then
        self:ScheduleNext(false)
    end
end

function ArkRogueVisitor:OnRemoveFromEntity()
    self.task:Cancel()
    self.inst:RemoveEventCallback("ark_gopnik_injured", self.onbearinjured)
    self:SetNaturalGopnik(nil)
    if self.active_duck ~= nil then
        self.inst:RemoveEventCallback("onremove", self.onvisitorremoved, self.active_duck)
    end
end

return ArkRogueVisitor
