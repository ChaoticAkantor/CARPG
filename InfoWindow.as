// Sends the MOTD GUI window to the player.
// The title is set via ServerName, text is split into 32-char chunks,
// then the server name is restored when done.
void ShowInfoMOTD(CBasePlayer@ pPlayer, const string& in szTitle, const string& in szMessage)
{
    if(pPlayer is null)
        return;

    // Set the window title bar.
    NetworkMessage title(MSG_ONE_UNRELIABLE, NetworkMessages::ServerName, pPlayer.edict());
    title.WriteString(szTitle);
    title.End();

    // 32-char sending buffer, matching the SCXPM ShowMOTD chunk size.
    uint iChars = 0;
    string szChunk = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";

    for(uint i = 0; i < szMessage.Length(); i++)
    {
        szChunk.SetCharAt(iChars, char(szMessage[i]));
        iChars++;
        if(iChars == 32)
        {
            NetworkMessage msg(MSG_ONE_UNRELIABLE, NetworkMessages::MOTD, pPlayer.edict());
            msg.WriteByte(0); // 0 = more data follows.
            msg.WriteString(szChunk);
            msg.End();
            iChars = 0;
        }
    }

    // Send any remaining characters that didn't fill a full chunk.
    if(iChars > 0)
    {
        szChunk.Truncate(iChars);
        NetworkMessage msg(MSG_ONE_UNRELIABLE, NetworkMessages::MOTD, pPlayer.edict());
        msg.WriteByte(0);
        msg.WriteString(szChunk);
        msg.End();
    }

    // 1 = end of MOTD, causes the window to open on the client.
    NetworkMessage endMsg(MSG_ONE_UNRELIABLE, NetworkMessages::MOTD, pPlayer.edict());
    endMsg.WriteByte(1);
    endMsg.WriteString("\n");
    endMsg.End();

    // Restore the actual server name.
    NetworkMessage restore(MSG_ONE_UNRELIABLE, NetworkMessages::ServerName, pPlayer.edict());
    restore.WriteString(g_EngineFuncs.CVarGetString("hostname"));
    restore.End();
}

// Looks up the player's current class and displays its description.
void ShowInfo(CBasePlayer@ pPlayer)
{
    if(pPlayer is null)
        return;

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(!g_PlayerRPGData.exists(steamID))
    {
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "[CARPG] No class data found.\n");
        return;
    }

    PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
    if(data is null || data.GetCurrentClass() == PlayerClass::CLASS_NONE)
    {
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK,
            "[CARPG] No class selected. Type 'class' to choose one.\n");
        return;
    }

    string szTitle = "CARPG Info - Class: " + data.GetClassName(data.GetCurrentClass());
    string szDesc = "[CARPG]\n"
        + "Commands:\n"
        + "Type 'UseAbility' to activate your class ability, or bind it to a button. For example: Bind mouse3 \"say UseAbility\" to use your class ability.\n"
        + "Type '/class' to select your class.\n"
        + "Type '/skills' to spend skillpoints.\n"
        + "Type '/challenges' to view challenges and completed progress.\n"
        + "Type '/info' or '/help' to see CARPG info.\n"
        + "Type '/difficulty' or '/scaling' to see player damage scaling.\n"
        + "Type '/hudsettings' to customize HUD colors and positions.\n"
        + "Admins: type '/mapsettings' to configure this map's CARPG mode.\n"
        + "Admins: type '/adminlist' to manage CARPG admins.\n\n"
        + "[XP]\n"
        + "Gain score to earn XP and increase your Class Level, awarding you with skillpoints and also contributing towards your next Prestige.\n\n"
        + "[Medals]\n"
        + "Each medal you hold grants +5% bonus XP. Medals are granted for completing challenges or being awarded by admins.\n\n"
        + "[Prestige]\n"
        + "Each prestige level grants +1 Skillpoint.\n\n"
        + "[Skills]\n"
        + "Earn skillpoints by leveling up. Skills have no cap, but give diminishing returns after a soft cap.\n\n"
        + "[Challenges]\n"
        + "Complete challenges to earn medals and bonus XP.\n\n"
        + "[Skills]\n"
            + GetSkillDescriptions(data.GetCurrentClass()) + "\n"
        + "[Class Ability]\n";
            szDesc += GetClassDescription(data.GetCurrentClass());

    ShowInfoMOTD(pPlayer, szTitle, szDesc);
}

