dictionary g_PlayerDragonsBreath;

class DamageOverTime
{
    EHandle hTarget;
    EHandle hOwner;
    float flDamage;
    float flInterval;
    float flNextTick;
    float flTicksRemaining;
}

array<DamageOverTime@> g_DragonsBreathBurns;
string strDragonsBreathActivateSound = "weapons/reload3.wav";
string strDragonsBreathImpactSound = "weapons/explode3.wav"; // Explosion sound.
string strDragonsBreathFireSound = "bullchicken/bc_acid2.wav"; // Fire DoT sound.
string strDragonsBreathFireSprite = "sprites/fire.spr"; // Fire effect.

// Damage multipliers per ammo type for Dragons Breath.
float GetDragonsBreathAmmoMultiplier(const string& in ammoName)
{
    if (ammoName == "9mm")              return 1.0f;
    if (ammoName == "357")              return 1.0f;
    if (ammoName == "buckshot")         return 1.00f; // Per pellet.
    if (ammoName == "556")              return 1.00f;
    if (ammoName == "bolts")            return 1.00f;
    //if (ammoName == "762")            return 2.00f;
    if (ammoName == "m40a1")            return 1.00f;
    if (ammoName == "uranium")          return 1.00f;
    if (ammoName == "rockets")          return 1.00f;
    if (ammoName == "sporeclip")        return 1.00f;
    if (ammoName == "ARgrenades")       return 1.00f;
    if (ammoName == "shock charges")    return 1.00f;
    if (ammoName == "Hornets")          return 1.00f;
    if (ammoName == "Hand Grenade")     return 1.00f;
    if (ammoName == "Trip Mine")        return 1.00f;
    if (ammoName == "Satchel Charge")   return 1.00f;
    return 1.0f; // Default multiplier if ammo type not found.
}

// Cost multipliers per ammo type for Dragons Breath activation.
float GetDragonsBreathAmmoCostMultiplier(const string& in ammoName)
{
    if (ammoName == "9mm")              return 1.0f;
    if (ammoName == "357")              return 2.0f;
    if (ammoName == "buckshot")         return 6.0f; // One per pellet.
    if (ammoName == "556")              return 1.0f;
    if (ammoName == "bolts")            return 5.0f;
    //if (ammoName == "762")            return 2.0f;
    if (ammoName == "m40a1")            return 2.0f;
    if (ammoName == "uranium")          return 2.0f;
    if (ammoName == "rockets")          return 10.0f;
    if (ammoName == "sporeclip")        return 10.0f;
    if (ammoName == "ARgrenades")       return 10.0f;
    if (ammoName == "shock charges")    return 2.0f;
    if (ammoName == "Hornets")          return 2.0f;
    if (ammoName == "Hand Grenade")     return 10.0f;
    if (ammoName == "Trip Mine")        return 10.0f;
    if (ammoName == "Satchel Charge")   return 10.0f;
    return 1.0f; // Default cost multiplier if ammo type not found.
}

class DragonsBreathData
{
    // Ability.
    private float m_flAbilityMax = 100.0f; // Max ability charge.
    private float m_flAbilityCostPerActivation = 100.0f; // Amount of charge to use per activation (Filling rounds). Should match max for single activation only.
    private float m_flAbilityRechargeTime = 120.0f; // Seconds to fully recharge ability.
    private float m_flDragonsBreathExplosionDamageBase = 0.05f; // Percentage of weapon damage as added Radius damage.
    private float m_flDragonsBreathFireDamageBase = 0.15f; // Percentage of weapon damage as Fire damage per tick damage.
    private float m_flDragonsBreathFireTicks = 5.0f; // Duration of fire damage DoT for Dragons Breath.
    private float m_flDragonsBreathFireInterval = 0.50f; // Interval in seconds between DoT ticks.
    private float m_flDragonsBreathRadius = 25.0f * 16; // Radius of fire damage DoT for Dragons Breath.

