local animation_fps = 30 -- Frame rate in the Mod Tools animation package.
local attack_animation_speed = 2
local attack_fps = animation_fps * attack_animation_speed

TUNING.ARK_GOPNIK = {
    HEALTH = 4500,
    ABSORB = .40,
    MASS = 200,
    PHYSICS_RADIUS = .65,
    SCALE = .95,
    WALK_SPEED = 2.8,
    RUN_SPEED = 2.8,
    FREEZE_RESISTANCE = 10,
    FREEZE_DURATION = 1.5,
    OUT_OF_COMBAT_TIME = 6,
    HEAL_PER_SECOND = 12,
    HIT_FLASH_TIME = .10,
    DAMAGE = 160,
    PLAYER_DAMAGE_MULT = .50,
    ATTACK_RANGE = 2.5,
    HIT_RANGE = 3.25,
    CLEAVE_RADIUS = 2.5,
    STUN_DURATION = 2,
    EPIC_STUN_DURATION = 1,
    STUN_COOLDOWN = 6,
    PLAYER_KNOCKBACK_RADIUS = 2.5,
    PLAYER_KNOCKBACK_MULT = .30,
    ANIMATION_FPS = animation_fps,
    ATTACK_ANIMATION_SPEED = attack_animation_speed,
    ATTACK_DURATION = 125 / attack_fps,
    ATTACK_HIT_TIME = 38 / attack_fps,
    PUNCH_IMPACT_OFFSET = 1.5,
    DIE_LOOT_TIME = 11 * FRAMES,
    DIE_DURATION = 35 * FRAMES,
    DIE_SOUND_DURATION = 2.2,
    DEPART_DURATION = 2.5,
    RETREAT_STEP_TIME = .5,
    RETREAT_STEP_DISTANCE = 2,
    TALK_DURATION = 2.5,
    FOLLOW_MIN = 3,
    FOLLOW_TARGET = 3.75,
    FOLLOW_MAX = 5,
    SIGHT_RADIUS = 14,
    CLOSE_ENEMY_RADIUS = 4,
    CHASE_RADIUS = 32,
    REVENGE_RADIUS = 42,
    AFTER_DUCK_CHASE_TIME = 6,
    RETURN_RADIUS = 48,
    RETURN_TIMEOUT = 15,
    SCAN_INTERVAL = .5,
    RETREAT_HEALTH = 1,
    SOUNDS = {
        CAST = "ark_gopnik/sfx/e_skill_bearhitcast",
        HIT = "ark_gopnik/sfx/e_skill_bearhit",
        DIE = "ark_gopnik/sfx/e_skill_beardie",
    },
    LOOT = { "ark_item_gold2", "ark_item_gold2", "pigskin", "meat", "meat", "gears" },
    GEM_LOOT = { "redgem", "bluegem", "purplegem" },
}

RegisterInventoryItemAtlas("images/ark_gopnik_icon.xml", "ark_gopnik.tex")
RegisterControlDefinition("ark_gopnik_stun", { duration = TUNING.ARK_GOPNIK.STUN_DURATION })

ArkHookFunction(GLOBAL, "ApplyControl", function(next, target, key, duration)
    if target ~= nil and target.prefab == "ark_gopnik" then
        return nil
    end
    return next(target, key, duration)
end)

AddComponentPostInit("controllable", function(component)
    if component.inst.prefab == "ark_gopnik" then
        ArkHookFunction(component, "ApplyControl", function() return nil end)
    end
end)
