/*
Replaces default Sven Co-op weapons/items with custom weapon pack equivalents.
Toggle is server wide, saved to a store file and changed from the CARPG settings menu (admins).
Original author: KometFox.
*/

const string WEAPON_REPLACER_PATH = "scripts/plugins/store/weapon_replacer.txt";
const float flWeaponReplaceDelay = 2.0f / 30.0f; // Entity must finish spawning before it can be swapped.

bool g_bWeaponReplacerEnabled = false;
dictionary g_WeaponReplacements; // Sven classname -> replacement classname.

void AddWeaponReplacement(const string& in szOriginal, const string& in szReplacement)
{
    g_WeaponReplacements[szOriginal] = szReplacement;
}

void InitializeWeaponReplacer()
{
    g_WeaponReplacements.deleteAll();

    // Replace Weapons.
    //AddWeaponReplacement("weapon_crowbar", "weapon_ins2kabar");
    //AddWeaponReplacement("weapon_pipewrench", "weapon_csknife");
    //AddWeaponReplacement("weapon_9mmhandgun", "weapon_csglock18");
    //AddWeaponReplacement("weapon_357", "weapon_csdeagle");
    //AddWeaponReplacement("weapon_eagle", "weapon_csdeagle");
    //AddWeaponReplacement("weapon_shotgun", "weapon_m3");
    //AddWeaponReplacement("weapon_9mmAR", "weapon_mp5navy");
    //AddWeaponReplacement("weapon_uzi", "weapon_ump45");
    //AddWeaponReplacement("weapon_uziakimbo", "weapon_p90");
    //AddWeaponReplacement("weapon_m16", "weapon_m4a1");
    //AddWeaponReplacement("weapon_m249", "weapon_csm249");
    //AddWeaponReplacement("weapon_rpg", "weapon_ins2at4");
    //AddWeaponReplacement("weapon_handgrenade", "weapon_hegrenade");
    //AddWeaponReplacement("weapon_crossbow", "weapon_sg550"); // Crossbow replaced with second sniper rifle.
    //AddWeaponReplacement("weapon_sniperrifle", "weapon_scout");
    //AddWeaponReplacement("weapon_egon", "weapon_ins2m2");

    // Replace ammo with weapons for hardcore ammo amounts.
    //AddWeaponReplacement("ammo_9mmclip", "weapon_glock");
    //AddWeaponReplacement("ammo_9mmbox", "weapon_mp5");
    //AddWeaponReplacement("ammo_9mmAR", "weapon_mp5");
    //AddWeaponReplacement("ammo_uziclip", "weapon_uzi");
    //AddWeaponReplacement("ammo_buckshot", "weapon_shotgun");
    //AddWeaponReplacement("ammo_357", "weapon_357");
    //AddWeaponReplacement("ammo_556", "weapon_m249");
    //AddWeaponReplacement("ammo_556clip", "weapon_m16");
    //AddWeaponReplacement("ammo_crossbow", "weapon_crossbow");
    //AddWeaponReplacement("ammo_762", "weapon_sniperrifle");
    //AddWeaponReplacement("ammo_ARgrenades", "item_battery");
    //AddWeaponReplacement("ammo_gaussclip", "weapon_gauss");
    //AddWeaponReplacement("ammo_rpgclip", "item_battery");
    //AddWeaponReplacement("ammo_spore", "item_battery");
    //AddWeaponReplacement("ammo_sporeclip", "item_battery");

    // Replace They Hunger weapons with Insurgency weapons.
    //AddWeaponReplacement("weapon_spanner", "weapon_ins2kukri");
    //AddWeaponReplacement("weapon_colt1911", "weapon_ins2m1911");
    //AddWeaponReplacement("weapon_sawedoff", "weapon_ins2ithaca");
    //AddWeaponReplacement("weapon_tommygun", "weapon_ins2m1928");
    //AddWeaponReplacement("weapon_m16a1", "weapon_ins2m16a1");
    //AddWeaponReplacement("weapon_m14", "weapon_ins2m21");
    //AddWeaponReplacement("weapon_greasegun", "weapon_ins2l2a3");
    //AddWeaponReplacement("weapon_teslagun", "weapon_ins2m2");

    LoadWeaponReplacerSetting();
}

