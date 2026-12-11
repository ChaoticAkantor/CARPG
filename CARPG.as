/*
My personal attempt at writing an RPG mod for Sven Co-op from the ground up.
Attempts to strike a better balance than other RPG mods.
Credit to Johnboy, his RPG mod was an inspiration for learning.
Credit to Namira, Zebigdt, LostHeart, HaikuLambda, Zergem and Dusk Hydra for most testing, as well as balancing, class and ability ideas.

This is our core file.
*/


// Includes to load other files.
#include "Includes"

const float flSchedulerInterval = 0.1f;

bool IsFriendlyDamage(CBaseEntity@ pAttacker, CBaseEntity@ pVictim)
{
    if(pAttacker is null || pVictim is null)
        return false;

    CBasePlayer@ victimPlayer = cast<CBasePlayer@>(pVictim);
    if(victimPlayer is null)
        return false;

    if(pAttacker.IsPlayer())
    {
        CBasePlayer@ attackerPlayer = cast<CBasePlayer@>(pAttacker);
        return attackerPlayer !is null && attackerPlayer is victimPlayer;
    }

    if(pAttacker.pev.owner !is null)
    {
        CBaseEntity@ ownerEntity = g_EntityFuncs.Instance(pAttacker.pev.owner);
        CBasePlayer@ ownerPlayer = cast<CBasePlayer@>(ownerEntity);
        return ownerPlayer !is null && ownerPlayer is victimPlayer;
    }

    return false;
}

dictionary g_ModelIndexCache;

int PrecacheModelIndexed(const string& in szModel)
{
    int iIndex = g_Game.PrecacheModel(szModel);
    g_ModelIndexCache[szModel] = iIndex;
    return iIndex;
}

int GetModelIndex(const string& in szModel)
{
    if(g_ModelIndexCache.exists(szModel))
        return int(g_ModelIndexCache[szModel]);

    return g_EngineFuncs.ModelIndex(szModel);
}

// Timers, precaches, and hook handling go here.
void PluginInit()
{
    g_Module.ScriptInfo.SetAuthor("ChaoticAkantor");
    g_Module.ScriptInfo.SetContactInfo("Discord: chaoticakantor");

    if(g_iSkillPointsPerRank < 0)
    {
        g_Game.AlertMessage(at_console, "CARPG: g_iSkillPointsPerRank must be non-negative; using 0.\n");
        g_iSkillPointsPerRank = 0;
    }
    if(g_iMaxMedals < 0)
    {
        g_Game.AlertMessage(at_console, "CARPG: g_iMaxMedals must be non-negative; using 0.\n");
        g_iMaxMedals = 0;
    }
    InitializeChallenges();
    InitializeWeaponReplacer();
    
    PluginReset(); // Call a full reset whenever plugin is initialised or reloaded.
}

void MapInit() // When a new map is started, all scripts are initialized by calling their MapInit function.
{
    g_PlayerRecoveryData.deleteAll();
    RefreshCurrentCARPGMapSettings();
    InitializeAmmoRegen();
    InitializeRecovery();
    g_ModelIndexCache.deleteAll(); // Indices are only valid for the map they were precached on.
    PrecacheMonster(); // Precache monsters and then also our model swaps.
    PrecacheClass(); // Precache class assets.
    g_EngineFuncs.ServerCommand("mp_survivalmode 0\n"); // Ensure survival mode is off by default, always.
}

void MapActivate() // Like MapInit, only called after all mapper placed entities have been activated and the sound list has been written.
{
    ReplaceWorldWeapons();
}

void MapStart(CBasePlayer@ pPlayer) // Called after 0.1 seconds of game activity, this is used to simplify the triggering on map start.
{
    if(IsCARPGDisabledOnCurrentMap())
    {
        g_Game.AlertMessage(at_console, "=== CARPG Disabled on " + g_szCARPGMapName + " ===\n");
        if(pPlayer !is null)
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "CARPG is disabled on this map. Admins can change this with /mapsettings.\n");
    }
    else
    {
        g_Game.AlertMessage(at_console, "=== CARPG Enabled! ===\n"); // Confirmation text in console.
        g_EngineFuncs.ServerCommand("mp_friendlyfire 0\n"); // Disable friendly fire to ensure certain abilities don't hurt ally monsters.
        g_Scheduler.SetTimeout("ShowHints", 5.0f); // Show hints X seconds after map load.
    }

    ClearMinions(); // Clear all minion data.
    ResetTimers(); // Reset timers.

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.CalculateStats(pPlayer); // Re-calculate stats on a new map.
            ResetPlayer(pPlayer); // Default abilities on a new map.
        }
    }
}

void PluginReset() // Used to force a full reload.
{
    //RemoveHooks(); // Remove Hooks.
    LoadCARPGMapSettings();
    ClearMinions(); // Clear all minion data.
    ResetData(); // Clear all dictionaries.
    RegisterHooks(); // Re-register Hooks.
    InitializeAmmoRegen(); // Re-apply multipliers for ammo recovery.
    InitializeRecovery(); // Re-apply multipliers for HP/AP recovery and hurt delay.
    ApplyDamageScaling(); // Re-apply damage scaling.
    SetupTimers(); // Re-setup timers.

    g_Game.AlertMessage(at_console, "=== CARPG Reset! ===\n"); // Confirmation.
}

void ResetTimers()
{
    g_Scheduler.ClearTimerList(); // Clear all timers.
    SetupTimers(); // Re-setup timers.
}

void ResetData()
{
    // Clear all dictionaries.
    g_PlayerRPGData.deleteAll();
    g_PlayerRecoveryData.deleteAll();
    g_PlayerMinions.deleteAll();
    g_XenologistMinions.deleteAll();
    g_NecromancerMinions.deleteAll();
    g_PlayerSentries.deleteAll();
    g_HealingAuras.deleteAll();
    g_PlayerBarriers.deleteAll();
    g_PlayerBloodlusts.deleteAll();
    g_PlayerCloaks.deleteAll();
    g_PlayerDragonsBreath.deleteAll();
    g_DragonsBreathBurns.resize(0);
    g_MedicAcidEffects.resize(0);
    g_ShockRifleData.deleteAll();
    g_PlayerSnarkNests.deleteAll();
    g_PlayerMortarStrikes.deleteAll();
}

void RegisterHooks()
{
    g_Hooks.RegisterHook(Hooks::Player::PlayerTakeDamage, @PlayerTakeDamage);
    g_Hooks.RegisterHook(Hooks::Player::ClientPutInServer, @ClientPutInServer);
    g_Hooks.RegisterHook(Hooks::Player::ClientDisconnect, @ClientDisconnect);
    g_Hooks.RegisterHook(Hooks::Player::ClientSay, @ClientSay);
    g_Hooks.RegisterHook(Hooks::Player::PlayerSpawn, @PlayerRespawn);
    g_Hooks.RegisterHook(Hooks::Monster::MonsterTakeDamage, @MonsterTakeDamage);
    g_Hooks.RegisterHook(Hooks::Monster::MonsterKilled, @MonsterKilled);
    g_Hooks.RegisterHook(Hooks::Player::PlayerRevived, @ChallengePlayerRevived);
    g_Hooks.RegisterHook(Hooks::Game::EntityCreated, @WeaponReplacerEntityCreated);
    //g_Hooks.RegisterHook(Hooks::Game::MapChange, @MapChange);
}

