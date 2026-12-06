local Shop = {
    APOLOGY = "ark_duck_shop_apology",
    HIRE = "ark_duck_shop_hire_gopnik",
}

local function AddWares(station, pool, count)
    local available = shallowcopy(pool)
    for _ = 1, math.min(count, #available) do
        local weight = 0
        for _, ware in ipairs(available) do
            weight = weight + ware.weight
        end
        local roll = math.random() * weight
        local chosen = #available
        for i, ware in ipairs(available) do
            roll = roll - ware.weight
            if roll < 0 then
                chosen = i
                break
            end
        end
        local ware = table.remove(available, chosen)
        station:LearnItem(ware.product, ware.recipe)
        station:SetRecipeCraftingLimit(ware.recipe, ware.limit)
    end
end

local function RollStock(station)
    local config = TUNING.ARK_DUCK_LORD
    local wares = config.SHOP_WARES
    AddWares(station, wares.base, config.SHOP_BASE_COUNT)
    AddWares(station, wares.advanced, config.SHOP_ADVANCED_COUNT)
    AddWares(station, wares.rare, math.random() < config.SHOP_EXTRA_RARE_CHANCE and 2 or 1)
    AddWares(station, wares.seasonal[TheWorld.state.season] or wares.seasonal.autumn, 1)
end

local function CanTradeWith(inst, doer)
    return doer ~= nil and doer:IsValid() and doer:HasTag("player")
        and not doer:HasAnyTag("playerghost", "INLIMBO")
        and doer.components.health ~= nil and not doer.components.health:IsDead()
        and doer:IsNear(inst, TUNING.RESEARCH_MACHINE_DIST)
end

local function IsService(name)
    return name == Shop.APOLOGY or name == Shop.HIRE
end

local function OffersHire(inst, mode, doer)
    return (mode == "normal" or mode == "farewell") and inst:CanHireGopnik(doer)
end

local function CanSeeRecipe(inst, mode, name, doer)
    if name == Shop.HIRE then
        return OffersHire(inst, mode, doer)
    elseif name == Shop.APOLOGY then
        return mode == "apology"
    end
    return mode == "normal"
end

local function GetRecipes(next, station, doer)
    local recipes = next(station, doer)
    if doer == nil then
        return recipes
    end

    local inst = station.inst
    local mode = inst._duck_shop_mode
    if mode == "normal" and (not station:KnowsRecipe(Shop.HIRE) or inst:CanHireGopnik(doer)) then
        return recipes
    end

    local displayed = {}
    for _, name in ipairs(recipes) do
        if CanSeeRecipe(inst, mode, name, doer) then
            displayed[#displayed + 1] = name
        end
    end
    return displayed
end

function Shop.CanBuy(recipe, doer, pt, rotation, inst)
    local station = inst ~= nil and inst:IsValid() and inst.prefab == "ark_duck_lord"
        and inst.components.craftingstation or nil
    return station ~= nil and inst.components.prototyper ~= nil
        and CanTradeWith(inst, doer)
        and CanSeeRecipe(inst, inst:GetShopMode(), recipe.name, doer)
        and (station:GetRecipeCraftingLimit(recipe.name) or 0) > 0
end

function Shop.OnServiceBuilt(doer, recipe, price)
    local builder = doer.replica.builder
    local inst = builder ~= nil and builder:GetCurrentPrototyper() or nil
    if Shop.CanBuy(recipe, doer, nil, nil, inst) then
        local accepted
        if recipe.name == Shop.HIRE then
            accepted = inst:HireGopnik(doer)
        elseif recipe.name == Shop.APOLOGY then
            accepted = inst:AcceptApology(doer)
        end
        if accepted then
            if inst:IsValid() then
                inst.SoundEmitter:PlaySound(TUNING.ARK_DUCK_LORD.SOUNDS.SALE)
                Shop.Refresh(inst)
            end
            return
        end
    end

    -- The builder already paid before executing the callback. A stale service must refund.
    if not doer.components.builder.freebuildmode and doer.components.ark_currency ~= nil then
        doer.components.ark_currency:AddArkGold(price)
    end
end

local function RefreshBuilders(doers)
    for doer in pairs(doers) do
        if doer:IsValid() and doer.components.builder ~= nil then
            doer.components.builder:EvaluateTechTrees()
        end
    end
end

local function HasWares(inst)
    for _, name in ipairs(inst.components.craftingstation:GetRecipes()) do
        if not IsService(name) and AllRecipes[name] ~= nil then
            return true
        end
    end
    return false
end

function Shop.IsSoldOut(inst)
    return inst._duck_shop_ready and inst:GetShopMode() == "normal" and not HasWares(inst)
end

local function OnTurnOn(inst)
    inst.components.locomotor:Stop()
    if inst._duck_shop_mode ~= "farewell" then
        inst:SayDuckLine("GREETING_" .. inst:GetRelationshipStatus())
    end
end

local function OnActivate(inst, doer, recipe)
    if IsService(recipe.name) then
        -- The native one-sale limit is consumed before this callback. Refresh it if the
        -- service is still offered, and hide it from the current employer only.
        Shop.Refresh(inst, true)
        return
    end

    local config = TUNING.ARK_DUCK_LORD
    local price = config.SHOP_PRICES[recipe.name]
    if price == nil then
        return
    end

    -- The native builder already delivered the product and charged its ingredient.
    -- Prototyper:Activate also updated stock before invoking this callback.
    if not doer.components.builder.freebuildmode then
        inst._duck_shop_spent = inst._duck_shop_spent + price
        inst:OnWaresPurchased(doer, price)
    end
    inst.SoundEmitter:PlaySound(config.SOUNDS.SALE)
    Shop.Refresh(inst, true)
    if not HasWares(inst) then
        inst:SayDuckLine("SOLD_OUT", true)
    end
end

local function UpdateService(station, name, visible)
    if visible == station:KnowsRecipe(name) then
        return false
    end
    if visible then
        station:LearnItem(name, name)
        station:SetRecipeCraftingLimit(name, 1)
    else
        station:ForgetRecipe(name)
    end
    return true
end

function Shop.Refresh(inst, refresh_builders)
    if not inst._duck_shop_ready then
        return
    end

    local station = inst.components.craftingstation
    local mode = inst:GetShopMode()
    local changed = mode ~= inst._duck_shop_mode
    inst._duck_shop_mode = mode

    local apology = mode == "apology"
    local hire = not not OffersHire(inst, mode)
    local apology_changed = UpdateService(station, Shop.APOLOGY, apology)
    local hire_changed = UpdateService(station, Shop.HIRE, hire)

    local prototyper = inst.components.prototyper
    if apology or hire or (mode == "normal" and HasWares(inst)) then
        if prototyper == nil then
            prototyper = inst:AddComponent("prototyper")
            prototyper.trees = TUNING.PROTOTYPER_TREES.ARK_DUCK_LORD_SHOP
            prototyper.restrictedtag = "player"
            prototyper.onturnon = OnTurnOn
            prototyper.onactivate = OnActivate
        elseif changed or apology_changed or hire_changed or refresh_builders then
            RefreshBuilders(shallowcopy(prototyper.doers))
        end
    elseif prototyper ~= nil then
        local doers = shallowcopy(prototyper.doers)
        inst:RemoveComponent("prototyper")
        RefreshBuilders(doers)
    end
end

function Shop.GetTrader(inst)
    local prototyper = inst.components.prototyper
    if prototyper == nil then
        return nil
    end
    local nearest, distance
    for doer in pairs(prototyper.doers) do
        if CanTradeWith(inst, doer) and doer.replica.builder ~= nil
            and doer.replica.builder:GetCurrentPrototyper() == inst
            and #inst.components.craftingstation:GetRecipes(doer) > 0 then
            local candidate = doer:GetDistanceSqToInst(inst)
            if distance == nil or candidate < distance then
                nearest, distance = doer, candidate
            end
        end
    end
    return nearest
end

function Shop.GetRemaining(inst)
    local station = inst.components.craftingstation
    local remaining = {}
    for _, name in ipairs(station:GetRecipes()) do
        local recipe = AllRecipes[name]
        local limit = station:GetRecipeCraftingLimit(name) or 0
        if recipe ~= nil and not IsService(name) and recipe.product ~= "ark_craft_callback" and limit > 0 then
            remaining[#remaining + 1] = { product = recipe.product, count = limit * recipe.numtogive }
        end
    end
    return remaining
end

function Shop.GetSpent(inst)
    return inst._duck_shop_spent
end

function Shop.OnSave(inst, data)
    data.duck_shop_ready = inst._duck_shop_ready
    data.duck_shop_spent = inst._duck_shop_spent
end

local function PruneRemovedWares(station)
    local removed = {}
    for _, name in ipairs(station:GetRecipes()) do
        if not IsService(name) and AllRecipes[name] == nil then
            removed[#removed + 1] = name
        end
    end
    for _, name in ipairs(removed) do
        station:ForgetRecipe(name)
    end
end

function Shop.OnLoad(inst, data)
    PruneRemovedWares(inst.components.craftingstation)
    if data ~= nil then
        -- CraftingStation:OnLoad has restored the saved list and limits already.
        inst._duck_shop_ready = data.duck_shop_ready or HasWares(inst)
        inst._duck_shop_spent = data.duck_shop_spent or 0
    end
end

function Shop.BeginVisit(inst, apology_only)
    if not inst._duck_shop_ready then
        if not apology_only then
            RollStock(inst.components.craftingstation)
        end
        inst._duck_shop_ready = true
    end
    Shop.Refresh(inst)
end

function Shop.Init(inst)
    local station = inst:AddComponent("craftingstation")
    ArkHookFunction(station, "GetRecipes", GetRecipes)
    inst._duck_shop_spent = 0
end

return Shop
