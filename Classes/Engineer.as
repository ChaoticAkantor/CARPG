string strSentryCreate = "weapons/mine_deploy.wav";
string strSentryRecall = "turret/tu_die.wav";

// Sentry Models.
string strSentryModel = "models/sentry.mdl";
string strSentryGibs = "models/computergibs.mdl";

// Sentry Sounds.
string strSentryFire = "weapons/hks_hl3.wav";
string strSentryPing = "turret/tu_ping.wav";
string strSentryActive = "turret/tu_active2.wav";
string strSentryDie = "turret/tu_die3.wav";
string strSentryDeploy = "turret/tu_deploy.wav";
string strSentrySpinUp = "turret/tu_spinup.wav";
string strSentrySpinDown = "turret/tu_spindown.wav";
string strSentrySearch = "turret/tu_search.wav";
string strSentryAlert = "turret/tu_alert.wav";

const Vector ELEMENT_COLOR = Vector(130, 200, 255); // R G B.

const float SENTRY_HULL_MODIFIER = 0.5f; // Multiplier for the native sentry hull.

string FormatSentrySecondsForHud(float t)
{
    t = Math.max(0.0f, t);
    int tenthsTotal = int(t * 10.0f + 0.5f);
    int whole = tenthsTotal / 10;
    int frac = tenthsTotal % 10;
    return "" + whole + "." + frac + "s";
}

dictionary g_PlayerSentries;

class SentryData
{
    // Sentry.
    private EHandle m_hSentry;
    private EHandle m_hSentry2; // Second sentry, from the Second Sentry skill.
    private float m_flSecondSentryBaseDamage = 0.50f; // Second sentry percent of first sentry's base damage.
    private bool m_bActive = false;
    private float m_flAbilityMax = 250.0f; // Base max duration.
    private float m_flAbilityRechargeTime = 15.0f; // Seconds to fully recharge from empty.
    private float m_flBaseHealth = 10000.0; // Base health of the sentry. Must be very high for it to be able to survive most encounters. Is now fixed and no longer scales.
    private float m_flSelfHealModifier = 2.0f; // Sentry self-healing multiplier.
    private float m_flHealRadius = 50.0f * 16.0f; // Sentry heal radius (ft converted to units).
    private float m_flAbilityDrain = 1.0f; // Ability drain per interval.
    private float m_flDrainInterval = 0.1f; // Ability drain interval in seconds.
    private float m_flRecallEnergyCost = 0.30f; // Ability percentage cost to recall.

    // Rocket Class Skill.
    private float m_flBaseRocketInterval = 60.0f; // Base interval between rocket shots. Reduced by skill.

    // Timers.
    private float m_flAbilityCharge = 0.0f;
    private float m_flNextDrain = 0.0f;
    private float m_flLastToggleTime = 0.0f;
    private float m_flToggleCooldown = 1.0f;
    private float m_flNextHeal = 0.0f;
    private float m_flHealInterval = 1.0f; // Interval between each heal tick.
    private float m_flNextVisualUpdate = 0.0f;
    private float m_flVisualUpdateInterval = 1.0f; // Time between visual updates. Same as heal rate.
    private float m_flCurrentRocketCooldown = 0.0f;
    private float m_flSecondRocketCooldown = 0.0f;
    private Vector m_vAuraColor = Vector(0, 255, 0); // Green color for healing.

    private ClassStats@ m_pStats = null;

    ClassStats@ GetStats() { return m_pStats; }
    void Initialize(ClassStats@ stats) { @m_pStats = stats; }
    bool HasStats() { return m_pStats !is null; }
    float GetAbilityCharge() { return m_flAbilityCharge; }
    float GetAbilityMax() { return GetScaledSentryDuration(); }
    void FillAbilityCharge() { m_flAbilityCharge = GetAbilityMax(); }

    float GetDeactivateCost() { return m_flRecallEnergyCost * GetScaledSentryDuration(); }

    bool IsActive() 
    { 
        // First check if we think we're active.
        if(!m_bActive)
            return false;
        
        // Check if the handle is valid.
        if(!m_hSentry.IsValid())
        {
            // Reset active state if handle is invalid.
            m_bActive = false;
            m_hSentry = null;
            return false;
        }
            
        // Then verify sentry exists and is alive.
        CBaseEntity@ pSentry = m_hSentry.GetEntity();
        if(pSentry is null || !pSentry.IsAlive())
        {
            // Reset active state if sentry doesn't exist or is dead.
            m_bActive = false;
            m_hSentry = null;
            return false;
        }

        return true;
    }