    // Ammo pool.
    private int m_iDragonsBreathPoolBase = 30.0f; // Base max ammo pool for Dragons Breath.
    private float m_flRoundsFillPercentage = 100.0f; // Percentage of max ammo pool to fill per activation.
    private float m_flRoundsInPool = 0.0f; // Used to store rounds currently in pool.

    // Timers.
    private float m_flAbilityCharge = 0.0f; // Used to store current ability charge.
    private float m_flLastToggleTime = 0.0f; // Used for last toggle time.
    private float m_flToggleCooldown = 0.10f; // Used to delay toggling to prevent spam.
    private EHandle m_hLastProjectile; // Last projectile that consumed a round, so one projectile only costs one round.
    private float m_flLastProjectileTime = 0.0f;
    private string m_strCurrentAmmoName = ""; // Ammo type of the held weapon.
    private ClassStats@ m_pStats = null;

    void UpdateAmmoFromWeapon(CBasePlayer@ pPlayer) // Update ammo name from player's active weapon for HUD display.
    {
        if(pPlayer is null) return;
        CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pPlayer.m_hActiveItem.GetEntity());
        if(pWeapon is null) return;
        int ammoType = pWeapon.PrimaryAmmoIndex();
        if(ammoType != -1)
            m_strCurrentAmmoName = GetAmmoName(ammoType);
    }

    // Called from MonsterTakeDamage when the player damages an enemy. Rounds are only spent and effects only applied here.
    void ProcOnDamage(CBasePlayer@ pPlayer, CBaseEntity@ pVictim, CBaseEntity@ pInflictor, float flDamage, int bitsDamageType)
    {
        // Our own radius and fire damage is DMG_BURN, which also prevents recursion.
        if(pPlayer is null || pVictim is null || flDamage <= 0.0f || (bitsDamageType & (DMG_BURN)) != 0 || g_bMedicAcidTick)
            return;

        CBasePlayerWeapon@ pActiveWeapon = cast<CBasePlayerWeapon@>(pPlayer.m_hActiveItem.GetEntity());
        if(pActiveWeapon is null || IsNonFirearmWeapon(pActiveWeapon))
            return;

        UpdateAmmoFromWeapon(pPlayer);

        // Anything that isn't the player or a weapon dealing the damage is a projectile (rocket, grenade, bolt etc).
        bool bProjectile = pInflictor !is null && pInflictor.entindex() != pPlayer.entindex() && cast<CBasePlayerWeapon@>(pInflictor) is null;
        bool bSameProjectile = bProjectile && m_hLastProjectile.GetEntity() is pInflictor && g_Engine.time - m_flLastProjectileTime < 0.1f;

        if(!bSameProjectile)
        {
            if(!HasRounds())
                return;

            ConsumeRound();
            if(bProjectile)
            {
                m_hLastProjectile = EHandle(pInflictor);
                m_flLastProjectileTime = g_Engine.time;
            }
            else
                m_hLastProjectile = EHandle();
        }

        ApplyDragonsBreath(pPlayer, pVictim.Center(), flDamage);
    }

    bool HasStats() { return m_pStats !is null; }
    bool HasRounds() { return m_flRoundsInPool > 0; }
    float GetRounds() { return m_flRoundsInPool; }
    float GetAbilityCost() { return m_flAbilityCostPerActivation; }
    float GetPerShotCost() { return GetDragonsBreathAmmoCostMultiplier(m_strCurrentAmmoName); }
    void ResetRounds()
    {
        m_flRoundsInPool = 0;
        m_flLastToggleTime = 0.0f; // g_Engine.time restarts on a new map, stale timestamps would block the toggle.
        m_flLastProjectileTime = 0.0f;
        m_hLastProjectile = EHandle();
    }
    void Initialize(ClassStats@ stats) { @m_pStats = stats; }
    float GetAbilityCharge() { return m_flAbilityCharge; }
    float GetAbilityMax() { return m_flAbilityMax; }
    void FillAbilityCharge() { m_flAbilityCharge = GetAbilityMax(); }

    float GetScaledAbilityRecharge()
    {
        if (m_pStats is null)
            return SKILL_BASIC_ABILITYRECHARGE; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_ABILITYRECHARGE);
        float rechargeBonus = SKILL_BASIC_ABILITYRECHARGE * skillLevel; // Bonus ability recharge speed based on skill level.

        return rechargeBonus + 1.0f;
    }

    void RechargeAbility()
    {
        if (m_flAbilityCharge >= m_flAbilityMax)
            return;

        float rechargeRate = m_flAbilityMax / m_flAbilityRechargeTime * GetScaledAbilityRecharge();
        m_flAbilityCharge += rechargeRate * flSchedulerInterval;
        if (m_flAbilityCharge > m_flAbilityMax)
            m_flAbilityCharge = m_flAbilityMax;
    }

    void Update(CBasePlayer@ pPlayer)
    {
        RechargeAbility();
    }

    float GetScaledExplosionDamagePercent()
    {
        float skillLevel = 0.0f;
        if(m_pStats !is null)
            skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_FIREBUG_EXPLOSIVEDAMAGE);

        return m_flDragonsBreathExplosionDamageBase * (1.0f + SKILL_FIREBUG_EXPLOSIVEDAMAGE * skillLevel);
    }

    float GetScaledExplosionDamage(float flDirectDamage)
    {
        return flDirectDamage * GetScaledExplosionDamagePercent() * GetDragonsBreathAmmoMultiplier(m_strCurrentAmmoName);
    }

    float GetScaledFireDamagePercent()
    {
        float skillLevel = 0.0f;
        if(m_pStats !is null)
            skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_FIREBUG_FIREDAMAGE);

        float fireDamagePercent = m_flDragonsBreathFireDamageBase * (1.0f +SKILL_FIREBUG_FIREDAMAGE * skillLevel);
        return fireDamagePercent;
    }

    float GetScaledFireDamage(float flDirectDamage)
    {
        return flDirectDamage * GetScaledFireDamagePercent();
    }

    float GetScaledFireDuration() // Calculate scaled fire duration.
    {
        if(m_pStats is null)
            return m_flDragonsBreathFireTicks / m_flDragonsBreathFireInterval; // Return base duration if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_FIREBUG_FIREDURATION);
        float modifier = 1.0f + (SKILL_FIREBUG_FIREDURATION * skillLevel);
        float baseDuration = m_flDragonsBreathFireTicks / m_flDragonsBreathFireInterval;

        return baseDuration * modifier;
    }

    float GetFireInterval() { return m_flDragonsBreathFireInterval; } // Get fire DoT tick interval.

    float GetFireRadius() { return m_flDragonsBreathRadius; } // Get fire DoT radius.

    float GetAmmoRefillPercent() { return m_flRoundsFillPercentage; } // Get refill percentage.

    int GetAmmoPerPack() // Calculate number of rounds to add per pack.
    {
        if(m_pStats is null)
            return m_iDragonsBreathPoolBase; // If no stats, return base.

        int maxRounds = GetMaxRounds();
        int roundsToAdd = int(maxRounds * (m_flRoundsFillPercentage / 100));
        return Math.max(1, roundsToAdd); // Always return at least 1 round.
    }

    // Apply one blast and ignite each eligible enemy in its radius.
    void ApplyDragonsBreath(CBasePlayer@ pPlayer, Vector impactPoint, float flDirectDamage)
    {
        if(pPlayer is null)
            return;

        g_WeaponFuncs.RadiusDamage(
            impactPoint,
            pPlayer.pev,
            pPlayer.pev,
            GetScaledExplosionDamage(flDirectDamage),
            GetFireRadius(),
            CLASS_PLAYER,
            DMG_BURN
        );

        NetworkMessage msgFireArea(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, impactPoint);
            msgFireArea.WriteByte(TE_SPRITETRAIL);
            msgFireArea.WriteCoord(impactPoint.x);
            msgFireArea.WriteCoord(impactPoint.y);
            msgFireArea.WriteCoord(impactPoint.z);
            msgFireArea.WriteCoord(impactPoint.x);
            msgFireArea.WriteCoord(impactPoint.y);
            msgFireArea.WriteCoord(impactPoint.z);
            msgFireArea.WriteShort(GetModelIndex(strDragonsBreathFireSprite));
            msgFireArea.WriteByte(8); // Count
            msgFireArea.WriteByte(1); // Life in 0.1's.
            msgFireArea.WriteByte(3); // Scale in 0.1's.
            msgFireArea.WriteByte(50); // Velocity along vector in 10's.
            msgFireArea.WriteByte(25); // Random velocity in 10's.
        msgFireArea.End();

        ApplyDragonsBreathFire(pPlayer, impactPoint, flDirectDamage);
    }

    // Apply a single tracked burn to each enemy in the area.
    void ApplyDragonsBreathFire(CBasePlayer@ pPlayer, Vector impactPoint, float flDirectDamage)
    {
        if(pPlayer is null)
            return;

        float fireDamage = GetScaledFireDamage(flDirectDamage);
        float fireInterval = GetFireInterval();
        if(fireDamage <= 0.0f || fireInterval <= 0.0f)
            return;

        float fireTicks = GetScaledFireDuration() / fireInterval;
        if(fireTicks <= 0.0f)
            return;

        float fireRadius = GetFireRadius();
        CBaseEntity@ pEntity = null;
        while((@pEntity = g_EntityFuncs.FindEntityInSphere(pEntity, impactPoint, fireRadius + 256.0f, "*", "classname")) !is null)
        {
            CBaseMonster@ pMonster = cast<CBaseMonster@>(pEntity);
            if(pMonster is null || !pMonster.IsAlive() || pMonster.IRelationship(pPlayer) == R_AL)
                continue;

            Vector targetMins = pMonster.pev.origin + pMonster.pev.mins;
            Vector targetMaxs = pMonster.pev.origin + pMonster.pev.maxs;
            Vector closestPoint;
            closestPoint.x = Math.max(targetMins.x, Math.min(targetMaxs.x, impactPoint.x));
            closestPoint.y = Math.max(targetMins.y, Math.min(targetMaxs.y, impactPoint.y));
            closestPoint.z = Math.max(targetMins.z, Math.min(targetMaxs.z, impactPoint.z));
            if((closestPoint - impactPoint).Length() > fireRadius)
                continue;

            if(StartDragonsBreathBurn(pMonster, pPlayer, fireDamage, fireInterval, fireTicks))
                ShowDragonsBreathBurn(pMonster);
        }
    }

    float GetFreeRoundsChance()
    {
        if(m_pStats is null)
            return 0.0f;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_FIREBUG_FREEROUNDS);
        return Math.clamp(0.0f, 1.0f, SKILL_FIREBUG_FREEROUNDS * skillLevel);
    }

    void ConsumeRound() 
    { 
        if(Math.RandomFloat(0.0f, 1.0f) < GetFreeRoundsChance())
            return; // Free round, nothing consumed from the pool.

        m_flRoundsInPool = Math.max(0.0f, m_flRoundsInPool - 1.0f * GetPerShotCost()); // Consume rounds based on ammo type cost multiplier.
    }

    int GetMaxRounds()
    {
        if(m_pStats is null)
            return m_iDragonsBreathPoolBase;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_FIREBUG_AMMOPOOL);
        float skillPower = SKILL_FIREBUG_AMMOPOOL;
        float modifier = m_iDragonsBreathPoolBase * (1.0f + skillPower * skillLevel); // Ammo pool size increase based on skill level.

        return int(modifier);
    }

    void ActivateDragonsBreath(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        float currentTime = g_Engine.time;
        if(currentTime - m_flLastToggleTime < m_flToggleCooldown)
            return;

        if(m_flRoundsInPool >= GetMaxRounds())
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Dragon's Breath Rounds full!\n");
            return;
        }

        float abilityCost = GetAbilityCost();
        if(m_flAbilityCharge < abilityCost)
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Need " + abilityCost + " Charge!\n");
            return;
        }

        int roundsToAdd = GetAmmoPerPack();
        
        int oldRoundsInPool = int(m_flRoundsInPool);
        m_flRoundsInPool = Math.min(m_flRoundsInPool + roundsToAdd, float(GetMaxRounds()));
        int actualAdded = int(m_flRoundsInPool) - oldRoundsInPool;

        m_flAbilityCharge = Math.max(0.0f, m_flAbilityCharge - abilityCost); // Deduct ability cost.

        g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_STATIC, strDragonsBreathActivateSound, 1.0f, ATTN_NORM, 0, PITCH_NORM);
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "+" + actualAdded + " Dragon's Breath Rounds\n");

        m_flLastToggleTime = 0.0f;
    }

}