void RemoveHooks()
{
    g_Hooks.RemoveHook(Hooks::Player::PlayerTakeDamage, @PlayerTakeDamage);
    g_Hooks.RemoveHook(Hooks::Player::ClientPutInServer, @ClientPutInServer);
    g_Hooks.RemoveHook(Hooks::Player::ClientDisconnect, @ClientDisconnect);
    g_Hooks.RemoveHook(Hooks::Player::ClientSay, @ClientSay);
    g_Hooks.RemoveHook(Hooks::Player::PlayerSpawn, @PlayerRespawn);
    g_Hooks.RemoveHook(Hooks::Monster::MonsterTakeDamage, @MonsterTakeDamage);
    g_Hooks.RemoveHook(Hooks::Monster::MonsterKilled, @MonsterKilled);
    g_Hooks.RemoveHook(Hooks::Player::PlayerRevived, @ChallengePlayerRevived);
    //g_Hooks.RemoveHook(Hooks::Game::MapChange, @MapChange);
}

void SetupTimers()
{
    g_Scheduler.ClearTimerList(); // Always clear timers first before setting them up again.

    if(IsCARPGDisabledOnCurrentMap())
        return;

    // Ammo Recovery System.
    g_Scheduler.SetInterval("AmmoTimerTick", g_flAmmoRegenTickInterval, g_Scheduler.REPEAT_INFINITE_TIMES); // Ammo recovery (interval in AmmoRegen.as).

    // Resource System.
    g_Scheduler.SetInterval("UpdateClassResource", g_flClassResourceHUDInterval, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for class resource display.

    // RPG/Class System.
    g_Scheduler.SetInterval("UpdatePlayerHUDs", g_flPlayerHUDInterval, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating RPG HUD.
    g_Scheduler.SetInterval("CheckAllPlayerScores", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for XP system.
    g_Scheduler.SetInterval("UpdateChallenges", 0.5f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for challenge checks.

    // Basic Skills.
    g_Scheduler.SetInterval("UpdateBasicSkills", g_flBasicSkillsTick, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating basic skills.

    // Class timers.
        // Medic.
        g_Scheduler.SetInterval("UpdateMedics", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating medics.

        // Engineer.
        g_Scheduler.SetInterval("UpdateEngineers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating engineers.

        // Robomancer.
        g_Scheduler.SetInterval("UpdateRobomancers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Robomancers.

        // Xenomancer.
        g_Scheduler.SetInterval("UpdateXenomancers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Xenomancers.

        // Necromancer.
        g_Scheduler.SetInterval("UpdateNecromancers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Necromancers.

        // Frostguard.
        g_Scheduler.SetInterval("UpdateFrostguards", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Frostguards.

        // Vampire.
        g_Scheduler.SetInterval("UpdateVampires", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Vampires.

        // Cloaker.
        g_Scheduler.SetInterval("UpdateCloakers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Cloakers.
        
        // Shocktrooper.
        g_Scheduler.SetInterval("UpdateShocktroopers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Shocktroopers.

        // Firebug.
        g_Scheduler.SetInterval("UpdateFirebugs", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Firebugs.

        // Swarmer.
        g_Scheduler.SetInterval("UpdateSwarmers", 0.1f, g_Scheduler.REPEAT_INFINITE_TIMES); // Timer for updating Swarmers.

        // Artillery.
        g_Scheduler.SetInterval("UpdateMortarStrikes", flSchedulerInterval, g_Scheduler.REPEAT_INFINITE_TIMES);
}

void PrecacheMonster()
{
    // Engineer Sentry.
    g_Game.PrecacheMonster("monster_sentry", true);

    // Robomancer Minions.
    g_Game.PrecacheMonster("monster_robogrunt", true);
    g_Game.PrecacheMonster("monster_human_assassin", true);
    g_Game.PrecacheMonster("monster_male_assassin", true);

    // Necromancer Minions.
    g_Game.PrecacheMonster("monster_headcrab", true); // Does not use original model!
    g_Game.PrecacheMonster("monster_zombie", true); // Does not use original model!
    g_Game.PrecacheMonster("monster_alien_slave", true); // Does not use original model!
    g_Game.PrecacheMonster("monster_gonome", true); // Does not use original model!
    g_Game.PrecacheMonster("monster_rat", true); // Just incase.
    
    // Xenomancer Minions.
    g_Game.PrecacheMonster("monster_houndeye", true);
    g_Game.PrecacheMonster("monster_pitdrone", true);
    g_Game.PrecacheMonster("monster_bullchicken", true);
    g_Game.PrecacheMonster("monster_shocktrooper", true);
    g_Game.PrecacheMonster("monster_babygarg", true);
    g_Game.PrecacheMonster("monster_alien_grunt", true); // Currently unused due to hornet owner damage bug.

    // Swarmer Snarks.
    g_Game.PrecacheMonster("monster_snark", true); // Does not use original model!

    // Misc.
    g_Game.PrecacheOther("rpg_rocket"); // Precache RPG's for Sentry.

    // Precache models that are swapped and don't use originals.
    PrecacheModelIndexed(strRobogruntModelF);
    PrecacheModelIndexed(strHumanAssassinModelF);
    PrecacheModelIndexed(strMaleAssassinModelF);
    PrecacheModelIndexed(strHeadcrabSpiderModel);
    PrecacheModelIndexed(strHeadcrabHandModel);
    PrecacheModelIndexed(strZombieModel);
    PrecacheModelIndexed(strSkeletonModel);
    PrecacheModelIndexed(strGonomeModel);
    PrecacheModelIndexed(strSnarkModel);
    PrecacheModelIndexed(strSnarkRatModel);

    // Evolution Skill.
    PrecacheModelIndexed(strHoundeyeModelEvolution);
    PrecacheModelIndexed(strPitdroneModelEvolution);
    PrecacheModelIndexed(strBullsquidModelEvolution);
    PrecacheModelIndexed(strShocktrooperModelEvolution);
    PrecacheModelIndexed(strBabygargModelEvolution);

    // Classic Mode.
    PrecacheModelIndexed(strRobogruntModelClassicShell);
    PrecacheModelIndexed(strRobogruntModelClassicShotgunShell);  
}

void PrecacheClass()
{
    PrecacheModelIndexed("sprites/tinyspit.spr"); // Attempt to fix tinyspit model index error.

    // CARPG Systems Precache.
        // Sounds.
        g_SoundSystem.PrecacheSound(strLevelUpSound);
        g_SoundSystem.PrecacheSound(strChallengeUnlockSound);
        g_SoundSystem.PrecacheSound(strClassChangeSound);
        g_SoundSystem.PrecacheSound(strSkillSpendSound);

    // Medic Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strHealAuraSprite);
        PrecacheModelIndexed(strHealAuraEffectSprite);
        PrecacheModelIndexed(strHealAuraAPEffectSprite);
        PrecacheModelIndexed(strHealAuraPoisonEffectSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strHealAuraActivateSound);
        g_SoundSystem.PrecacheSound(strHealSound);
        g_SoundSystem.PrecacheSound(strReviveSound);
        g_SoundSystem.PrecacheSound(strPoisonSound);

    // Engineer Ability Precache.
        // Models/Sprites.

    // Xenomancer Ability Precache.
        // Sounds.
        g_SoundSystem.PrecacheSound(strXenMinionSoundCreate);

    // Necromancer Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strNecroMiasmaSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strNecroMinionSoundCreate);

    // Shocktrooper Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strShockLightningSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strShockrifleEquipSound);
        g_SoundSystem.PrecacheSound(strShockLightningSound);
        g_SoundSystem.PrecacheSound(strShockDisplacerSound);

    // Vampire Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strBloodlustSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strBloodlustStartSound);
        g_SoundSystem.PrecacheSound(strBloodlustEndSound);
        g_SoundSystem.PrecacheSound(strBloodlustActiveSound);

    // Frostguard Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strBarrierReflectSprite);
        PrecacheModelIndexed(strBarrierLinkSprite);
        PrecacheModelIndexed(strBarrierGibModel);

        // Sounds.
        g_SoundSystem.PrecacheSound(strBarrierToggleSound);
        g_SoundSystem.PrecacheSound(strBarrierHitSound);
        g_SoundSystem.PrecacheSound(strBarrierBreakSound);
        g_SoundSystem.PrecacheSound(strBarrierActiveSound);

    // Cloaker Ability Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strCloakNovaSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strCloakActivateSound);
        g_SoundSystem.PrecacheSound(strCloakActiveSound);
        g_SoundSystem.PrecacheSound(strCloakNovaSound);

    // Firebug Class Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strDragonsBreathFireSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strDragonsBreathActivateSound);
        g_SoundSystem.PrecacheSound(strDragonsBreathImpactSound);
        g_SoundSystem.PrecacheSound(strDragonsBreathFireSound);

    //Artillery Class Precache.
        // Models/Sprites.
        PrecacheModelIndexed(strMortarStrikeTargetSprite);

        // Sounds.
        g_SoundSystem.PrecacheSound(strMortarStrikeTargetSound);
        g_SoundSystem.PrecacheSound(strMortarStrikeLaunchSound);
        g_SoundSystem.PrecacheSound(strMortarStrikeAirSound);
        g_SoundSystem.PrecacheSound(strMortarStrikeFailSound);
}

//HookReturnCode MapChange(const string& in nextMap) // Called on map change.
//{
    //PluginReset(); // Reset all plugin elements on map change.
    //return HOOK_CONTINUE;
//}

HookReturnCode MonsterTakeDamage(DamageInfo@ info) // Class weapon and minion damage scaling is done here.
{
    if(IsCARPGDisabledOnCurrentMap())
        return HOOK_CONTINUE;

    if(info is null || info.pVictim is null || info.pAttacker is null)
        return HOOK_CONTINUE;

    // Check if attacker is a minion.
    CBaseEntity@ attacker = info.pAttacker;
    CBaseEntity@ victim = info.pVictim;
    bool isFriendlyDamage = IsFriendlyDamage(attacker, victim);

    // Barnacles don't trigger MonsterKilled, so count lethal hits here.
    if(victim.GetClassname() == "monster_barnacle" && victim.pev.health > 0.0f && info.flDamage >= victim.pev.health)
        CountChallengeKill(victim);

    string targetname = string(attacker.pev.targetname);
    Vector targetPos = info.pVictim.pev.origin;

    if(targetname.StartsWith("_sentry_"))
    {
        string ownerIndex = targetname.SubString(8);
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;

        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_PlayerSentries.exists(steamID))
            return HOOK_CONTINUE;

        SentryData@ sentry = cast<SentryData@>(g_PlayerSentries[steamID]);
        if(sentry is null)
            return HOOK_CONTINUE;

        // Sentry damage scaling.
        float damageSentryMultiplier = sentry.GetScaledDamage();
        if(sentry.IsSecondSentry(attacker))
            damageSentryMultiplier *= sentry.GetSecondSentryDamageScale();
        info.flDamage *= damageSentryMultiplier;

    }
    else if(targetname.StartsWith("_robominion_"))
    {
        // Find owner's MinionData by the index in targetname.
        string ownerIndex = targetname.SubString(12); // Skip "_robominion_".
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;
            
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;
            
        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_PlayerMinions.exists(steamID))
            return HOOK_CONTINUE;
            
        MinionData@ minion = cast<MinionData@>(g_PlayerMinions[steamID]);
        if(minion is null)
            return HOOK_CONTINUE;
            
        // Apply the damage multiplier.
        float damageRoboMultiplier = minion.GetScaledDamage();
        info.flDamage *= damageRoboMultiplier;

        // Process extra damage effects.
        minion.ProcessMinionLifesteal(pOwner, attacker, info.flDamage);
    }
    else if(targetname.StartsWith("_xenminion_"))
    {
        // Find owner's XenMinionData by the index in targetname.
        string ownerIndex = targetname.SubString(11); // Skip "_xenminion_".
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;
            
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;
            
        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_XenologistMinions.exists(steamID))
            return HOOK_CONTINUE;
            
        XenMinionData@ xenMinion = cast<XenMinionData@>(g_XenologistMinions[steamID]);
        if(xenMinion is null)
            return HOOK_CONTINUE;
            
        // Apply the damage multiplier.
        int minionType = 0;
        array<XenMinionInfo>@ minions = xenMinion.GetMinions();
        for(uint i = 0; i < minions.length(); ++i)
        {
            if(minions[i].hMinion.GetEntity() is attacker)
            {
                minionType = minions[i].type;
                break;
            }
        }

        float damageXenMultiplier = xenMinion.GetScaledDamage(minionType) * xenMinion.GetScaledEvolution();
        info.flDamage *= damageXenMultiplier;

        // Process extra damage effects.
        xenMinion.ProcessMinionLifesteal(pOwner, attacker, info.flDamage);
    }
    else if(targetname.StartsWith("_necrominion_"))
    {
        // Find owner's NecroMinionData by the index in targetname.
        string ownerIndex = targetname.SubString(13); // Skip "_necrominion_".
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;
            
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;
            
        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_NecromancerMinions.exists(steamID))
            return HOOK_CONTINUE;
            
        NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
        if(necroMinion is null)
            return HOOK_CONTINUE;
            
        // Apply the damage multiplier.
        float damageNecroMultiplier = necroMinion.GetScaledDamage();
        info.flDamage *= damageNecroMultiplier;

        // Process extra damage effects.
        necroMinion.ProcessMinionLifesteal(pOwner, attacker, info.flDamage);

        // Alter the damage type.
        info.bitsDamageType |= DMG_POISON;
    }
    else if(targetname.StartsWith("_necrominion_rats_"))
    {
        // Find owner's NecroMinionData by the index in targetname.
        string ownerIndex = targetname.SubString(18); // Skip "_necrominion_rats_".
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;
            
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;
            
        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_NecromancerMinions.exists(steamID))
            return HOOK_CONTINUE;
            
        NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
        if(necroMinion is null)
            return HOOK_CONTINUE;
            
        // Apply the damage multiplier.
        float damageNecroMultiplier = necroMinion.GetScaledDamage();
        info.flDamage *= damageNecroMultiplier;

        // Process extra damage effects.
        necroMinion.ProcessMinionLifesteal(pOwner, attacker, info.flDamage);

        // Alter the damage type.
        info.bitsDamageType |= DMG_POISON;
    }
    else if(targetname.StartsWith("_snark_"))
    {
        // Find owner's player index from targetname.
        string ownerIndex = targetname.SubString(7); // Skip "_snark_"
        if(ownerIndex.IsEmpty())
            return HOOK_CONTINUE;
            
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(atoi(ownerIndex));
        if(pOwner is null || !pOwner.IsConnected())
            return HOOK_CONTINUE;
        
        string steamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(steamID.IsEmpty() || !g_PlayerSnarkNests.exists(steamID))
            return HOOK_CONTINUE;
            
        SnarkNestData@ snarkNest = cast<SnarkNestData@>(g_PlayerSnarkNests[steamID]);
        if(snarkNest is null)
            return HOOK_CONTINUE;
            
        // Apply the damage multiplier.
        float damageSnarkMultiplier = snarkNest.GetScaledDamage();
        info.flDamage *= damageSnarkMultiplier;

        // Process extra damage effects.
        //snarkNest.ProcessMinionLifesteal(pOwner, info.flDamage);

        snarkNest.TryDuplicateSnark(pOwner, attacker);
    }

    if(info.pAttacker is null || !info.pAttacker.IsPlayer())
        return HOOK_CONTINUE;
        
    CBasePlayer@ pAttacker = cast<CBasePlayer@>(info.pAttacker);
    string steamID = g_EngineFuncs.GetPlayerAuthId(pAttacker.edict());
    
    // Handle all class-specific damage scaling.
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            switch(data.GetCurrentClass())
            {
                case PlayerClass::CLASS_SHOCKTROOPER:
                {
                    if(g_ShockRifleData.exists(steamID))
                    {
                        ShockRifleData@ shockRifle = cast<ShockRifleData@>(g_ShockRifleData[steamID]);
                        if(shockRifle !is null)
                        {
                            CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pAttacker.m_hActiveItem.GetEntity());
                            bool hasActiveShockRifle = pWeapon !is null && pWeapon.GetClassname() == "weapon_shockrifle";
                            if(hasActiveShockRifle)
                            {
                                float damageMultiplier = shockRifle.GetScaledDamage();
                                info.flDamage *= damageMultiplier; // Scaling damage multiplier for shocktroopers.
                            }

                            if(!isFriendlyDamage)
                                shockRifle.ProcessDamageAbilityCharge(pAttacker, info.flDamage); // Process ability charge on damage dealt.

                            // Discharge chain lightning from the primary hit.
                            if(hasActiveShockRifle)
                                shockRifle.ApplyLightningStrike(pAttacker, victim, info.flDamage);
                        }
                    }
                    break;
                }
                case PlayerClass::CLASS_VAMPIRE:
                {
                    // Get bloodlust data for lifesteal and energy steal processing.
                    if(g_PlayerBloodlusts.exists(steamID))
                    {
                        BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
                        if(bloodlust !is null)
                        {
                            if(!isFriendlyDamage)
                                bloodlust.ProcessLifesteal(pAttacker, info.flDamage); // Process lifesteal on damage dealt.
                            
                            if(!isFriendlyDamage)
                                bloodlust.ProcessDamageAbilityCharge(pAttacker, info.flDamage); // Process ability charge on damage dealt.
                        }
                    }
                    break;
                }
                case PlayerClass::CLASS_FIREBUG:
                {
                    if(g_PlayerDragonsBreath.exists(steamID))
                    {
                        DragonsBreathData@ db = cast<DragonsBreathData@>(g_PlayerDragonsBreath[steamID]);
                        if(db !is null && !isFriendlyDamage)
                            db.ProcOnDamage(pAttacker, victim, info.pInflictor, info.flDamage, info.bitsDamageType);
                    }
                    break;
                }
                case PlayerClass::CLASS_ARTILLERY:
                {
                    if(g_PlayerMortarStrikes.exists(steamID))
                    {
                        MortarStrikeData@ mortar = cast<MortarStrikeData@>(g_PlayerMortarStrikes[steamID]);
                        if(mortar !is null && !isFriendlyDamage && info.pInflictor is pAttacker && (info.bitsDamageType & DMG_BLAST) != 0)
                            mortar.ApplyIncendiaryDamage(pAttacker, victim, info.flDamage);
                    }
                    break;
                }
                case PlayerClass::CLASS_XENOMANCER:
                {

                    break;
                }
                case PlayerClass::CLASS_FROSTGUARD:
                {

                    break;
                }
                case PlayerClass::CLASS_CLOAKER:
                {
                    // Handle Cloak damage multiplier.
                    if(g_PlayerCloaks.exists(steamID))
                    {
                        CloakData@ cloak = cast<CloakData@>(g_PlayerCloaks[steamID]);
                        if(cloak !is null && cloak.IsActive())
                        {
                            float damageMultiplier = cloak.GetDamageMultiplier(pAttacker); // Get multiplier.
                            float originalDamage = info.flDamage; // Store original damage so we can use to to scale drain.
                                info.flDamage *= damageMultiplier; // Calculate damage with the multiplier.

                            cloak.DrainEnergyFromShot(pAttacker, originalDamage); // Drain energy on dealing damage.
                        }
                    }
                    break;
                }
            }
        }
    }

    // Handle basic skills lifesteal and armorsteal.
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null && !isFriendlyDamage)
        {
            ProcessBasicLifesteal(pAttacker, info.flDamage);
            ProcessBasicArmorsteal(pAttacker, info.flDamage);
        }
    }

    // Critical hit challenge.
    if(!isFriendlyDamage && info.flDamage > 100.0f)
        ChallengeComplete(pAttacker, "criticalhit");

    return HOOK_CONTINUE;
}

// Wraps the damage handling to detect survived hits for challenges.
HookReturnCode PlayerTakeDamage(DamageInfo@ pDamageInfo)
{
    if(pDamageInfo is null || pDamageInfo.pVictim is null)
        return HOOK_CONTINUE;

    float originalDamage = pDamageInfo.flDamage;
    HookReturnCode result = PlayerTakeDamageInner(pDamageInfo);

    CBasePlayer@ pVictim = cast<CBasePlayer@>(pDamageInfo.pVictim);
    if(pVictim !is null && pVictim.IsAlive() && !IsCARPGDisabledOnCurrentMap())
    {
        float finalDamage = pDamageInfo.flDamage;
        float health = pVictim.pev.health;

        if(finalDamage > 100.0f && finalDamage < health)
            ChallengeComplete(pVictim, "ninelives");

        if((pDamageInfo.bitsDamageType & DMG_FALL) != 0 && originalDamage >= health && finalDamage < health)
            ChallengeComplete(pVictim, "survivefall");
    }

    return result;
}

HookReturnCode PlayerTakeDamageInner(DamageInfo@ pDamageInfo)
{
    if(IsCARPGDisabledOnCurrentMap())
        return HOOK_CONTINUE;

    if(pDamageInfo is null || pDamageInfo.pVictim is null) 
        return HOOK_CONTINUE;

    CBasePlayer@ pPlayer = cast<CBasePlayer@>(pDamageInfo.pVictim);
    if(pPlayer is null || pDamageInfo.flDamage <= 0) 
        return HOOK_CONTINUE;

    StopPlayerRegen(pPlayer);

    // Get attacker before any damage calculations.
    CBaseEntity@ attacker = pDamageInfo.pAttacker;

    BarrierData@ linkedBarrier = null;
    CBasePlayer@ linkedOwner = null;
    float nearestBarrierDistance = BARRIER_LINK_RANGE;

    // Shared shields don't absorb friendly fire from other players (including the shield owner). Self and environmental damage (e.g. falling) still does.
    CBasePlayer@ pLinkedAttackerPlayer = cast<CBasePlayer@>(attacker);
    bool isLinkedFriendlyFire = pLinkedAttackerPlayer !is null && pLinkedAttackerPlayer !is pPlayer;

    for(int i = 1; i <= g_Engine.maxClients && !isLinkedFriendlyFire; ++i)
    {
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pOwner is null || !pOwner.IsConnected() || !pOwner.IsAlive() || pOwner is pPlayer)
            continue;

        string ownerSteamID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(!g_PlayerBarriers.exists(ownerSteamID) || !g_PlayerRPGData.exists(ownerSteamID))
            continue;

        PlayerData@ ownerData = cast<PlayerData@>(g_PlayerRPGData[ownerSteamID]);
        if(ownerData is null || ownerData.GetCurrentClass() != PlayerClass::CLASS_FROSTGUARD)
            continue;

        BarrierData@ candidateBarrier = cast<BarrierData@>(g_PlayerBarriers[ownerSteamID]);
        if(candidateBarrier is null || !candidateBarrier.IsActive() || !candidateBarrier.IsLinkedPlayer(pPlayer))
            continue;

        float distance = (pPlayer.pev.origin - pOwner.pev.origin).Length();
        if(distance < nearestBarrierDistance)
        {
            nearestBarrierDistance = distance;
            @linkedBarrier = candidateBarrier;
            @linkedOwner = pOwner;
        }
    }

    if(linkedBarrier !is null && linkedOwner !is null)
    {
        CBaseEntity@ barrierAttacker = (attacker !is null) ? attacker : cast<CBaseEntity@>(pPlayer);
        linkedBarrier.HandleBarrier(linkedOwner, barrierAttacker, pDamageInfo.flDamage, pDamageInfo.flDamage, pPlayer);
    }

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    
    // Vampire damage reduction depends on remaining ability charge and only applies while Bloodlust is active.
    if(g_PlayerRPGData.exists(steamID) && g_PlayerBloodlusts.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
        if(data !is null && bloodlust !is null && data.GetCurrentClass() == PlayerClass::CLASS_VAMPIRE)
        {
            float reducedDamage = 0.0f;
            bloodlust.HandleDamageReduction(pPlayer, pDamageInfo.flDamage, reducedDamage);
            pDamageInfo.flDamage = reducedDamage;
        }
    }

    // Robomancer minion aura reduces damage for any player in range, not only the owner.
    pDamageInfo.flDamage *= (1.0f - GetRoboAuraDamageReduction(pPlayer));

    if(linkedBarrier !is null && linkedOwner !is null)
        return HOOK_CONTINUE;

    if(g_PlayerRPGData.exists(steamID)) // Barrier damage checks.
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_FROSTGUARD && g_PlayerBarriers.exists(steamID))
        {
            BarrierData@ barrier = cast<BarrierData@>(g_PlayerBarriers[steamID]);
            if(barrier !is null && barrier.IsActive())
            {
                // Skip barrier for friendly players only.
                CBasePlayer@ pAttackerPlayer = cast<CBasePlayer@>(attacker);
                bool isFriendly = pAttackerPlayer !is null && pAttackerPlayer !is pPlayer;

                if(!isFriendly)
                {
                    // Use pPlayer as fallback for null attacker (e.g. environmental/fall damage).
                    CBaseEntity@ barrierAttacker = (attacker !is null) ? attacker : cast<CBaseEntity@>(pPlayer);
                    barrier.HandleBarrier(pPlayer, barrierAttacker, pDamageInfo.flDamage, pDamageInfo.flDamage);

                    CBaseMonster@ pMonster = cast<CBaseMonster@>(attacker);
                    if(pMonster !is null)
                    {
                        string attackerClass = attacker.GetClassname();
                        bool isTurret = (attackerClass == "monster_turret" || attackerClass == "monster_miniturret");
                        if(!isTurret && barrier.GetScaledDamageReflection() > 0.0f)
                        {
                            barrier.ApplyReflectDamage(attacker.pev.origin, attacker);
                        }
                    }
                }
            }
        }
        return HOOK_CONTINUE;
    }

    return HOOK_CONTINUE;
}

HookReturnCode ClientPutInServer(CBasePlayer@ pPlayer)
{
    if(pPlayer is null) return HOOK_CONTINUE;
    
    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(steamID.IsEmpty()) return HOOK_CONTINUE;
    
    PlayerData@ data;    
    if(!g_PlayerRPGData.exists(steamID)) // Create or load data for the player when they join.
    {
        @data = PlayerData(steamID);
        @g_PlayerRPGData[steamID] = @data;
        g_Game.AlertMessage(at_console, "RPG: Created new data for " + steamID + "\n");
    }
    else
    {
        @data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
    }
    
    if(data !is null)
    {
        data.CalculateStats(pPlayer); // Calculate stats on join. Calculate also initializes them!
        ResetPlayer(pPlayer); //  Defaults abilities if they rejoined.
        if(!IsCARPGDisabledOnCurrentMap())
            RefillHealthArmor(pPlayer); // Refill health and armor to full.
    }
    
    // Show class menu if no class selected.
    if(!IsCARPGDisabledOnCurrentMap() && data.GetCurrentClass() == PlayerClass::CLASS_NONE)
    {
        g_Scheduler.SetTimeout("ShowClassMenuDelayed", 0.1f, @pPlayer);
    }

    ApplyDamageScaling(); // Re-apply damage scaling as the player count has changed.

    return HOOK_CONTINUE;
}

HookReturnCode PlayerRespawn(CBasePlayer@ pPlayer)
{
    if(pPlayer is null)
        return HOOK_CONTINUE;

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.CalculateStats(pPlayer); // Re-calculate stats if we respawn.
            ResetPlayer(pPlayer); // We respawned, so default abilities.
            if(!IsCARPGDisabledOnCurrentMap())
                RefillHealthArmor(pPlayer); // Refill health and armor to full.

            // Show class menu if no class selected.
            if(!IsCARPGDisabledOnCurrentMap() && data.GetCurrentClass() == PlayerClass::CLASS_NONE)
            {
                g_Scheduler.SetTimeout("ShowClassMenuDelayed", 0.1f, @pPlayer);
            }
        }
    }

    return HOOK_CONTINUE;
}

