local Shop = {}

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
    if math.random() < config.SHOP_BONUS_CHANCE then
        AddWares(station, wares.bonus, 1)
    end
end

local function CanTradeWith(inst, doer)
    return doer ~= nil and doer:IsValid() and doer:HasTag("player")
        and not doer:HasAnyTag("playerghost", "INLIMBO")
        and doer.components.health ~= nil and not doer.components.health:IsDead()
        and doer:IsNear(inst, TUNING.RESEARCH_MACHINE_DIST)
end

function Shop.CanBuy(recipe, doer, pt, rotation, inst)
    local station = inst ~= nil and inst:IsValid() and inst.prefab == "ark_duck_lord"
        and inst.components.craftingstation or nil
    return station ~= nil and inst.components.prototyper ~= nil and inst._duck_shop_allowed
        and CanTradeWith(inst, doer)
        and (station:GetRecipeCraftingLimit(recipe.name) or 0) > 0
end

local function RefreshBuilders(doers)
    for doer in pairs(doers) do
        if doer:IsValid() and doer.components.builder ~= nil then
            doer.components.builder:EvaluateTechTrees()
        end
    end
end

local function HasStock(inst)
    return #inst.components.craftingstation:GetRecipes() > 0
end

local function OnTurnOn(inst)
    inst.components.locomotor:Stop()
    inst:SayDuckLine("GREETING")
end

local function OnActivate(inst, doer, recipe)
    local config = TUNING.ARK_DUCK_LORD
    local price = config.SHOP_PRICES[recipe.name]
    if price == nil then
        return
    end

    -- The native builder already delivered the product and charged its ingredient.
    -- Prototyper:Activate also updated stock before invoking this callback.
    if not doer.components.builder.freebuildmode then
        inst._duck_shop_spent = inst._duck_shop_spent + price
    end
    inst.SoundEmitter:PlaySound(config.SOUNDS.SALE)

    if HasStock(inst) then
        RefreshBuilders(shallowcopy(inst.components.prototyper.doers))
    else
        Shop.SetOpen(inst, false)
        inst:SayDuckLine("SOLD_OUT", true)
    end
end

function Shop.SetOpen(inst, allowed)
    inst._duck_shop_allowed = allowed
    local prototyper = inst.components.prototyper
    if allowed and inst._duck_shop_ready and HasStock(inst) then
        if prototyper == nil then
            prototyper = inst:AddComponent("prototyper")
            prototyper.trees = TUNING.PROTOTYPER_TREES.ARK_DUCK_LORD_SHOP
            prototyper.restrictedtag = "player"
            prototyper.onturnon = OnTurnOn
            prototyper.onactivate = OnActivate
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
            and doer.replica.builder:GetCurrentPrototyper() == inst then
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
        if recipe ~= nil and limit > 0 then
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

function Shop.OnLoad(inst, data)
    if data ~= nil then
        -- CraftingStation:OnLoad has restored the saved list and limits already.
        inst._duck_shop_ready = data.duck_shop_ready or HasStock(inst)
        inst._duck_shop_spent = data.duck_shop_spent or 0
    end
end

local function InitializeStock(inst)
    if not inst._duck_shop_ready then
        RollStock(inst.components.craftingstation)
        inst._duck_shop_ready = true
    end
    Shop.SetOpen(inst, inst._duck_shop_allowed)
end

function Shop.Init(inst)
    inst:AddComponent("craftingstation")
    inst._duck_shop_allowed = true
    inst._duck_shop_spent = 0
    -- Loading a visitor and restoring its native craftingstation happens before this task.
    inst:DoTaskInTime(0, InitializeStock)
end

return Shop
