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
}, { "ARK_TECHNOLOGY", "TOOLS" })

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
        if item.components.inventoryitem == nil or item.components.inventoryitem:GetGrandOwner() ~= doer then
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

-- 专属步行手杖升级动作：支持地上、背包、装备栏与容器内键鼠/手柄交互，不污染常规交易与背包整理。
local ARK_SKADI_DOLL_UPGRADE = AddAction(
    "ARK_SKADI_DOLL_UPGRADE",
    STRINGS.ACTIONS.UPGRADE.GENERIC,
    function(act)
        local item = act.invobject
        local target = act.target
        local doer = act.doer
        if item == nil or target == nil or doer == nil
            or not item:IsValid() or not target:IsValid()
            or target.UpgradeWithCane == nil then
            return false
        end
        if item.prefab ~= "cane"
            or not target:HasTag("ark_skadi_doll")
            or target:HasTag("ark_skadi_doll_upgraded") then
            return false
        end
        local inv = doer.components.inventory
        if inv == nil or not inv:CanAccessItem(item) then
            return false
        end
        if target.components.inventoryitem ~= nil
            and target.components.inventoryitem:IsHeld()
            and not inv:CanAccessItem(target) then
            return false
        end
        return target:UpgradeWithCane(item, doer)
    end
)
ARK_SKADI_DOLL_UPGRADE.priority = 10
ARK_SKADI_DOLL_UPGRADE.mount_valid = true

AddComponentAction("USEITEM", "inventoryitem", function(inst, doer, target, actions, right)
    if inst ~= nil
        and inst.prefab == "cane"
        and target ~= nil
        and target:HasTag("ark_skadi_doll")
        and not target:HasTag("ark_skadi_doll_upgraded")
        and not (
            doer.replica.rider ~= nil
            and doer.replica.rider:IsRiding()
            and not (target.replica.inventoryitem ~= nil and target.replica.inventoryitem:IsGrandOwner(doer))
        ) then
        table.insert(actions, ACTIONS.ARK_SKADI_DOLL_UPGRADE)
    end
end)