HookReturnCode ClientDisconnect(CBasePlayer@ pPlayer)
{
    g_PlayerRecoveryData.delete(string(pPlayer.entindex()));
    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.CalculateStats(pPlayer); // Re-Calculate stats on disconnect incase we rejoin.
            ResetPlayer(pPlayer); // We disconnected, so default abilities incase we rejoin.
        }
    }
    
    // First ensure all minions are destroyed.
    if(g_PlayerMinions.exists(steamID))
    {
        MinionData@ minion = cast<MinionData@>(g_PlayerMinions[steamID]);
        if(minion !is null)
        {
            minion.DestroyAllMinions(pPlayer);
        }
        g_PlayerMinions.delete(steamID); // Delete the dictionary entry.
    }
    
    if(g_XenologistMinions.exists(steamID))
    {
        XenMinionData@ xenMinion = cast<XenMinionData@>(g_XenologistMinions[steamID]);
        if(xenMinion !is null)
        {
            xenMinion.DestroyAllMinions(pPlayer);
        }
        g_XenologistMinions.delete(steamID); // Delete the dictionary entry.
    }
    
    if(g_NecromancerMinions.exists(steamID))
    {
        NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
        if(necroMinion !is null)
        {
            necroMinion.DestroyAllMinions(pPlayer);
        }
        g_NecromancerMinions.delete(steamID); // Delete the dictionary entry.
    }

    g_PlayerMortarStrikes.delete(steamID);
    
    // Then save player data.
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.SaveToFile(); // Save player data when they disconnect.
        }
    }

    ApplyDamageScaling(); // Re-apply damage scaling as player count has changed.

    return HOOK_CONTINUE;
}