void UpdateFirebugs()
{
    UpdateDragonsBreathBurns();

    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer is null || !pPlayer.IsConnected())
            continue;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(!g_PlayerRPGData.exists(steamID))
            continue;

        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data is null || data.GetCurrentClass() != PlayerClass::CLASS_FIREBUG)
            continue;

        if(!g_PlayerDragonsBreath.exists(steamID))
        {
            DragonsBreathData db;
            db.Initialize(data.GetCurrentClassStats());
            @g_PlayerDragonsBreath[steamID] = db;
        }

        DragonsBreathData@ db = cast<DragonsBreathData@>(g_PlayerDragonsBreath[steamID]);
        if(db !is null)
            db.Update(pPlayer);
    }
}

bool StartDragonsBreathBurn(CBaseEntity@ pTarget, CBasePlayer@ pOwner, float flDamage, float flInterval, float flTicks)
{
    return StartDamageOverTime(g_DragonsBreathBurns, pTarget, pOwner, flDamage, flInterval, flTicks);
}

bool StartDamageOverTime(array<DamageOverTime@>& inout effects, CBaseEntity@ pTarget, CBasePlayer@ pOwner, float flDamage, float flInterval, float flTicks)
{
    if(pTarget is null || pOwner is null || flDamage <= 0.0f || flInterval <= 0.0f || flTicks <= 0.0f)
        return false;

    for(int i = int(effects.length()) - 1; i >= 0; i--)
    {
        DamageOverTime@ burn = effects[i];
        CBaseEntity@ existingTarget = burn.hTarget.GetEntity();
        if(existingTarget is null || !existingTarget.IsAlive() || burn.flTicksRemaining <= 0.0f)
        {
            effects.removeAt(i);
            continue;
        }

        if(existingTarget is pTarget)
        {
            if(flDamage > burn.flDamage)
            {
                burn.flDamage = flDamage;
                burn.hOwner = EHandle(pOwner); // Credit the stronger hit's owner.
            }

            burn.flTicksRemaining = flTicks;
            burn.flNextTick = g_Engine.time + burn.flInterval * Math.min(1.0f, flTicks);
            return true;
        }
    }

    DamageOverTime@ burn = DamageOverTime();
    burn.hTarget = EHandle(pTarget);
    burn.hOwner = EHandle(pOwner);
    burn.flDamage = flDamage;
    burn.flInterval = flInterval;
    burn.flNextTick = g_Engine.time + flInterval * Math.min(1.0f, flTicks);
    burn.flTicksRemaining = flTicks;
    effects.insertLast(burn);
    return true;
}