    float GetScaledAbilityRecharge()
    {
        if (m_pStats is null)
            return SKILL_BASIC_ABILITYRECHARGE; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_ABILITYRECHARGE);
        float rechargeBonus = SKILL_BASIC_ABILITYRECHARGE * skillLevel; // Bonus ability recharge speed based on skill level.

        return rechargeBonus + 1.0f;
    }

    float GetScaledSentryDuration() // Calculate scaled sentry duration.
    {
        if(m_pStats is null)
            return m_flAbilityMax; // Return base duration if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_SENTRYDURATION);
        float skillPower = SKILL_ENGINEER_SENTRYDURATION;
        float modifier = 1.0f + (skillLevel * skillPower); // Fire duration increase scales from skill level.

        return modifier * m_flAbilityMax; // Total duration is modified base duration.
    }

    float GetScaledDamage() // Damage scaling is applied through MonsterTakeDamage.
    {
        if(m_pStats is null)
            return 1.0f; // Restore to default, but is always null when we have no minions.

        float sentryScaledDamage = 1.0f; // Default multiplier, must be 1.0f to not alter base damage.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_SENTRYDAMAGE);
        float skillPower = SKILL_ENGINEER_SENTRYDAMAGE;
        float modifier = 1.0f + (skillPower * skillLevel); // This is just adding to the default modifier of 1.0.

        return modifier;
    }

    float GetScaledHealAmount()
    {
        if(m_pStats is null)
            return 0.0f; // Return default if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_MINIHEALAURA);
        float skillPower = SKILL_ENGINEER_MINIHEALAURA;
        float modifier = skillPower * skillLevel;

        return modifier;
    }

    float GetScaledAnimationSpeed()
    {
        if(m_pStats is null)
            return 1.0f; // Return default if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_SENTRYSPEED);
        float skillPower = SKILL_ENGINEER_SENTRYSPEED;
        float modifier = 1.0f + (skillPower * skillLevel);

        return modifier;
    }

    float GetRocketInterval()
    {
        if(m_pStats is null)
            return m_flBaseRocketInterval;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_ROCKETS);
        float interval = m_flBaseRocketInterval * Math.max(0.05f, 1.0f - (SKILL_ENGINEER_ROCKETS * skillLevel));

        return Math.max(m_flBaseRocketInterval * 0.05f, interval);
    }

    string GetRocketCooldownDisplay()
    {
        if(m_flCurrentRocketCooldown > 0.0f)
            return "[Rockets: " + FormatSentrySecondsForHud(m_flCurrentRocketCooldown) + "]";

        return "[Rockets: Ready]";
    }

    void RocketTimerTick()
    {
        m_flCurrentRocketCooldown = Math.max(0.0f, m_flCurrentRocketCooldown - flSchedulerInterval);
        m_flSecondRocketCooldown = Math.max(0.0f, m_flSecondRocketCooldown - flSchedulerInterval);
    }

    CBaseEntity@ GetSentryEntity()
    {
        return m_hSentry.GetEntity();
    }

    void ToggleSentry(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        float currentTime = g_Engine.time;
        if(currentTime - m_flLastToggleTime < m_flToggleCooldown)
            return;

        if(m_bActive)
        {
            // With the second sentry skill, activating again places a second sentry before recalling.
            if(CanPlaceSecondSentry())
            {
                CBaseEntity@ pSecond = CreateSentry(pPlayer);
                if(pSecond !is null)
                {
                    m_hSentry2 = EHandle(pSecond);
                    m_flLastToggleTime = currentTime;
                    g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_WEAPON, strSentryCreate, 1.0f, ATTN_NORM);
                    g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Second Sentry Deployed!\n");
                }
                return;
            }

            DestroySentry(pPlayer);
            return;
        }

        // Check ability charge requirements for deployment.
        if(m_flAbilityCharge < GetDeactivateCost())
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Need " + formatFloat(m_flRecallEnergyCost * 100.0f, "f", 0, 2) + "%% Charge!");
            return;
        }

        SpawnSentry(pPlayer);
        m_flLastToggleTime = 0.0f;
    }

    void ApplyMinionGlow(CBaseEntity@ pMinion, CBasePlayer@ pPlayer)
    {
        if(pMinion is null)
            return;

        // Apply the glowing effect.
        pMinion.pev.renderfx = kRenderFxGlowShell;
        pMinion.pev.rendermode = kRenderNormal;
        pMinion.pev.renderamt = 1;
        pMinion.pev.rendercolor = GetMinionGlowColor(pPlayer, Vector(0, 255, 150)); // Default Light Green.
    }

    private void SpawnSentry(CBasePlayer@ pPlayer)
    {
        CBaseEntity@ pSentry = CreateSentry(pPlayer);
        if(pSentry !is null)
        {
            m_hSentry = EHandle(pSentry);

            g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_WEAPON, strSentryCreate, 1.0f, ATTN_NORM);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Sentry Deployed!\n");

            m_bActive = true;
            m_flNextDrain = 0.0f;
            m_flNextHeal = 0.0f;
            m_flNextVisualUpdate = 0.0f;
        }
    }

    // Creates a sentry in front of the player. Returns null if there is no valid space to place it.
    private CBaseEntity@ CreateSentry(CBasePlayer@ pPlayer)
    {
        Vector vecSrc = pPlayer.GetGunPosition();
        Vector spawnForward, spawnRight, spawnUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, spawnForward, spawnRight, spawnUp);
        
        Vector vecTarget = vecSrc + (spawnForward * 64);
        vecTarget.z -= 32;

        // Pull the placement point back if a wall is in the way.
        TraceResult trWall;
        g_Utility.TraceLine(vecSrc, vecTarget, ignore_monsters, pPlayer.edict(), trWall);
        if(trWall.flFraction < 1.0f)
            vecTarget = trWall.vecEndPos - (spawnForward * 16.0f);

        vecSrc = vecTarget;
        
        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = Vector(0, pPlayer.pev.angles.y, 0).ToString();
        keys["targetname"] = "_sentry_" + pPlayer.entindex();
        keys["displayname"] = string(pPlayer.pev.netname) + "'s Sentry";
        keys["health"] = string(m_flBaseHealth); // Base health.
        keys["scale"] = "1"; // Size of the sentry.
        keys["friendly"] = "1"; // Force friendly.
        keys["spawnflags"] = "16384"; // 16384 No Dyn Collision, 32 (ACTIVE).
        keys["is_player_ally"] = "1"; // Force ally with player.

        CBaseEntity@ pSentry = g_EntityFuncs.CreateEntity("monster_sentry", keys, true);
        if(pSentry !is null)
        {
            ApplyMinionGlow(pSentry, pPlayer); // Apply glow effect before dispatch.

            g_EntityFuncs.DispatchSpawn(pSentry.edict()); // Dispatch the spawn.

            g_EntityFuncs.SetSize(pSentry.pev, pSentry.pev.mins * SENTRY_HULL_MODIFIER, pSentry.pev.maxs * SENTRY_HULL_MODIFIER);
            g_EntityFuncs.SetOrigin(pSentry, pSentry.pev.origin); // Refresh entity origin.

            // Sentry won't wake unless touched or damaged, regardless of spawnflags. Gently encourage it :P.
            pSentry.TakeDamage(pPlayer.pev, pPlayer.pev, 0.0f, DMG_GENERIC);
        }
        return pSentry;
    }

    // The second sentry can be placed while the first is active, if the skill is learned.
    bool CanPlaceSecondSentry()
    {
        return m_bActive && !IsSecondActive() && m_pStats !is null
            && m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_SECONDSENTRY) > 0;
    }

    bool IsSecondActive()
    {
        CBaseEntity@ pSecond = m_hSentry2.GetEntity();
        return pSecond !is null && pSecond.IsAlive();
    }

    bool IsSecondSentry(CBaseEntity@ pEntity)
    {
        return pEntity !is null && m_hSentry2.IsValid() && m_hSentry2.GetEntity() is pEntity;
    }

    // Damage multiplier of the second sentry relative to the first: 50% at level 1, +10% per extra level.
    float GetSecondSentryDamageScale()
    {
        if(m_pStats is null)
            return m_flSecondSentryBaseDamage;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_ENGINEER_SECONDSENTRY);
        return m_flSecondSentryBaseDamage + Math.max(0.0f, skillLevel - 1.0f) * SKILL_ENGINEER_SECONDSENTRY;
    }

    private void RemoveSecondSentry()
    {
        CBaseEntity@ pSecond = m_hSentry2.GetEntity();
        if(pSecond !is null)
            g_EntityFuncs.Remove(pSecond);
        m_hSentry2 = null;
    }

    void DestroySentry(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
        {
            // Just handle the cleanup
            if(m_hSentry.IsValid())
            {
                CBaseEntity@ pSentry = m_hSentry.GetEntity();
                if(pSentry !is null)
                {
                    g_EntityFuncs.Remove(pSentry);
                }
            }
            
            // Always ensure we reset the state.
            RemoveSecondSentry();
            m_bActive = false;
            m_hSentry = null;
            return;
        }
        
        if(!m_bActive)
        {
            RemoveSecondSentry();
            m_bActive = false;
            m_hSentry = null;
            return;
        }

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());

        CBaseEntity@ pSentry = m_hSentry.GetEntity();
        if(pSentry !is null)
        {
            // Handle different destroy conditions.
            if(pSentry.pev.health <= 0)
            {
                // Remove all energy if killed by damage.
                m_flAbilityCharge = 0.0f;
                g_EntityFuncs.Remove(pSentry);
                g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Sentry Destroyed!\n");
            }
            else
            {
                // Manual destruction - apply recall cost.
                m_flAbilityCharge = Math.max(0.0f, m_flAbilityCharge - GetDeactivateCost());

                g_EntityFuncs.Remove(pSentry); // Remove the sentry entity.
                g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Sentry Recalled!\n");
                g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_WEAPON, strSentryRecall, 1.0f, ATTN_NORM);
            }
        }

        // Always ensure we reset the state properly.
        RemoveSecondSentry();
        m_bActive = false;
        m_hSentry = null;
    }
    
    // Reset function to clean up any active sentries.
    void Reset()
    {   
        // Find the player using the same method as other abilities.
        CBasePlayer@ pPlayer = null;
        
        if(m_pStats !is null)
        {
            // Find the player via stats.
            for(int i = 1; i <= g_Engine.maxClients; i++)
            {
                CBasePlayer@ tempPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
                if(tempPlayer !is null && tempPlayer.IsConnected())
                {
                    string steamID = g_EngineFuncs.GetPlayerAuthId(tempPlayer.edict());
                    if(g_PlayerRPGData.exists(steamID))
                    {
                        PlayerData@ playerData = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                        if(playerData !is null && playerData.GetCurrentClassStats() is m_pStats)
                        {
                            @pPlayer = tempPlayer;
                            break;
                        }
                    }
                }
            }
        }
        
        // Try to find player from sentry owner if available.
        if(pPlayer is null && m_hSentry.IsValid())
        {
            CBaseEntity@ pSentry = m_hSentry.GetEntity();
            if(pSentry !is null && pSentry.pev.owner !is null)
            {
                @pPlayer = cast<CBasePlayer@>(g_EntityFuncs.Instance(pSentry.pev.owner));
            }
        }
        
        if(pPlayer !is null)
        {
            DestroySentry(pPlayer);
        }
        else
        {
            // If we can't find the player, just remove the sentry directly.
            if(m_hSentry.IsValid())
            {
                CBaseEntity@ pSentry = m_hSentry.GetEntity();
                if(pSentry !is null)
                {
                    g_EntityFuncs.Remove(pSentry);
                }
            }
            
            // Always ensure we reset the active state and clear the handle.
            RemoveSecondSentry();
            m_bActive = false;
            m_hSentry = null;
        }
    }

    void RechargeAbility()
    {
        if (m_flAbilityCharge >= GetScaledSentryDuration())
            return;

        float rechargeRate = GetScaledSentryDuration() / m_flAbilityRechargeTime * GetScaledAbilityRecharge();
        m_flAbilityCharge += rechargeRate * flSchedulerInterval;
        
        if (m_flAbilityCharge > GetScaledSentryDuration()) // If it goes over the max, readjust it.
            m_flAbilityCharge = GetScaledSentryDuration();
    }

    void FireRockets(CBaseEntity@ pSentry, bool bSecond)
    {
        if(pSentry is null || m_pStats is null)
            return;

        if(m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_ROCKETS) <= 0)
            return;

        if((bSecond ? m_flSecondRocketCooldown : m_flCurrentRocketCooldown) > 0.0f)
            return;

        CBaseMonster@ pMonster = cast<CBaseMonster@>(pSentry);
        if(pMonster is null || !pMonster.m_hEnemy.IsValid())
            return;

        CBaseEntity@ pTarget = pMonster.m_hEnemy.GetEntity();
        if(pTarget is null || !pTarget.IsAlive())
            return;

        Vector vecSrc = pSentry.pev.origin + Vector(0, 0, 32);
        Vector vecTarget = pTarget.Center();
        Vector vecDirection = (vecTarget - vecSrc).Normalize();
        Vector vecAngles = Math.VecToAngles(vecDirection);

        dictionary keys;
        keys["origin"] = vecSrc.ToString();
        keys["angles"] = vecAngles.ToString();

        CBaseEntity@ pRocket = g_EntityFuncs.CreateEntity("rpg_rocket", keys, true);
        if(pRocket is null)
            return;

        @pRocket.pev.owner = pSentry.edict();
        g_EntityFuncs.DispatchSpawn(pRocket.edict());
        pRocket.pev.velocity = vecDirection * 1000.0f;
        pRocket.pev.angles = vecAngles;
        if(bSecond)
            m_flSecondRocketCooldown = GetRocketInterval();
        else
            m_flCurrentRocketCooldown = GetRocketInterval();
    }

    void Update(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;

        CBaseEntity@ pExistingSentry = m_hSentry.GetEntity();

        if(!m_bActive)
        {
            // Recharge whilst sentry is not deployed.
            RechargeAbility();
            return;
        }

        CBaseEntity@ pSentry = m_hSentry.GetEntity();
        if(pSentry is null || !pSentry.IsAlive())
        {
            // Ensure we properly reset state if sentry is invalid.
            DestroySentry(pPlayer);
            return;
        }

        float currentTime = g_Engine.time;

        FireRockets(pSentry, false);
        SentryHeal(pSentry, IsSecondActive() ? m_hSentry2.GetEntity() : null);
        UpdateVisualEffect(pPlayer);
        UpdateSecondSentry(pPlayer);
        if(m_hSentry2.IsValid())
            FireRockets(m_hSentry2.GetEntity(), true);

        // Handle energy drain.
        // Also catch g_Engine.time going backwards (map restart), which would otherwise stall the drain.
        if(currentTime >= m_flNextDrain || m_flNextDrain > currentTime + m_flDrainInterval)
        {
            m_flNextDrain = currentTime + m_flDrainInterval;

            float drainAmount = GetEnergyDrain();
            if(m_flAbilityCharge > 0.0f)
            {
                m_flAbilityCharge -= Math.min(drainAmount, m_flAbilityCharge);

                if(m_flAbilityCharge <= 0.0f)
                {
                    DestroySentry(pPlayer);
                    return;
                }
            }

            // Handle frag transfer.
            if(pSentry.pev.frags > 0)
            {
                // Transfer frags to player.
                pPlayer.pev.frags += pSentry.pev.frags;
                pSentry.pev.frags = 0;
            }

            // Cast monster and check monster is not null.
            CBaseMonster@ pMonster = cast<CBaseMonster@>(pExistingSentry);
            if(pMonster !is null)
            {
                // Set some values after casting incase they override.
                pMonster.pev.framerate = GetScaledAnimationSpeed(); // Animation speed modifier, make them far more useful.
                pMonster.m_flFieldOfView = -1.0; // Max their field of view.
            }
        }
    }

    private void UpdateSecondSentry(CBasePlayer@ pPlayer)
    {
        if(!m_hSentry2.IsValid())
            return;

        CBaseEntity@ pSecond = m_hSentry2.GetEntity();
        if(pSecond is null || !pSecond.IsAlive() || m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_SECONDSENTRY) <= 0)
        {
            RemoveSecondSentry();
            return;
        }

        ApplyMinionGlow(pSecond, pPlayer);

        if(pSecond.pev.frags > 0)
        {
            pPlayer.pev.frags += pSecond.pev.frags;
            pSecond.pev.frags = 0;
        }

        CBaseMonster@ pMonster = cast<CBaseMonster@>(pSecond);
        if(pMonster !is null)
        {
            pMonster.pev.framerate = GetScaledAnimationSpeed();
            pMonster.m_flFieldOfView = -1.0;
        }
    }

    private void SentryHeal(CBaseEntity@ pSentry, CBaseEntity@ pSecond)
    {
        if(m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_MINIHEALAURA) <= 0)
            return;

        float currentTime = g_Engine.time;
        if(currentTime < m_flNextHeal)
            return;
            
        m_flNextHeal = currentTime + m_flHealInterval;
        float healAmount = 0.0f;

        // Each sentry includes itself when healing.
        HealSentrySelf(pSentry);
        if(pSecond !is null)
            HealSentrySelf(pSecond);

        for(int i = 1; i <= g_Engine.maxClients; i++)
        {
            CBasePlayer@ pTarget = g_PlayerFuncs.FindPlayerByIndex(i);
            if(pTarget !is null && pTarget.IsConnected() && pTarget.IsAlive())
            {
                // Overlapping auras do not stack, players are healed once per pulse.
                bool inRange = (pTarget.pev.origin - pSentry.pev.origin).Length() <= m_flHealRadius
                    || (pSecond !is null && (pTarget.pev.origin - pSecond.pev.origin).Length() <= m_flHealRadius);
                if(inRange)
                {
                    if(pTarget.pev.health < pTarget.pev.max_health)
                    {
                        float healthMaxPercent = pTarget.pev.max_health / 100.0f; // Calculate target's max health as percentage.
                        healAmount = GetScaledHealAmount() * healthMaxPercent; // Calculate heal amount based on target's max health and scaling.
                        pTarget.pev.health = Math.min(pTarget.pev.health + healAmount, pTarget.pev.max_health);
                    }

                    ApplyHealEffect(pTarget); // Do regen effect on players.
                }
            }
        }
    }

    private void HealSentrySelf(CBaseEntity@ pSentry)
    {
        if(pSentry.pev.health < pSentry.pev.max_health)
        {
            // Sentry self-healing is modified.
            float healthMaxPercent = pSentry.pev.max_health / 100.0f; // Calculate senty's max health as percentage.
            float healAmount = GetScaledHealAmount() * healthMaxPercent; // Calculate heal amount based on sentry's max health and scaling.
            pSentry.pev.health = Math.min(pSentry.pev.health + (healAmount * m_flSelfHealModifier), pSentry.pev.max_health);
        }

        ApplyHealEffect(pSentry); // Do regen effect on sentry.
    }

    private void ApplyHealEffect(CBaseEntity@ target)
    {
        if(target is null)
            return;

        if(m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_MINIHEALAURA) <= 0)
            return;

        Vector pos = target.pev.origin;
        Vector mins = pos - Vector(16, 16, 0);
        Vector maxs = pos + Vector(16, 16, 64);

        // Bubbles Effect.
        NetworkMessage aura2msg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
            aura2msg.WriteByte(TE_BUBBLES);
            aura2msg.WriteCoord(mins.x);
            aura2msg.WriteCoord(mins.y);
            aura2msg.WriteCoord(mins.z);
            aura2msg.WriteCoord(maxs.x);
            aura2msg.WriteCoord(maxs.y);
            aura2msg.WriteCoord(maxs.z);
            aura2msg.WriteCoord(80.0f); // Height of the bubble effect.
            aura2msg.WriteShort(GetModelIndex(strHealAuraEffectSprite));
            aura2msg.WriteByte(3); // Count.
            aura2msg.WriteCoord(6.0f); // Speed.
            aura2msg.End();
    }

    private void UpdateVisualEffect(CBasePlayer@ pPlayer)
    {
        if (!m_bActive || pPlayer is null)
            return;
            
        float currentTime = g_Engine.time;
        if(currentTime < m_flNextVisualUpdate)
            return;

        CBaseEntity@ pSentry = m_hSentry.GetEntity();
        if(pSentry is null)
            return;
        
        m_flNextVisualUpdate = currentTime + m_flVisualUpdateInterval;

        // Ensure glow effect is maintained.
        ApplyMinionGlow(pSentry, pPlayer);

        if(m_pStats.GetSkillLevel(SkillID::SKILL_ENGINEER_MINIHEALAURA) <= 0)
            return;

        DrawAuraEffects(pSentry);
        if(IsSecondActive())
            DrawAuraEffects(m_hSentry2.GetEntity());
    }

    private void DrawAuraEffects(CBaseEntity@ pSentry)
    {
        Vector pos = pSentry.pev.origin;
        Vector mins = pos - Vector(16, 16, 0);
        Vector maxs = pos + Vector(16, 16, 64);
            
        // Aura Beam Cylinder Effect.
        NetworkMessage auramsg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
            auramsg.WriteByte(TE_BEAMCYLINDER);
            auramsg.WriteCoord(pos.x);
            auramsg.WriteCoord(pos.y);
            auramsg.WriteCoord(pos.z);
            auramsg.WriteCoord(pos.x);
            auramsg.WriteCoord(pos.y);
            auramsg.WriteCoord(pos.z + m_flHealRadius); // Height.
            auramsg.WriteShort(GetModelIndex(strHealAuraSprite));
            auramsg.WriteByte(0); // Starting frame.
            auramsg.WriteByte(0); // Frame rate (no effect).
            auramsg.WriteByte(uint8(m_flHealInterval * 10)); // Life * 0.1s (make life match duration).
            auramsg.WriteByte(32); // Width.
            auramsg.WriteByte(0); // Noise.
            auramsg.WriteByte(int(m_vAuraColor.x));
            auramsg.WriteByte(int(m_vAuraColor.y));
            auramsg.WriteByte(int(m_vAuraColor.z));
            auramsg.WriteByte(128); // Brightness.
            auramsg.WriteByte(0); // Scroll speed (no effect).
            auramsg.End();

        // Health Bubbles Effect.
        NetworkMessage aura2msg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
            aura2msg.WriteByte(TE_BUBBLES);
            aura2msg.WriteCoord(mins.x);
            aura2msg.WriteCoord(mins.y);
            aura2msg.WriteCoord(mins.z);
            aura2msg.WriteCoord(maxs.x);
            aura2msg.WriteCoord(maxs.y);
            aura2msg.WriteCoord(maxs.z);
            aura2msg.WriteCoord(80.0f); // Height of the bubble effect.
            aura2msg.WriteShort(GetModelIndex(strHealAuraEffectSprite));
            aura2msg.WriteByte(18); // Count.
            aura2msg.WriteCoord(6.0f); // Speed.
            aura2msg.End();
    }

    float GetHealRadius()
    {
        if(!HasStats() || m_pStats is null)
            return m_flHealRadius;

        float radius = m_flHealRadius;

        return radius;
    }

    float GetEnergyDrain()
    {
        if(!HasStats() || m_pStats is null)
            return m_flAbilityDrain;

        float abilityDrain = m_flAbilityDrain;

        return abilityDrain;
    }
}

