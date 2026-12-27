local assets = {
    Asset("ANIM", "anim/ark_pocket.zip"),
    Asset("ANIM", "anim/ui_icepack_2x3.zip"),
    Asset("ATLAS", "images/inventoryimages/ark_pocket.xml"),
    Asset("IMAGE", "images/inventoryimages/ark_pocket.tex"),
}

local function OnOpen(inst, data)
    if not inst.components.inventoryitem:IsHeld() then
        inst.AnimState:PlayAnimation("open")
        inst.AnimState:PushAnimation("opend", true)
    else
        inst.AnimState:PlayAnimation("opend", true)
    end
end

local function OnAnyOpen(inst, data)
    local sound_target = data ~= nil and data.doer or inst
    if sound_target.SoundEmitter ~= nil then
        sound_target.SoundEmitter:PlaySound("dontstarve/wilson/backpack_open")
    end
end

local function OnClose(inst, doer)
    if not inst.components.inventoryitem:IsHeld() then
        inst.AnimState:PlayAnimation("close")
        inst.AnimState:PushAnimation("closed", true)
    else
        inst.AnimState:PlayAnimation("closed", true)
    end
end

local function OnAnyClose(inst, data)
    local sound_target = data ~= nil and data.doer or inst
    if sound_target.SoundEmitter ~= nil then
        sound_target.SoundEmitter:PlaySound("dontstarve/wilson/backpack_close")
    end
end

local function OnDropped(inst)
    if inst.components.container ~= nil and inst.components.container:IsOpen() then
        inst.components.container:Close()
    else
        inst.AnimState:PlayAnimation("closed", true)
    end
end

local function OnPutInInventory(inst)
    if inst.components.container ~= nil and inst.components.container:IsOpen() then
        inst.components.container:Close()
    else
        inst.AnimState:PlayAnimation("closed", true)
    end
end

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()

    inst.MiniMapEntity:SetIcon("ark_pocket.tex")

    MakeInventoryPhysics(inst)

    inst.AnimState:SetBank("ark_pocket")
    inst.AnimState:SetBuild("ark_pocket")
    inst.AnimState:PlayAnimation("closed", true)
    inst.scrapbook_anim = "closed"

    inst:AddTag("ark_pocket")
    inst:AddTag("portablestorage")

    MakeInventoryFloatable(inst, "med", nil, 0.75)

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")

    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.imagename = "ark_pocket"
    inst.components.inventoryitem.atlasname = "images/inventoryimages/ark_pocket.xml"
    inst.components.inventoryitem:SetOnDroppedFn(OnDropped)
    inst.components.inventoryitem:SetOnPutInInventoryFn(OnPutInInventory)

    inst:AddComponent("container")
    inst.components.container:WidgetSetup("ark_pocket")
    inst.components.container.canbeopened = true
    inst.components.container.skipopensnd = true
    inst.components.container.skipclosesnd = true
    inst.components.container.droponopen = true
    inst.components.container.onopenfn = OnOpen
    inst.components.container.onanyopenfn = OnAnyOpen
    inst.components.container.onclosefn = OnClose
    inst.components.container.onanyclosefn = OnAnyClose

    inst:AddComponent("preserver")
    inst.components.preserver:SetPerishRateMultiplier(TUNING.ARK_POCKET.PERISH_MULT)

    MakeHauntableLaunchAndDropFirstItem(inst)

    return inst
end

return Prefab("ark_pocket", fn, assets)
