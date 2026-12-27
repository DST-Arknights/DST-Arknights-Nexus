local assets = {
    Asset("ANIM", "anim/ark_skadi_doll.zip"),
    Asset("ATLAS", "images/inventoryimages/ark_skadi_doll.xml"),
    Asset("IMAGE", "images/inventoryimages/ark_skadi_doll.tex"),
}

local function SetOwnerGlow(owner, enabled)
    if owner ~= nil and owner:IsValid() and owner._ark_skadi_doll_glowing ~= nil then
        local target = enabled == true
        if owner._ark_skadi_doll_glowing:value() ~= target then
            owner._ark_skadi_doll_glowing:set(target)
        end
    end
end

local function StopMusic(inst)
    local emitter_owner = inst._music_emitter_owner
    if emitter_owner ~= nil and emitter_owner:IsValid() then
        if emitter_owner.SoundEmitter ~= nil then
            emitter_owner.SoundEmitter:KillSound(TUNING.ARK_SKADI_DOLL.MUSIC_SOUND_NAME)
        end
        SetOwnerGlow(emitter_owner, false)
    end
    if inst.SoundEmitter ~= nil then
        inst.SoundEmitter:KillSound(TUNING.ARK_SKADI_DOLL.MUSIC_SOUND_NAME)
    end
    inst._music_emitter_owner = nil
    inst:RemoveTag("ark_skadi_doll_playing")
end

local function StartMusic(inst, owner)
    StopMusic(inst)
    if owner == nil or not owner:IsValid() or owner.SoundEmitter == nil then
        return false
    end
    -- 装备中的物品处于 INLIMBO，没有实时世界坐标；3D 音乐需挂在持有者的 SoundEmitter 上播放。
    owner.SoundEmitter:KillSound(TUNING.ARK_SKADI_DOLL.MUSIC_SOUND_NAME)
    owner.SoundEmitter:PlaySound(
        TUNING.ARK_SKADI_DOLL.MUSIC_EVENT,
        TUNING.ARK_SKADI_DOLL.MUSIC_SOUND_NAME,
        TUNING.ARK_SKADI_DOLL.MUSIC_VOLUME
    )
    inst._music_emitter_owner = owner
    inst:AddTag("ark_skadi_doll_playing")
    SetOwnerGlow(owner, true)
    return true
end

local function ToggleSkadiMusic(inst, doer)
    if inst:HasTag("ark_skadi_doll_playing") then
        StopMusic(inst)
        return true
    end
    local owner = doer or (inst.components.inventoryitem ~= nil and inst.components.inventoryitem:GetGrandOwner() or nil)
    if not (inst.components.equippable ~= nil and inst.components.equippable:IsEquipped()) then
        return false
    end
    return StartMusic(inst, owner)
end

local function ClearOwnerListeners(inst)
    local owner = inst._music_owner
    if owner ~= nil then
        inst:RemoveEventCallback("death", inst._on_owner_disabled, owner)
        inst:RemoveEventCallback("ms_becameghost", inst._on_owner_disabled, owner)
        inst._music_owner = nil
    end
end

local function AttachOwnerListeners(inst, owner)
    ClearOwnerListeners(inst)
    if owner ~= nil then
        inst._music_owner = owner
        inst:ListenForEvent("death", inst._on_owner_disabled, owner)
        inst:ListenForEvent("ms_becameghost", inst._on_owner_disabled, owner)
    end
end

local function ApplyUpgrades(inst)
    if inst._upgrades.cane then
        inst:AddTag("ark_skadi_doll_upgraded")
        inst.components.equippable.walkspeedmult = TUNING.ARK_SKADI_DOLL.CANE_SPEED_MULT
    else
        inst:RemoveTag("ark_skadi_doll_upgraded")
        inst.components.equippable.walkspeedmult = nil
    end
end

local function SetUpgradedCane(inst, enabled)
    inst._upgrades.cane = enabled == true
    ApplyUpgrades(inst)
end

