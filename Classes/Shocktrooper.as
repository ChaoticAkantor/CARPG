string strShockrifleEquipSound = "weapons/shock_draw.wav";
string strShockLightningSound = "tor/tor-staff-discharge.wav";
string strShockLightningSprite = "sprites/lgtning.spr"; // Chain lightning bolt visual.
string strShockDisplacerSound = "weapons/displacer_fire.wav";

string FormatDisplacerSecondsForHud(float t)
{
    t = Math.max(0.0f, t);
    int tenthsTotal = int(t * 10.0f + 0.5f);
    int whole = tenthsTotal / 10;
    int frac = tenthsTotal % 10;
    return "" + whole + "." + frac + "s";
}

dictionary g_ShockRifleData;

class ShockRifleData 
{
    // Shocktrooper ability scaling values.
    private float m_flAbilityMax = 100.0f; // Ability max charge (has no bearing on ability scaling for shocktrooper).
    private float m_flBaseMaxAmmo = 200.0f; // Base maximum ammo for the shock rifle.
    private float m_flAbilityRechargeTime = 120.0f; // Seconds to fully recharge ability.

    // Damage Charge Skill.
    private float m_flBaseDamageAbilityCharge = 0.02f; // Percent of damage dealt converted to ability charge.

    // Displacer Skill.
    private float m_flDisplacerDamage = 100.0f; // Damage dealt by the displacer portal.
    private float m_flDisplacerRadius = 600.0f; // Radius of the displacer portal damage.
    private float m_flDisplacerCooldown = 60.0f; // Base cooldown between displacer portals.

    // Lightning Strike Skill.
    private float m_flLightningStrikeRadius = 150.0f * 16.0f; // Radius of the area strike in units.
    private float m_flLightningBaseDamage = 0.10f; // Base fraction of the hit damage dealt as lightning damage.
    private bool m_bLightningActive = false; // Re-entrancy guard: prevents RadiusDamage from triggering another strike on nearby enemies.

    // Timers.
    private float m_flAbilityCharge = 0.0f; // Used to store current ability charge.
    private float m_flCooldown = 10.0f; // To account for ingame delay before being allowed to collect another shockroach.
    private float m_flLastUseTime = 0.0f; // Stores last use time.
    private float m_flCurrentDisplacerCooldown = 0.0f;

    private ClassStats@ m_pStats = null;

    bool HasStats() { return m_pStats !is null; }    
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
    
    float GetScaledDamage()
    {
        if(m_pStats is null)
            return 1.0f; // Normal damage if no stats.

        float shockrifleDamage = 1.0f; // Default damage multiplier.
            
        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_DAMAGE);
        float skillPower = SKILL_SHOCK_DAMAGE; // Bonus damage based on skill level.
        float modifier = 1.0f + (skillPower * skillLevel);

