local containers = require("containers")

TUNING.ARK_POCKET = {
    PERISH_MULT = 0,
}

local icon_atlas = "images/inventoryimages/ark_pocket.xml"
RegisterInventoryItemAtlas(icon_atlas, "ark_pocket.tex")

local params = containers.params

params.ark_pocket = {
    widget = {
        slotpos = {},
        slotbg = {},
        animbank = "ui_icepack_2x3",
        animbuild = "ui_icepack_2x3",
        pos = Vector3(75, 195, 0),
        side_align_tip = 160,
    },
    type = "chest",
}

for y = 0, 2 do
    for x = 0, 1 do
        table.insert(params.ark_pocket.widget.slotpos, Vector3(-163 + (75 * x), -75 * y + 73, 0))
        table.insert(params.ark_pocket.widget.slotbg, { image = "preparedfood_slot.tex", atlas = "images/hud2.xml" })
    end
end

function params.ark_pocket.itemtestfn(container, item, slot)
    if item == nil or item:HasTag("ark_pocket")
        or item.replica.container ~= nil
        or (item.components ~= nil and item.components.container ~= nil) then
        return false
    end

    if item:HasTag("smallcreature") then
        return false
    end

    if item:HasTag("icebox_valid") then
        return true
    end

    if not (item:HasTag("fresh") or item:HasTag("stale") or item:HasTag("spoiled")) then
        return false
    end

    if item:HasTag("preparedfood") then
        return true
    end

    for _, foodtype in pairs(FOODTYPE) do
        if item:HasTag("edible_" .. foodtype) then
            return true
        end
    end

    return false
end

containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, #params.ark_pocket.widget.slotpos)

AddRecipe2("ark_pocket", {
    Ingredient("opalpreciousgem", 1),
    Ingredient("tentaclespots", 4),
    Ingredient("beeswax", 2),
    Ingredient("nightmarefuel", 4),
}, TECH.MAGIC_THREE, {
    atlas = icon_atlas,
    image = "ark_pocket.tex",
    force_hint = true,
}, { "ARK_TECHNOLOGY", "CONTAINERS", "COOKING", "MODS" })
