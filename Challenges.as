/* Challenge system. Challenges reward class XP and medals and can only be completed once per player. */

class Challenge
{
    string id;          // Unique key used by ChallengeComplete and saved to player data. No spaces or commas.
    string name;
    string description;
    int xpReward;
    int medalReward;
}

array<Challenge@> g_Challenges;

// Adds a challenge to the list. Ignored if the id is already registered.
void AddChallenge(const string& in id, const string& in name, const string& in description, int xpReward, int medalReward)
{
    if(FindChallenge(id) !is null)
        return;

    Challenge c;
    c.id = id;
    c.name = name;
    c.description = description;
    c.xpReward = Math.max(0, xpReward);
    c.medalReward = Math.max(0, medalReward);
    g_Challenges.insertLast(c);
}

Challenge@ FindChallenge(const string& in id)
{
    for(uint i = 0; i < g_Challenges.length(); i++)
    {
        if(g_Challenges[i].id == id)
            return g_Challenges[i];
    }
    return null;
}

// Define all challenges here.
void InitializeChallenges()
{
    g_Challenges.resize(0);
    // AddChallenge("example_id", "Example Challenge", "Description shown in the challenge window.", XP, MEDALS);

    // Teamplay.
    AddChallenge("getrevived", "Second Chance", "Revive, or be revived by another player.", 50, 1);
    AddChallenge("reviveunderwater", "Glub blub blub", "Revive, or be revived underwater.", 50, 1);
    AddChallenge("2players", "Wingman", "Play on a sever with at least 2 players.", 50, 1);
    AddChallenge("4players", "Squad", "Play on a sever with at least 4 players.", 50, 1);

    // Survival.
    AddChallenge("criticalhit", "Critical Hit", "Deal over 100 damage in a single hit.", 50, 1);
    AddChallenge("surviveunderwater", "What Gills?", "Survive underwater for longer than 60s.", 50, 1);
    AddChallenge("survivefall", "Broken Legs", "Survive a fatal fall.", 50, 1);
    AddChallenge("neardeath", "Near Death Experience", "Survive with only 1HP remaining.", 100, 1);
    AddChallenge("ninelives", "Nine Lives", "Survive after taking more than 100 damage in a single hit.", 100, 1);

    // Kills. Kills count for everyone on the server, even if no damage is dealt.
    AddChallenge("barnaclekills", "Eat This", "Kill 50 Barnacles.", 250, 1);
    AddChallenge("headcrabkills", "Head Humpers", "Kill 100 Headcrabs.", 500, 1);
    AddChallenge("zombiekills", "The Residents Are Evil", "Kill 100 Zombies.", 500, 1);
    AddChallenge("humangruntkills", "Surface Tension", "Kill 100 Grunt Soldiers.", 1000, 1);
    AddChallenge("vortigauntkills", "Vortessence", "Kill 100 Vortigaunts.", 500, 1);
    AddChallenge("houndeyekills", "Sonic Boom", "Kill 100 Houndeyes.", 500, 1);
    AddChallenge("bullsquidkills", "Angry Squid", "Kill 100 Bullsquids.", 500, 1);
    AddChallenge("gonomekills", "Biohazard", "Kill 50 Gonomes.", 1000, 1);
    AddChallenge("ichykills", "Gaping Maw", "Kill 50 Ichthyosaur.", 500, 1);
    AddChallenge("robogruntkills", "Terminator", "Kill 50 Robogrunts.", 1000, 1);
    AddChallenge("hassnkills", "Cloak & Dagger", "Kill 50 Female Assassins.", 1000, 1);
    AddChallenge("massnkills", "Redacted", "Kill 50 Blackops Soldiers.", 1000, 1);
    AddChallenge("babygargkills", "Not So Gargantuan", "Kill 5 Baby Gargantua.", 1000, 1);
    AddChallenge("gargantuakills", "Gargantuan", "Kill 5 Gargantua.", 5000, 2);
    AddChallenge("bigmommakills", "Broodmother", "Kill 5 Gonarch.", 5000, 2);
    AddChallenge("nihilanthkills", "Resonance Cascade", "Kill a Nihilanth.", 5000, 5);

    // Leveling.
    AddChallenge("classmax1", "Accomplished", "Reach the maximum level with one class.", 1000, 1);
    AddChallenge("classmax2", "Well Trained", "Reach the maximum level with two classes.", 5000, 2);
    AddChallenge("classmax3", "Decorated", "Reach the maximum level with three classes.", 10000, 3);

    // Prestige.
    AddChallenge("prestige1", "Determined", "Reach Prestige 1.", 1000, 1);
    AddChallenge("prestige5", "Getting Serious", "Reach Prestige 5.", 5000, 5);
    AddChallenge("prestige10", "Addicted", "Reach Prestige 10.", 10000, 10);
    AddChallenge("prestige25", "Fanatic", "Reach Prestige 25.", 25000, 25);
    AddChallenge("prestige50", "Obsessed", "Reach Prestige 50.", 50000, 50);
    AddChallenge("prestige100", "Mental", "Reach Prestige 100.", 100000, 100);
    AddChallenge("prestige250", "Insane", "Reach Prestige 250.", 20000, 0);
    AddChallenge("prestige500", "Seriously!?", "Reach Prestige 500.", 500000, 0);

}