        return modifier;
    }

    float GetScaledMaxAmmo()
    {
        if(m_pStats is null)
            return m_flBaseMaxAmmo; // Base max ammo if no stats.

        float maxAmmo = m_flBaseMaxAmmo; // Default max ammo.
            
        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_CAPACITY);
        float skillPower = SKILL_SHOCK_CAPACITY; // Bonus capacity based on skill level.
        float modifier = maxAmmo * (1.0f + skillPower * skillLevel);

        return modifier;
    }

    float GetScaledDamageAbilityCharge()
    {
        if(m_pStats is null)
            return m_flBaseDamageAbilityCharge;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_DAMAGEABILITYCHARGE);
        float skillPower = SKILL_SHOCK_DAMAGEABILITYCHARGE;
        return m_flBaseDamageAbilityCharge * (1.0f + skillPower * skillLevel);
    }

    float GetScaledLightningDamage()
    {
        if(m_pStats is null)
            return 1.0f; // Normal damage if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_LIGHTNING);
        if(skillLevel <= 0)
            return 0.0f;

        // Base share of hit damage at level 1, each further level adds a percentage of that base.
        return m_flLightningBaseDamage * (1.0f + SKILL_SHOCK_LIGHTNING * (skillLevel - 1.0f));
    }

    float GetScaledDisplacerCooldown()
    {
        float cooldown = m_flDisplacerCooldown;

        if(m_pStats !is null)
        {
            float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_DISPLACER);
            cooldown *= Math.max(0.05f, 1.0f - (SKILL_SHOCK_DISPLACER * skillLevel));
        }

        return cooldown;
    }

    float GetDisplacerCooldownRemaining() { return m_flCurrentDisplacerCooldown; }

    string GetDisplacerCooldownDisplay()
    {
        if(m_flCurrentDisplacerCooldown > 0.0f)
            return "[Displacer Orb: " + FormatDisplacerSecondsForHud(m_flCurrentDisplacerCooldown) + "]";

        return "[Displacer Orb: Ready - Press Ability]";
    }

    void DisplacerTimerTick()
    {
        if(m_flCurrentDisplacerCooldown <= 0.0f)
            return;

        m_flCurrentDisplacerCooldown -= flSchedulerInterval;

        if(m_flCurrentDisplacerCooldown < 0.0f)
            m_flCurrentDisplacerCooldown = 0.0f;
    }

    void FireDisplacerPortal(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || m_pStats is null)
            return;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_SHOCK_DISPLACER);
        if(skillLevel <= 0)
            return;

        if(m_flCurrentDisplacerCooldown > 0.0f)
            return;

        Vector vecSrc = pPlayer.GetGunPosition();
        Vector vecForward, vecRight, vecUp;
        g_EngineFuncs.AngleVectors(pPlayer.pev.v_angle, vecForward, vecRight, vecUp);
        vecSrc = vecSrc + (vecForward * 16.0f);

        CBaseEntity@ pPortal = g_EntityFuncs.CreateDisplacerPortal(
            vecSrc,
            vecForward * 1000.0f,
            pPlayer.edict(),
            m_flDisplacerDamage,
            m_flDisplacerRadius);
        if(pPortal is null)
            return;

        m_flCurrentDisplacerCooldown = GetScaledDisplacerCooldown();
        g_SoundSystem.EmitSound(pPlayer.edict(), CHAN_WEAPON, strShockDisplacerSound, 1.0f, ATTN_NORM);
    }

    float ProcessDamageAbilityCharge(CBasePlayer@ pPlayer, float damageDealt)
    {
        if(pPlayer is null)
            return 0.0f;

        if(m_pStats is null) // If no stats, no damage ability charge.
            return 0.0f;

        float damageAbilityChargeMult = GetScaledDamageAbilityCharge();
        float gainAmount = damageDealt * damageAbilityChargeMult;

        // Add to current charge, capped at max.
        m_flAbilityCharge = Math.min(m_flAbilityCharge + gainAmount, m_flAbilityMax);

        return gainAmount;
    }

    void Update(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected())
            return;

        DisplacerTimerTick();

        // Only recharge when shock rifle is NOT equipped.
        CBasePlayerItem@ pItem = pPlayer.HasNamedPlayerItem("weapon_shockrifle");
        if(pItem is null)
        {
            RechargeAbility();
            m_flLastUseTime = 0.0f; // Reset last use time to prevent cooldown issues.
        }
    }

    void EquipShockRifle(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !HasStats()) 
            return;

        float flCurrentTime = g_Engine.time;
        float timeSinceLastUse = flCurrentTime - m_flLastUseTime;
        
        // Fix cooldown timer if it somehow exceeds limits.
        if(timeSinceLastUse > m_flCooldown || timeSinceLastUse < 0.0f)
            timeSinceLastUse = m_flCooldown;
            
        // Check if player already has shock rifle.
        CBasePlayerItem@ pItem = pPlayer.HasNamedPlayerItem("weapon_shockrifle");
        CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pItem);
        
        // If player has shock rifle and is holding it, attempt to fire displacer portal if skill is available.
        if(pWeapon !is null && pPlayer.m_hActiveItem.GetEntity() is pWeapon)
        {
            if(m_pStats !is null && m_pStats.GetSkillLevel(SkillID::SKILL_SHOCK_DISPLACER) > 0)
            {
                FireDisplacerPortal(pPlayer);
                return;
            }
            
            m_flLastUseTime = 0.0f;
            return;
        }
        else if(pWeapon !is null) // If player has shock rifle but isn't holding it, do nothing.
        {
            return;
        }

        // Create new shock rifle - first check charge.
        if(m_flAbilityCharge < m_flAbilityMax)
        {
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Shock Rifle recharging...\n");
            return;
        }
        
        // Now check cooldown since we have enough charge.
        if(timeSinceLastUse < m_flCooldown)
        {
            float remainingCooldown = m_flCooldown - timeSinceLastUse;
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Shock Rifle equip cooldown: " + int(remainingCooldown) + "s\n");
            return;
        }

        // Use the charge.
        m_flAbilityCharge = 0.0f;
        
        // Give the weapon.
        pPlayer.GiveNamedItem("weapon_shockrifle");
        
        // Set scaled max capacity and give the ammo.
        int ammoIndex = g_PlayerFuncs.GetAmmoIndex("shock charges");
        pPlayer.m_rgAmmo(ammoIndex, int(GetScaledMaxAmmo()));
        
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Shock Rifle equipped!\n");
        g_SoundSystem.PlaySound(pPlayer.edict(), CHAN_WEAPON, strShockrifleEquipSound, 1.0f, ATTN_NORM, 0, PITCH_NORM);
        
        m_flLastUseTime = flCurrentTime;
    }

    void RemoveShockRifle(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;
            
        CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pPlayer.HasNamedPlayerItem("weapon_shockrifle"));
        if(pWeapon !is null)
            g_EntityFuncs.Remove(pWeapon);
    }

    // Called from MonsterTakeDamage after the damage multiplier is applied.
    // Fires a lightning bolt from the sky above the target and deals area damage.
    void ApplyLightningStrike(CBasePlayer@ pAttacker, CBaseEntity@ pVictim, float flDealtDamage)
    {
        if(pAttacker is null || pVictim is null || flDealtDamage <= 0.0f)
            return;
        
        if(m_bLightningActive)
            return;

        if(m_pStats !is null && m_pStats.GetSkillLevel(SkillID::SKILL_SHOCK_LIGHTNING) > 0)
        {

            Vector hitPos    = pVictim.pev.origin;
            float  strikeDmg = flDealtDamage * GetScaledLightningDamage(); // Scale lightning damage based on skill level.
            int    sprIdx    = GetModelIndex(strShockLightningSprite);
            Vector skyPos    = Vector(hitPos.x, hitPos.y, hitPos.z + 2048);

            // Lightning bolt from the sky down to the target.
            NetworkMessage bolt(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, hitPos);
                bolt.WriteByte(TE_LIGHTNING);
                bolt.WriteCoord(skyPos.x);
                bolt.WriteCoord(skyPos.y);
                bolt.WriteCoord(skyPos.z);
                bolt.WriteCoord(hitPos.x);
                bolt.WriteCoord(hitPos.y);
                bolt.WriteCoord(hitPos.z);
                bolt.WriteByte(10);   // Life * 0.1s.
                bolt.WriteByte(50);   // Width.
                bolt.WriteByte(80);  // Amplitude.
                bolt.WriteShort(sprIdx);
            bolt.End();

            // Dynamic light at the impact point.
            NetworkMessage dlight(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, hitPos);
                dlight.WriteByte(TE_DLIGHT);
                dlight.WriteCoord(hitPos.x);
                dlight.WriteCoord(hitPos.y);
                dlight.WriteCoord(hitPos.z);
                dlight.WriteByte(int(25)); // Radius.
                dlight.WriteByte(0); // R
                dlight.WriteByte(150); // G
                dlight.WriteByte(255); // B
                dlight.WriteByte(5);  // Life * 0.1s.
                dlight.WriteByte(10);   // Decay per 0.1s.
            dlight.End();

            m_bLightningActive = true; // Enable recursion guard.

            // Radius damage.
            g_WeaponFuncs.RadiusDamage(hitPos, pAttacker.pev, pAttacker.pev, strikeDmg, m_flLightningStrikeRadius, CLASS_PLAYER, DMG_GENERIC | DMG_SHOCK);
            
            // Play explosion sound.
            g_SoundSystem.EmitSound(pAttacker.edict(), CHAN_ITEM, strShockLightningSound, 1.0f, ATTN_NORM);

            m_bLightningActive = false; // Disable recursion guard.

        }
    }
}

void CheckWeaponsShockRifle()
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
                if(data !is null && data.GetCurrentClass() != PlayerClass::CLASS_SHOCKTROOPER)
                {
                    // Remove shock rifle if player switches class.
                    CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pPlayer.HasNamedPlayerItem("weapon_shockrifle"));
                    if(pWeapon !is null)
                        g_EntityFuncs.Remove(pWeapon);
                }
            }
        }
    }
}

void UpdateShocktroopers()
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
        if(data is null || data.GetCurrentClass() != PlayerClass::CLASS_SHOCKTROOPER)
            continue;

        if(!g_ShockRifleData.exists(steamID))
            continue;

        ShockRifleData@ shockRifle = cast<ShockRifleData@>(g_ShockRifleData[steamID]);
        if(shockRifle !is null)
            shockRifle.Update(pPlayer);
    }
}