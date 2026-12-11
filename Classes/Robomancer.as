// Sounds and sprites.
string strRobogruntSoundCreate = "weapons/mine_deploy.wav";
string strRobogruntSoundBeam = "debris/beamstart14.wav";

// Precache strings for monsters model swaps.
string strRobogruntModelF = "models/rgruntf.mdl"; // Friendly skin model swap for Robogrunts.
string strHumanAssassinModelF = "models/hassassinf.mdl"; // Friendly skin model swap for Human (female) assasin.
string strMaleAssassinModelF = "models/massnf.mdl"; // Friendly skin model swap for Male assasin.
string strRobogruntModelClassicShell = "models/hlclassic/shell.mdl"; // Used when Classic mode is enabled.
string strRobogruntModelClassicShotgunShell = "models/hlclassic/shotgunshell.mdl"; // Used when Classic mode is enabled.

dictionary g_PlayerMinions;

enum MinionType // Minion type.
{
    MINION_FEMALEASSASSIN = 0, // Female Assasin.
    MINION_MALEASSASSIN = 1, // Male assassin.
    MINION_ROBOGRUNT = 2 // Robogrunt.
}

const array<float> ROBO_HP_BASE = 
{
    400.0f,  // Female Assassin.
    400.0f,  // Male Assassin.
    500.0f  // Robogrunt.
};

const array<float> ROBO_HP_MODIFIERS =
{
    1.00,  // Female Assasin.
    1.00,  // Male Assassin.
    1.00   // Robogrunt.
};

const array<float> ROBO_DMG_MODIFIERS = 
{
    1.00,  // Female Assassin.
    1.00,  // Male Assassin.
    1.00   // Robogrunt.
};

const array<float> ROBO_ANIMATION_SPEEDS = 
{
    1.25,  // Female Assassin.
    1.25,  // Male Assassin.
    1.25   // Robogrunt.
};

const array<int> MINION_COSTS = 
{
    50,  // Female Assassin.
    50,  // Male Assassin.
    100   // Robogrunt.
};

const array<Vector> ROBO_GLOW_COLORS =
{
    Vector(125, 75 , 255),   // Female Assassin Orchid.
    Vector(125, 50, 255),   // Male Assassin Violet.
    Vector(125, 0, 255)    // Robogrunt Purple.
};

// Per-type collision bounds relative to each minion's origin; adjust these for testing.
// Multiplier for each native minion hull; 0.0 preserves the current zero-sized hull.
const array<float> ROBO_MINION_HULL_MODIFIERS =
{
    0.5f, // Female Assassin.
    0.5f, // Male Assassin.
    0.5f  // Robogrunt.
};

const array<string> ROBO_NAMES = 
{
    "Android Assassin",
    "Android Sniper",
    "Robo Grunt"
};

const array<string> ROBO_ENTITIES = 
{
    "monster_human_assassin",
    "monster_male_assassin",
    "monster_robogrunt"
};

enum SupportType // Index into SUPPORT_COSTS / SUPPORT_NAMES.
{
    SUPPORT_MEDKIT = 0,
    SUPPORT_BATTERY = 1,
    SUPPORT_AMMO = 2
}

// Menu choice IDs for support options. Kept separate from minion indices (0-2) and management IDs (98/99).
const int MENU_CREATE_MEDKIT = 10;
const int MENU_CREATE_BATTERY = 11;
const int MENU_CREATE_AMMO = 12;

const array<int> SUPPORT_COSTS = 
{
    25,  // Medkit.
    50,  // Battery.
    25   // Ammo Box.
};

const array<string> SUPPORT_NAMES = 
{
    "Medkit:",
    "Battery:",
    "Ammo Box:"
};

// Structure to track minion type.
class MinionInfo
{
    EHandle hMinion;
    int type;
    
    MinionInfo() { type = 0; }
    MinionInfo(EHandle h, int t) { hMinion = h; type = t; }
}

class MinionData
{
    private MinionMenu@ m_pMenu;
    private array<MinionInfo> m_hMinions;
    private bool m_bActive = false;

    // Monster variables.
    private float m_flMinionPointMax = 100.0f; // Max pool for minions. Can be increased with skill.
    private float m_flAbilityRechargeTime = 70.0f; // Seconds to fully recharge the entire max pool from empty.
    private float m_flHealthRegenInterval = 1.0f; // Interval for regen.

    // Damage reduction aura skill.
    private float m_flDamageReductionCap = 0.90f; // Percent to cap damage reduction at.
    private float m_flAuraRange = 250.0f * 16.0f; // Max range of the aura around each minion.
    private float m_flAuraInterval = 0.5f; // Seconds between aura ring effects.
    private float m_flAuraBeamLife = 0.5f; // Ring lifetime, shorter means the ring expands less.
    private Vector m_vAuraColor = Vector(0, 160, 255); // Aura ring colour.
    private float m_flNextAuraTime = 0.0f;

    // Support Abilities.
    private float m_flSupportThrowSpeed = 150.0f; // Forward speed support items are thrown at.
    private float m_flSupportThrowLift = 250.0f; // Upward speed added to the throw for arc.

    // Medkit.
    private float m_flMedkitHealBase = 25.0f; // Base heal value when picking up a created medkit.

    // Battery.
    private float m_flBatteryRestoreBase = 15.0f; // Base restore value when picking up a created battery.
    