dictionary g_UnderwaterStart; // Steam ID -> time the player went underwater.

// Maps a monster classname to its kill challenge id and the kills required.
bool GetKillChallenge(const string& in classname, string& out id, int& out goal)
{
    if(classname == "monster_barnacle")                     { id = "barnaclekills"; goal = 50; }
    else if(classname == "monster_headcrab" || classname == "monster_babycrab") { id = "headcrabkills"; goal = 100; }
    else if(classname == "monster_zombie" || classname == "monster_zombie_barney" || classname == "monster_zombie_soldier") { id = "zombiekills"; goal = 100; }
    else if(classname == "monster_human_grunt")             { id = "humangruntkills"; goal = 100; }
    else if(classname == "monster_alien_slave")             { id = "vortigauntkills"; goal = 100; }
    else if(classname == "monster_houndeye")                { id = "houndeyekills"; goal = 100; }
    else if(classname == "monster_bullchicken")             { id = "bullsquidkills"; goal = 100; }
    else if(classname == "monster_gonome")                  { id = "gonomekills"; goal = 50; }
    else if(classname == "monster_ichthyosaur")             { id = "ichykills"; goal = 50; }
    else if(classname == "monster_robogrunt")               { id = "robogruntkills"; goal = 50; }
    else if(classname == "monster_human_assassin")          { id = "hassnkills"; goal = 50; }
    else if(classname == "monster_male_assassin")           { id = "massnkills"; goal = 50; }
    else if(classname == "monster_babygarg")                { id = "babygargkills"; goal = 5; }
    else if(classname == "monster_gargantua")               { id = "gargantuakills"; goal = 5; }
    else if(classname == "monster_bigmomma")                { id = "bigmommakills"; goal = 5; }
    else if(classname == "monster_nihilanth")               { id = "nihilanthkills"; goal = 1; }
    else
        return false;

    return true;
}

// Counts a kill towards the kill challenges of every player on the server.
void CountChallengeKill(CBaseEntity@ pVictim)
{
    if(pVictim is null)
        return;

    string targetname = string(pVictim.pev.targetname);
    if(targetname.StartsWith("_"))
        return; // Player minions.

    CBaseMonster@ pMonster = cast<CBaseMonster@>(pVictim);
    if(pMonster is null || pMonster.IsPlayerAlly())
        return;

    string id;
    int goal;
    if(!GetKillChallenge(pVictim.GetClassname(), id, goal))
        return;

    for(int i = 1; i <= g_Engine.maxClients; i++)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer is null || !pPlayer.IsConnected())
            continue;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(!g_PlayerRPGData.exists(steamID))
            continue;

        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data is null || data.HasCompletedChallenge(id))
            continue;

        if(data.AddKillCount(id) >= goal)
            ChallengeComplete(pPlayer, id);
    }
}