void ShowDragonsBreathBurn(CBaseEntity@ pTarget)
{
    if(pTarget is null)
        return;

    Vector burnPoint = pTarget.Center();
    NetworkMessage msgFireArea(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, burnPoint);
        msgFireArea.WriteByte(TE_SPRITETRAIL);
        msgFireArea.WriteCoord(burnPoint.x);
        msgFireArea.WriteCoord(burnPoint.y);
        msgFireArea.WriteCoord(burnPoint.z);
        msgFireArea.WriteCoord(burnPoint.x);
        msgFireArea.WriteCoord(burnPoint.y);
        msgFireArea.WriteCoord(burnPoint.z);
        msgFireArea.WriteShort(GetModelIndex(strDragonsBreathFireSprite));
        msgFireArea.WriteByte(3); // Count
        msgFireArea.WriteByte(1); // Life in 0.1's.
        msgFireArea.WriteByte(2); // Scale in 0.1's.
        msgFireArea.WriteByte(30); // Velocity along vector in 10's.
        msgFireArea.WriteByte(15); // Random velocity in 10's.
    msgFireArea.End();

    g_SoundSystem.PlaySound(pTarget.edict(), CHAN_STATIC, strDragonsBreathFireSound, 0.6f, ATTN_NORM, 0, PITCH_NORM + Math.RandomLong(-5, 5));
}