    // Ammo Box.
    private int m_flAmmoRestoreBase9mm = 60; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBase357 = 6; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBaseBuckshot = 8; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBaseBolts = 10; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBase556 = 30; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBase762 = 5; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).
    private int m_flAmmoRestoreBaseUranium = 20; // Fixed amount of ammo restored of this type when picking up a created ammo box (weaponbox).

    // Minion Team Lifesteal Self-heal modifier.
    private float m_flSelfHealMult = 0.10f; // Multiplier for self-healing from minion lifesteal.

    // Timers and trackers.
    private float m_flAbilityCharge = 1.0f; // Current available charge.
    private float m_flMinionResourceCost = 0.0f; // Initialisation cost to summon 1 minion default.
    private int m_iReservePool = 0; // Tracks the current reserve pool used for minions.
    private float m_flLastToggleTime = 0.0f;
    private float m_flLastRegenTime = 0.0f;
    private float m_flLastMessageTime = 0.0f;
    private float m_flToggleCooldown = 1.0f;
    private bool m_bInitialized = false;
    private ClassStats@ m_pStats = null;

    void Initialize(ClassStats@ stats) { @m_pStats = stats; }
    ClassStats@ GetStats() { return m_pStats; }

    bool IsInitialized() { return m_bInitialized; }
    void SetInitialized() { m_bInitialized = true; }

    int GetMinionCount() { return m_hMinions.length(); }
    int GetReservePool() { return m_iReservePool; }
    void SetReservePoolZero() { m_iReservePool = 0; }
    bool HasStats() { return m_pStats !is null; }

    float GetMinionPointIncrease()
    {
        if(m_pStats is null)
            return 0.0f; // No bonus if no stats.

        float minionPoints = m_flMinionPointMax;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_MINION_POINT);
        float skillPower = SKILL_MINION_POINT;

        return minionPoints * (skillPower * skillLevel); // Bonus minion points from skill.
    }

    float GetAbilityMax()
    {
        float maxPoints = m_flMinionPointMax + GetMinionPointIncrease();
        return maxPoints < 1.0f ? 1.0f : maxPoints;
    }

    float GetAbilityCharge() { return m_flAbilityCharge; }
    void FillAbilityCharge() { m_flAbilityCharge = GetAbilityMax(); }

    float GetScaledAbilityRecharge()
    {
        if (m_pStats is null)
            return 1.0f; // Use the base recharge rate if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_ABILITYRECHARGE);
        float rechargeBonus = SKILL_BASIC_ABILITYRECHARGE * skillLevel; // Bonus ability recharge speed based on skill level.

        return rechargeBonus + 1.0f;
    }

    void RechargeAbility()
    {
        float chargeMax = Math.max(0.0f, GetAbilityMax() - m_iReservePool);
        if (m_flAbilityCharge >= chargeMax)
            return;

        float rechargeRate = GetAbilityMax() / m_flAbilityRechargeTime * GetScaledAbilityRecharge();
        m_flAbilityCharge += rechargeRate * flSchedulerInterval;
        if (m_flAbilityCharge > chargeMax)
            m_flAbilityCharge = chargeMax;
    }

    bool IsActive() 
    { 
        // Clean invalid minions first.
        for(int i = m_hMinions.length() - 1; i >= 0; i--)
        {
            // Checking IsValid(), GetEntity(), and also if the entity is alive.
            EHandle hMinion = m_hMinions[i].hMinion;
            if(!hMinion.IsValid())
            {
                m_hMinions.removeAt(i);
                continue;
            }
            
            CBaseEntity@ pEntity = hMinion.GetEntity();
            if(pEntity is null || !pEntity.IsAlive() || pEntity.pev.health <= 0)
            {
                m_hMinions.removeAt(i);
            }
        }
        
        // The minions are active if there are any in the list.
        return m_hMinions.length() > 0;
    }

    float GetScaledHealth(int minionType = 0)
    {
        if(m_pStats is null)
            return ROBO_HP_BASE[minionType] * ROBO_HP_MODIFIERS[minionType]; // Return base health with type modifier if no stats.

        float minionScaledHealth = ROBO_HP_BASE[minionType]; // Start with base health for each type.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_MINION_HP);
        float skillPower = SKILL_MINION_HP;
        
        float modifier = 1.0f + (skillLevel * skillPower); // Calculate modifier based on skill level.

        minionScaledHealth *= modifier * ROBO_HP_MODIFIERS[minionType]; // Apply skill and type modifier after scaling.

        return minionScaledHealth;
    }

    float GetScaledDamage(int minionType = 0) // Damage scaling is applied through MonsterTakeDamage.
    {
        if(m_pStats is null)
            return ROBO_DMG_MODIFIERS[minionType]; // Return type modifier only if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_MINION_DAMAGE);
        float skillPower = SKILL_MINION_DAMAGE;
        float modifier = 1.0f + (skillLevel * skillPower); // Calculate modifier based on skill level.

        return modifier * ROBO_DMG_MODIFIERS[minionType];
    }

    void SetMinionBounds(CBaseMonster@ pMonster, int minionType)
    {
        if(pMonster is null || minionType < 0 || uint(minionType) >= ROBO_MINION_HULL_MODIFIERS.length())
            return;

        float boundsScale = ROBO_MINION_HULL_MODIFIERS[minionType];
        Vector scaledMins = pMonster.pev.mins * boundsScale;
        Vector scaledMaxs = pMonster.pev.maxs * boundsScale;

        g_EntityFuncs.SetSize(pMonster.pev, scaledMins, scaledMaxs);
    }

    float GetMinionRegen() // Get minion regen based on skill level.
    { 
        if(m_pStats is null)
            return 0.0f; // Default if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_MINION_REGEN);
        float skillPower = SKILL_MINION_REGEN;
        float modifier = skillLevel * skillPower; // Regen is zero with no skill points spent.

        return modifier;
    }

    float GetLifestealPercent() // Get minion lifesteal based on level.
    { 
        if(m_pStats is null)
            return 0.0f; // Default if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_MINION_LIFESTEAL);
        float skillPower = SKILL_MINION_LIFESTEAL;
        float modifier = skillLevel * skillPower; // Scale from skill.

        return modifier;
    }

    // Damage reduction, as a modifier. Applied by the minion aura and never stacks.
    float GetDamageReduction()
    {
        if(m_pStats is null)
            return 0.0f;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ROBOMANCER_DAMAGEREDUCTION);
        float skillPower = SKILL_ROBOMANCER_DAMAGEREDUCTION;

        return Math.clamp(0.0f, m_flDamageReductionCap, skillPower * skillLevel); // Cap damage reduction.
    }

    float GetAuraRange() { return m_flAuraRange; }

    // True if the target is within the aura range of any living minion.
    bool IsInAura(CBaseEntity@ pTarget)
    {
        if(pTarget is null)
            return false;

        for(uint i = 0; i < m_hMinions.length(); i++)
        {
            CBaseEntity@ pMinion = m_hMinions[i].hMinion.GetEntity();
            if(pMinion !is null && pMinion.IsAlive() && pMinion.pev.health > 0 && pMinion.pev.deadflag == DEAD_NO
                && (pMinion.pev.origin - pTarget.pev.origin).Length() <= m_flAuraRange)
                return true;
        }
        return false;
    }

    // Draws the aura ring around each living minion.
    void ProcessAura()
    {
        if(m_pStats is null || m_pStats.GetSkillLevel(SkillID::SKILL_ROBOMANCER_DAMAGEREDUCTION) <= 0)
            return;

        float now = g_Engine.time;
        if(now < m_flNextAuraTime)
            return;
        m_flNextAuraTime = now + m_flAuraInterval;

        for(uint i = 0; i < m_hMinions.length(); i++)
        {
            CBaseEntity@ pMinion = m_hMinions[i].hMinion.GetEntity();
            if(pMinion is null || !pMinion.IsAlive() || pMinion.pev.health <= 0 || pMinion.pev.deadflag != DEAD_NO)
                continue;

            Vector pos = pMinion.pev.origin;
            NetworkMessage ringmsg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
                ringmsg.WriteByte(TE_BEAMCYLINDER);
                ringmsg.WriteCoord(pos.x);
                ringmsg.WriteCoord(pos.y);
                ringmsg.WriteCoord(pos.z);
                ringmsg.WriteCoord(pos.x);
                ringmsg.WriteCoord(pos.y);
                ringmsg.WriteCoord(pos.z + 32); // Height.
                ringmsg.WriteShort(GetModelIndex(strHealAuraSprite));
                ringmsg.WriteByte(0); // Starting frame.
                ringmsg.WriteByte(0); // Frame rate (no effect).
                ringmsg.WriteByte(uint8(m_flAuraBeamLife * 10)); // Life * 0.1s.
                ringmsg.WriteByte(32); // Width.
                ringmsg.WriteByte(0); // Noise (No effect).
                ringmsg.WriteByte(int(m_vAuraColor.x));
                ringmsg.WriteByte(int(m_vAuraColor.y));
                ringmsg.WriteByte(int(m_vAuraColor.z));
                ringmsg.WriteByte(128); // Brightness.
                ringmsg.WriteByte(0); // Scroll speed (no effect).
            ringmsg.End();
        }
    }

    float GetFabricationStrength() // Get fabrication strength based on skill level.
    {
        if(m_pStats is null)
            return 0.0f;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ROBOMANCER_FABRICATIONSTRENGTH);
        float skillPower = SKILL_ROBOMANCER_FABRICATIONSTRENGTH;
        float modifier = (1.0f + skillLevel * skillPower);

        return modifier;
    }

    void CreateMedkit(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        if(GetAbilityMax() <= 0.0f)
            return;

        if(m_flAbilityCharge < SUPPORT_COSTS[SUPPORT_MEDKIT])
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_MEDKIT] + " requires " + SUPPORT_COSTS[SUPPORT_MEDKIT] + " charge!\n");
            return;
        }

        // Initialize stats if needed.
        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(m_pStats is null)
        {
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }

        Vector vecSrc = pPlayer.GetGunPosition();
        Vector spawnForward, spawnRight, spawnUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, spawnForward, spawnRight, spawnUp);
        
        vecSrc = vecSrc + (spawnForward * 32); // Spawn just in front of the player and throw from there.

        float scaledHealth = m_flMedkitHealBase;
        scaledHealth *= GetFabricationStrength();

        int spawnFlags = 256 | 1024; // Combine flags.
        
        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = Vector(0, pPlayer.pev.angles.y, 0).ToString();
        keys["health"] = "" + int(scaledHealth);
        keys["healthcap"] = "0"; // Maximum heal limit, will overheal to this value if it's higher than your max!
        keys["scale"] = "1"; // Size
        keys["spawnflags"] = "" + spawnFlags;
        keys["movetype"] = "0";
        keys["renderfx"] = "19"; // Glow shell.
        keys["renderamt"] = "5";
        keys["rendercolor"] = "0 255 0"; // Green glow.

        CBaseEntity@ pCreatedMedkit = g_EntityFuncs.CreateEntity("item_healthkit", keys, true);
        if(pCreatedMedkit !is null)
        {   
            g_EntityFuncs.DispatchSpawn(pCreatedMedkit.edict()); // Dispatch the entity.

            // Throw it out in the direction the player is looking, keeping the player's own momentum.
            pCreatedMedkit.pev.velocity = (spawnForward * m_flSupportThrowSpeed) + (spawnUp * m_flSupportThrowLift) + pPlayer.pev.velocity;
            
            m_flAbilityCharge -= SUPPORT_COSTS[SUPPORT_MEDKIT]; // Deduct from ability charge.

            g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_STATIC, strRobogruntSoundCreate, 1.0f, ATTN_NORM);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_MEDKIT] + " created!\n");
        }
    }

    void CreateBattery(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        if(GetAbilityMax() <= 0.0f)
            return;

        if(m_flAbilityCharge < SUPPORT_COSTS[SUPPORT_BATTERY])
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_BATTERY] + " requires " + SUPPORT_COSTS[SUPPORT_BATTERY] + " charge!\n");
            return;
        }

        // Initialize stats if needed.
        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(m_pStats is null)
        {
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }

        Vector vecSrc = pPlayer.GetGunPosition();
        Vector spawnForward, spawnRight, spawnUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, spawnForward, spawnRight, spawnUp);
        
        vecSrc = vecSrc + (spawnForward * 32); // Spawn just in front of the player and throw from there.

        float scaledRestore = m_flBatteryRestoreBase;
        scaledRestore *= GetFabricationStrength();
        int spawnFlags = 256 | 1024; // Combine flags.
        
        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = Vector(0, pPlayer.pev.angles.y, 0).ToString();
        keys["health"] = "" + int(scaledRestore);
        keys["healthcap"] = "0"; // Maximum heal limit, will overheal to this value if it's higher than your max!
        keys["scale"] = "1"; // Size
        keys["spawnflags"] = "" + spawnFlags;
        keys["movetype"] = "0";
        keys["renderfx"] = "19"; // Glow shell.
        keys["renderamt"] = "5";
        keys["rendercolor"] = "0 100 255"; // Light Blue glow.

        CBaseEntity@ pCreatedBattery = g_EntityFuncs.CreateEntity("item_battery", keys, true);
        if(pCreatedBattery !is null)
        {   
            g_EntityFuncs.DispatchSpawn(pCreatedBattery.edict()); // Dispatch the entity.

            // Throw it out in the direction the player is looking, keeping the player's own momentum.
            pCreatedBattery.pev.velocity = (spawnForward * m_flSupportThrowSpeed) + (spawnUp * m_flSupportThrowLift) + pPlayer.pev.velocity;
            
            m_flAbilityCharge -= SUPPORT_COSTS[SUPPORT_BATTERY]; // Deduct from ability charge.

            g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_STATIC, strRobogruntSoundCreate, 1.0f, ATTN_NORM);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_BATTERY] + " created!\n");
        }
    }

    void CreateAmmoBox(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        if(GetAbilityMax() <= 0.0f)
            return;

        if(m_flAbilityCharge < SUPPORT_COSTS[SUPPORT_AMMO])
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_AMMO] + " requires " + SUPPORT_COSTS[SUPPORT_AMMO] + " charge!\n");
            return;
        }

        // Initialize stats if needed.
        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(m_pStats is null)
        {
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }

        Vector vecSrc = pPlayer.GetGunPosition();
        Vector spawnForward, spawnRight, spawnUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, spawnForward, spawnRight, spawnUp);
        
        vecSrc = vecSrc + (spawnForward * 32); // Spawn just in front of the player and throw from there.

        // Get ammo restore values for each type.
        int restore9mm = m_flAmmoRestoreBase9mm;
        int restore357 = m_flAmmoRestoreBase357;
        int restoreBuckshot = m_flAmmoRestoreBaseBuckshot;
        int restoreBolts = m_flAmmoRestoreBaseBolts;
        int restore556 = m_flAmmoRestoreBase556;
        int restore762 = m_flAmmoRestoreBase762;
        int restoreUranium = m_flAmmoRestoreBaseUranium;
        
        // Apply fabrication strength modifier.
        float fabricationStrength = GetFabricationStrength();

            restore9mm = int(restore9mm * fabricationStrength);
            restore357 = int(restore357 * fabricationStrength);
            restoreBuckshot = int(restoreBuckshot * fabricationStrength);
            restoreBolts = int(restoreBolts * fabricationStrength);
            restore556 = int(restore556 * fabricationStrength);
            restore762 = int(restore762 * fabricationStrength);
            restoreUranium = int(restoreUranium * fabricationStrength);

        int spawnFlags = 256 | 1024; // Combine flags.
        
        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = Vector(0, pPlayer.pev.angles.y, 0).ToString();
        keys["scale"] = "1"; // Size
        keys["spawnflags"] = "" + spawnFlags;
        keys["movetype"] = "0";
        keys["renderfx"] = "19"; // Glow shell.
        keys["renderamt"] = "5";
        keys["rendercolor"] = "255 100 0"; // Orange glow.
        keys["bullet9mm"] = "" + restore9mm;
        keys["bullet357"] = "" + restore357;
        keys["buckshot"] = "" + restoreBuckshot;
        keys["bolts"] = "" + restoreBolts;
        keys["bullet556"] = "" + restore556;
        keys["m40a1"] = "" + restore762;
        keys["uranium"] = "" + restoreUranium;

        CBaseEntity@ pCreatedAmmo = g_EntityFuncs.CreateEntity("weaponbox", keys, true);
        if(pCreatedAmmo !is null)
        {   
            g_EntityFuncs.DispatchSpawn(pCreatedAmmo.edict()); // Dispatch the entity.

            // Throw it out in the direction the player is looking, keeping the player's own momentum.
            pCreatedAmmo.pev.velocity = (spawnForward * m_flSupportThrowSpeed) + (spawnUp * m_flSupportThrowLift) + pPlayer.pev.velocity;
            
            m_flAbilityCharge -= SUPPORT_COSTS[SUPPORT_AMMO]; // Deduct from ability charge.

            g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_STATIC, strRobogruntSoundCreate, 1.0f, ATTN_NORM);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, SUPPORT_NAMES[SUPPORT_AMMO] + " created!\n");
        }
    }
    
    array<MinionInfo>@ GetMinions() { return m_hMinions; }

    CBaseEntity@ GetMinionEntity(uint index)
    {
        if(index >= m_hMinions.length())
            return null;
            
        // Validate the entity reference before returning it.
        CBaseEntity@ pMinion = m_hMinions[index].hMinion.GetEntity();
        if(pMinion is null || pMinion.pev.health <= 0)
        {
            // Entity is invalid or dead, remove it from our list.
            m_hMinions.removeAt(index);
            PruneMinions();
            return null;
        }
        
        return pMinion;
    }

    MinionData() 
    {
        @m_pMenu = MinionMenu(this);
    }

    void SpawnMinion(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        float currentTime = g_Engine.time;
        if(currentTime - m_flLastToggleTime < m_flToggleCooldown)
            return;

        m_flLastToggleTime = 0.0f;

        m_pMenu.ShowRobotMinionMenu(pPlayer); // Show menu.
    }

    void SpawnSpecificMinion(CBasePlayer@ pPlayer, int minionType)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        float maxPool = GetAbilityMax();
        if(maxPool <= 0.0f)
            return;

        PruneMinions();

        // Check resources for spawning new minion.
        if(m_iReservePool + MINION_COSTS[minionType] > maxPool)
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Not enough points for " + ROBO_NAMES[minionType] + "!\n");
            return;
        }

        if(m_flAbilityCharge < MINION_COSTS[minionType])
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, ROBO_NAMES[minionType] + " is recharging!\n");
            return;
        }

        // Initialize stats if needed.
        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(m_pStats is null)
        {
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }

        Vector vecSrc = pPlayer.GetGunPosition();
        Vector spawnForward, spawnRight, spawnUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, spawnForward, spawnRight, spawnUp);
        
        vecSrc = vecSrc + (spawnForward * 64);
        vecSrc.z -= 32;

        float scaledHealth = GetScaledHealth(minionType);
        float scaledDamage = GetScaledDamage(minionType);
        
        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = Vector(0, pPlayer.pev.angles.y, 0).ToString();
        keys["targetname"] = "_robominion_" + pPlayer.entindex();
        keys["displayname"] = string(pPlayer.pev.netname) + "'s " + ROBO_NAMES[minionType];
        keys["health"] = string(scaledHealth);
        keys["scale"] = "1";
        keys["spawnflags"] = "8388608";
        keys["is_player_ally"] = "1";
        keys["is_not_revivable"] = "1"; // Disable revival.
        keys["bloodcolor"] = "2"; // Set blood color to yellow.
        keys["freeroam"] = "2"; // Always enable node roaming.

        // Set head based on minion type.
        if(minionType == MINION_MALEASSASSIN)
            keys["head"] = "2"; // NV Goggles.

        // Set weapons based on minion type.
        if(minionType == MINION_FEMALEASSASSIN)
            keys["weapons"] = "-1";
        if(minionType == MINION_MALEASSASSIN)
            keys["weapons"] = "10";
        if(minionType == MINION_ROBOGRUNT)
            keys["weapons"] = "5";

        CBaseEntity@ pRoboMinion = g_EntityFuncs.CreateEntity(ROBO_ENTITIES[minionType], keys, true);
        if(pRoboMinion !is null)
        {   
            // Apply glow effect before dispatch.
            ApplyMinionGlow(pRoboMinion, pPlayer, minionType);

            CBaseMonster@ pMonster = cast<CBaseMonster@>(pRoboMinion);
            if(pMonster !is null)
                pMonster.m_hGuardEnt = EHandle(pPlayer); // Guard the player, turn down follow requests.

            //@pRoboMinion.pev.owner = @pPlayer.edict(); // Set the owner to the spawning player.

            g_EntityFuncs.DispatchSpawn(pRoboMinion.edict()); // Dispatch the entity.

            SetMinionBounds(pMonster, minionType);
            g_EntityFuncs.SetOrigin(pMonster, pMonster.pev.origin);

            //Refresh entity origin.
            g_EntityFuncs.SetOrigin(pMonster, pMonster.pev.origin);

            // Store both the minion handle and its type.
            MinionInfo info;
            info.hMinion = EHandle(pRoboMinion);
            info.type = minionType;
            m_hMinions.insertLast(info);
            
            m_iReservePool += MINION_COSTS[minionType]; // Add to reserve pool when minion is created.
            m_flAbilityCharge -= MINION_COSTS[minionType]; // Deduct from ability charge.

            g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_STATIC, strRobogruntSoundCreate, 1.0f, ATTN_NORM);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, ROBO_NAMES[minionType] + " deployed!\n");

            // Place the spawn portal at the centre of the minion's bounding box.
            Vector vecMinionCenter = (pRoboMinion.pev.absmin + pRoboMinion.pev.absmax) * 0.5f;

            // A small downward velocity lets the portal hit the floor and disappear.
            g_EntityFuncs.CreateDisplacerPortal(
                vecMinionCenter, // Origin.
                Vector(0, 0, -25), // Velocity.
                pPlayer.edict(), // Owner.
                0.0f, // Damage.
                150.0f); // Radius.
        }
    }

    void RobotUpdate(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;

        // Remove invalid Minions and check frags.
        for(int i = m_hMinions.length() - 1; i >= 0; i--)
        {
            CBaseEntity@ pExistingMinion = m_hMinions[i].hMinion.GetEntity();
            
            // If the minion no longer exists in the game world.
            if(pExistingMinion is null)
            {
                // Remove from our list and update reserve pool.
                m_hMinions.removeAt(i);
                continue;
            }

            // Check if any minions have died.
            if(pExistingMinion.pev.health <= 0 || !pExistingMinion.IsAlive() || pExistingMinion.pev.deadflag != DEAD_NO)
            {
                // Use Killed to properly destroy the minion.
                pExistingMinion.Killed(pPlayer.pev, GIB_ALWAYS); // Ensure gibbing to remove possibility of revival.
                
                // Also immediately remove from our list to prevent multiple Killed calls.
                m_hMinions.removeAt(i);
                continue;
            }
            
             // Cast to CBaseMonster to check monster-specific properties.
            CBaseMonster@ pMonster = cast<CBaseMonster@>(pExistingMinion);

            // Set some values after casting incase they override.
            int minionType = m_hMinions[i].type;
            if(minionType >= 0 && uint(minionType) < ROBO_ANIMATION_SPEEDS.length())
            {
                pMonster.pev.framerate = ROBO_ANIMATION_SPEEDS[minionType]; // Different speeds per minion type.
            }

            pMonster.m_flFieldOfView = -1.0; // Max their field of view.

            // Check if minion has gained a frag, transfer to owner.
            if(pExistingMinion.pev.frags > 0)
            {
                // Transfer frags to player.
                pPlayer.pev.frags += pExistingMinion.pev.frags;
                pExistingMinion.pev.frags = 0;
            }
            
            // Ensure max_health is properly set and updated dynamically (e.g. when skills change).
            pExistingMinion.pev.max_health = GetScaledHealth(m_hMinions[i].type);

            if(pExistingMinion.pev.health > pExistingMinion.pev.max_health)
                pExistingMinion.pev.health = pExistingMinion.pev.max_health;
            
            // Ensure glow effect is maintained.
            ApplyMinionGlow(pExistingMinion, pPlayer, m_hMinions[i].type);
        }

        // Always recalculate the reserve pool to ensure it's accurate.
        PruneMinions();

        // Update stats reference for stat menu.
        if(m_pStats is null)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_ROBOMANCER)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }
    }

    void DestroyAllMinions(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;

        PruneMinions();
        if(m_hMinions.length() == 0 && m_iReservePool == 0)
            return;

        bool anyDestroyed = false;
        
        // Destroy all Minions from last to first.
        for(int i = int(m_hMinions.length()) - 1; i >= 0; i--)
        {
            CBaseEntity@ pExistingMinion = m_hMinions[i].hMinion.GetEntity();
            if(pExistingMinion !is null)
            {
                // Use Killed to destroy active minions naturally.
                pExistingMinion.Killed(pPlayer.pev, GIB_ALWAYS); // Ensure gibbing, incase they are in dying state and revivable.
                anyDestroyed = true;
            }
            // Always remove from array, even if entity pointer is null
            m_hMinions.removeAt(i);
        }

        // Return spent points only when the player manually clears their minions.
        m_flAbilityCharge = Math.min(m_flAbilityCharge + m_iReservePool, GetAbilityMax());
        m_iReservePool = 0;
        
        if(anyDestroyed)
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "All Robots destroyed!\n");
        else
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Robots cleared!\n");
    }
    
    // Reset function to clean up all active minions.
    void Reset()
    {
        // Find the player if possible.
        CBasePlayer@ pPlayer = null;
        
        if(m_pStats !is null)
        {
            for(int i = 1; i <= g_Engine.maxClients; i++)
            {
                CBasePlayer@ tempPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
                if(tempPlayer !is null && tempPlayer.IsConnected())
                {
                    string steamID = g_EngineFuncs.GetPlayerAuthId(tempPlayer.edict());
                    PlayerData@ playerData = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                    if(playerData !is null && playerData.GetCurrentClassStats() is m_pStats)
                    {
                        @pPlayer = tempPlayer;
                        break;
                    }
                }
            }
        }
        
        if(pPlayer !is null)
        {
            DestroyAllMinions(pPlayer);
        }
        else
        {  
            // Just in case, try to remove any that might exist.
            for(int i = m_hMinions.length() - 1; i >= 0; i--)
            {
                CBaseEntity@ pExistingMinion = m_hMinions[i].hMinion.GetEntity();
                if(pExistingMinion !is null)
                {
                    g_EntityFuncs.Remove(pExistingMinion);
                }
            }
            
            // Clear the array and reset pool.
            m_hMinions.resize(0);
            m_iReservePool = 0;
            m_flAbilityCharge = 1.0f;
        }
    }

    void MinionRegen()
    {
        // Only process regen if enough time has passed.
        float currentTime = g_Engine.time;
        if(currentTime - m_flLastRegenTime < m_flHealthRegenInterval)
            return;
            
        m_flLastRegenTime = currentTime;

        for(uint i = 0; i < m_hMinions.length(); i++)
        {
            CBaseEntity@ pMinion = m_hMinions[i].hMinion.GetEntity();
            if(pMinion !is null)
            {
                // Cast to CBaseMonster to check monster-specific properties.
                CBaseMonster@ pMonster = cast<CBaseMonster@>(pMinion);
                
                // Only regenerate if the monster is alive (not in a dying state).
                if(pMonster !is null && pMonster.pev.deadflag == DEAD_NO && pMinion.pev.health > 0)
                {
                    // Ensure max_health is properly set.
                    pMinion.pev.max_health = GetScaledHealth(m_hMinions[i].type);

                    // Get scaled regen based on skill level.
                    float regenAmount = GetMinionRegen(); // This already scales with level.
                    float flHealAmount = pMinion.pev.max_health * regenAmount; // Apply scaled regen.

                    if(pMinion.pev.health < pMinion.pev.max_health)
                    {
                        pMinion.pev.health = Math.min(pMinion.pev.health + flHealAmount, pMinion.pev.max_health); // Add health.
                    }
                }
            }
        }
    }
    
    void ApplyMinionGlow(CBaseEntity@ pMinion, CBasePlayer@ pPlayer, int minionType = 0)
    {
        if(pMinion is null)
            return;
            
        // Apply the glowing effect.
        pMinion.pev.renderfx = kRenderFxGlowShell; // Effect.
        pMinion.pev.rendermode = kRenderNormal; // Render mode.
        pMinion.pev.renderamt = 5; // Shell thickness.
        pMinion.pev.rendercolor = GetMinionGlowColor(pPlayer, ROBO_GLOW_COLORS[minionType]);
    }
    
    void PruneMinions()
    {
        int newReservePool = 0;
        for(int i = int(m_hMinions.length()) - 1; i >= 0; i--)
        {
            CBaseEntity@ pMinion = m_hMinions[i].hMinion.GetEntity();
            if(pMinion is null || !pMinion.IsAlive() || pMinion.pev.health <= 0)
            {
                m_hMinions.removeAt(i);
                continue;
            }

            int minionType = m_hMinions[i].type;
            if(minionType >= 0 && uint(minionType) < MINION_COSTS.length())
                newReservePool += MINION_COSTS[minionType];
            }
        
        m_iReservePool = newReservePool;
    }

    // Called when a minion deals damage to an enemy. Take damage dealt, then heal nearby players based on lifesteal percentage.
    void ProcessMinionLifesteal(CBasePlayer@ pPlayer, CBaseEntity@ pMinion, float flDamageDealt)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || flDamageDealt <= 0.0f)
            return;

        float healAmount = flDamageDealt * GetLifestealPercent();
        if(healAmount <= 0.0f)
            return;

        if(pMinion !is null && pMinion.IsAlive() && pMinion.pev.health < pMinion.pev.max_health)
        {
            float minionHealAmount = healAmount * m_flSelfHealMult; // Also heal the attacking minion for a fraction.
            pMinion.pev.health = Math.min(pMinion.pev.health + minionHealAmount, pMinion.pev.max_health);
        }

        // Find all players within the radius.
        Vector searchOrigin = pPlayer.pev.origin;
        CBaseEntity@ pEntity = null;
        while((@pEntity = g_EntityFuncs.FindEntityInSphere(pEntity, searchOrigin, 1440, "player", "classname")) !is null)
        {
            CBasePlayer@ pRecipient = cast<CBasePlayer@>(pEntity);
            if(pRecipient is null || !pRecipient.IsConnected() || !pRecipient.IsAlive() || pRecipient.pev.health >= pRecipient.pev.max_health)
                continue;

            // Set minimum heal amount.
            float minHeal = 0.25f;

            // Ensure minimum heal amount.
            if (healAmount < minHeal)
                healAmount = minHeal;

            // Heal the player, do not exceed max.
            pRecipient.pev.health = Math.min(pRecipient.pev.health + healAmount, pRecipient.pev.max_health);

            // Play healing effects on the recipient.
            Vector pos = pRecipient.pev.origin;
            Vector mins = pos - Vector(16, 16, 0);
            Vector maxs = pos + Vector(16, 16, 64);
            NetworkMessage healeffect(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
            healeffect.WriteByte(TE_BUBBLES);
            healeffect.WriteCoord(mins.x);
            healeffect.WriteCoord(mins.y);
            healeffect.WriteCoord(mins.z);
            healeffect.WriteCoord(maxs.x);
            healeffect.WriteCoord(maxs.y);
            healeffect.WriteCoord(maxs.z);
            healeffect.WriteCoord(80.0f);
            healeffect.WriteShort(GetModelIndex(strHealAuraEffectSprite));
            healeffect.WriteByte(1); // Count.
            healeffect.WriteCoord(6.0f); // Speed.
            healeffect.End();
        }
    }

    void TeleportMinions(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        if(m_hMinions.length() == 0)
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "No Robots to teleport!\n");
            return;
        }

        Vector playerPos = pPlayer.pev.origin;
        Vector spawnForward, spawnRight, spawnUp;
        float radius = 60.0f;
        float angleStep = (180.0f / m_hMinions.length());

        for(uint i = 0; i < m_hMinions.length(); i++)
        {
            CBaseEntity@ pMinion = m_hMinions[i].hMinion.GetEntity();
            if(pMinion !is null)
            {
                float angle = angleStep * i;
                g_EngineFuncs.AngleVectors(Vector(0, angle, 0), spawnForward, spawnRight, spawnUp);
                Vector offset = spawnForward * radius;
                pMinion.pev.origin = playerPos + offset;
                pMinion.pev.angles = pPlayer.pev.angles;
            }
        }

        g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_STATIC, strRobogruntSoundBeam, 1.0f, ATTN_NORM);
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Robots teleported!\n");
    }
}