// Chat command handling.
HookReturnCode ClientSay(SayParameters@ pParams)
{
    CBasePlayer@ pPlayer = pParams.GetPlayer();
    const CCommand@ args = pParams.GetArguments();
    
    if(args.ArgC() > 0)
    {
        string command = args.Arg(0).ToLowercase();

        if(IsCARPGDisabledOnCurrentMap() && IsCARPGFeatureChatCommand(command))
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK,
                "CARPG is disabled on this map. Admins can change this with /mapsettings.\n");
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }

        if((command == "/adminlist" || command == "/admins") && args.ArgC() == 1)
        {
            Menu::ShowAdminListMenu(pPlayer);
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }

        if((command == "/mapsettings" || command == "/map") && args.ArgC() == 1)
        {
            Menu::ShowMapSettingsMenu(pPlayer);
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        
        // CLASS command (no arguments).
        if(command == "/class" || command == "/classmenu" || command == "/selectclass" && args.ArgC() == 1)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                {
                    data.ShowClassMenu(pPlayer);
                    pParams.ShouldHide = true;
                    return HOOK_HANDLED;
                }
            }
        }
        // SKILLS command (no arguments).
        else if(command == "/skills" || command == "/skillmenu" || command == "/selectskills" || command == "/spendskills" && args.ArgC() == 1)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                {
                    if(data.GetCurrentClass() == PlayerClass::CLASS_NONE)
                        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "[CARPG] Select a class first (type 'class').\n");
                    else
                        data.ShowSkillsMenu(pPlayer);
                    pParams.ShouldHide = true;
                    return HOOK_HANDLED;
                }
            }
        }
        // USEABILITY command (no arguments).
        else if(command == "useability" && args.ArgC() == 1)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                {
                    // Engineer ability handling.
                    if(data.GetCurrentClass() == PlayerClass::CLASS_ENGINEER)
                    {
                        if(!g_PlayerSentries.exists(steamID))
                        {
                            SentryData sentry;
                            @g_PlayerSentries[steamID] = sentry;
                            sentry.Initialize(data.GetCurrentClassStats());
                        }
                        SentryData@ sentry = cast<SentryData@>(g_PlayerSentries[steamID]);
                        if(sentry !is null)
                            sentry.ToggleSentry(pPlayer);
                    }
                    // Robomancer ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                    {
                        if(!g_PlayerMinions.exists(steamID))
                        {
                            MinionData MinionData;
                            @g_PlayerMinions[steamID] = MinionData;
                        }
                        MinionData@ Minion = cast<MinionData@>(g_PlayerMinions[steamID]);
                        if(Minion !is null)
                            Minion.SpawnMinion(pPlayer);
                    }
                    // Medic ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_MEDIC)
                    {
                        if(!g_HealingAuras.exists(steamID))
                        {
                            HealingAura aura;
                            @g_HealingAuras[steamID] = aura;
                        }
                        HealingAura@ aura = cast<HealingAura@>(g_HealingAuras[steamID]);
                        if(aura !is null)
                            aura.ActivateHeal(pPlayer);
                    }
                    // Shocktrooper ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_SHOCKTROOPER)
                    {
                        if(!g_ShockRifleData.exists(steamID))
                        {
                            ShockRifleData shockRifle;
                            @g_ShockRifleData[steamID] = shockRifle;
                            shockRifle.Initialize(data.GetCurrentClassStats());
                        }
                        ShockRifleData@ shockRifle = cast<ShockRifleData@>(g_ShockRifleData[steamID]);
                        if(shockRifle !is null)
                            shockRifle.EquipShockRifle(pPlayer);
                    }
                    // Frostguard ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_FROSTGUARD)
                    {
                        if(!g_PlayerBarriers.exists(steamID))
                        {
                            BarrierData barrier;
                            barrier.Initialize(data.GetCurrentClassStats());
                            @g_PlayerBarriers[steamID] = barrier;
                        }
                        else
                        {
                            BarrierData@ existingBarrier = cast<BarrierData@>(g_PlayerBarriers[steamID]);
                            if(existingBarrier !is null)
                            {
                                existingBarrier.Initialize(data.GetCurrentClassStats());
                            }
                        }
                        
                        BarrierData@ barrierRef = cast<BarrierData@>(g_PlayerBarriers[steamID]);
                        if(barrierRef !is null)
                        {
                            barrierRef.ToggleBarrier(pPlayer);
                        }
                    }
                    // Vampire ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_VAMPIRE)
                    {
                        if(!g_PlayerBloodlusts.exists(steamID))
                        {
                            BloodlustData bloodlust;
                            @g_PlayerBloodlusts[steamID] = bloodlust;
                            bloodlust.Initialize(data.GetCurrentClassStats());
                        }

                        BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
                        if(bloodlust !is null)
                            bloodlust.ToggleBloodlust(pPlayer);
                    }
                    // Cloaker ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_CLOAKER)
                    {
                        if(!g_PlayerCloaks.exists(steamID))
                        {
                            CloakData cloak;
                            @g_PlayerCloaks[steamID] = cloak;
                            cloak.Initialize(data.GetCurrentClassStats());
                        }
                        CloakData@ cloak = cast<CloakData@>(g_PlayerCloaks[steamID]);
                        if(cloak !is null)
                            cloak.ToggleCloak(pPlayer);
                    }
                    // Firebug ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_FIREBUG)
                    {
                        if(!g_PlayerDragonsBreath.exists(steamID))
                        {
                            DragonsBreathData DragonsBreath;
                            @g_PlayerDragonsBreath[steamID] = DragonsBreath;
                            DragonsBreath.Initialize(data.GetCurrentClassStats());
                        }
                        DragonsBreathData@ DragonsBreath = cast<DragonsBreathData@>(g_PlayerDragonsBreath[steamID]);
                        if(DragonsBreath !is null)
                            DragonsBreath.ActivateDragonsBreath(pPlayer);
                    }
                    // Xenologist ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_XENOMANCER)
                    {
                        if(!g_XenologistMinions.exists(steamID))
                        {
                            XenMinionData xenData;
                            @g_XenologistMinions[steamID] = xenData;
                        }
                        XenMinionData@ xenMinion = cast<XenMinionData@>(g_XenologistMinions[steamID]);
                        if(xenMinion !is null)
                            xenMinion.SpawnXenMinion(pPlayer);
                    }
                    // Necromancer ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_NECROMANCER)
                    {
                        if(!g_NecromancerMinions.exists(steamID))
                        {
                            NecroMinionData necroData;
                            @g_NecromancerMinions[steamID] = necroData;
                        }
                        NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
                        if(necroMinion !is null)
                            necroMinion.SpawnNecroMinion(pPlayer);
                    }
                    // Swarmer ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_SWARMER)
                    {
                        if(!g_PlayerSnarkNests.exists(steamID))
                        {
                            SnarkNestData snarkNestData;
                            @g_PlayerSnarkNests[steamID] = snarkNestData;
                            snarkNestData.Initialize(data.GetCurrentClassStats());
                        }
                        SnarkNestData@ snarkNest = cast<SnarkNestData@>(g_PlayerSnarkNests[steamID]);
                        if(snarkNest !is null)
                            snarkNest.SummonSnarks(pPlayer);
                    }

                    // Artillery ability handling.
                    else if(data.GetCurrentClass() == PlayerClass::CLASS_ARTILLERY)
                    {
                        if(!g_PlayerMortarStrikes.exists(steamID))
                        {
                            MortarStrikeData mortar;
                            mortar.Initialize(data.GetCurrentClassStats());
                            @g_PlayerMortarStrikes[steamID] = mortar;
                        }
                        MortarStrikeData@ mortar = cast<MortarStrikeData@>(g_PlayerMortarStrikes[steamID]);
                        if(mortar !is null)
                            mortar.LaunchMortar(pPlayer);
                    }
                    
                    pParams.ShouldHide = true;
                    return HOOK_HANDLED;
                }
            }
        }
        // INFOWINDOW/HELP command (no arguments).
        else if((command == "/info" || command == "/help") && args.ArgC() == 1)
        {
            ShowInfo(pPlayer);
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        // CHALLENGES command (no arguments).
        else if((command == "/challenges" || command == "/medals") && args.ArgC() == 1)
        {
            ShowChallenges(pPlayer);
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        // DIFFICULTY / SCALING command (no arguments).
        else if((command == "/difficulty" || command == "/scaling") && args.ArgC() == 1)
        {
            ApplyDamageScaling();
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        // SETTINGS command.
        else if((command == "/settings" || command == "/options" || command == "/hud") && args.ArgC() == 1)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                    Menu::ShowHUDSettingsMenu(data, pPlayer);
            }
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        // HINTS command (no arguments).
        else if(command == "/hints" && args.ArgC() == 1)
        {
            PrintHints(pPlayer);
            pParams.ShouldHide = true;
            return HOOK_HANDLED;
        }
        // DEBUG command (no arguments, admin only).
        else if(command == "/debug" && args.ArgC() == 1)
        {
            if(IsAdmin(pPlayer))
            {
                Menu::ShowDebugMenu(pPlayer);
                pParams.ShouldHide = true;
                return HOOK_HANDLED;
            }
            else
            {
                g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "Only admins can access the debug menu.\n");
                pParams.ShouldHide = true;
                return HOOK_HANDLED;
            }
        }
    }
    
    return HOOK_CONTINUE;
}