// Covers revives by any means (including the medkit weapon). The reviver is taken to be the nearest living player holding a medkit.
HookReturnCode ChallengePlayerRevived(CBasePlayer@ pPlayer)
{
    if(pPlayer is null || IsCARPGDisabledOnCurrentMap())
        return HOOK_CONTINUE;

    CBasePlayer@ pReviver = null;
    float bestDistance = 256.0f;
    for(int i = 1; i <= g_Engine.maxClients; i++)
    {
        CBasePlayer@ pOther = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pOther is null || pOther is pPlayer || !pOther.IsConnected() || !pOther.IsAlive())
            continue;

        CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>(pOther.m_hActiveItem.GetEntity());
        if(pWeapon is null || pWeapon.GetClassname() != "weapon_medkit")
            continue;

        float distance = (pOther.pev.origin - pPlayer.pev.origin).Length();
        if(distance < bestDistance)
        {
            bestDistance = distance;
            @pReviver = pOther;
        }
    }

    bool underwater = pPlayer.pev.waterlevel >= 3 || (pReviver !is null && pReviver.pev.waterlevel >= 3);

    ChallengeComplete(pPlayer, "getrevived");
    if(underwater)
        ChallengeComplete(pPlayer, "reviveunderwater");

    if(pReviver !is null)
    {
        ChallengeComplete(pReviver, "getrevived");
        if(underwater)
            ChallengeComplete(pReviver, "reviveunderwater");
    }

    return HOOK_CONTINUE;
}

HookReturnCode MonsterKilled(CBaseMonster@ pMonster, CBaseEntity@ pAttacker, int iGib)
{
    if(!IsCARPGDisabledOnCurrentMap())
        CountChallengeKill(pMonster);

    return HOOK_CONTINUE;
}

// Periodic checks for challenges that depend on player state.
void UpdateChallenges()
{
    int playerCount = g_PlayerFuncs.GetNumPlayers();

    for(int i = 1; i <= g_Engine.maxClients; i++)
    {
        CBasePlayer@ pPlayer = g_PlayerFuncs.FindPlayerByIndex(i);
        if(pPlayer is null || !pPlayer.IsConnected())
            continue;

        string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
        if(!g_PlayerRPGData.exists(steamID))
            continue;

        PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
        if(data is null)
            continue;

        // Class levels.
        int maxedClasses = 0;
        for(uint c = 0; c < g_ClassList.length(); c++)
        {
            ClassStats@ stats = data.GetClassStats(g_ClassList[c]);
            if(stats !is null && stats.IsMaxLevel())
                maxedClasses++;
        }
        if(maxedClasses >= 1) ChallengeComplete(pPlayer, "classmax1");
        if(maxedClasses >= 2) ChallengeComplete(pPlayer, "classmax2");
        if(maxedClasses >= 3) ChallengeComplete(pPlayer, "classmax3");

        // Prestige.
        int rank = data.GetRebirthRank();
        if(rank >= 1)   ChallengeComplete(pPlayer, "prestige1");
        if(rank >= 5)   ChallengeComplete(pPlayer, "prestige5");
        if(rank >= 10)  ChallengeComplete(pPlayer, "prestige10");
        if(rank >= 25)  ChallengeComplete(pPlayer, "prestige25");
        if(rank >= 50)  ChallengeComplete(pPlayer, "prestige50");
        if(rank >= 100) ChallengeComplete(pPlayer, "prestige100");
        if(rank >= 250) ChallengeComplete(pPlayer, "prestige250");
        if(rank >= 500) ChallengeComplete(pPlayer, "prestige500");

        // Players on the server.
        if(playerCount >= 2) ChallengeComplete(pPlayer, "2players");
        if(playerCount >= 4) ChallengeComplete(pPlayer, "4players");

        if(!pPlayer.IsAlive())
        {
            g_UnderwaterStart.delete(steamID);
            continue;
        }

        // Near death.
        if(pPlayer.pev.health > 0.0f && pPlayer.pev.health <= 1.0f)
            ChallengeComplete(pPlayer, "neardeath");

        // Underwater survival.
        if(pPlayer.pev.waterlevel >= 3)
        {
            double startTime = 0.0;
            if(!g_UnderwaterStart.get(steamID, startTime))
                g_UnderwaterStart.set(steamID, double(g_Engine.time));
            else if(g_Engine.time - startTime >= 60.0)
                ChallengeComplete(pPlayer, "surviveunderwater");
        }
        else
            g_UnderwaterStart.delete(steamID);
    }
}