AddStategraphActionHandler("wilson", ActionHandler(ACTIONS.ARK_SKADI_DOLL_UPGRADE, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(ACTIONS.ARK_SKADI_DOLL_UPGRADE, "doshortaction"))

-- 客户端本地呼吸泛光：服务端仅同步玩家上的 net_bool，所有非专服客户端（含 Listen Server 房主）
-- 监听 dirty 后按 FRAMES 本地驱动深海微光，保证队友可见且零持续网络同步开销。
local function ClearPlayerSkadiGlowEffect(inst)
    if inst._ark_skadi_doll_glow_applied and inst:IsValid() and inst.AnimState ~= nil then
        inst.AnimState:ClearSymbolBloom("swap_object")
        inst.AnimState:SetSymbolLightOverride("swap_object", 0)
        inst.AnimState:SetSymbolAddColour("swap_object", 0, 0, 0, 0)
    end
    inst._ark_skadi_doll_glow_applied = false
end

local function ClearPlayerSkadiGlow(inst)
    if inst._ark_skadi_doll_glow_task ~= nil then
        inst._ark_skadi_doll_glow_task:Cancel()
        inst._ark_skadi_doll_glow_task = nil
    end
    ClearPlayerSkadiGlowEffect(inst)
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
        -- 切走手持或舞台剧等临时覆写 swap_object 时立即清除已施加泛光；保留定时任务以便恢复为玩偶后继续呼吸。
        ClearPlayerSkadiGlowEffect(inst)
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
--    没有按对移除单个图层交换的接口。卸下玩偶清屏后，直接依据 owner.components.skinner 与原版 CLOTHING 表
--    纯计算并重放皮肤原有图层交换（与 components/skinner.lua:SetSkinsOnAnim 保持一致），
--    避免对全局 SetSkinsOnAnim 注入 Lua Table Proxy，也不波及客户端 UI（skinspuppet/playerbadge）。
-- 2. DST 原版 Skinner 的 SetSkinMode / CopySkinsFromPlayer / SwapCopiedPlayerSkins 均会调用
--    SetSkinsOnAnim -> ClearSymbolExchanges()，因此在这些入口结束后为手持玩偶的实体补回图层交换。
local CLOTHING_ORDER = { "legs", "body", "feet", "hand" }

local function ResolveSkinnerParams(owner, skinner)
    local skintype = skinner.skintype or "normal_skin"
    local clothing_names = skinner.clothing or {}
    local monkey_curse = skinner.monkey_curse
    local prefab
    local base_skin

    if skinner.copiedplayer_data ~= nil and skinner.copiedplayer_data.prefab ~= nil then
        prefab = skinner.copiedplayer_data.prefab
        local skindata = GetSkinData ~= nil and GetSkinData(skinner.skin_name) or nil
        base_skin = (skindata ~= nil and skindata.skins ~= nil and skindata.skins[skintype]) or prefab or ""
    else
        prefab = owner.prefab
        local skin_data = skinner.skin_data
        if skintype == "ghost_skin" then
            base_skin = (skin_data ~= nil and skin_data[skintype]) or owner.ghostbuild or ("ghost_" .. prefab .. "_build")
        else
            base_skin = (skin_data ~= nil and skin_data[skintype]) or prefab or ""
        end
    end

    return prefab, base_skin or "", clothing_names, monkey_curse, skintype
end

local function ReplaySkinnerSymbolExchanges(owner)
    local skinner = owner.components.skinner
    if skinner == nil or SKIN_TYPES_THAT_RECEIVE_CLOTHING == nil or CLOTHING == nil then
        return
    end
    local prefab, base_skin, clothing_names, monkey_curse, skintype = ResolveSkinnerParams(owner, skinner)
    if not table.contains(SKIN_TYPES_THAT_RECEIVE_CLOTHING, skintype) then
        return
    end

    local anim = owner.AnimState
    local torso_build = nil
    local pelvis_build = nil
    local skirt_build = nil
    local leg_build = nil
    local foot_build = nil

    local tuck_torso = (BASE_TORSO_TUCK ~= nil and BASE_TORSO_TUCK[base_skin]) or "skirt"
    local legs_cuff_size = (BASE_LEGS_SIZE ~= nil and BASE_LEGS_SIZE[base_skin]) or 1
    local feet_cuff_size = (BASE_FEET_SIZE ~= nil and BASE_FEET_SIZE[base_skin]) or 1

    local allow_arms = true
    local allow_torso = true
    if prefab == "wolfgang" then
        if skintype == "normal_skin" then
            allow_arms = false
        elseif skintype == "mighty_skin" then
            allow_arms = false
            allow_torso = false
            local body_name = clothing_names["body"]
            if body_name ~= nil and CLOTHING[body_name] ~= nil and CLOTHING[body_name].symbol_overrides ~= nil then
                local has_torso = false
                local has_pelvis = false
                for _, sym in pairs(CLOTHING[body_name].symbol_overrides) do
                    if sym == "torso" then
                        has_torso = true
                    elseif sym == "torso_pelvis" then
                        has_pelvis = true
                    end
                end
                if has_torso and has_pelvis then
                    allow_torso = true
                end
            end
        end
    end

    local symbols_to_use_base = {}
    for _, name in pairs(clothing_names) do
        local data = CLOTHING[name]
        if data ~= nil and data.base_fallbacks ~= nil then
            for _, base_sym in pairs(data.base_fallbacks) do
                symbols_to_use_base[base_sym] = true
            end
        end
    end

    local symbol_overridden = {}

    for _, slot_type in ipairs(CLOTHING_ORDER) do
        local name = clothing_names[slot_type]
        local data = name ~= nil and CLOTHING[name] or nil
        if data ~= nil then
            if skintype == "normal_skin" and (data.symbol_overrides_skinny ~= nil or data.symbol_overrides_mighty ~= nil) then
                local skinny = data.symbol_overrides_skinny
                local mighty = data.symbol_overrides_mighty
                if (skinny ~= nil and (skinny["arm_upper"] or skinny["arm_upper_skin"] or skinny["arm_lower"] or skinny["arm_lower_cuff"]))
                    or (mighty ~= nil and (mighty["arm_upper"] or mighty["arm_upper_skin"] or mighty["arm_lower"] or mighty["arm_lower_cuff"])) then
                    allow_arms = true
                end
            elseif skintype == "mighty_skin" and data.symbol_overrides_mighty ~= nil then
                local skinny = data.symbol_overrides_skinny
                local mighty = data.symbol_overrides_mighty
                if (skinny ~= nil and (skinny["arm_upper"] or skinny["arm_upper_skin"] or skinny["arm_lower"] or skinny["arm_lower_cuff"]))
                    or (mighty["arm_upper"] or mighty["arm_upper_skin"] or mighty["arm_lower"] or mighty["arm_lower_cuff"]) then
                    allow_arms = true
                end
                if mighty["torso"] then
                    allow_torso = true
                end
            end

            local src_symbols_alt = nil
            if data.symbol_overrides_by_character ~= nil then
                src_symbols_alt = data.symbol_overrides_by_character[prefab] or data.symbol_overrides_by_character["default"]
            end

            if slot_type == "body" then
                local use_leg_boot = leg_build ~= nil and CLOTHING[leg_build] ~= nil and CLOTHING[leg_build].has_leg_boot
                if leg_build == foot_build and use_leg_boot
                    and data.symbol_overrides ~= nil and table.contains(data.symbol_overrides, "leg") then
                    foot_build = nil
                    feet_cuff_size = 1
                end
            end

            local symbols = {}
            if data.symbol_overrides ~= nil then
                for _, symbol in ipairs(data.symbol_overrides) do
                    symbols[symbol] = true
                end
            end
            if src_symbols_alt ~= nil then
                for symbol in pairs(src_symbols_alt) do
                    symbols[symbol] = true
                end
            end

            for sym in pairs(symbols) do
                if not ModManager:IsModCharacterClothingSymbolExcluded(prefab, sym) then
                    local skip_wolfgang = (not allow_torso and sym == "torso")
                        or (not allow_arms and (sym == "arm_upper" or sym == "arm_upper_skin" or sym == "arm_lower" or (sym == "arm_lower_cuff" and slot_type == "body")))
                    if not skip_wolfgang and not symbols_to_use_base[sym] then
                        local real_build = GetBuildForItem ~= nil and GetBuildForItem(name) or name
                        if sym == "torso" then
                            torso_build = real_build
                        elseif sym == "torso_pelvis" then
                            pelvis_build = real_build
                        elseif sym == "skirt" then
                            skirt_build = real_build
                        elseif sym == "leg" then
                            leg_build = real_build
                        elseif sym == "foot" then
                            foot_build = real_build
                        end
                        symbol_overridden[sym] = true
                        if sym == "leg" then
                            legs_cuff_size = data.legs_cuff_size ~= nil and data.legs_cuff_size or 1
                        elseif sym == "foot" then
                            feet_cuff_size = data.feet_cuff_size ~= nil and data.feet_cuff_size or 1
                        end
                    end
                end
            end

            if data.torso_tuck ~= nil and allow_torso then
                tuck_torso = data.torso_tuck
            end
        end
    end

    if prefab == "wonkey"
        or monkey_curse == "MONKEY_CURSE_1"
        or monkey_curse == "MONKEY_CURSE_2"
        or monkey_curse == "MONKEY_CURSE_3" then
        feet_cuff_size = 3
    end

    if not allow_torso then
        tuck_torso = "full"
    end

    local wide = false
    if BASE_ALTERNATE_FOR_BODY ~= nil and BASE_ALTERNATE_FOR_BODY[base_skin]
        and ((torso_build == nil and (pelvis_build ~= nil or skirt_build ~= nil))
            or (pelvis_build == nil and (torso_build ~= nil or skirt_build ~= nil))) then
        wide = true
    end
    if BASE_ALTERNATE_FOR_SKIRT ~= nil and BASE_ALTERNATE_FOR_SKIRT[base_skin]
        and torso_build ~= nil and skirt_build == nil then
        wide = true
    end

    local has_nub = BASE_FEET_SIZE ~= nil and BASE_FEET_SIZE[base_skin] == -1
    local nub_build = base_skin
    local assigned_leg = clothing_names["legs"]
    if assigned_leg ~= nil and CLOTHING[assigned_leg] ~= nil and CLOTHING[assigned_leg].has_nub then
        has_nub = true
        nub_build = assigned_leg
    end
    if has_nub and symbol_overridden["leg"] and not symbol_overridden["foot"] and leg_build ~= nub_build then
        feet_cuff_size = 0
    end

    if tuck_torso == "untucked" or (tuck_torso == "untucked_wide" and wide) then
        anim:SetSymbolExchange("skirt", "torso")
    elseif tuck_torso == "pelvis_skirt" then
        anim:SetSymbolExchange("skirt", "torso_pelvis")
    elseif tuck_torso == "pelvis_belt" then
        anim:SetSymbolExchange("skirt", "torso")
    end
    if legs_cuff_size > feet_cuff_size then
        anim:SetMultiSymbolExchange("leg", "foot")
    end
end

local function RestoreOwnerSymbolExchanges(owner)
    if owner == nil or not owner:IsValid() or owner.AnimState == nil then
        return
    end
    owner.AnimState:ClearSymbolExchanges()
    ReplaySkinnerSymbolExchanges(owner)
end

local function ReapplyDollSymbolExchange(owner)
    if owner == nil or not owner:IsValid() or owner.AnimState == nil then
        return
    end
    local inv = owner.components.inventory
    local hand = inv ~= nil and inv:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
    if hand ~= nil and hand:HasTag("ark_skadi_doll") then
        owner.AnimState:SetMultiSymbolExchange("swap_object", "hand")
    end
end

local function FinishWithReapply(owner1, owner2, ...)
    ReapplyDollSymbolExchange(owner1)
    if owner2 ~= nil then
        ReapplyDollSymbolExchange(owner2)
    end
    return ...
end

AddComponentPostInit("skinner", function(self)
    ArkHookFunction(self, "SetSkinMode", function(next, skinner, ...)
        return FinishWithReapply(skinner.inst, nil, next(skinner, ...))
    end)
    ArkHookFunction(self, "CopySkinsFromPlayer", function(next, skinner, ...)
        return FinishWithReapply(skinner.inst, nil, next(skinner, ...))
    end)
    ArkHookFunction(self, "SwapCopiedPlayerSkins", function(next, skinner, copiedplayer, ...)
        return FinishWithReapply(skinner.inst, copiedplayer, next(skinner, copiedplayer, ...))
    end)
end)

AddPrefabPostInit("ark_skadi_doll", function(inst)
    if not TheWorld.ismastersim then
        return
    end
    inst._restore_symbol_exchanges = RestoreOwnerSymbolExchanges
end)
