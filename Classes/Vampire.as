// New skill to consume corpses and gain health? (gibs the corpse).

string strBloodlustStartSound = "garg/gar_pain1.wav";
string strBloodlustEndSound = "player/breathe2.wav";
string strBloodlustActiveSound = "player/heartbeat1.wav";
string strBloodlustSprite = "sprites/saveme.spr";

const Vector BLOODLUST_COLOR = Vector(255, 0, 0); // Red glow.

dictionary g_PlayerBloodlusts;

void UpdateVampires()
{
    const int iMaxPlayers = g_Engine.maxClients;
    for(int i = 1; i <= iMaxPlayers; ++i)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer !is null && pPlayer.IsConnected())
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerBloodlusts.exists(steamID))
            {
                BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
                if(bloodlust !is null)
                {
                    bloodlust.Update(pPlayer);
                }
            }
        }
    }
}

class BloodlustData
{
    // Remember to account for bloodlust double bonus when balancing!
    private bool m_bActive = false; // Used for active state of ability.
    private float m_flAbilityMax = 200.0f; // Base max duration.
    private float m_flAbilityRechargeTime = 60.0f; // Seconds to fully recharge from empty.
    private float m_flBloodlustAbilityDrainInterval = 0.1f; // Interval to remove ability charge.
    private float m_flBloodlustAbilityCost = 1.0f; // Ability drain per interval.
    private float m_flBloodlustDrainGrowth = 0.004f; // Drain increase per interval.
    private int m_iBloodlustStartHeartbeatPitch = PITCH_NORM; // Pitch of the heartbeat sound when bloodlust starts. Pitch never drops below this.
    private int m_iBloodlustMaxHeartbeatPitch = 250; // Maximum pitch for heartbeat sound to increase to during bloodlust.
    private float m_flBloodlustAbilityDeactivateCost = 1.00f; // Ability cost percentage when manually deactivating bloodlust.

    // Bloodlust.
    private float m_flBaseLifesteal = 0.10f; // Lifesteal % base. Doubles during bloodlust!
    private float m_flBaseDamageAbilityCharge = 0.30f; // Percentage of damage dealt converted to ability charge.
    private float m_flDamageReductionCap = 0.80f; // Maximum damage reduction cap.

    // Timers.
    private float m_flAbilityCharge = 0.0f; // Current charge.
    private float m_flToggleCooldownBloodlust = 0.5f; // Cooldown between toggles.
    private float m_flLastDrainTime = 0.0f; // Stores last drain time.
    private float m_flLastToggleTime = 0.0f; // Stores last toggle time.
    private float m_flDrainMultiplier = 1.0f;
    private int m_iHeartbeatPitch = PITCH_NORM;

    private ClassStats@ m_pStats = null;

    bool IsActive() { return m_bActive; }
    bool HasStats() { return m_pStats !is null; }
    float GetAbilityCharge() { return m_flAbilityCharge; }
    float GetAbilityMax() { return GetScaledBloodlustDuration(); }
    void FillAbilityCharge() { m_flAbilityCharge = GetAbilityMax(); }
    
    void Initialize(ClassStats@ stats) { @m_pStats = stats; }

    float GetAbilityCost() { return m_flBloodlustAbilityCost; } // Grab ability cost.

    float GetDeactivateCost() { return m_flBloodlustAbilityDeactivateCost * GetScaledBloodlustDuration();} // Ability cost to deactivate.

    float GetScaledAbilityRecharge()
    {
        if (m_pStats is null)
            return SKILL_BASIC_ABILITYRECHARGE; // Return base if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_ABILITYRECHARGE);
        float rechargeBonus = SKILL_BASIC_ABILITYRECHARGE * skillLevel; // Bonus ability recharge speed based on skill level.

        return rechargeBonus + 1.0f;
    }

    float GetScaledBloodlustDuration() // Calculate scaled bloodlust duration.
    {
        if(m_pStats is null)
            return m_flAbilityMax; // Return base duration if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_DURATION);
        float skillPower = SKILL_VAMPIRE_DURATION;
        float modifier = 1.0f + (skillLevel * skillPower); // Fire duration increase scales from skill level.

        return modifier * m_flAbilityMax; // Total duration is modified base duration.
    }

