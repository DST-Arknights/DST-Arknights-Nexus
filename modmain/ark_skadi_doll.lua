TUNING.ARK_SKADI_DOLL = {
    DAPPERNESS = TUNING.DAPPERNESS_SMALL,
    CANE_SPEED_MULT = TUNING.CANE_SPEED_MULT,
    MUSIC_EVENT = "ark_skadi_doll/music/undertide",
    MUSIC_SOUND_NAME = "ark_skadi_doll_undertide",
    MUSIC_VOLUME = 0.4,
    GLOW_PULSE_PERIOD = 4.8,
}

local TWO_PI = math.pi * 2
local SKADI_DOLL_BUILD_HASH = hash("ark_skadi_doll")

local icon_atlas = "images/inventoryimages/ark_skadi_doll.xml"
RegisterInventoryItemAtlas(icon_atlas, "ark_skadi_doll.tex")

AddRecipe2("ark_skadi_doll", {
    Ingredient("turf_shellbeach", 2),
    Ingredient("beefalowool", 2),
    Ingredient("silk", 2),
}, TECH.SCIENCE_TWO, {
    atlas = icon_atlas,
    image = "ark_skadi_doll.tex",
    force_hint = true,
}, { "ARK_TECHNOLOGY", "TOOLS", "MODS" })

-- 自定义即时切换动作（instant = true），避免原版 useableequippeditem 默认走 dolongaction 蹲地制作动作。
local ARK_SKADI_DOLL_TOGGLE = AddAction(
    "ARK_SKADI_DOLL_TOGGLE",
    STRINGS.ARK_SKADI_DOLL.ACTION_START,
    function(act)
        local item = act.invobject
        local doer = act.doer
        if item == nil or doer == nil or item.ToggleSkadiMusic == nil then
            return false
        end
        if item.components.equippable == nil or not item.components.equippable:IsEquipped() then
            return false
        end
        if doer.components.inventory == nil or not doer.components.inventory:IsOpenedBy(doer) then
            return false
        end
        return item:ToggleSkadiMusic(doer)
    end
)
ARK_SKADI_DOLL_TOGGLE.priority = 1
ARK_SKADI_DOLL_TOGGLE.instant = true
ARK_SKADI_DOLL_TOGGLE.mount_valid = true
ARK_SKADI_DOLL_TOGGLE.stroverridefn = function(act)
    if act.invobject ~= nil and act.invobject:HasTag("ark_skadi_doll_playing") then
        return STRINGS.ARK_SKADI_DOLL.ACTION_STOP
    end
    return STRINGS.ARK_SKADI_DOLL.ACTION_START
end

AddComponentAction("INVENTORY", "equippable", function(inst, doer, actions)
    if inst:HasTag("ark_skadi_doll")
        and inst.replica.equippable ~= nil
        and inst.replica.equippable:IsEquipped()
        and doer.replica.inventory ~= nil
        and doer.replica.inventory:IsOpenedBy(doer) then
        table.insert(actions, ACTIONS.ARK_SKADI_DOLL_TOGGLE)
    end
end)

-- 客户端本地呼吸泛光：服务端仅同步玩家上的 net_bool，所有非专服客户端（含 Listen Server 房主）
-- 监听 dirty 后按 FRAMES 本地驱动深海微光，保证队友可见且零持续网络同步开销。
local function ClearPlayerSkadiGlow(inst)
    if inst._ark_skadi_doll_glow_task ~= nil then
        inst._ark_skadi_doll_glow_task:Cancel()
        inst._ark_skadi_doll_glow_task = nil
    end
    if inst._ark_skadi_doll_glow_applied and inst:IsValid() and inst.AnimState ~= nil then
        local override_build = inst.AnimState:GetSymbolOverride("swap_object")
        if override_build == nil or override_build == 0 or override_build == SKADI_DOLL_BUILD_HASH then
            inst.AnimState:ClearSymbolBloom("swap_object")
            inst.AnimState:SetSymbolLightOverride("swap_object", 0)
            inst.AnimState:SetSymbolAddColour("swap_object", 0, 0, 0, 0)
        end
    end
    inst._ark_skadi_doll_glow_applied = false
    inst._ark_skadi_doll_glow_phase = 0
end

local function ApplyPlayerSkadiGlowFrame(inst, wave)
    if not inst._ark_skadi_doll_glow_applied then
        inst.AnimState:SetSymbolBloom("swap_object")
        inst._ark_skadi_doll_glow_applied = true
    end
    -- 深海微光呼吸泛光：仅作用于手持玩偶的 swap_object 图层。
    inst.AnimState:SetSymbolLightOverride("swap_object", 0.10 + 0.42 * wave)
    inst.AnimState:SetSymbolAddColour(
        "swap_object",
        0.02 + 0.11 * wave,
        0.05 + 0.21 * wave,
        0.09 + 0.31 * wave,
        0
    )
end

local function UpdatePlayerSkadiGlow(inst)
    if not inst:IsValid() or inst.AnimState == nil or inst._ark_skadi_doll_glowing == nil
        or not inst._ark_skadi_doll_glowing:value() then
        ClearPlayerSkadiGlow(inst)
        return
    end
    local override_build = inst.AnimState:GetSymbolOverride("swap_object")
    if override_build ~= SKADI_DOLL_BUILD_HASH then
        return
    end
    local period = TUNING.ARK_SKADI_DOLL.GLOW_PULSE_PERIOD or 4.8
    local step = TWO_PI * FRAMES / period
    inst._ark_skadi_doll_glow_phase = ((inst._ark_skadi_doll_glow_phase or 0) + step) % TWO_PI
    -- 0 -> 1 -> 0 平滑余弦呼吸波，起始无突兀闪烁。
    local wave = 0.5 - 0.5 * math.cos(inst._ark_skadi_doll_glow_phase)
    ApplyPlayerSkadiGlowFrame(inst, wave)
