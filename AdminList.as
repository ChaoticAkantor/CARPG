array<string> g_AdminList = {
    //"STEAM_0:1:21530096",
    //"STEAM_0:0:2883221",
    //"STEAM_0:1:20587240"
};

bool IsListedAdmin(const string& in steamID)
{
    return !steamID.IsEmpty() && g_AdminList.find(steamID) >= 0;
}

bool IsAdmin(CBasePlayer@ pPlayer)
{
    if(pPlayer is null)
        return false;

    return g_PlayerFuncs.AdminLevel(pPlayer) >= ADMIN_YES
        || IsListedAdmin(g_EngineFuncs.GetPlayerAuthId(pPlayer.edict()));
}

bool AddAdmin(const string& in steamID)
{
    if(steamID.IsEmpty() || IsListedAdmin(steamID))
        return false;

    g_AdminList.insertLast(steamID);
    return true;
}

bool RemoveAdmin(const string& in steamID)
{
    if(g_AdminList.length() <= 1)
        return false;

    int index = g_AdminList.find(steamID);
    if(index < 0)
        return false;

    g_AdminList.removeAt(index);
    return true;
}