class MinionMenu 
{
    private CTextMenu@ m_pMenu;
    private MinionData@ m_pOwner;
    
    MinionMenu(MinionData@ owner) 
    {
        @m_pOwner = owner;
    }
    
    void ShowRobotMinionMenu(CBasePlayer@ pPlayer) 
    {
        if(pPlayer is null) return;
        
        @m_pMenu = CTextMenu(TextMenuPlayerSlotCallback(this.MenuCallback));
        m_pMenu.SetTitle("[Robot Control Menu]\n");
        
        // Add minion deployment options.
        for(uint i = 0; i < ROBO_NAMES.length(); i++) 
        {
            m_pMenu.AddItem("Deploy " + ROBO_NAMES[i] + " (Need: " + MINION_COSTS[i] + ")\n", any(i));
        }

        // Add support options. Each has its own menu ID and its own create function.
        m_pMenu.AddItem("Fabricate " + SUPPORT_NAMES[SUPPORT_MEDKIT] + " (Cost: " + SUPPORT_COSTS[SUPPORT_MEDKIT] + ")\n", any(MENU_CREATE_MEDKIT));
        m_pMenu.AddItem("Fabricate " + SUPPORT_NAMES[SUPPORT_BATTERY] + " (Cost: " + SUPPORT_COSTS[SUPPORT_BATTERY] + ")\n", any(MENU_CREATE_BATTERY));
        m_pMenu.AddItem("Fabricate " + SUPPORT_NAMES[SUPPORT_AMMO] + " (Cost: " + SUPPORT_COSTS[SUPPORT_AMMO] + ")\n", any(MENU_CREATE_AMMO));

        // Add management options if we have minions.
        if(m_pOwner.GetMinionCount() > 0 || m_pOwner.GetReservePool() > 0) 
        {
            m_pMenu.AddItem("Teleport All\n", any(99));
            m_pMenu.AddItem("Destroy All\n", any(98));
        }
        
        m_pMenu.Register();
        m_pMenu.Open(0, 0, pPlayer);
    }
    