// Check and update all player scores for XP system.
void CheckAllPlayerScores() 
{
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i) 
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer is null || !pPlayer.IsConnected()) 
            continue;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(steamID.IsEmpty())
            continue;

        if(!g_PlayerRPGData.exists(steamID))
        {
            // Create new player data and store it by reference.
            PlayerData@ data = PlayerData(steamID);
            @g_PlayerRPGData[steamID] = @data;
        }

        // Get existing data by reference.
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.CheckScoreChange(pPlayer);
        }
    }
}

void UpdateAllPlayerStats() // Update ALL currently connected player's stats.
{
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                {
                    data.CalculateStats(pPlayer); // Calculate stats. Also initializes them!
                }
            }
        }
    }
}

void UpdatePlayerHUDs()
{
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(!steamID.IsEmpty() && g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null)
                {
                    data.UpdateRPGHUD(pPlayer);
                }
            }
        }
    }
}

void ResetPlayer(CBasePlayer@ pPlayer) // Reset Abilities, HP/AP and Energy.
{
    if (pPlayer is null)
        return;
        
    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());

    // Reset Heal Aura.
    if (g_HealingAuras.exists(steamID))
    {
        HealingAura@ aura = cast<HealingAura@>(g_HealingAuras[steamID]);
        if (aura !is null)
        {
            aura.ResetHeal(pPlayer);
        }
    }

    // Reset Barrier.
    if (g_PlayerBarriers.exists(steamID))
    {
        BarrierData@ barrier = cast<BarrierData@>(g_PlayerBarriers[steamID]);
        if (barrier !is null)
        {
            barrier.DeactivateBarrier(pPlayer);
        }
    }
   
    // Reset Bloodlust.
    if (g_PlayerBloodlusts.exists(steamID))
    {
        BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
        if (bloodlust !is null)
        {
            bloodlust.DeactivateBloodlust(pPlayer);
        }
    }

    // Reset Cloak.
    if (g_PlayerCloaks.exists(steamID))
    {
        CloakData@ cloak = cast<CloakData@>(g_PlayerCloaks[steamID]);
        if (cloak !is null)
        {
            cloak.DeactivateCloak(pPlayer);
        }
    }

    // Reset Dragon's Breath Rounds.
    if(g_PlayerDragonsBreath.exists(steamID))
    {
        DragonsBreathData@ DragonsBreath = cast<DragonsBreathData@>(g_PlayerDragonsBreath[steamID]);
        if(DragonsBreath !is null)
        {
            DragonsBreath.ResetRounds();
        }
    }

    // Reset Engineer Sentry.
    if(g_PlayerSentries.exists(steamID))
    {
        SentryData@ sentry = cast<SentryData@>(g_PlayerSentries[steamID]);
        if(sentry !is null)
        {
            sentry.DestroySentry(pPlayer);
        }
    }

    // Reset Robomancer Minions.
    if(g_PlayerMinions.exists(steamID))
    {
        MinionData@ minion = cast<MinionData@>(g_PlayerMinions[steamID]);
        if(minion !is null)
        {
            minion.DestroyAllMinions(pPlayer);
        }
        g_PlayerMinions.delete(steamID); // Delete to ensure fresh initialization
    }

    // Reset Xenologist Minions and pools.
    if(g_XenologistMinions.exists(steamID))
    {
        XenMinionData@ xenMinion = cast<XenMinionData@>(g_XenologistMinions[steamID]);
        if(xenMinion !is null)
        {
            xenMinion.DestroyAllMinions(pPlayer);
        }
        g_XenologistMinions.delete(steamID); // Delete to ensure fresh initialization
    }
    
    // Reset Necromancer Minions and pools.
    if(g_NecromancerMinions.exists(steamID))
    {
        NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
        if(necroMinion !is null)
        {
            necroMinion.DestroyAllMinions(pPlayer);
        }
        g_NecromancerMinions.delete(steamID); // Delete to ensure fresh initialization
    }
    
    // Reset Swarmer's Snark Nests
    if(g_PlayerSnarkNests.exists(steamID))
    {
        SnarkNestData@ snarkNestData = cast<SnarkNestData@>(g_PlayerSnarkNests[steamID]);
        if(snarkNestData !is null)
        {
            snarkNestData.Reset();
        }
    }

    // Reset Artillery Mortar Strikes.
    if(g_PlayerMortarStrikes.exists(steamID))
    {
        MortarStrikeData@ mortar = cast<MortarStrikeData@>(g_PlayerMortarStrikes[steamID]);
        if(mortar !is null)
            mortar.CancelStrike();
    }
}

