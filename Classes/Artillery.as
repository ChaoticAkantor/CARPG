// Sounds and sprites.
string strMortarStrikeTargetSound = "buttons/button7.wav";
string strMortarStrikeLaunchSound = "weapons/mortar.wav";
string strMortarStrikeAirSound = "weapons/mortar.wav";
string strMortarStrikeFailSound = "buttons/button2.wav";
string strMortarStrikeTargetSprite = "sprites/laserbeam.spr";

dictionary g_PlayerMortarStrikes;

class MortarStrike
{
    Vector vecTarget; // Target position of the strike.
    float flImpactTime = 0.0f; // Time the mortar lands, 0 once it has landed.
    float flAirSoundTime = 0.0f; // Time the incoming sound plays, 0 once played.
    float flNextClusterTime = 0.0f; // Time the next cluster explodes.
    int iClustersRemaining = 0; // Clusters still waiting to explode.
}

class MortarStrikeData
{   
    // Mortar ability.
    private float m_flMortarStrikeDelay = 3.0f; // Delay before the mortar hits.
    private float m_flAbilityMax = 1.0f; // Maximum ability charge.
    private float m_flAbilityCost = 1.0f; // Amount of charge to use per mortar strike.
    private float m_flAbilityRechargeTime = 30.0f; // Time in seconds to fully recharge from empty.
    private float m_flMortarStrikeBaseDamage = 40.0f; // Base damage of each mortar.
    private float m_flMortarStrikeRange = 250.0f * 16.0f; // Max range of the mortar targeting location.
    private float m_flMortarStrikeRadius = 50.0f * 16.0f; // Radius of the mortar explosion

    // Cluster skill.
    int m_iMortarStrikeClusterAmount = 3; // Base number of clusters per strike.
    float m_flMortarStrikeClusterDamage = 0.10f; // Base damage of mortar to use for each cluster explosion.
    float m_flMortarStrikeClusterRadius = 1.00f; // % of base radius for each cluster explosion.
    float m_flMortarStrikeClusterDisperseRadius = 15.0f * 16.0f; // Dispersion radius for clusters.

    // Incendiary skill.
    float m_flMortarStrikeIncendiaryDamage = 0.10f; // Base fraction of explosion hit damage per fire tick.
    float m_flMortarStrikeIncendiaryDuration = 10.0f; // Duration of the incendiary effect.
    float m_flMortarStrikeIncendiaryInterval = 0.5f; // Interval between incendiary damage ticks.
    private bool m_bMortarExplosionActive = false; // Identifies mortar damage in the synchronous damage hook.

    // Timers.
    private float m_flCooldown = 0.8f; // Cooldown time between mortar uses.
    private float m_flAbilityCharge = 0.0f; // Used to track ability charge.
    private float m_flLastUseTime = 0.0f; // Tracks the last time the mortar was used.
    private float m_flMortarStrikeAirSoundLead = m_flMortarStrikeDelay; // How long before impact the incoming sound plays.
    private float m_flMortarStrikeClusterInterval = 0.15f; // Time between each cluster explosion.
    private array<MortarStrike@> m_Strikes; // Strikes in flight, several can be active at once.

    private ClassStats@ m_pStats = null;
    bool HasStats() { return m_pStats !is null; }
    float GetAbilityCharge() { return m_flAbilityCharge; }
    float GetAbilityMax() { return m_flAbilityMax * GetScaledMortarCharges(); }
    float GetAbilityCost() { return m_flAbilityCost; }
    void FillAbilityCharge() { m_flAbilityCharge = GetAbilityMax(); }

    void CancelStrike()
    {
        m_Strikes.resize(0);
        m_flLastUseTime = 0.0f; // g_Engine.time restarts on a new map, a stale timestamp would keep the cooldown stuck.
    }
    
    void SetStats(ClassStats@ stats) 
    { 
        @m_pStats = stats; 
    }
    
    void Initialize(ClassStats@ stats)
    {
        @m_pStats = stats;
    }

    float GetScaledAbilityRecharge()
    {
        if (m_pStats is null)
            return 1.0f; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_ABILITYRECHARGE);
        float rechargeBonus = SKILL_BASIC_ABILITYRECHARGE * skillLevel; // Bonus ability recharge speed based on skill level.

