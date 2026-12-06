local ANIMATION_FPS = 30

TUNING.ARK_DUCK_LORD = {
    HEALTH = 2400,
    ABSORB = .25,
    WALK_SPEED = 2.8,
    RUN_SPEED = 9,
    SCALE = 1,
    MASS = 80,
    PHYSICS_RADIUS = .55,
    WANDER_RADIUS = 18,
    FREEZE_RESISTANCE = 5,
    FREEZE_DURATION = 2,
    SENSOR_INTERVAL = .25,
    DANGER_ENTER = 7,
    DANGER_LEAVE = 10,
    FIRE_ENTER = 3,
    FIRE_LEAVE = 4,
    BOSS_ENTER = 4,
    BOSS_LEAVE = 6,
    SCARE_TRACK_DISTANCE = 16,
    PANIC_MEMORY = 3,
    QUACK_COOLDOWN = 8,
    TALK_COOLDOWN = 6,
    TALK_DURATION = 4,
    LOST_COIN_LINE_DELAY = 4,
    HIT_FLASH_TIME = .10,
    ESCAPE_TIME = 35,
    ESCAPE_TRACK_DISTANCE = 42,
    DIE_BURST_TIME = 5 / ANIMATION_FPS, -- First frame with detached box pieces in anim.bin.
    DIE_DURATION = 61 / ANIMATION_FPS,
    COIN_THRESHOLDS = { .75, .50, .25 },
    COINS_PER_THRESHOLD = { 2, 3 },
    IDLE_COIN_INTERVAL = { 25, 35 },
    IDLE_COIN_CAP = 6,
    BASE_PAYOUT = { 1, 2 },
    REFUND_FRACTION = .50,
    TRUSTED_THRESHOLD = 60,
    REGULAR_THRESHOLD = 25,
    SHOP_APOLOGY_PRICE = 20000,
    SHOP_HIRE_PRICE = 8000,
    HIRE_FAREWELL_TIME = 8,
    BUY_AFFINITY_COST = 500,
    BUY_AFFINITY_CAP = 15,
    GIFT_AFFINITY_CAP = 20,
    RESCUE_TRACK_TIME = 15,
    RESCUE_AFFINITY_CAP = 45,
    RESCUE_NORMAL_CAP = 12,
    RESCUE_STRONG_HEALTH = 800,
    RESCUE_FIRE_COOLDOWN = 60,
    INJURED_AFFINITY_COST = 10,
    PLAYER_RESCUE_RADIUS = 48,
    GIFT_TIERS = {
        { points = 3, gold = { 250, 400 }, items = {
            "goldnugget", "pigskin", "gears", "marble", "meatballs", "bonestew", "honeyham", "waffles", "dragonpie", "perogies",
        } },
        { points = 8, gold = { 800, 1200 }, items = {
            "redgem", "bluegem", "purplegem", "livinglog", "moonrocknugget", "tentaclespots", "walrus_tusk",
            "ark_item_mtl_sl_g4", "ark_item_mtl_sl_boss4", "ark_item_mtl_sl_ds", "ark_item_mtl_sl_bn", "ark_item_mtl_sl_pp",
        } },
        { points = 18, gold = { 2500, 4000 }, items = {
            "yellowgem", "greengem", "orangegem", "thulecite", "deerclops_eyeball", "bearger_fur", "dragon_scales",
            "minotaurhorn", "hivehat", "royal_jelly", "shroom_skin",
        } },
    },
    RESCUE = {
        NORMAL = { points = 5, gold = { 150, 300 } },
        STRONG = { points = 12, gold = { 550, 900 } },
        EPIC = { points = 25, gold = { 1500, 2500 } },
        FIRE = { points = 6 },
    },
    SOUNDS = {
        RUN = "ark_duck_lord/sfx/e_skill_duckrun",
        DIE = "ark_duck_lord/sfx/e_skill_duckdie",
        SALE = "ark_duck_lord/sfx/d_avg_goldcoin",
    },
    VISITOR = {
        FIRST_DAYS = { 4.5, 7.5 },
        RETURN_DAYS = { 6, 12 },
        GRUDGE_RETURN_CYCLES = 2,
        SPAWN_RADIUS = { 24, 36 },
        STAY_TIME = { 720, 960 },
        SOLD_OUT_STAY_TIME = 15,
        RETRY_TIME = 30,
        ANNOUNCE_RADIUS = 48,
    },
}

local function ShowArrival(encounter)
    if encounter == "ark_duck_lord" then
        Networking_SystemMessage(STRINGS.ARK_DUCK_LORD.ARRIVAL)
    end
end

AddClientModRPCHandler(modname, "ArkRogueVisitorArrived", ShowArrival)

local function AnnounceArrival(world, data)
    local rpc = GetClientModRPC(modname, "ArkRogueVisitorArrived")
    for _, player in ipairs(data.players) do
        if player == ThePlayer then
            ShowArrival(data.encounter)
        elseif player.userid ~= nil and player.userid ~= "" then
            SendModRPCToClient(rpc, player.userid, data.encounter)
        end
    end
end

AddPrefabPostInit("world", function(world)
    if world.ismastersim then
        world:AddComponent("ark_duck_relationship")
        if world:HasTag("forest") then
            world:AddComponent("ark_rogue_visitor")
            world:ListenForEvent("ark_rogue_visitor_arrived", AnnounceArrival)
        end
    end
end)

-- Native burnable emits onextinguish without a doer. Keep credit scoped to
-- the synchronous player action that actually put out the flames.
local function AsExtinguisher(doer, next, ...)
    local relationship = TheWorld ~= nil and TheWorld.ismastersim and TheWorld.components.ark_duck_relationship
    if not relationship or doer == nil or not doer:IsValid() or not doer:HasTag("player") then
        return next(...)
    end
    local previous = relationship.extinguisher
    relationship.extinguisher = doer
    local ok, success, reason = pcall(next, ...)
    relationship.extinguisher = previous
    if not ok then
        error(success, 0)
    end
    return success, reason
end

local function WithExtinguisher(next, action)
    return AsExtinguisher(action.doer, next, action)
end

for _, action in ipairs({ ACTIONS.MANUALEXTINGUISH, ACTIONS.EXTINGUISH, ACTIONS.POUR_WATER,
    ACTIONS.POUR_WATER_GROUNDTILE, ACTIONS.FAN }) do
    ArkHookFunction(action, "fn", WithExtinguisher)
end

AddPrefabPostInit("waterballoon", function(inst)
    if TheWorld.ismastersim and inst.components.complexprojectile ~= nil then
        ArkHookFunction(inst.components.complexprojectile, "Hit", function(next, projectile, target)
            return AsExtinguisher(projectile.attacker, next, projectile, target)
        end)
    end
end)