local function UpgradeWithCane(inst, item, doer)
    if inst._upgrades.cane then
        return false
    end
    if item == nil or not item:IsValid() or item.prefab ~= "cane" then
        return false
    end

    if item.components.stackable ~= nil and item.components.stackable:IsStack() then
        local single = item.components.stackable:Get(1)
        if single ~= nil then
            single:Remove()
        end
    else
        if item.components.inventoryitem ~= nil then
            item.components.inventoryitem:RemoveFromOwner(true)
        end
        item:Remove()
    end

    SetUpgradedCane(inst, true)

    local sound_emitter = (doer ~= nil and doer:IsValid() and doer.SoundEmitter)
        or (not inst:IsInLimbo() and inst.SoundEmitter)
        or nil
    if sound_emitter ~= nil then
        sound_emitter:PlaySound("dontstarve/common/telebase_gemplace")
    end

    return true
end

local function OnEquip(inst, owner)
    owner.AnimState:Show("ARM_carry")
    owner.AnimState:Hide("ARM_normal")
    -- 将 swap_object 与 hand 图层互换，让玩偶绘于手掌前方而不被手指遮挡。
    owner.AnimState:SetMultiSymbolExchange("swap_object", "hand")
    owner.AnimState:OverrideSymbol("swap_object", "ark_skadi_doll", "swap_object")
    AttachOwnerListeners(inst, owner)
end

local function OnUnequip(inst, owner)
    StopMusic(inst)
    ClearOwnerListeners(inst)
    if inst._restore_symbol_exchanges ~= nil then
        inst._restore_symbol_exchanges(owner)
    else
        owner.AnimState:ClearSymbolExchanges()
    end
    owner.AnimState:ClearOverrideSymbol("swap_object")
    owner.AnimState:Hide("ARM_carry")
    owner.AnimState:Show("ARM_normal")
end

local function OnEquipToModel(inst, owner, from_ground)
    StopMusic(inst)
    ClearOwnerListeners(inst)
    owner.AnimState:Show("ARM_carry")
    owner.AnimState:Hide("ARM_normal")
    owner.AnimState:SetMultiSymbolExchange("swap_object", "hand")
    owner.AnimState:OverrideSymbol("swap_object", "ark_skadi_doll", "swap_object")
end

local function GetStatus(inst)
    return inst._upgrades.cane and "UPGRADED" or "GENERIC"
end

local function OnSave(inst, data)
    if inst._upgrades.cane then
        data.upgrades = { cane = true }
    end
end

local function OnLoad(inst, data)
    if data ~= nil and data.upgrades ~= nil then
        SetUpgradedCane(inst, data.upgrades.cane == true)
    end
end

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)

    inst.AnimState:SetBank("ark_skadi_doll")
    inst.AnimState:SetBuild("ark_skadi_doll")
    inst.AnimState:PlayAnimation("idle")
    inst.scrapbook_anim = "idle"

    inst:AddTag("ark_skadi_doll")

    MakeInventoryFloatable(inst, "med", nil, 0.75)

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst._upgrades = { cane = false }
    inst._music_owner = nil
    inst._music_emitter_owner = nil
    inst._on_owner_disabled = function()
        StopMusic(inst)
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = GetStatus

    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.imagename = "ark_skadi_doll"
    inst.components.inventoryitem.atlasname = "images/inventoryimages/ark_skadi_doll.xml"
    inst.components.inventoryitem:SetOnDroppedFn(StopMusic)
    inst.components.inventoryitem:SetOnPutInInventoryFn(StopMusic)

    inst:AddComponent("equippable")
    inst.components.equippable.dapperness = TUNING.ARK_SKADI_DOLL.DAPPERNESS
    inst.components.equippable:SetOnEquip(OnEquip)
    inst.components.equippable:SetOnUnequip(OnUnequip)
    inst.components.equippable:SetOnEquipToModel(OnEquipToModel)

    inst.ToggleSkadiMusic = ToggleSkadiMusic
    inst.SetUpgradedCane = SetUpgradedCane
    inst.UpgradeWithCane = UpgradeWithCane
    inst.OnSave = OnSave
    inst.OnLoad = OnLoad
    inst:ListenForEvent("onremove", function()
        StopMusic(inst)
        ClearOwnerListeners(inst)
    end)

    MakeHauntableLaunch(inst)

    return inst
end

return Prefab("ark_skadi_doll", fn, assets)