        return rechargeBonus + 1.0f;
    }

    float GetScaledMortarDamage()
    {
        if (m_pStats is null)
            return m_flMortarStrikeBaseDamage; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_MORTARDAMAGE);
        return m_flMortarStrikeBaseDamage * (1.0f + SKILL_ARTILLERY_MORTARDAMAGE * skillLevel);
    }

    float GetScaledClusterDamage()
    {
        float baseDamage = GetScaledMortarDamage() * m_flMortarStrikeClusterDamage; // Cluster damage is a portion of the mortar damage.
        if (m_pStats is null)
            return baseDamage; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_MORTARCLUSTERDAMAGE);
        return baseDamage * (1.0f + SKILL_ARTILLERY_MORTARCLUSTERDAMAGE * skillLevel);
    }

    float GetScaledIncendiaryDamagePercent()
    {
        if(m_pStats is null || m_pStats.GetSkillLevel(SkillID::SKILL_ARTILLERY_INCIDIARYDAMAGE) <= 0)
            return 0.0f;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_INCIDIARYDAMAGE);
        return m_flMortarStrikeIncendiaryDamage * (1.0f + SKILL_ARTILLERY_INCIDIARYDAMAGE * skillLevel);
    }

    float GetScaledIncendiaryDamage()
    {
        return GetScaledMortarDamage() * GetScaledIncendiaryDamagePercent();
    }

    void ApplyIncendiaryDamage(CBasePlayer@ pPlayer, CBaseEntity@ pVictim, float damage)
    {
        if(!m_bMortarExplosionActive || pPlayer is null || damage <= 0.0f || m_flMortarStrikeIncendiaryInterval <= 0.0f)
            return;

        CBaseMonster@ pMonster = cast<CBaseMonster@>(pVictim);
        if(pMonster is null || !pMonster.IsAlive() || pMonster.IRelationship(pPlayer) == R_AL)
            return;

        float fireDamage = damage * GetScaledIncendiaryDamagePercent();
        float fireTicks = m_flMortarStrikeIncendiaryDuration / m_flMortarStrikeIncendiaryInterval;
        if(StartDragonsBreathBurn(pMonster, pPlayer, fireDamage, m_flMortarStrikeIncendiaryInterval, fireTicks))
            ShowDragonsBreathBurn(pMonster);
    }

    float GetMortarIncendiaryDuration() { return m_flMortarStrikeIncendiaryDuration; }
    float GetMortarIncendiaryInterval() { return m_flMortarStrikeIncendiaryInterval; }

    float GetScaledMortarRadius()
    {
        if (m_pStats is null)
            return m_flMortarStrikeRadius; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_MORTARRADIUS);
        return m_flMortarStrikeRadius * (1.0f + SKILL_ARTILLERY_MORTARRADIUS * skillLevel);
    }

    float GetClusterRadius()
    {
        return GetScaledMortarRadius() * m_flMortarStrikeClusterRadius;
    }

    int GetScaledClusterCount()
    {
        if(m_pStats is null)
            return m_iMortarStrikeClusterAmount;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_MORTARCLUSTER);
        return int(m_iMortarStrikeClusterAmount * (1.0f + SKILL_ARTILLERY_MORTARCLUSTER * skillLevel));
    }

    float GetScaledMortarCharges() // Used to increase number of ability uses (ability max).
    {
        if(m_pStats is null)
            return 1.0f; // Default if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ARTILLERY_MORTARCHARGES);
        float skillPower = SKILL_ARTILLERY_MORTARCHARGES;
        float modifier = 1.0f + (skillPower * skillLevel);

        return modifier;
    }

    void RechargeAbility()
    {   
        float maxCharge = GetAbilityMax(); // Includes bonus charges from skills.
        if (m_flAbilityCharge >= maxCharge)
            return;

        // Rate is per base charge, so extra max charges take proportionally longer to fill.
        float rechargeRate = m_flAbilityMax / m_flAbilityRechargeTime * GetScaledAbilityRecharge();
        m_flAbilityCharge += rechargeRate * flSchedulerInterval;
        if (m_flAbilityCharge > maxCharge)
            m_flAbilityCharge = maxCharge;
    }

    void Update(CBasePlayer@ pPlayer)
    {
        RechargeAbility();
        UpdateStrikes(pPlayer);
    }

    private void UpdateStrikes(CBasePlayer@ pPlayer)
    {
        float currentTime = g_Engine.time;

        for(int i = int(m_Strikes.length()) - 1; i >= 0; i--)
        {
            MortarStrike@ strike = m_Strikes[i];

            if(strike.flImpactTime > 0.0f)
            {
                if(strike.flAirSoundTime > 0.0f && currentTime >= strike.flAirSoundTime)
                {
                    strike.flAirSoundTime = 0.0f;
                    g_SoundSystem.PlaySound(pPlayer.edict(), CHAN_STATIC, strMortarStrikeAirSound, 0.8, ATTN_NORM, 0, PITCH_NORM);
                }

                if(currentTime >= strike.flImpactTime)
                {
                    strike.flImpactTime = 0.0f;
                    CreateExplosion(strike.vecTarget, pPlayer, GetScaledMortarDamage(), GetScaledMortarRadius());

                    strike.iClustersRemaining = GetScaledClusterCount();
                    strike.flNextClusterTime = currentTime + m_flMortarStrikeClusterInterval;
                    if(strike.iClustersRemaining <= 0)
                        m_Strikes.removeAt(i);
                }
                continue;
            }

            if(currentTime >= strike.flNextClusterTime)
            {
                CreateClusterExplosion(pPlayer, strike.vecTarget);
                --strike.iClustersRemaining;
                strike.flNextClusterTime = currentTime + m_flMortarStrikeClusterInterval;
                if(strike.iClustersRemaining <= 0)
                    m_Strikes.removeAt(i);
            }
        }
    }

    bool IsOnCooldown()
    {
        float currentTime = g_Engine.time;
        if(currentTime - m_flLastUseTime < m_flCooldown)
        {
            return true;
        }
        return false;
    }

    void LaunchMortar(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        if(IsOnCooldown())
            return;

        float abilityCost = GetAbilityCost();
        if(m_flAbilityCharge < abilityCost)
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Need " + abilityCost + " Charge!\n");
            g_SoundSystem.PlaySound(pPlayer.edict(), CHAN_STATIC, strMortarStrikeFailSound, 0.8, ATTN_NORM, 0, PITCH_NORM);
            return;
        }
        
        // Get player's view target.
        TraceResult tr;
        Vector vecSrc = pPlayer.EyePosition();
        Math.MakeVectors(pPlayer.pev.v_angle);
        Vector vecEnd = vecSrc + g_Engine.v_forward * m_flMortarStrikeRange;
        
        g_Utility.TraceLine(vecSrc, vecEnd, dont_ignore_monsters, pPlayer.edict(), tr);
        
        CBaseEntity@ pTarget = tr.pHit !is null ? g_EntityFuncs.Instance(tr.pHit) : null;
        bool bMonsterTarget = pTarget !is null && !pTarget.IsPlayer() && cast<CBaseMonster@>(pTarget) !is null;

        // Allow targeting the floor or a monster.
        if(tr.pHit !is null && tr.flFraction < 1.0 && (tr.vecPlaneNormal.z >= 0.7 || bMonsterTarget))
        {
            m_flAbilityCharge = Math.max(0.0f, m_flAbilityCharge - abilityCost); // Deduct ability cost.
            
            // Start cooldown.
            m_flLastUseTime = g_Engine.time;
            
            // Create target marker and effects.
            CreateTargetMarker(tr.vecEndPos);

            // Play mortar set and charge sound.
            g_SoundSystem.PlaySound(pPlayer.edict(), CHAN_ITEM, strMortarStrikeTargetSound, 0.8, ATTN_NORM, 0, PITCH_NORM);
        
            // Start the strike timers, handled in Update.
            MortarStrike@ strike = MortarStrike();
            strike.vecTarget = tr.vecEndPos;
            strike.flImpactTime = g_Engine.time + m_flMortarStrikeDelay;
            strike.flAirSoundTime = strike.flImpactTime - m_flMortarStrikeAirSoundLead;
            m_Strikes.insertLast(strike);
            
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Mortar strike incoming!\n");
        }
        else
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Invalid target location!\n");
            g_SoundSystem.PlaySound(pPlayer.edict(), CHAN_STATIC, strMortarStrikeFailSound, 0.8, ATTN_NORM, 0, PITCH_NORM);
        }
    }

    private void CreateTargetMarker(Vector position)
    {
        NetworkMessage targetMsg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, position);
            targetMsg.WriteByte(TE_BEAMCYLINDER);
            targetMsg.WriteCoord(position.x);
            targetMsg.WriteCoord(position.y);
            targetMsg.WriteCoord(position.z);
            targetMsg.WriteCoord(position.x);
            targetMsg.WriteCoord(position.y);
            targetMsg.WriteCoord(position.z + 32.0);
            targetMsg.WriteShort(GetModelIndex(strMortarStrikeTargetSprite));
            targetMsg.WriteByte(0); // Starting frame.
            targetMsg.WriteByte(0); // Frame rate.
            targetMsg.WriteByte(int(m_flMortarStrikeDelay * 10.0)); // Life.
            targetMsg.WriteByte(32); // Width.
            targetMsg.WriteByte(0); // Noise (no effect). 
            targetMsg.WriteByte(255); // R
            targetMsg.WriteByte(0); // G
            targetMsg.WriteByte(0); // B
            targetMsg.WriteByte(128); // Brightness.
            targetMsg.WriteByte(0); // Scroll speed (no effect).
        targetMsg.End();
    }

    private void CreateClusterExplosion(CBasePlayer@ pAttacker, const Vector& in vecTarget)
    {
        // Only clusters scatter, the main mortar always hits the target.
        float angle = Math.RandomFloat(0, Math.PI * 2);
        float dist = Math.RandomFloat(0.0f, m_flMortarStrikeClusterDisperseRadius);

        // Trace outward from just above the target so walls stop the scatter instead of letting it go out of bounds.
        Vector vecStart = vecTarget + Vector(0, 0, 32);
        Vector vecScatter = vecStart + Vector(cos(angle) * dist, sin(angle) * dist, 0);
        TraceResult tr;
        g_Utility.TraceLine(vecStart, vecScatter, ignore_monsters, null, tr);
        if(tr.flFraction < 1.0)
            vecScatter = tr.vecEndPos + tr.vecPlaneNormal * 16.0f; // Push off the wall so the explosion isn't inside it.

        // Trace down to place the explosion on the ground, otherwise it detonates at target height.
        Vector explosionPos = Vector(vecScatter.x, vecScatter.y, vecTarget.z);
        g_Utility.TraceLine(vecScatter, vecScatter + Vector(0, 0, -64), ignore_monsters, null, tr);
        if(tr.flFraction < 1.0)
            explosionPos = tr.vecEndPos;

        CreateExplosion(explosionPos, pAttacker, GetScaledClusterDamage(), GetClusterRadius());
    }

    private void CreateExplosion(Vector position, CBasePlayer@ pAttacker, float damage, float radius)
    {
        m_bMortarExplosionActive = true;
        g_WeaponFuncs.RadiusDamage(
            position,
            pAttacker.pev,
            pAttacker.pev,
            damage,
            radius,
            CLASS_PLAYER,
            DMG_BLAST
        );
        m_bMortarExplosionActive = false;

        // Visual only, damage is dealt above. The API's radius is 2.5x its magnitude, clamped to keep the sprite scale valid.
        int min = 10; // Min to scale.
        int max = 150; // Max to scale.
        int magnitude = int(radius / 2.5f);

        if(magnitude < min)
            magnitude = min;
        else if(magnitude > max)
            magnitude = max;

        g_EntityFuncs.CreateExplosion(
            position, // Position of the explosion.
            Vector(0, 0, 0), // Angles of the explosion.
            pAttacker.edict(), // Owner of the explosion.
            magnitude, // Magnitude, controls the visual size.
            false // Don't deal damage.
        );
    }
}

void UpdateMortarStrikes()
{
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
        if(data is null || data.GetCurrentClass() != PlayerClass::CLASS_ARTILLERY)
            continue;

        if(!g_PlayerMortarStrikes.exists(steamID))
            continue;

        MortarStrikeData@ mortar = cast<MortarStrikeData@>(g_PlayerMortarStrikes[steamID]);
        if(mortar !is null)
            mortar.Update(pPlayer);
    }
}