// Completes a challenge for a player, awarding its XP and medals. Returns false if already completed or unknown.
bool ChallengeComplete(CBasePlayer@ pPlayer, const string& in id)
{
    if(pPlayer is null || !pPlayer.IsConnected())
        return false;

    Challenge@ challenge = FindChallenge(id);
    if(challenge is null)
    {
        g_Game.AlertMessage(at_console, "CARPG: Unknown challenge '" + id + "'.\n");
        return false;
    }

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    if(!g_PlayerRPGData.exists(steamID))
        return false;

    PlayerData@ data = cast<PlayerData@>(g_PlayerRPGData[steamID]);
    if(data is null || data.HasCompletedChallenge(id))
        return false;

    data.MarkChallengeCompleted(id);
    data.AddMedals(challenge.medalReward);

    ClassStats@ stats = data.GetCurrentClassStats();
    if(stats !is null)
        stats.AddXP(challenge.xpReward, pPlayer, data);

    g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "[CARPG] Challenge complete: " + challenge.name
        + " (+" + challenge.xpReward + " XP, +" + challenge.medalReward + " Medals)\n");
    g_SoundSystem.EmitSoundDyn(pPlayer.edict(), CHAN_STATIC, strChallengeUnlockSound, 1.0f, ATTN_NORM, 0, PITCH_NORM);
    data.SaveToFile();
    return true;
}

// Displays every challenge in the MOTD window, in the same style as the info window.
void ShowChallenges(CBasePlayer@ pPlayer)
{
    if(pPlayer is null)
        return;

    string steamID = g_EngineFuncs.GetPlayerAuthId(pPlayer.edict());
    PlayerData@ data = g_PlayerRPGData.exists(steamID) ? cast<PlayerData@>(g_PlayerRPGData[steamID]) : null;
    if(data is null)
    {
        g_PlayerFuncs.ClientPrint(pPlayer, HUD_PRINTTALK, "[CARPG] No player data found.\n");
        return;
    }

    int completed = 0;
    string szList = "";
    for(uint i = 0; i < g_Challenges.length(); i++)
    {
        Challenge@ c = g_Challenges[i];
        bool done = data.HasCompletedChallenge(c.id);
        if(done) completed++;

        szList += (done ? "[Completed] " : "[ ] ") + c.name + "\n"
            + c.description + "\n"
            + "Reward: " + c.xpReward + " XP, " + c.medalReward + " Medals\n\n";
    }
    if(g_Challenges.length() == 0)
        szList = "There are no challenges available.\n";

    string szDesc = "Medals: " + data.GetMedals() + " (+" + int(data.GetMedalXPBonus() * 100.0f + 0.5f) + "% XP)\n"
        + "Completed: " + completed + "/" + g_Challenges.length() + "\n\n" + szList;

    ShowInfoMOTD(pPlayer, "CARPG Challenges", szDesc);
}