void ApplyCARPGMapModeRuntime(int previousMode, int newMode)
{
    if(previousMode == newMode)
        return;

    InitializeAmmoRegen();
    InitializeRecovery();

    for(int i = 1; i <= g_Engine.maxClients; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer is null || !pPlayer.IsConnected())
            continue;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(g_PlayerRPGData.exists(steamID))
        {
            PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
            if(data !is null)
            {
                data.CalculateStats(pPlayer);
                if(newMode == CARPG_MAP_DISABLED)
                    ResetPlayer(pPlayer);
            }
        }
        else if(newMode == CARPG_MAP_DISABLED)
        {
            pPlayer.pev.max_health = 100.0f;
            pPlayer.pev.armortype = 100.0f;
            if(pPlayer.pev.health > pPlayer.pev.max_health)
                pPlayer.pev.health = pPlayer.pev.max_health;
            if(pPlayer.pev.armorvalue > pPlayer.pev.armortype)
                pPlayer.pev.armorvalue = pPlayer.pev.armortype;
        }
    }

    ApplyDamageScaling();
    SetupTimers();

    string status = newMode == CARPG_MAP_DISABLED ? "disabled" : "enabled";
    g_PlayerFuncs.ClientPrintAll(HUD_PRINTTALK, "CARPG is now " + status + " for this map.\n");
}