    private void MenuCallback(CTextMenu@ menu, CBasePlayer@ pPlayer, int page, const CTextMenuItem@ item) 
    {
        if(item !is null && pPlayer !is null) 
        {
            int choice;
            item.m_pUserData.retrieve(choice);
            
            if(choice == 98) 
            {
                // Destroy all minions.
                m_pOwner.DestroyAllMinions(pPlayer);
            }
            else if(choice == 99)
            {
                // Teleport existing minions.
                m_pOwner.TeleportMinions(pPlayer);
            }
            else if(choice >= 0 && uint(choice) < ROBO_NAMES.length())
            {
                // Spawn new minion with selected weapon.
                m_pOwner.SpawnSpecificMinion(pPlayer, choice);
            }
            else if(choice == MENU_CREATE_MEDKIT)
            {
                m_pOwner.CreateMedkit(pPlayer);
            }
            else if(choice == MENU_CREATE_BATTERY) 
            { 
                m_pOwner.CreateBattery(pPlayer); 
            }
            else if(choice == MENU_CREATE_AMMO) 
            { 
                m_pOwner.CreateAmmoBox(pPlayer); 
            }
        }
    }
}

void UpdateRobomancers()
{   
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            
            // Initialize MinionData if it doesn't exist.
            if(!g_PlayerMinions.exists(steamID))
            {
                MinionData data;
                @g_PlayerMinions[steamID] = data;
            }

            MinionData@ Minion = cast<MinionData@>(g_PlayerMinions[steamID]);
            if(Minion !is null)
            {
                // Reset stale minions once on map load or plugin reload.
                if(!Minion.IsInitialized())
                {
                    Minion.Reset();
                    Minion.SetInitialized();
                }
                
                // Check if player switched away from Engineer.
                if(g_PlayerRPGData.exists(steamID))
                {
                    PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                    if(data !is null)
                    {
                        if(data.GetCurrentClass() != PlayerClass::CLASS_ROBOMANCER)
                        {
                            // Player is not Engineer, destroy active minions or clear references.
                            if(Minion.IsActive() || Minion.GetReservePool() > 0)
                            {
                                //g_Game.AlertMessage(at_console, "CARPG: Player " + steamID + " is not Robomancer, clearing minions\n");
                                Minion.DestroyAllMinions(pPlayer);
                                continue;  // Skip rest of updates.
                            }
                        }
                        else if(!Minion.HasStats())
                        {
                            // Update stats for Robomancer.
                            Minion.Initialize(data.GetCurrentClassStats());
                        }
                    }
                }
                
                // Make sure resource limits are enforced.
                Minion.PruneMinions();
                float roboMax = Minion.GetAbilityMax();
                if(roboMax > 0.0f && Minion.GetReservePool() > roboMax)
                {
                    // Over the limit, destroy minions until we're within limits.
                    Minion.DestroyAllMinions(pPlayer);
                }

                Minion.MinionRegen(); // Minion Regeneration.
                Minion.RechargeAbility(); // Recharge minion points.

                // Always update scaling values for stats menu.
                Minion.GetScaledHealth();
                Minion.GetScaledDamage();

                // Normal update for active minions.
                Minion.RobotUpdate(pPlayer);
                Minion.ProcessAura();
            }
        }
    }
}

// Highest Robomancer aura reduction covering a player. Auras from different minions never stack.
float GetRoboAuraDamageReduction(CBasePlayer@ pPlayer)
{
    float best = 0.0f;
    for(int i = 1; i <= g_Engine.maxClients; ++i)
    {
        CBasePlayer@ pOwner = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pOwner is null || !pOwner.IsConnected())
            continue;

        string ownerID = g_EngineFuncs.GetPlayerAuthId(pOwner.edict());
        if(!g_PlayerMinions.exists(ownerID) || !g_PlayerRPGData.exists(ownerID))
            continue;

        PlayerData@ ownerData = cast<PlayerData@>(g_PlayerRPGData[ownerID]);
        MinionData@ minions = cast<MinionData@>(g_PlayerMinions[ownerID]);
        if(ownerData is null || minions is null || ownerData.GetCurrentClass() != PlayerClass::CLASS_ROBOMANCER)
            continue;

        float reduction = minions.GetDamageReduction();
        if(reduction > best && minions.IsInAura(pPlayer))
            best = reduction;
    }
    return best;
}