end

local function SyncPlayerSkadiGlow(inst)
    if not inst:IsValid() or inst._ark_skadi_doll_glowing == nil then
        ClearPlayerSkadiGlow(inst)
        return
    end
    if inst._ark_skadi_doll_glowing:value() then
        if inst._ark_skadi_doll_glow_task == nil then
            inst._ark_skadi_doll_glow_phase = 0
            inst._ark_skadi_doll_glow_task = inst:DoPeriodicTask(FRAMES, UpdatePlayerSkadiGlow)
            if inst.AnimState ~= nil and inst.AnimState:GetSymbolOverride("swap_object") == SKADI_DOLL_BUILD_HASH then
                ApplyPlayerSkadiGlowFrame(inst, 0)
            end
        end
    else
        ClearPlayerSkadiGlow(inst)
    end
end

AddPlayerPostInit(function(inst)
    inst._ark_skadi_doll_glowing = net_bool(inst.GUID, "ark_skadi_doll._glowing", "ark_skadi_doll_glowing_dirty")
    if not TheNet:IsDedicated() then
        inst._ark_skadi_doll_glow_applied = false
        inst._ark_skadi_doll_glow_phase = 0
        inst._ark_skadi_doll_glow_task = nil
        inst:ListenForEvent("ark_skadi_doll_glowing_dirty", SyncPlayerSkadiGlow)
        inst:ListenForEvent("onremove", ClearPlayerSkadiGlow)
        inst:DoTaskInTime(0, SyncPlayerSkadiGlow)
    end
end)

-- 非标处理说明：
-- 1. DST 引擎的 AnimState 仅提供 SetSymbolExchange / SetMultiSymbolExchange / ClearSymbolExchanges，
--    没有按对移除单个图层交换的接口。通过录制 SetSkinsOnAnim 施加的原版皮肤图层交换，
--    在卸下玩偶时清屏后仅重放皮肤原有交换对，避免误清角色裙摆/裤腿等皮肤层级，也无需重调 SetSkinMode。
-- 2. DST 原版 Skinner:SetSkinMode -> SetSkinsOnAnim 会无条件调用 anim_state:ClearSymbolExchanges()。
--    读档、衣柜换装、复活时都会清空玩偶在 OnEquip 设置的 SetMultiSymbolExchange("swap_object", "hand")，
--    因此在 SetSkinMode 结束后为当前手持玩偶的角色补回图层交换。
local recorded_symbol_exchanges = setmetatable({}, { __mode = "k" })
local skin_exchange_hooked = false

local function CreateRecordingAnimState(real_anim, entries)
    return setmetatable({}, {
        __index = function(_, key)
            if key == "ClearSymbolExchanges" then
                return function()
                    for i = #entries, 1, -1 do
                        entries[i] = nil
                    end
                    return real_anim:ClearSymbolExchanges()
                end
            elseif key == "SetSymbolExchange" then
                return function(_, sym1, sym2)
                    entries[#entries + 1] = { multi = false, sym1 = sym1, sym2 = sym2 }
                    return real_anim:SetSymbolExchange(sym1, sym2)
                end
            elseif key == "SetMultiSymbolExchange" then
                return function(_, sym1, sym2)
                    entries[#entries + 1] = { multi = true, sym1 = sym1, sym2 = sym2 }
                    return real_anim:SetMultiSymbolExchange(sym1, sym2)
                end
            end
            local member = real_anim[key]
            if type(member) == "function" then
                return function(_, ...)
                    return member(real_anim, ...)
                end
            end
            return member
        end,
    })
end

local function EnsureSkinExchangeHook()
    if skin_exchange_hooked or type(GLOBAL.SetSkinsOnAnim) ~= "function" then
        return
    end
    skin_exchange_hooked = true
    ArkHookFunction(GLOBAL, "SetSkinsOnAnim", function(next, anim_state, ...)
        if anim_state == nil then
            return next(anim_state, ...)
        end
        local entries = {}
        recorded_symbol_exchanges[anim_state] = entries
        local proxy = CreateRecordingAnimState(anim_state, entries)
        return next(proxy, ...)
    end)
end

local function RestoreOwnerSymbolExchanges(owner)
    if owner == nil or not owner:IsValid() or owner.AnimState == nil then
        return
    end
    local anim = owner.AnimState
    anim:ClearSymbolExchanges()
    local entries = recorded_symbol_exchanges[anim]
    if entries ~= nil then
        for i = 1, #entries do
            local entry = entries[i]
            if entry.multi then
                anim:SetMultiSymbolExchange(entry.sym1, entry.sym2)
            else
                anim:SetSymbolExchange(entry.sym1, entry.sym2)
            end
        end
    end
end

EnsureSkinExchangeHook()

AddComponentPostInit("skinner", function(self)
    EnsureSkinExchangeHook()
    ArkHookFunction(self, "SetSkinMode", function(next, skinner, ...)
        local ret = next(skinner, ...)
        local owner = skinner.inst
        local inv = owner ~= nil and owner.components.inventory or nil
        local hand = inv ~= nil and inv:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
        if hand ~= nil and hand:HasTag("ark_skadi_doll") and owner.AnimState ~= nil then
            owner.AnimState:SetMultiSymbolExchange("swap_object", "hand")
        end
        return ret
    end)
end)

AddPrefabPostInit("ark_skadi_doll", function(inst)
    if not TheWorld.ismastersim then
        return
    end
    inst._restore_symbol_exchanges = RestoreOwnerSymbolExchanges
end)
