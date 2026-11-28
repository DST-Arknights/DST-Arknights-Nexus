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
    SOUNDS = {
        RUN = "ark_duck_lord/sfx/e_skill_duckrun",
        DIE = "ark_duck_lord/sfx/e_skill_duckdie",
        SALE = "ark_duck_lord/sfx/d_avg_goldcoin",
    },
    VISITOR = {
        FIRST_DAYS = { 3, 5 },
        RETURN_DAYS = { 4, 8 },
        SPAWN_RADIUS = { 24, 36 },
        STAY_TIME = { 720, 960 },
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
    if world.ismastersim and world:HasTag("forest") then
        world:AddComponent("ark_rogue_visitor")
        world:ListenForEvent("ark_rogue_visitor_arrived", AnnounceArrival)
    end
end)