void ShowClassMenuDelayed(CBasePlayer@ pPlayer)
{
    if(pPlayer is null || !pPlayer.IsConnected())
        return;

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(g_PlayerRPGData.exists(steamID))
    {
        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data !is null)
        {
            data.ShowClassMenu(pPlayer);
        }
    }
}

void ClearMinions()
{
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            
            // Clear Robomancer minions.
            if(g_PlayerMinions.exists(steamID))
            {
                MinionData@ minion = cast<MinionData@>(g_PlayerMinions[steamID]);
                if(minion !is null)
                {
                    minion.DestroyAllMinions(pPlayer);
                }
            }
            
            // Clear Xenomancer minions.
            if(g_XenologistMinions.exists(steamID))
            {
                XenMinionData@ xenMinion = cast<XenMinionData@>(g_XenologistMinions[steamID]);
                if(xenMinion !is null)
                {
                    xenMinion.DestroyAllMinions(pPlayer);
                }
            }
            
            // Clear Necromancer minions.
            if(g_NecromancerMinions.exists(steamID))
            {
                NecroMinionData@ necroMinion = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
                if(necroMinion !is null)
                {
                    necroMinion.DestroyAllMinions(pPlayer);
                }
            }
        }
    }
    
    // Fallback for any minions not cleared by player iteration (in case dictionary entries exist without connected players).
    CBasePlayer@ fallbackPlayer = null;
    
    // Find any valid player to use as the killer for orphaned minions.
    for(int i = 1; i <= g_Engine.maxClients; i++)
    {
        @fallbackPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(fallbackPlayer !is null)
            break;
    }
}

