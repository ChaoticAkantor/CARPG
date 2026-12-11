/*
This file handles class HUD display.
*/

float g_flClassResourceHUDInterval = 0.1f; // How often the class resource HUD updates.

string GetResourceBar(float current, float maximum, int barLength = 20)
{ 
    float ratio = current / maximum;
    string output = "[";
    
    // Calculate how many segments should be filled.
    int filledSegments = int(ratio * barLength);
    
    for(int i = 0; i < barLength; i++)
    {
        if(i < filledSegments)
            output += "|"; // Filled segment.
        else
            output += " "; // Empty segment.
    }
    
    output += "]";
    return output;
}

void UpdateClassResource() // Update the class resource HUD display for all players.
{
    // Iterate through all connected players
    for (int i = 1; i <= g_Engine.maxClients; i++)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if (pPlayer is null || !pPlayer.IsConnected())
            continue;
            
        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        
        if(!g_PlayerRPGData.exists(steamID))
            continue;

        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data is null)
            continue;

        float current = 0.0f;
        float maximum = 1.0f;

        HUDTextParams params;
        params.channel = 6;
        int resourcePosition = data.GetHUDPositionIndex(CARPG_HUD_RESOURCE);
        params.x = GetCARPGHUDPositionX(CARPG_HUD_RESOURCE, resourcePosition);
        params.y = GetCARPGHUDPositionY(CARPG_HUD_RESOURCE, resourcePosition);
        params.effect = 0; // 0: Fade in/out, 1: Credits, 2: Scan Out.
        params.fadeinTime = 0;
        params.fadeoutTime = 0;
        params.holdTime = g_flClassResourceHUDInterval * 10.0f; // How long message displays.
        params.fxTime = 0.0; // Effect time (scan effect only).

        // Primary Colour.
        Vector resourceColor = GetCARPGHUDColorValue(data.GetHUDColorIndex(CARPG_HUD_RESOURCE));
        params.r1 = int(resourceColor.x);
        params.g1 = int(resourceColor.y);
        params.b1 = int(resourceColor.z);

        // Effect Colour.
        params.r2 = 0;
        params.g2 = 255;
        params.b2 = 255;

        string resourceName = "Ability Charge"; // Rename our ability charge to class specific resource name.
        string resourceInfo = "";

        PlayerClass currentClass = data.GetCurrentClass();
        ClassStats@ stats = data.GetCurrentClassStats();
        switch(currentClass)
        {
            case PlayerClass::CLASS_MEDIC:
                resourceName = "Heal";
                if(g_HealingAuras.exists(steamID))
                {
                    HealingAura@ healingAura = cast<HealingAura@>(g_HealingAuras[steamID]);
                    if(healingAura !is null)
                    {
                        current = healingAura.GetAbilityCharge();
                        maximum = healingAura.GetAbilityMax();
                        
                        resourceInfo += "[Heal: " + formatFloat(healingAura.GetScaledHealAmount(), "f", 0, 2) + "%" + "] ";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_MEDIC_OVERHEAL) > 0)
                            resourceInfo += "[Overheal: " + formatFloat((healingAura.GetScaledOverhealPercent() - 1.0f) * 100.0f, "f", 0, 2) + "%]\n";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_MEDIC_HEALREGEN) > 0)
                            resourceInfo += "[Regen: " + formatFloat(healingAura.GetScaledRegenAmount(), "f", 0, 2) + "%/s]\n";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_MEDIC_HEALAP) > 0)
                            resourceInfo += "[AP Restore: " + formatFloat(healingAura.GetScaledHealAP(), "f", 0, 2) + "%]\n";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_MEDIC_POISON) > 0)
                            resourceInfo += "[Acid DMG: " + formatFloat(healingAura.GetPoisonDamageAmount(), "f", 0, 2) + " x " + formatFloat(healingAura.GetPoisonDuration(), "f", 0, 2) + "s]\n";

                        
                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_MEDIC_REVIVE) > 0)
                            resourceInfo += healingAura.GetReviveCooldownDisplay() + "\n";

                    }
                }
                break;

            case PlayerClass::CLASS_VAMPIRE:
                resourceName = "Bloodlust";
                if(g_PlayerBloodlusts.exists(steamID))
                {
                    BloodlustData@ bloodlust = cast<BloodlustData@>(g_PlayerBloodlusts[steamID]);
                    if(bloodlust !is null)
                    {
                        current = bloodlust.GetAbilityCharge();
                        maximum = bloodlust.GetAbilityMax();

                        resourceInfo += "[Lifesteal: " + formatFloat(bloodlust.GetScaledLifesteal() * 100, "f", 0, 2) + "%] ";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_VAMPIRE_DAMAGEREDUCTION) > 0)
                            resourceInfo += "[DMG Reduction: " +  formatFloat(bloodlust.GetDamageReduction(pPlayer) * 100, "f", 0, 2) + "%]\n";

                        resourceInfo += "[DMG Ability Charge: " +  formatFloat(bloodlust.GetScaledDamageAbilityCharge() * 100, "f", 0, 2) + "%]\n";

                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_VAMPIRE_OVERHEAL) > 0)
                            resourceInfo += "[Lifesteal Overheal: " + formatFloat(bloodlust.GetScaledOverhealPercent() * 100, "f", 0, 0) + "%]";
                    }
                }
                break;

            case PlayerClass::CLASS_ROBOMANCER:
                resourceName = "Robo Reserve";
                if(g_PlayerMinions.exists(steamID))
                {
                    MinionData@ minionData = cast<MinionData@>(g_PlayerMinions[steamID]);
                    if(minionData !is null)
                    {
                        current = minionData.GetAbilityCharge();
                        maximum = minionData.GetAbilityMax();
                        if(stats !is null && stats.GetSkillLevel(SkillID::SKILL_ROBOMANCER_DAMAGEREDUCTION) > 0)
                            resourceInfo += "[DMG Reduction: " + formatFloat(minionData.GetDamageReduction() * 100, "f", 0, 2) + "%]\n";

                        array<MinionInfo>@ minions = minionData.GetMinions();
                        if(minions !is null && minions.length() > 0)
                        {
                            for(uint minionIndex = 0; minionIndex < minions.length(); minionIndex++)
                            {
                                CBaseEntity@ pMinion = minions[minionIndex].hMinion.GetEntity();
                                if(pMinion is null || pMinion.pev.health <= 0)
                                    continue;

                                string minionName = "Robogrunt";
                                int minionType = minions[minionIndex].type;
                                if(minionType >= 0 && uint(minionType) < ROBO_NAMES.length())
                                    minionName = ROBO_NAMES[minionType];
                                resourceInfo += "[" + minionName + ": " + int(pMinion.pev.health) + " HP]\n";
                            }
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_XENOMANCER:
                resourceName = "Xeno Reserve";
                if(g_XenologistMinions.exists(steamID))
                {
                    XenMinionData@ minionData = cast<XenMinionData@>(g_XenologistMinions[steamID]);
                    if(minionData !is null)
                    {
                        current = minionData.GetAbilityCharge();
                        maximum = minionData.GetAbilityMax();
                        array<XenMinionInfo>@ minions = minionData.GetMinions();
                        if(minions !is null && minions.length() > 0)
                        {
                            for(uint minionIndex = 0; minionIndex < minions.length(); minionIndex++)
                            {
                                CBaseEntity@ pMinion = minions[minionIndex].hMinion.GetEntity();
                                if(pMinion is null || pMinion.pev.health <= 0)
                                    continue;

                                string creatureName = "Creature";
                                int minionType = minions[minionIndex].type;
                                if(minionType >= 0 && uint(minionType) < XEN_NAMES.length())
                                    creatureName = XEN_NAMES[minionType];
                                resourceInfo += "[" + creatureName + ": " + int(pMinion.pev.health) + " HP]\n";
                            }
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_NECROMANCER:
                resourceName = "Necro Reserve";
                if(g_NecromancerMinions.exists(steamID))
                {
                    NecroMinionData@ minionData = cast<NecroMinionData@>(g_NecromancerMinions[steamID]);
                    if(minionData !is null)
                    {
                        current = minionData.GetAbilityCharge();
                        maximum = minionData.GetAbilityMax();
                        array<NecroMinionInfo>@ minions = minionData.GetMinions();
                        if(minions !is null && minions.length() > 0)
                        {
                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_NECROMANCER_RATS) > 0)
                                resourceInfo += minionData.GetRatCooldownDisplay() + " ";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_NECROMANCER_MIASMA) > 0)
                                resourceInfo += "[Miasma DMG: " + formatFloat(minionData.GetMiasmaDamageAmount(), "f", 0, 2) + "/s]\n";

                            array<CBaseEntity@> validMinions;
                            array<int> validTypes;
                            for(uint minionIndex = 0; minionIndex < minions.length(); minionIndex++)
                            {
                                CBaseEntity@ pMinion = minions[minionIndex].hMinion.GetEntity();
                                if(pMinion !is null && pMinion.pev.health > 0)
                                {
                                    validMinions.insertLast(pMinion);
                                    validTypes.insertLast(minions[minionIndex].type);
                                }
                            }
                            for(uint j = 0; j < validMinions.length(); j++)
                            {
                                string zombieName = "Zombie";
                                int zombieType = validTypes[j];
                                if(zombieType >= 0 && uint(zombieType) < NECRO_NAMES.length())
                                    zombieName = NECRO_NAMES[zombieType];
                                resourceInfo += "[" + zombieName + ": " + int(validMinions[j].pev.health) + " HP]\n";
                            }
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_ENGINEER:
                resourceName = "Sentry";
                if(g_PlayerSentries.exists(steamID))
                {
                    SentryData@ sentryData = cast<SentryData@>(g_PlayerSentries[steamID]);
                    if(sentryData !is null)
                    {
                        current = sentryData.GetAbilityCharge();
                        maximum = sentryData.GetAbilityMax();
                        if(sentryData.IsActive())
                        {
                            CBaseEntity@ pSentry = sentryData.GetSentryEntity();
                            if(pSentry !is null)
                            {
                                float healthPercent = (pSentry.pev.health / pSentry.pev.max_health) * 100;

                                // Disabled HP display as turret is now functionally immortal.
                                //resourceInfo += "[HP: " + formatFloat(healthPercent, "f", 0, 0) + "%] ";

                                resourceInfo += "[DMG: " + formatFloat(sentryData.GetScaledDamage() * 100, "f", 0, 2) + "%]\n";

                                if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_ENGINEER_ROCKETS) > 0)
                                    resourceInfo += sentryData.GetRocketCooldownDisplay() + "\n";

                                if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_ENGINEER_MINIHEALAURA) > 0)
                                    resourceInfo += "[Heal: " + formatFloat(sentryData.GetScaledHealAmount(), "f", 0, 2) + "% HP/s]\n";
                            }
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_FROSTGUARD:
                resourceName = "Ice Shield";
                if(g_PlayerBarriers.exists(steamID))
                {
                    BarrierData@ barrier = cast<BarrierData@>(g_PlayerBarriers[steamID]);
                    if(barrier !is null)
                    {
                        current = barrier.GetAbilityCharge();
                        maximum = barrier.GetShieldMaxHP();

                        if(stats !is null && stats.GetSkillLevel(SkillID::SKILL_FROSTGUARD_SHATTERNOVA) > 0)
                            resourceInfo += "[Nova DMG: " + formatFloat(barrier.GetNovaDamage(), "f", 0, 2) + "]\n";
                            
                        if(barrier.IsActive())
                        {
                            if((stats !is null && stats.GetSkillLevel(SkillID::SKILL_FROSTGUARD_TEAMLINK) > 0) || barrier.GetShieldDamageReduction() > 0.0f)
                                resourceInfo += "[Links: " + barrier.GetLinkedPlayerCount() + "] [Shield DR: " + formatFloat(barrier.GetShieldDamageReduction() * 100, "f", 0, 2) + "%]\n";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FROSTGUARD_DAMAGEREFLECT) > 0)
                                resourceInfo += "[DMG Reflect: " + formatFloat(barrier.GetScaledDamageReflection() * 100, "f", 0, 2) + "%]\n";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FROSTGUARD_HPABSORB) > 0)
                                resourceInfo += "[HP Absorb: " + formatFloat(barrier.GetScaledHealthAbsorb() * 100, "f", 0, 2) + "%]\n";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FROSTGUARD_ACTIVERECHARGE) > 0)
                                resourceInfo += "[Recharge Speed: " + formatFloat(barrier.GetActiveRechargeRate() * 100, "f", 0, 2) + "%] ";
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_SHOCKTROOPER:
                resourceName = "Super Shockrifle";
                if(g_ShockRifleData.exists(steamID))
                {
                    ShockRifleData@ shockData = cast<ShockRifleData@>(g_ShockRifleData[steamID]);
                    if(shockData !is null)
                    {
                        current = shockData.GetAbilityCharge();
                        maximum = shockData.GetAbilityMax();

                        bool hasShockRifleEquipped = false;
                        CBasePlayerItem@ currentItem = pPlayer.HasNamedPlayerItem("weapon_shockrifle");

                        if(currentItem !is null && pPlayer.m_hActiveItem.GetEntity() is currentItem)
                            hasShockRifleEquipped = true;
                        
                        resourceInfo += "[Ability DMG Charge: " + formatFloat(shockData.GetScaledDamageAbilityCharge() * 100, "f", 0, 2) + "%] ";

                        if(hasShockRifleEquipped)
                        {
                            resourceInfo += "[DMG: " + formatFloat(shockData.GetScaledDamage() * 100, "f", 0, 2) + "%]\n";
                        
                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_SHOCK_LIGHTNING) > 0)
                            resourceInfo += "[Lightning Strike DMG: " + formatFloat(shockData.GetScaledLightningDamage() * 100, "f", 0, 2) + "%]\n";
                        
                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_SHOCK_DISPLACER) > 0)
                            resourceInfo += shockData.GetDisplacerCooldownDisplay() + "\n";
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_CLOAKER:
                resourceName = "Cloak";
                if(g_PlayerCloaks.exists(steamID))
                {
                    CloakData@ cloak = cast<CloakData@>(g_PlayerCloaks[steamID]);
                    if(cloak !is null)
                    {
                        current = cloak.GetAbilityCharge();
                        maximum = cloak.GetAbilityMax();
                        if(cloak.IsActive())
                        {
                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_CLOAKER_CLOAKDAMAGE) > 0)
                                resourceInfo += "[Cloaked DMG: " + formatFloat(cloak.GetDamageMultiplier(pPlayer) * 100, "f", 0, 2) + "%]\n";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_CLOAKER_CLOAKNOVADAMAGE) > 0)
                                resourceInfo += "[Nova DMG: " + formatFloat(cloak.GetNovaDamage(), "f", 0, 2) + "]";
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_FIREBUG:
                resourceName = "Dragon's Breath";
                if(g_PlayerDragonsBreath.exists(steamID))
                {
                    DragonsBreathData@ dragonsBreath = cast<DragonsBreathData@>(g_PlayerDragonsBreath[steamID]);
                    if(dragonsBreath !is null)
                    {
                        current = dragonsBreath.GetAbilityCharge();
                        maximum = dragonsBreath.GetAbilityMax();
                        dragonsBreath.UpdateAmmoFromWeapon(pPlayer);
                        resourceInfo += "[Rounds: " + int(dragonsBreath.GetRounds()) + "/" + dragonsBreath.GetMaxRounds() + "] ";
                        resourceInfo += "[Cost: " + dragonsBreath.GetPerShotCost() + "]\n";
                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FIREBUG_FREEROUNDS) > 0)
                            resourceInfo += "[Free Rounds: " + formatFloat(dragonsBreath.GetFreeRoundsChance() * 100.0f, "f", 0, 2) + "%]\n";
                        if(dragonsBreath.HasRounds())
                        {
                            resourceInfo += "[Radius DMG: " + formatFloat(dragonsBreath.GetScaledExplosionDamagePercent() * 100.0f, "f", 0, 2) + "%] ";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FIREBUG_FIREDAMAGE) > 0)
                                resourceInfo += "[Fire DMG: " + formatFloat(dragonsBreath.GetScaledFireDamagePercent() * 100.0f, "f", 0, 2) + "%/s]\n";

                            if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_FIREBUG_FIREDURATION) > 0)
                                resourceInfo += "[Fire Duration: " + formatFloat(dragonsBreath.GetScaledFireDuration(), "f", 0, 2) + "s] ";
                        }
                    }
                }
                break;

            case PlayerClass::CLASS_SWARMER:
                resourceName = "Snark Swarm";
                if(g_PlayerSnarkNests.exists(steamID))
                {
                    SnarkNestData@ snarkData = cast<SnarkNestData@>(g_PlayerSnarkNests[steamID]);
                    if(snarkData !is null)
                    {
                        current = snarkData.GetAbilityCharge();
                        maximum = snarkData.GetAbilityMax();
                        resourceInfo += "[Snark Swarm Size: " + formatFloat(snarkData.GetSnarkCount(), "f", 0, 0) + "]";
                        if (stats !is null && stats.GetSkillLevel(SkillID::SKILL_SWARMER_SNARKDUPLICATE) > 0)
                            resourceInfo += " [Duplicate Chance: " + formatFloat(snarkData.GetDuplicateChance() * 100.0f, "f", 0, 2) + "%]";
                    }
                }
                break;

            case PlayerClass::CLASS_ARTILLERY:
                resourceName = "Mortar Strike";
                if(g_PlayerMortarStrikes.exists(steamID))
                {
                    MortarStrikeData@ mortar = cast<MortarStrikeData@>(g_PlayerMortarStrikes[steamID]);
                    if(mortar !is null)
                    {
                        current = mortar.GetAbilityCharge();
                        maximum = mortar.GetAbilityMax();
                        resourceInfo += "[Mortar DMG: " + formatFloat(mortar.GetScaledMortarDamage(), "f", 0, 2) + "] ";

                        resourceInfo += "[Cluster DMG: " + formatFloat(mortar.GetScaledClusterDamage(), "f", 0, 2) + " x " + mortar.GetScaledClusterCount() + "]\n";

                        resourceInfo += "[Mortar Radius: " + formatFloat(mortar.GetClusterRadius() / 16.0f, "f", 0, 2) + "ft] ";

                        if(stats !is null && stats.GetSkillLevel(SkillID::SKILL_ARTILLERY_INCIDIARYDAMAGE) > 0)
                        resourceInfo += "[Fire DMG: " + formatFloat(mortar.GetScaledIncendiaryDamage(), "f", 0, 2) + " x " + formatFloat(mortar.GetMortarIncendiaryDuration(), "f", 0, 2) + "s] ";
                    }
                }
                break;
        }

        if(maximum <= 0.0f) continue;

        string hudText = resourceName + ": (" + int(current) + "/" + int(maximum) + ") - " + GetResourceBar(current, maximum) + "\n" + resourceInfo;
        g_PlayerFuncs.HudMessage(pPlayer, params, hudText);
    }
}