    float GetLifestealAmount()
    {
        if(m_pStats is null)
            return 0.0f; // No lifesteal if no stats.

        // First scale from the vampire lifesteal skill.
        float baseLifesteal = m_flBaseLifesteal; // Base lifesteal percentage.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_LIFESTEAL);
        float skillPower = SKILL_VAMPIRE_LIFESTEAL;
        float modifierVampire = baseLifesteal * (1.0f + skillPower * skillLevel); // Increase lifesteal by a percentage, from vampire's lifesteal skill.


        // Then scale from the basic lifesteal skill.
        float baseLifestealBasic = 0.0f; // Base lifesteal from the basic lifesteal skill.

        float skillLevelBasic = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_BASIC_LIFESTEAL);
        float skillPowerBasic = SKILL_BASIC_LIFESTEAL;
        float modifierBasic = baseLifestealBasic + (skillPowerBasic * skillLevelBasic); // Add any lifesteal from the basic lifesteal skill.
        modifierBasic *= (1.0f + skillPower * skillLevel); // Increase lifesteal by a percentage, from vampire's lifesteal skill.

        return modifierVampire + modifierBasic;
    }

    float GetScaledLifesteal()
    {
        float lifestealAmount = GetLifestealAmount();

        // Bloodlust doubles the combined passive and basic lifesteal.
        return m_bActive ? lifestealAmount * 2.0f : lifestealAmount;
    }

    float GetScaledDamageAbilityCharge()
    {
        if(m_pStats is null)
            return m_flBaseDamageAbilityCharge;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_DAMAGEABILITYCHARGE);
        float skillPower = SKILL_VAMPIRE_DAMAGEABILITYCHARGE;
        return m_flBaseDamageAbilityCharge * (1.0f + skillPower * skillLevel);
    }

    // Damage reduction, as a modifier. Based on remaining ability charge and only applies whilst Bloodlust is active.
    float GetDamageReduction(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || m_pStats is null || !m_bActive)
            return 0.0f;

        float maxCharge = GetAbilityMax();
        if(maxCharge <= 0.0f)
            return 0.0f;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_DAMAGEREDUCTION);
        float skillPower = SKILL_VAMPIRE_DAMAGEREDUCTION;
        float chargeFraction = Math.clamp(0.0f, 1.0f, m_flAbilityCharge / maxCharge);
        float damageReduction = skillPower * skillLevel * chargeFraction * 10.0f;

        return Math.clamp(0.0f, m_flDamageReductionCap, damageReduction); // Cap damage reduction.
    }

    float GetScaledOverhealPercent() 
    { 
        if(m_pStats is null)
            return 1.0f; // No overheal if no stats.

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_OVERHEAL);
        float skillPower = SKILL_VAMPIRE_OVERHEAL;
        float overhealBonus = skillPower * skillLevel; // Overheal percent scaled from skill.
            
        return 1.0f + overhealBonus; // Passive overheal.
    }

    void ConvertAPToHP(CBasePlayer@ pPlayer) 
    { 
        if(m_pStats is null)
            return;

        float skillLevel = m_pStats.GetEffectiveSkillLevel(SkillID::SKILL_VAMPIRE_APCONVERSION);
        float skillPower = SKILL_VAMPIRE_APCONVERSION;
        float apConversionBonus = skillPower * skillLevel; // AP conversion percent scaled from skill.

        float maxHealth = pPlayer.pev.max_health;
        float maxArmor = pPlayer.pev.armortype;

        float apToConvert = maxArmor * apConversionBonus; // HP amount that would be converted to AP.
        float newMaxAP = maxArmor - apToConvert; // New AP after conversion.

        pPlayer.pev.max_health = maxHealth + apToConvert; // Increase max health by converted AP.
        pPlayer.pev.armortype = newMaxAP; // Set new max AP.

        if (pPlayer.pev.armorvalue > newMaxAP)
            pPlayer.pev.armorvalue = newMaxAP; // Reduce current AP if it exceeds new max to remove any overcharge.
    }
    
    void ToggleBloodlust(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
            return;

        float currentTime = g_Engine.time;
        if(currentTime - m_flLastToggleTime < m_flToggleCooldownBloodlust)
            return;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(!g_PlayerRPGData.exists(steamID))
            return;

        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data is null)
            return;

        if(!m_bActive)
        {
            // Require minimum charge to activate.
            if(m_flAbilityCharge < GetDeactivateCost())
            {
                g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Need " + formatFloat(m_flBloodlustAbilityDeactivateCost * 100, "f", 0, 2) + "%% Charge!");
                return;
            }
            
            m_bActive = true; // Set to active.
            m_flLastDrainTime = currentTime; // Reset drain timer on activation.
            m_flDrainMultiplier = 1.0f;
            m_iHeartbeatPitch = m_iBloodlustStartHeartbeatPitch;

            g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_ITEM, strBloodlustStartSound, 1.0f, ATTN_NORM, SND_FORCE_SINGLE, 0, PITCH_NORM);
            g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_STATIC, strBloodlustActiveSound, 0.8f, ATTN_NORM, SND_FORCE_LOOP, m_iHeartbeatPitch);

            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Bloodlust Activated!\n");
        }
        else
        {
            // Apply ability cost for manual deactivation.
            m_flAbilityCharge -= GetDeactivateCost();
            if(m_flAbilityCharge < 0.0f)
                m_flAbilityCharge = 0.0f;

            DeactivateBloodlust(pPlayer);
        }
        
        m_flLastToggleTime = 0.0f;
    }

    void HandleDamageReduction(CBasePlayer@ pPlayer, float bloodlustDamageTaken, float& out bloodlustReducedDamage)
    {
        if(pPlayer is null || m_pStats is null)
        {
            bloodlustReducedDamage = bloodlustDamageTaken; // No change in damage.
            return;
        }

        float reductionModifier = GetDamageReduction(pPlayer);
        bloodlustReducedDamage = bloodlustDamageTaken * (1.0f - reductionModifier); // Apply directly.
    }

    void RechargeAbility()
    {
        if (m_flAbilityCharge >= GetScaledBloodlustDuration())
            return;

        float rechargeRate = GetScaledBloodlustDuration() / m_flAbilityRechargeTime * GetScaledAbilityRecharge();
        m_flAbilityCharge += rechargeRate * flSchedulerInterval;

        if (m_flAbilityCharge > GetScaledBloodlustDuration())
            m_flAbilityCharge = GetScaledBloodlustDuration();
    }

    void Update(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null || !pPlayer.IsConnected() || !pPlayer.IsAlive())
        {
            DeactivateBloodlust(pPlayer); // Deactivate if the above criteria is not met.
            return;
        }

        if(m_pStats is null)
        {
            string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
            if(g_PlayerRPGData.exists(steamID))
            {
                PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
                if(data !is null && data.GetCurrentClass() == PlayerClass::CLASS_VAMPIRE)
                {
                    @m_pStats = data.GetCurrentClassStats();
                }
            }
        }

        if(m_bActive)
            ApplyGlow(pPlayer); // Ensure glow is applied when active.

        if(!m_bActive)
        {
            RechargeAbility(); // Recharge when inactive.
            RemoveGlow(pPlayer); // Ensure glow is removed when not active.
            return;
        }

        float currentTime = g_Engine.time;
        if(currentTime - m_flLastDrainTime >= m_flBloodlustAbilityDrainInterval) // Interval for ability drain.
        {
            m_flAbilityCharge -= m_flBloodlustAbilityCost * m_flDrainMultiplier;
            m_flDrainMultiplier *= 1.0f + m_flBloodlustDrainGrowth;
            if(m_flAbilityCharge <= 0.0f)
            {
                m_flAbilityCharge = 0.0f;
                DeactivateBloodlust(pPlayer);
            }
            else
            {
                int pitch = int(Math.max(float(m_iBloodlustStartHeartbeatPitch), Math.min(float(m_iBloodlustMaxHeartbeatPitch), float(m_iBloodlustStartHeartbeatPitch) * m_flDrainMultiplier))); // Only ever speeds up from the start pitch.
                if(pitch != m_iHeartbeatPitch)
                {
                    m_iHeartbeatPitch = pitch;
                    g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_STATIC, strBloodlustActiveSound, 0.8f, ATTN_NORM, SND_CHANGE_PITCH | SND_FORCE_LOOP, pitch);
                }
            }

            m_flLastDrainTime = currentTime;
        }
    }

    float ProcessLifesteal(CBasePlayer@ pPlayer, float damageDealt)
    {
        if(pPlayer is null)
            return 0.0f;

        if(m_pStats is null) // If no stats, no lifesteal.
            return 0.0f;

        float lifestealMult = GetScaledLifesteal();
        float healAmount = damageDealt * lifestealMult; // Heal amount from lifesteal.
        float overhealPercent = pPlayer.pev.max_health * GetScaledOverhealPercent(); // Max health including overheal.

        if (healAmount > 0.0f && healAmount < 1.0f) // Ensure at least 1HP healed if healAmount returns a value below 1.
            healAmount = 1.0f;

        if(pPlayer.pev.health < overhealPercent) // Heal HP if below max.
        {
            pPlayer.pev.health = Math.min(pPlayer.pev.health + healAmount, overhealPercent);

            ApplyLifestealEffect(pPlayer); // Visual effect for healing from lifesteal.

            return healAmount;
        }

        return 0.0f;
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
        m_flAbilityCharge = Math.min(m_flAbilityCharge + gainAmount, GetScaledBloodlustDuration());

        return gainAmount;
    }

    void ApplyLifestealEffect(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;

        Vector pos = pPlayer.pev.origin;
        Vector mins = pos - Vector(16, 16, 0);
        Vector maxs = pos + Vector(16, 16, 64);

        NetworkMessage bubbleMsg(MSG_PVS, NetworkMessages::SVC_TEMPENTITY, pos);
            bubbleMsg.WriteByte(TE_BUBBLES);
            bubbleMsg.WriteCoord(mins.x);
            bubbleMsg.WriteCoord(mins.y);
            bubbleMsg.WriteCoord(mins.z);
            bubbleMsg.WriteCoord(maxs.x);
            bubbleMsg.WriteCoord(maxs.y);
            bubbleMsg.WriteCoord(maxs.z);
            bubbleMsg.WriteCoord(80.0f);
            bubbleMsg.WriteShort(GetModelIndex(strHealAuraEffectSprite));
            bubbleMsg.WriteByte(1); // Count.
            bubbleMsg.WriteCoord(6.0f); // Lifetime.
        bubbleMsg.End();
    }

    void DeactivateBloodlust(CBasePlayer@ pPlayer)
    {
        if(!m_bActive)
            return;
            
        if(pPlayer !is null)
        {
            m_bActive = false;
            g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_ITEM, strBloodlustEndSound, 1.0f, ATTN_NORM, SND_FORCE_SINGLE, PITCH_LOW);
            g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_STATIC, strBloodlustActiveSound, 0.0f, ATTN_NORM, SND_STOP);
            g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTCENTER, "Bloodlust Ended!\n");
        }
    }

    private void ApplyGlow(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;
            
        // Apply glow shell
        pPlayer.pev.renderfx = kRenderFxGlowShell;
        pPlayer.pev.rendermode = kRenderNormal;
        pPlayer.pev.renderamt = 5; // Shell thickness.
        pPlayer.pev.rendercolor = BLOODLUST_COLOR;
    }

    private void RemoveGlow(CBasePlayer@ pPlayer)
    {
        if(pPlayer is null)
            return;
        
        pPlayer.pev.renderfx = kRenderFxNone;
        pPlayer.pev.rendermode = kRenderNormal;
        pPlayer.pev.renderamt = 255;
        pPlayer.pev.rendercolor = Vector(255, 255, 255);
    }
}