// Lists every skill available to the class with its per-level effect.
string GetSkillDescriptions(PlayerClass pClass)
{
    string result = "";
    array<SkillID> skills = GetStandardSkillIDs();
    array<SkillID> classSkills = GetClassSkillIDs(pClass);
    for(uint i = 0; i < classSkills.length(); i++)
        skills.insertLast(classSkills[i]);

    for(uint i = 0; i < skills.length(); i++)
    {
        int idx = int(skills[i]);
        if(idx < 0 || idx >= int(g_SkillDefs.length()) || g_SkillDefs[idx] is null)
            continue;
        result += g_SkillDefs[idx].name + ": " + g_SkillDefs[idx].GetDescription(1) + "\n";
    }
    return result;
}

// Returns the description string for the given class.
string GetClassDescription(PlayerClass pClass)
{
    switch(pClass)
    {
        case PlayerClass::CLASS_MEDIC:
            return
                "{Heal}\n\n"
                "Cost all charge to activate.\n"
                "Heals allies (players and friendly NPCs including minions) in a very large radius.\n" 
                "Healing is dealt as a percentage of the target's max health.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_VAMPIRE:
            return
                "{Bloodlust}\n\n"
                "Can heal and recharge ability by dealing damage.\n"
                "Activating Bloodlust doubles lifesteal and drains ability charge; its charge will drain faster, the longer it is used.\n"
                "Can be ended early by activating again, but costs a percentage of ability charge.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_ENGINEER:
            return
                "{Sentry Turret}\n\n"
                "Can be recalled for a cost by activating again, but costs a percentage of ability charge.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_ROBOMANCER:
            return
                "{Robogrunt Minions}\n\n"
                "Can summon friendly Androids or Robots and choose their weapon type, HP varies by type.\n"
                "Can fabricate support items: Health, Battery, and Ammo (bullet type only).\n"
                "Robogrunts have 80% resistance to damage except for explosion, shock, frost, acid and energy types.\n"
                "Minion movement and attack speed is increased.\n"
                "Minion limit depends on minion type and points reserved.\n"
                "Can be commanded with Sven NPC keybinds.\n"
                "Minion menu can also be used to teleport or kill all minions.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_XENOMANCER:
            return
                "{Xen Minions}\n\n"
                "Can summon different friendly Xen Creatures, HP varies by type.\n"
                "Minion movement and attack speed is increased, varies by type.\n"
                "Minion limit depends on minion type and points reserved.\n"
                "Can be commanded with Sven NPC keybinds.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_NECROMANCER:
            return
                "{Undead Minions}\n\n"
                "Can summon different friendly Undead Creatures, HP and damage varies by type.\n"
                "Undead Creatures have higher health than other minion types.\n"
                "Minion movement and attack speed is increased, varies by type.\n"
                "Minion limit depends on minion type and points reserved.\n"
                "Can be commanded with Sven NPC keybinds.\n"
                "Minion menu can also be used to teleport or kill all minions.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_FROSTGUARD:
            return
                "{Ice Shield}\n\n"
                "Ice Shield will absorb all damage until it shatters and has it's own HP.\n"
                "Can be ended early by activating again, but costs a percentage of ability charge.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_SHOCKTROOPER:
            return
                "{Super Shockrifle}\n\n"
                "Equips a supercharged version of the Shockrifle.\n"
                "Damage dealt to monsters recharges your ability by a small amount, regardless of your equipped weapon.\n"
                "Ability will not recharge over time while you have a Shockrifle.\n"
                "Picking up any Shockroach will convert it to a Super Shockroach.\n"
                "Alt-fire will restore AP for allies hit by the beams.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_CLOAKER:
            return
                "{Cloak}\n"
                "Activating Cloak will grant invisibility.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";


        case PlayerClass::CLASS_FIREBUG:
            return
                "{Dragon's Breath Ammo}\n\n"
                "Dragon's Breath rounds, which grant added damage and a damage over time effect to ALL weapons.\n"
                "Added damage and damage over time only apply to direct hits, but added damage is dealt in a radius.\n"
                "Activating the ability will consume all charge and add more rounds to the ammo pool.\n"
                "Shots consume a number of rounds based on the ammo type used.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_SWARMER:
            return
                "{Super Snark Swarm}\n\n"
                "Release a small swarm of supercharged Snarks at high velocity to attack enemies.\n"
                "Supercharged Snarks are larger and have increased health and damage.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        case PlayerClass::CLASS_ARTILLERY:
            return
                "{Mortar Strike}\n\n"
                "Target the ground or a monster and activate the ability to call a delayed mortar strike.\n"
                "More skills can be unlocked to add extra effects to this ability.\n"
                "Type skills to spend skillpoints.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";

        default:
            return
                "No class is selected!\n\n"
                "Type 'class' in chat to select one.\n"
                "Type in console: Bind mouse3 \"say UseAbility\" to use your Class Ability.\n";
    }
}