void LoadWeaponReplacerSetting()
{
    g_bWeaponReplacerEnabled = false;

    File@ file = g_FileSystem.OpenFile(WEAPON_REPLACER_PATH, OpenFile::READ);
    if(file !is null && file.IsOpen())
    {
        string line;
        file.ReadLine(line);
        g_bWeaponReplacerEnabled = atoi(line) != 0;
        file.Close();
    }
}

void SaveWeaponReplacerSetting()
{
    File@ file = g_FileSystem.OpenFile(WEAPON_REPLACER_PATH, OpenFile::WRITE);
    if(file is null || !file.IsOpen())
    {
        g_Game.AlertMessage(at_console, "CARPG: Could not save weapon replacer setting to " + WEAPON_REPLACER_PATH + "\n");
        return;
    }

    file.Write(g_bWeaponReplacerEnabled ? "1\n" : "0\n");
    file.Close();
}

void SetWeaponReplacerEnabled(bool bEnabled)
{
    if(g_bWeaponReplacerEnabled == bEnabled)
        return;

    g_bWeaponReplacerEnabled = bEnabled;
    SaveWeaponReplacerSetting();

    if(bEnabled)
        ReplaceWorldWeapons();
}

// Held weapons are replaced too, the intent is to fully remove vanilla weapons.
bool CanReplaceEntity(CBaseEntity@ pEntity)
{
    return pEntity !is null;
}

void ReplaceEntity(CBaseEntity@ pEntity, const string& in szReplacement)
{
    Vector vecOrigin = pEntity.pev.origin;
    g_EntityFuncs.Remove(pEntity);

    CBaseEntity@ pNewItem = g_EntityFuncs.Create(szReplacement, vecOrigin, g_vecZero, false);
    if(pNewItem !is null)
        pNewItem.pev.spawnflags = 1024; // Stops the replacement respawning where it lay.
}

// Swaps everything already in the map, used on map activation and when the toggle is switched on.
void ReplaceWorldWeapons()
{
    if(!g_bWeaponReplacerEnabled || g_WeaponReplacements.isEmpty())
        return;

    array<string>@ keys = g_WeaponReplacements.getKeys();
    for(uint i = 0; i < keys.length(); ++i)
    {
        string szReplacement = string(g_WeaponReplacements[keys[i]]);
        CBaseEntity@ pEntity = null;
        while((@pEntity = g_EntityFuncs.FindEntityByClassname(pEntity, keys[i])) !is null)
        {
            if(CanReplaceEntity(pEntity))
                ReplaceEntity(pEntity, szReplacement);
        }
    }
}

void ReplaceEntityByHandle(EHandle hEntity, string szReplacement)
{
    CBaseEntity@ pEntity = hEntity.GetEntity();
    if(CanReplaceEntity(pEntity))
        ReplaceEntity(pEntity, szReplacement);
}

HookReturnCode WeaponReplacerEntityCreated(CBaseEntity@ pEntity)
{
    // Cheap early outs so a timer is only ever scheduled for entities that will be replaced.
    if(!g_bWeaponReplacerEnabled || pEntity is null || g_WeaponReplacements.isEmpty())
        return HOOK_CONTINUE;

    string szClassname = pEntity.pev.classname;
    if(!g_WeaponReplacements.exists(szClassname))
        return HOOK_CONTINUE;

    g_Scheduler.SetTimeout("ReplaceEntityByHandle", flWeaponReplaceDelay, EHandle(pEntity), string(g_WeaponReplacements[szClassname]));
    return HOOK_CONTINUE;
}