void UpdateDragonsBreathBurns()
{
    UpdateDamageOverTime(g_DragonsBreathBurns, DMG_BURN);
}

void UpdateDamageOverTime(array<DamageOverTime@>& inout effects, int damageType)
{
    float currentTime = g_Engine.time;
    CBaseEntity@ pWorld = g_EntityFuncs.Instance(0);

    for(int i = int(effects.length()) - 1; i >= 0; i--)
    {
        DamageOverTime@ burn = effects[i];
        CBaseEntity@ pTarget = burn.hTarget.GetEntity();
        CBaseEntity@ pOwner = burn.hOwner.GetEntity();
        CBaseMonster@ pMonster = cast<CBaseMonster@>(pTarget);

        if(pMonster is null || !pMonster.IsAlive() || burn.flTicksRemaining <= 0.0f)
        {
            effects.removeAt(i);
            continue;
        }

        if(currentTime < burn.flNextTick)
            continue;

        if(pOwner !is null && pMonster.IRelationship(pOwner) == R_AL)
        {
            effects.removeAt(i);
            continue;
        }

        CBaseEntity@ attacker = pOwner is null ? pWorld : pOwner;
        if(attacker !is null)
        {
            bool wasMedicAcidTick = g_bMedicAcidTick;
            if(damageType == DMG_ACID)
                g_bMedicAcidTick = true;
            pMonster.TakeDamage(attacker.pev, attacker.pev, burn.flDamage * Math.min(1.0f, burn.flTicksRemaining), damageType);
            g_bMedicAcidTick = wasMedicAcidTick;
            if(damageType == DMG_ACID)
                ShowMedicAcid(pMonster);
            else
                ShowDragonsBreathBurn(pMonster);
        }

        burn.flTicksRemaining -= Math.min(1.0f, burn.flTicksRemaining);
        if(burn.flTicksRemaining <= 0.0f)
            effects.removeAt(i);
        else
            burn.flNextTick = currentTime + burn.flInterval * Math.min(1.0f, burn.flTicksRemaining);
    }
}

