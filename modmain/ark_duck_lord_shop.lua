local Shop = require("ark_duck_lord_shop")
local config = TUNING.ARK_DUCK_LORD
local icon_atlas = "images/ark_duck_lord_prototyper.xml"

RegisterInventoryItemAtlas(icon_atlas, "ark_duck_lord.tex")

AddTechBranch("ARK_DUCK_LORD_SHOP")
AddTechRequirement("ARK_DUCK_LORD_SHOP_ONE", "ARK_DUCK_LORD_SHOP", 1)
AddPrototyperTree("ARK_DUCK_LORD_SHOP", { ARK_DUCK_LORD_SHOP = 1 })
AddPrototyperDef("ark_duck_lord", {
    icon_atlas = icon_atlas,
    icon_image = "ark_duck_lord_prototyper.tex",
    is_crafting_station = true,
    action_str = "ARK_DUCK_LORD",
    filter_text = STRINGS.UI.CRAFTING_FILTERS.ARK_DUCK_LORD,
})

AddComponentPostInit("playeractionpicker", function(picker)
    ArkHookFunction(picker, "GetLeftClickActions", function(next, self, position, target, ...)
        local actions = next(self, position, target, ...)
        local action = actions[1]
        if target ~= nil and target.prefab == "ark_duck_lord" and action ~= nil
            and action.action == ACTIONS.ATTACK and action.target == target
            and self.inst.replica.inventory:GetActiveItem() == nil
            and not self.inst.components.playercontroller:IsControlPressed(CONTROL_FORCE_ATTACK) then
            -- Equipped weapon actions can bypass the scene actions from the open shop.
            for _, scene_action in ipairs(self:GetSceneActions(target)) do
                if scene_action.action == ACTIONS.OPEN_CRAFTING then
                    return { scene_action }
                end
            end
        end
        return actions
    end)
end)

config.SHOP_BASE_COUNT = 2
config.SHOP_ADVANCED_COUNT = 2
config.SHOP_EXTRA_RARE_CHANCE = .35
config.SHOP_BONUS_CHANCE = .35
config.SHOP_PRICES = {}

-- Like wanderingtradershop_*, wares are unlocked by the station's live stock.
-- A tech level alone would also make unstocked or sold-out wares craftable.
local recipe_tech = shallowcopy(TECH.ARK_DUCK_LORD_SHOP_ONE)
for tech, level in pairs(TECH.LOST) do
    recipe_tech[tech] = math.max(recipe_tech[tech] or 0, level)
end

local function Ware(product, count, limit, price, weight, atlas)
    local recipe = "ark_duck_shop_" .. product
    config.SHOP_PRICES[recipe] = price
    STRINGS.RECIPE_DESC[string.upper(recipe)] = string.format(STRINGS.ARK_DUCK_LORD.OFFER, count)
    AddRecipe2(recipe, { Ingredient("ark_gold", price) }, recipe_tech, {
        product = product,
        numtogive = count,
        nounlock = true,
        limitedamount = true,
        station_tag = "ark_duck_lord",
        sg_state = "give",
        actionstr = "ARK_DUCK_LORD",
        description = recipe,
        atlas = atlas,
        canbuild = Shop.CanBuy,
    })
    return { product = product, recipe = recipe, limit = limit, weight = weight or 1 }
end

local function BonusWare(product, price)
    return Ware(product, 1, 1, price, nil, "images/ark_item.xml")
end

local function Service(name, price, atlas, image, action)
    local recipe = AddRecipe2(name, { Ingredient("ark_gold", price) }, recipe_tech, {
        product = "ark_craft_callback",
        dropitem = true,
        nounlock = true,
        limitedamount = true,
        station_tag = "ark_duck_lord",
        sg_state = "give",
        actionstr = action,
        description = name,
        atlas = atlas,
        image = image,
        canbuild = Shop.CanBuy,
    })
    recipe.OnBuiltFn = function(ghost, doer)
        Shop.OnServiceBuilt(doer, recipe, price)
    end
end

Service(Shop.APOLOGY, config.SHOP_APOLOGY_PRICE, "images/ark_item.xml", "ark_item_gold3.tex", "ARK_DUCK_LORD_APOLOGY")
Service(Shop.HIRE, config.SHOP_HIRE_PRICE, "images/ark_gopnik_icon.xml", "ark_gopnik_icon.tex", "ARK_DUCK_LORD_HIRE")

config.SHOP_WARES = {
    base = {
        Ware("goldnugget", 4, 2, 600),
        Ware("gears", 2, 1, 1200),
        Ware("pigskin", 3, 2, 750),
        Ware("cutreeds", 6, 2, 500),
        Ware("marble", 4, 2, 700),
    },
    advanced = {
        Ware("livinglog", 2, 1, 1600),
        Ware("nightmarefuel", 4, 2, 1000),
        Ware("transistor", 2, 1, 1400),
        Ware("moonrocknugget", 4, 1, 1800),
        Ware("tentaclespots", 1, 1, 2000),
        Ware("silk", 6, 2, 600),
    },
    rare = {
        Ware("redgem", 1, 1, 2500),
        Ware("bluegem", 1, 1, 2500),
        Ware("purplegem", 1, 1, 3500),
        Ware("yellowgem", 1, 1, 6000),
        Ware("greengem", 1, 1, 8000),
        Ware("thulecite", 3, 1, 5500),
        Ware("walrus_tusk", 1, 1, 10000, .35),
    },
    seasonal = {
        autumn = {
            Ware("beefalowool", 4, 2, 500),
            Ware("fireflies", 2, 1, 900),
        },
        winter = {
            Ware("heatrock", 1, 1, 1200),
            Ware("feather_robin_winter", 4, 1, 900),
        },
        spring = {
            Ware("umbrella", 1, 1, 900),
            Ware("lightbulb", 6, 2, 600),
        },
        summer = {
            Ware("nitre", 6, 2, 700),
            Ware("ice", 8, 2, 500),
        },
    },
    bonus = {
        BonusWare("ark_item_mtl_sl_g4", 1800),
        BonusWare("ark_item_mtl_sl_boss4", 2400),
        BonusWare("ark_item_mtl_sl_ds", 4500),
        BonusWare("ark_item_mtl_sl_bn", 4500),
        BonusWare("ark_item_mtl_sl_pp", 4500),
    },
}
