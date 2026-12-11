#pragma dynamic 250000
#pragma newdecls required
#pragma semicolon 1

#include <sourcemod>
#include <autoexecconfig>
#include <SteamWorks>
#include <discord>
#include <discord_utilities>

#undef REQUIRE_PLUGIN
#include <adminmenu>
#include <calladmin>
#include <sourcebanspp>
#include <sourcecomms>
#define USES_CHAT_COLORS
#include <shavit>
#include <multicolors>
#include <bugreport>
#include <basecomm>
#include <materialadmin>
#define REQUIRE_PLUGIN

#include "discord_utilities/global.sp"
#include "discord_utilities/natives.sp"
#include "discord_utilities/discordrequest.sp"
#include "discord_utilities/function.sp"
#include "discord_utilities/forwards.sp"
#include "discord_utilities/sql.sp"
#include "discord_utilities/modules.sp"
#include "discord_utilities/adminmenu.sp"

public Plugin myinfo =
{
	name = PLUGIN_NAME,
	author = PLUGIN_AUTHOR,
	description = PLUGIN_DESC,
	version = PLUGIN_VERSION,
	url = PLUGIN_URL
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	g_bLateLoad = late;

	RegPluginLibrary("DiscordUtilities");

	CreateNative("DU_IsChecked", Native_IsChecked);
	CreateNative("DU_IsMember", Native_IsDiscordMember);
	CreateNative("DU_GetUserId", Native_GetUserId);
	CreateNative("DU_GetUserIdBySteamId", Native_GetUserIdBySteamId);
	CreateNative("DU_RefreshClients", Native_RefreshClients);
	CreateNative("DU_GetIP", Native_GetIP);
	CreateNative("DU_CheckRole", Native_CheckRole);
	CreateNative("DU_AddRole", Native_AddRole);
	CreateNative("DU_DeleteRole", Native_DeleteRole);
	CreateNative("DU_SendMessage", Native_SendMessage);
	CreateNative("DU_SendEmbed", Native_SendEmbed);
	CreateNative("DU_GetUniqueCode", Native_GetUniqueCode);
	CreateNative("DU_GetAvatarURL", Native_GetAvatarURL);
	CreateNative("DU_IsBotConnected", Native_IsBotConnected);
	CreateNative("DU_UnlinkAccount", Native_UnlinkAccount);
	CreateNative("DU_ReloadConfig", Native_ReloadConfig);

	g_hOnLinkedAccount = new GlobalForward("DU_OnLinkedAccount", ET_Ignore, Param_Cell, Param_String, Param_String, Param_String);
	g_hOnAccountRevoked = new GlobalForward("DU_OnAccountRevoked", ET_Ignore, Param_Cell, Param_String);
	g_hOnCheckedAccounts = new GlobalForward("DU_OnCheckedAccounts", ET_Event, Param_String, Param_String, Param_String);
	g_hOnClientLoaded = new GlobalForward("DU_OnClientLoaded", ET_Ignore, Param_Cell);
	g_hOnBlockedCommandUse = new GlobalForward("DU_OnBlockedCommandUse", ET_Event, Param_Cell, Param_String);

	return APLRes_Success;
}

public void OnPluginStart()
{
	RegAdminCmd("sm_checkrole", Command_CheckRole, ADMFLAG_ROOT, "Check if you have a Discord role by role ID.");
	RegAdminCmd("sm_addrole", Command_AddRole, ADMFLAG_ROOT, "Add a Discord role to yourself by role ID.");
	RegAdminCmd("sm_deleterole", Command_DeleteRole, ADMFLAG_ROOT, "Remove a Discord role from yourself by role ID.");
	RegAdminCmd("sm_du_reload", Command_ReloadConfig, ADMFLAG_CONFIG, "Reload Discord Utilities configuration and bot listeners.");
	RegAdminCmd("sm_du_status", Command_Status, ADMFLAG_GENERIC, "Show Discord Utilities connection and module status.");

	g_smRateLeft = new StringMap();
	g_smRateReset = new StringMap();
	g_smRateLimit = new StringMap();
	g_aCallAdmin_ReportedList = new ArrayList(ByteCountToCells(64));

	char sBuffer[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, sBuffer, sizeof(sBuffer), "configs/du/");
	if (!DirExists(sBuffer))
	{
		CreateDirectory(sBuffer, 511);
	}
	BuildPath(Path_SM, g_sLastMapPath, sizeof(g_sLastMapPath), "configs/du/discord_lastmap.txt");

	AddCommandListener(Command_AdminChat, "sm_chat");

	CreateCvars();

	LoadTranslations("common.phrases");
	LoadTranslations("Discord-Utilities.phrases");

	if (LibraryExists("adminmenu"))
	{
		TopMenu topmenu = GetAdminTopMenu();
		if (topmenu != null)
		{
			OnAdminMenuReady(topmenu);
		}
	}

	if (g_bLateLoad)
	{
		OnAllPluginsLoaded();
		OnConfigsExecuted();
		CreateTimer(7.0, Timer_RefreshClients, _, TIMER_FLAG_NO_MAPCHANGE);
		CreateTimer(10.0, VerifyAccounts, _, TIMER_FLAG_NO_MAPCHANGE);
	}
}