// Melee weapons have no primary ammo index (-1) and the medkit uses health ammo, so Dragon's Breath ignores both.
bool IsNonFirearmWeapon(CBasePlayerWeapon@ pWeapon)
{
    if(pWeapon is null)
        return true;

    int ammoIdx = pWeapon.PrimaryAmmoIndex();
    if(ammoIdx < 0)
        return true;

    int healthIdx = g_PlayerFuncs.GetAmmoIndex("health");
    return healthIdx >= 0 && ammoIdx == healthIdx;
}

// Helper function to get ammo name from index.
string GetAmmoName(int ammoType)
{
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("9mm"))           return "9mm";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("357"))           return "357";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("buckshot"))      return "buckshot";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("556"))           return "556";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("bolts"))         return "bolts";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("rockets"))       return "rockets";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("uranium"))       return "uranium";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("m40a1"))         return "m40a1";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("sporeclip"))     return "sporeclip";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("ARgrenades"))    return "ARgrenades";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("shock charges")) return "shock charges";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("Hornets"))       return "Hornets";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("Hand Grenade"))  return "Hand Grenade";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("Trip Mine"))     return "Trip Mine";
    if(ammoType == g_PlayerFuncs.GetAmmoIndex("Satchel Charge")) return "Satchel Charge";
    return "";
}