bool IsCARPGFeatureChatCommand(const string& in command)
{
    return command == "class" || command == "useability"
        || command == "/skills" || command == "/skillmenu" || command == "/selectskills" || command == "/spendskills"
        || command == "/info" || command == "/difficulty" || command == "/scaling"
        || command == "/hudsettings" || command == "/hud"
        || command == "/hints" || command == "/help" || command == "/debug";
}

void ShowHints()
{
    PrintHints(null);
}

void PrintHintLine(CBasePlayer@ pPlayer, const string& in text)
{
    if(pPlayer is null)
        g_PlayerFuncs.ClientPrintAll(HUD_PRINTTALK, text + "\n");
    else
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, text + "\n");
}

void PrintHints(CBasePlayer@ pPlayer)
{
    PrintHintLine(pPlayer, "Bind mouse3 \"say UseAbility\" to use your class ability.");
    PrintHintLine(pPlayer, "Type '/help' or '/info' to open CARPG info window.");
}

void RefillHealthArmor(CBasePlayer@ pPlayer)
{
    {
        // Refill HP and a percentage of AP.
        float APRefillPercent = 0.15f;

        APRefillPercent = pPlayer.pev.armortype * APRefillPercent; // Get armor percent to refill.

        pPlayer.pev.health = pPlayer.pev.max_health; // Always set 100% HP on spawn.

        pPlayer.pev.armorvalue = APRefillPercent; // Refill percentage of AP on spawn.
    }
}