void UpdateEngineers()
{   
    for(int i = 1; i <= g_Engine.maxClients; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            
            if(!g_PlayerSentries.exists(steamID))
            {
                SentryData data;
                @g_PlayerSentries[steamID] = data;
            }

            SentryData@ sentry = cast<SentryData@>(g_PlayerSentries[steamID]);
            if(sentry !is null)
            {
                sentry.RocketTimerTick();

                // Check for invalid entity references first.
                if(sentry.IsActive())
                {
                    // The IsActive() call will reset m_bActive if the sentry is invalid.
                    if(!sentry.IsActive())
                    {
                        sentry.Reset();
                    }
                }
                
                // Check if player switched class
                if(g_PlayerRPGData.exists(steamID))
                {
                    PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                    if(data !is null)
                    {
                        if(data.GetCurrentClass() != PlayerClass::CLASS_ENGINEER)
                        {
                            // Player is no longer Engineer, destroy any active sentries.
                            if(sentry.IsActive())
                            {
                                sentry.DestroySentry(pPlayer);
                            }
                            continue;
                        }
                        else if(!sentry.HasStats())
                        {
                            // Initialize stats if needed.
                            sentry.Initialize(data.GetCurrentClassStats());
                        }
                    }
                }

                // Update the sentry if we have one.
                sentry.Update(pPlayer);
            }
        }
    }
}