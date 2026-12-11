public void OnPluginEnd()
{
	KillBot();
	delete g_hDB;
	delete g_hFinalMemberList;
	delete g_aCallAdmin_ReportedList;
	delete g_smRateLimit;
	delete g_smRateReset;
	delete g_smRateLeft;
}

public void OnLibraryAdded(const char[] szLibrary)
{
	if (StrEqual(szLibrary, "sourcebans++")) g_bSourceBans = true;
	else if (StrEqual(szLibrary, "sourcecomms++")) g_bSourceComms = true;
	else if (StrEqual(szLibrary, "calladmin")) g_bCallAdmin = true;
	else if (StrEqual(szLibrary, "shavit")) g_bShavit = true;
	else if (StrEqual(szLibrary, "bugreport")) g_bBugReport = true;
	else if (StrEqual(szLibrary, "basecomm")) g_bBaseComm = true;
	else if (StrEqual(szLibrary, "materialadmin")) g_bMaterialAdmin = true;
}

public void OnLibraryRemoved(const char[] szLibrary)
{
	if (StrEqual(szLibrary, "sourcebans++")) g_bSourceBans = false;
	else if (StrEqual(szLibrary, "sourcecomms++")) g_bSourceComms = false;
	else if (StrEqual(szLibrary, "calladmin")) g_bCallAdmin = false;
	else if (StrEqual(szLibrary, "shavit")) g_bShavit = false;
	else if (StrEqual(szLibrary, "bugreport")) g_bBugReport = false;
	else if (StrEqual(szLibrary, "basecomm")) g_bBaseComm = false;
	else if (StrEqual(szLibrary, "materialadmin")) g_bMaterialAdmin = false;
	else if (StrEqual(szLibrary, "adminmenu")) g_hAdminMenu = null;
}

public void OnAllPluginsLoaded()
{
	if (!LibraryExists("discord-api"))
	{
		SetFailState("[Discord-Utilities] This plugin requires \"Discord-API\" by Deathknife (https://github.com/Deathknife/sourcemod-discord).");
	}

	g_bSourceBans = LibraryExists("sourcebans++");
	g_bSourceComms = LibraryExists("sourcecomms++");
	g_bCallAdmin = LibraryExists("calladmin");
	g_bShavit = LibraryExists("shavit");
	g_bBugReport = LibraryExists("bugreport");
	g_bBaseComm = LibraryExists("basecomm");
	g_bMaterialAdmin = LibraryExists("materialadmin");
}

public void OnConfigsExecuted()
{
	LoadCvars();

	if (g_bCallAdmin)
	{
		CallAdmin_GetHostName(g_sServerName, sizeof(g_sServerName));
		if (g_aCallAdmin_ReportedList != null)
		{
			g_aCallAdmin_ReportedList.Clear();
		}
	}
	else
	{
		FindConVar("hostname").GetString(g_sServerName, sizeof(g_sServerName));
	}

	if (g_sBotToken[0] != '\0')
	{
		if (g_sViewIDCommand[0] != '\0' && !CommandExists(g_sViewIDCommand))
		{
			RegConsoleCmd(g_sViewIDCommand, Command_ViewId, "View your Discord verification code.");
		}

		if (g_hBot == null)
		{
			CreateBot();
		}

		ConnectToDatabase();
		LoadCommands();

		if (!CommandExists("sm_deleteaccount"))
		{
			RegAdminCmd("sm_deleteaccount", Command_DeleteAccount, ADMFLAG_ROOT, "Unlink a player's Discord account from the database.");
		}
	}

	StartVerificationTimer();
}

public void OnMapEnd()
{
	g_hVerifyTimer = null;
	KillBot();
}

public void OnMapStart()
{
	if (g_sMap_Webhook[0] == '\0')
	{
		return;
	}

	char PrevMap[64], map[PLATFORM_MAX_PATH], displayname[64], buffer[256];
	GetLastMap(PrevMap, sizeof(PrevMap));
	GetCurrentMap(map, sizeof(map));
	GetMapDisplayName(map, displayname, sizeof(displayname));

	g_cMap_Thumbnail.GetString(buffer, sizeof(buffer));
	ReplaceString(buffer, sizeof(buffer), "MAPNAME", displayname);

	if (!StrEqual(PrevMap, displayname))
	{
		DataPack data;
		CreateDataTimer(g_cMap_Delay.FloatValue, Timer_DisplayMapNotification, data, TIMER_FLAG_NO_MAPCHANGE);
		data.WriteString(displayname);
		data.WriteString(buffer);
	}
}

public Action Command_AdminChat(int client, const char[] command, int argc)
{
	if (g_sAdminChatRelay_Webhook[0] == '\0' || g_sAdminChatRelay_Mode[0] != '0')
	{
		return Plugin_Continue;
	}

	if (1 <= client <= MaxClients && IsClientInGame(client))
	{
		if (g_bBaseComm && BaseComm_IsClientGagged(client))
		{
			return Plugin_Continue;
		}

		char sMessage[256];
		GetCmdArgString(sMessage, sizeof(sMessage));
		SendChatRelay(client, sMessage, g_sAdminChatRelay_Webhook);
	}
	return Plugin_Continue;
}

public Action OnClientSayCommand(int client, const char[] command, const char[] sArgs)
{
	if (!g_bChatRelayEnabled || (g_sChatRelay_Webhook[0] == '\0' && g_sAdminChatRelay_Webhook[0] == '\0'))
	{
		return Plugin_Continue;
	}

	if (1 <= client <= MaxClients && IsClientInGame(client))
	{
		if (g_bBaseComm && BaseComm_IsClientGagged(client))
		{
			return Plugin_Continue;
		}
		if (!StrEqual(command, "say") && !StrEqual(command, "say_team"))
		{
			return Plugin_Continue;
		}
		if (IsChatTrigger())
		{
			return Plugin_Continue;
		}
		if (StrEqual(command, "say_team") && sArgs[0] == '@')
		{
			bool bAdmin = CheckCommandAccess(client, "", ADMFLAG_GENERIC);
			if (g_sAdminChatRelay_Mode[0] == '0')
			{
				SendChatRelay(client, sArgs[1], g_sAdminChatRelay_Webhook, bAdmin);
			}
			return Plugin_Continue;
		}
		if (StrEqual(command, "say") && sArgs[0] == '@')
		{
			if (g_sChatRelay_Webhook[0] != '\0')
			{
				SendChatRelay(client, sArgs[1], g_sChatRelay_Webhook, true, true);
			}
			return Plugin_Continue;
		}
		if (g_sAdminChatRelay_Mode[0] != '\0' && !StrEqual(g_sAdminChatRelay_Mode, "0", false) && g_sAdminChatRelay_Mode[1] == '\0')
		{
			if (g_sAdminChatRelay_Webhook[0] != '\0' && CheckAdminFlags(client, ReadFlagString(g_sAdminChatRelay_Mode)))
			{
				SendChatRelay(client, sArgs, g_sAdminChatRelay_Webhook);
			}
		}
		else if (g_sChatRelay_Webhook[0] != '\0')
		{
			SendChatRelay(client, sArgs, g_sChatRelay_Webhook);
		}
	}
	return Plugin_Continue;
}

public Action OnLogAction(Handle hSource, Identity ident, int client, int target, const char[] sMsg)
{
	if (g_sAdminLog_Webhook[0] == '\0' || client <= 0 || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}

	if (StrContains(sMsg, "sm_chat", false) != -1)
	{
		return Plugin_Continue;
	}

	SendAdminLog(client, sMsg);
	return Plugin_Continue;
}

public void OnClientDisconnect(int client)
{
	if (g_hDB != null && !IsFakeClient(client))
	{
		UpdatePlayer(client);
	}
}

public void OnClientConnected(int client)
{
	g_bChecked[client] = false;
	g_sAvatarURL[client][0] = '\0';
	g_bMember[client] = false;
	g_sUniqueCode[client][0] = '\0';
	g_sUserID[client][0] = '\0';
	g_bRoleGiven[client] = false;
}

public void OnClientPostAdminCheck(int client)
{
	if (IsFakeClient(client))
	{
		return;
	}

	if (g_hDB != null)
	{
		char szQuery[512], szSteamId[32];
		if (GetClientAuthId(client, AuthId_Steam2, szSteamId, sizeof(szSteamId)))
		{
			g_hDB.Format(szQuery, sizeof(szQuery), "SELECT userid, member FROM %s WHERE steamid = '%s'", g_sTableName, szSteamId);
			g_hDB.Query(SQLQuery_GetUserData, szQuery, GetClientUserId(client));
		}
	}

	FetchClientSteamAvatar(client);
}

public void OnSettingsChanged(ConVar convar, const char[] oldVal, const char[] newVal)
{
	if (StrEqual(oldVal, newVal, true))
	{
		return;
	}

	if (convar == g_cCallAdmin_Webhook) strcopy(g_sCallAdmin_Webhook, sizeof(g_sCallAdmin_Webhook), newVal);
	else if (convar == g_cCallAdmin_BotName) strcopy(g_sCallAdmin_BotName, sizeof(g_sCallAdmin_BotName), newVal);
	else if (convar == g_cCallAdmin_BotAvatar) strcopy(g_sCallAdmin_BotAvatar, sizeof(g_sCallAdmin_BotAvatar), newVal);
	else if (convar == g_cCallAdmin_Color) strcopy(g_sCallAdmin_Color, sizeof(g_sCallAdmin_Color), newVal);
	else if (convar == g_cCallAdmin_Content) strcopy(g_sCallAdmin_Content, sizeof(g_sCallAdmin_Content), newVal);
	else if (convar == g_cCallAdmin_FooterIcon) strcopy(g_sCallAdmin_FooterIcon, sizeof(g_sCallAdmin_FooterIcon), newVal);
	else if (convar == g_cBugReport_Webhook) strcopy(g_sBugReport_Webhook, sizeof(g_sBugReport_Webhook), newVal);
	else if (convar == g_cBugReport_BotName) strcopy(g_sBugReport_BotName, sizeof(g_sBugReport_BotName), newVal);
	else if (convar == g_cBugReport_BotAvatar) strcopy(g_sBugReport_BotAvatar, sizeof(g_sBugReport_BotAvatar), newVal);
	else if (convar == g_cBugReport_Color) strcopy(g_sBugReport_Color, sizeof(g_sBugReport_Color), newVal);
	else if (convar == g_cBugReport_Content) strcopy(g_sBugReport_Content, sizeof(g_sBugReport_Content), newVal);
	else if (convar == g_cBugReport_FooterIcon) strcopy(g_sBugReport_FooterIcon, sizeof(g_sBugReport_FooterIcon), newVal);
	else if (convar == g_cSourceBans_Webhook) strcopy(g_sSourceBans_Webhook, sizeof(g_sSourceBans_Webhook), newVal);
	else if (convar == g_cSourceBans_BotName) strcopy(g_sSourceBans_BotName, sizeof(g_sSourceBans_BotName), newVal);
	else if (convar == g_cSourceBans_BotAvatar) strcopy(g_sSourceBans_BotAvatar, sizeof(g_sSourceBans_BotAvatar), newVal);
	else if (convar == g_cSourceBans_Color) strcopy(g_sSourceBans_Color, sizeof(g_sSourceBans_Color), newVal);
	else if (convar == g_cSourceBans_PermaColor) strcopy(g_sSourceBans_PermaColor, sizeof(g_sSourceBans_PermaColor), newVal);
	else if (convar == g_cSourceBans_Content) strcopy(g_sSourceBans_Content, sizeof(g_sSourceBans_Content), newVal);
	else if (convar == g_cSourceBans_FooterIcon) strcopy(g_sSourceBans_FooterIcon, sizeof(g_sSourceBans_FooterIcon), newVal);
	else if (convar == g_cSourceComms_Webhook) strcopy(g_sSourceComms_Webhook, sizeof(g_sSourceComms_Webhook), newVal);
	else if (convar == g_cSourceComms_BotName) strcopy(g_sSourceComms_BotName, sizeof(g_sSourceComms_BotName), newVal);
	else if (convar == g_cSourceComms_BotAvatar) strcopy(g_sSourceComms_BotAvatar, sizeof(g_sSourceComms_BotAvatar), newVal);
	else if (convar == g_cSourceComms_Color) strcopy(g_sSourceComms_Color, sizeof(g_sSourceComms_Color), newVal);
	else if (convar == g_cSourceComms_PermaColor) strcopy(g_sSourceComms_PermaColor, sizeof(g_sSourceComms_PermaColor), newVal);
	else if (convar == g_cSourceComms_Content) strcopy(g_sSourceComms_Content, sizeof(g_sSourceComms_Content), newVal);
	else if (convar == g_cSourceComms_FooterIcon) strcopy(g_sSourceComms_FooterIcon, sizeof(g_sSourceComms_FooterIcon), newVal);
	else if (convar == g_cMap_Webhook) strcopy(g_sMap_Webhook, sizeof(g_sMap_Webhook), newVal);
	else if (convar == g_cMap_BotName) strcopy(g_sMap_BotName, sizeof(g_sMap_BotName), newVal);
	else if (convar == g_cMap_BotAvatar) strcopy(g_sMap_BotAvatar, sizeof(g_sMap_BotAvatar), newVal);
	else if (convar == g_cMap_Color) strcopy(g_sMap_Color, sizeof(g_sMap_Color), newVal);
	else if (convar == g_cMap_Content) strcopy(g_sMap_Content, sizeof(g_sMap_Content), newVal);
	else if (convar == g_cChatRelay_Enabled) g_bChatRelayEnabled = convar.BoolValue;
	else if (convar == g_cChatRelay_Webhook) strcopy(g_sChatRelay_Webhook, sizeof(g_sChatRelay_Webhook), newVal);
	else if (convar == g_cChatRelay_BlockList) ParseBlockList(newVal, g_sChatRelay_BlockList, MAX_BLOCKLIST_LIMIT, 64);
	else if (convar == g_cAdminChatRelay_Mode) strcopy(g_sAdminChatRelay_Mode, sizeof(g_sAdminChatRelay_Mode), newVal);
	else if (convar == g_cAdminChatRelay_Webhook) strcopy(g_sAdminChatRelay_Webhook, sizeof(g_sAdminChatRelay_Webhook), newVal);
	else if (convar == g_cAdminChatRelay_BlockList) ParseBlockList(newVal, g_sAdminChatRelay_BlockList, MAX_BLOCKLIST_LIMIT, 64);
	else if (convar == g_cAdminLog_Webhook) strcopy(g_sAdminLog_Webhook, sizeof(g_sAdminLog_Webhook), newVal);
	else if (convar == g_cAdminLog_BlockList) ParseBlockList(newVal, g_sAdminLog_BlockList, MAX_BLOCKLIST_LIMIT, 64);
	else if (convar == g_cVerificationChannelID)
	{
		strcopy(g_sVerificationChannelID, sizeof(g_sVerificationChannelID), newVal);
		TrimString(g_sVerificationChannelID);
		CreateBot();
	}
	else if (convar == g_cChatRelayChannelID)
	{
		strcopy(g_sChatRelayChannelID, sizeof(g_sChatRelayChannelID), newVal);
		TrimString(g_sChatRelayChannelID);
		CreateBot();
	}
	else if (convar == g_cAdminChatRelayChannelID)
	{
		strcopy(g_sAdminChatRelayChannelID, sizeof(g_sAdminChatRelayChannelID), newVal);
		TrimString(g_sAdminChatRelayChannelID);
		CreateBot();
	}
	else if (convar == g_cAdminCommandChannelID)
	{
		strcopy(g_sAdminCommandChannelID, sizeof(g_sAdminCommandChannelID), newVal);
		TrimString(g_sAdminCommandChannelID);
		CreateBot();
	}
	else if (convar == g_cGuildID)
	{
		strcopy(g_sGuildID, sizeof(g_sGuildID), newVal);
		TrimString(g_sGuildID);
	}
	else if (convar == g_cRoleID)
	{
		strcopy(g_sRoleID, sizeof(g_sRoleID), newVal);
		TrimString(g_sRoleID);
	}
	else if (convar == g_cAPIKey) strcopy(g_sAPIKey, sizeof(g_sAPIKey), newVal);
	else if (convar == g_cBotToken)
	{
		strcopy(g_sBotToken, sizeof(g_sBotToken), newVal);
		TrimString(g_sBotToken);
		if (g_sBotToken[0] != '\0')
		{
			CreateBot();
		}
		else
		{
			KillBot();
		}
	}
	else if (convar == g_cDNSServerIP)
	{
		strcopy(g_sServerIP, sizeof(g_sServerIP), newVal);
		ServerIP(g_sServerIP, sizeof(g_sServerIP));
	}
	else if (convar == g_cCheckInterval) StartVerificationTimer();
	else if (convar == g_cMessageCheckInterval)
	{
		if (g_hBot != null)
		{
			g_hBot.MessageCheckInterval = convar.FloatValue;
		}
	}
	else if (convar == g_cLinkCommand) strcopy(g_sLinkCommand, sizeof(g_sLinkCommand), newVal);
	else if (convar == g_cViewIDCommand) strcopy(g_sViewIDCommand, sizeof(g_sViewIDCommand), newVal);
	else if (convar == g_cInviteLink) strcopy(g_sInviteLink, sizeof(g_sInviteLink), newVal);
	else if (convar == g_cDiscordPrefix) strcopy(g_sDiscordPrefix, sizeof(g_sDiscordPrefix), newVal);
	else if (convar == g_cServerPrefix) strcopy(g_sServerPrefix, sizeof(g_sServerPrefix), newVal);
	else if (convar == g_cDatabaseName || convar == g_cTableName)
	{
		g_cTableName.GetString(g_sTableName, sizeof(g_sTableName));
		if (g_sBotToken[0] != '\0')
		{
			ConnectToDatabase();
		}
	}
}

public void GuildList(DiscordBot bawt, char[] id, char[] name, char[] icon, bool owner, int permissions, const bool listen)
{
	if (g_hBot != null)
	{
		g_hBot.GetGuildChannels(id, ChannelList, ChannelListAll, listen);
	}
}

public void GuildListAll(DiscordBot bot, ArrayList id, ArrayList name, ArrayList icon, ArrayList owner, ArrayList permissions, any data)
{
	/* Required non-null callback for SM 1.12+ WritePackFunction compatibility */
}

public void ChannelListAll(DiscordBot bot, char[] guild, ArrayList Channels, any data)
{
	/* Required non-null callback for SM 1.12+ WritePackFunction compatibility */
}

public void ChannelList(DiscordBot bawt, const char[] guild, DiscordChannel Channel, const bool listen)
{
	if (g_sBotToken[0] == '\0' || !HasAnyBotChannelConfigured())
	{
		return;
	}
	if (g_hBot == null || Channel == null)
	{
		return;
	}
	if (g_hBot.IsListeningToChannel(Channel))
	{
		return;
	}

	char id[DISCORD_ID_LENGTH], name[64];
	Channel.GetID(id, sizeof(id));
	Channel.GetName(name, sizeof(name));

	if (strlen(g_sChatRelayChannelID) > 10 && StrEqual(id, g_sChatRelayChannelID))
	{
		g_hBot.StartListeningToChannel(Channel, ChatRelayReceived);
	}

	if (strlen(g_sAdminChatRelayChannelID) > 10 && StrEqual(id, g_sAdminChatRelayChannelID))
	{
		bool bModeValid = (g_sAdminChatRelay_Mode[0] != '\0')
			&& ((g_sAdminChatRelay_Mode[0] == '0' && g_sAdminChatRelay_Mode[1] != '\0') || g_sAdminChatRelay_Mode[0] != '0');
		if (bModeValid)
		{
			g_hBot.StartListeningToChannel(Channel, AdminChatRelayReceived);
		}
	}

	if (strlen(g_sAdminCommandChannelID) > 10 && StrEqual(id, g_sAdminCommandChannelID))
	{
		g_hBot.StartListeningToChannel(Channel, ExecuteAdminCommands);
	}

	if (strlen(g_sVerificationChannelID) > 10 && StrEqual(id, g_sVerificationChannelID))
	{
		strcopy(g_sVerificationChannelName, sizeof(g_sVerificationChannelName), name);
		if (listen)
		{
			g_hBot.StartListeningToChannel(Channel, OnMessageReceived);
		}
	}
}

public void CallAdmin_OnServerDataChanged(ConVar convar, ServerData type, const char[] oldVal, const char[] newVal)
{
	if (type == ServerData_HostName)
	{
		CallAdmin_GetHostName(g_sServerName, sizeof(g_sServerName));
	}
}

public Action Command_CheckRole(int client, int args)
{
	if (client == 0 || g_sUserID[client][0] == '\0' || args != 1)
	{
		return Plugin_Handled;
	}
	char role[DISCORD_ID_LENGTH];
	GetCmdArg(1, role, sizeof(role));
	CheckingRole(g_sUserID[client], role, k_EHTTPMethodGET);
	return Plugin_Handled;
}

public Action Command_AddRole(int client, int args)
{
	if (client == 0 || g_sUserID[client][0] == '\0' || args != 1)
	{
		return Plugin_Handled;
	}
	char role[DISCORD_ID_LENGTH];
	GetCmdArg(1, role, sizeof(role));
	ManagingRole(g_sUserID[client], role, k_EHTTPMethodPUT);
	return Plugin_Handled;
}

public Action Command_DeleteRole(int client, int args)
{
	if (client == 0 || g_sUserID[client][0] == '\0' || args != 1)
	{
		return Plugin_Handled;
	}
	char role[DISCORD_ID_LENGTH];
	GetCmdArg(1, role, sizeof(role));
	ManagingRole(g_sUserID[client], role, k_EHTTPMethodDELETE);
	return Plugin_Handled;
}

public Action Command_ReloadConfig(int client, int args)
{
	ReloadPluginConfig();
	if (client == 0)
	{
		PrintToServer("[Discord-Utilities] Configuration reloaded.");
	}
	else
	{
		CReplyToCommand(client, "%s %T", g_sServerPrefix, "ConfigReloaded", client);
	}
	return Plugin_Handled;
}

public Action Command_Status(int client, int args)
{
	ShowStatusToClient(client);
	return Plugin_Handled;
}

public Action Command_ViewId(int client, int args)
{
	if (client == 0 || g_sVerificationChannelID[0] == '\0')
	{
		return Plugin_Handled;
	}
	if (!g_bChecked[client])
	{
		CReplyToCommand(client, "%s %T", g_sServerPrefix, "TryAgainLater", client);
		return Plugin_Handled;
	}

	CPrintToChat(client, "%s %T", g_sServerPrefix, "LinkConnect", client);
	CPrintToChat(client, "%s {orange}%s{default}", g_sServerPrefix, g_sInviteLink);
	CPrintToChat(client, "%s %T", g_sServerPrefix, "LinkUsage", client, g_sLinkCommand, g_sUniqueCode[client], g_sVerificationChannelName);
	CPrintToChat(client, "%s %T", g_sServerPrefix, "CopyPasteFromConsole", client);

	char buf[256], sPlainPrefix[128];
	strcopy(sPlainPrefix, sizeof(sPlainPrefix), g_sServerPrefix);
	RemoveColors(sPlainPrefix, sizeof(sPlainPrefix));

	PrintToConsole(client, "*****************************************************");
	PrintToConsole(client, "%s %T", sPlainPrefix, "LinkConnect", client);
	PrintToConsole(client, "%s %s", sPlainPrefix, g_sInviteLink);
	FormatEx(buf, sizeof(buf), "%T", "LinkUsage", client, g_sLinkCommand, g_sUniqueCode[client], g_sVerificationChannelName);
	RemoveColors(buf, sizeof(buf));
	PrintToConsole(client, "%s %s", sPlainPrefix, buf);
	PrintToConsole(client, "*****************************************************");

	return Plugin_Handled;
}

public Action Command_DeleteAccount(int client, int args)
{
	if (g_hDB == null)
	{
		CReplyToCommand(client, "%s %T", g_sServerPrefix, "TryAgainLater", client);
		return Plugin_Handled;
	}
	if (args != 1)
	{
		CReplyToCommand(client, "%s Usage: sm_deleteaccount <playername|STEAMID>", g_sServerPrefix);
		return Plugin_Handled;
	}

	char buffer[64], sQuery[512];
	GetCmdArg(1, buffer, sizeof(buffer));
	int iTarget = -1;

	if (StrContains(buffer, "STEAM_") == -1)
	{
		iTarget = FindTarget(client, buffer, true, false);
		if (iTarget == -1)
		{
			return Plugin_Handled;
		}
		GetClientAuthId(iTarget, AuthId_Steam2, buffer, sizeof(buffer));
	}

	if (g_bIsMySQL)
	{
		g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE `%s` SET `userid` = '', `member` = 0 WHERE `steamid` = '%s';", g_sTableName, buffer);
	}
	else
	{
		g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE %s SET userid = '', member = 0 WHERE steamid = '%s';", g_sTableName, buffer);
	}

	DataPack pack = new DataPack();
	pack.WriteCell((client > 0) ? GetClientUserId(client) : 0);
	pack.WriteCell((iTarget > 0) ? GetClientUserId(iTarget) : 0);
	g_hDB.Query(SQLQuery_DeleteAccount, sQuery, pack);
	return Plugin_Handled;
}

public Action Check(int client, const char[] command, int args)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}

	Action action = Plugin_Handled;
	Call_StartForward(g_hOnBlockedCommandUse);
	Call_PushCell(client);
	Call_PushString(command);
	Call_Finish(action);

	if (action == Plugin_Continue)
	{
		return Plugin_Continue;
	}
	if (action > Plugin_Handled)
	{
		return action;
	}

	if (!g_bMember[client])
	{
		char sCmdDisplay[32];
		FormatCommandDisplay(g_sViewIDCommand, sCmdDisplay, sizeof(sCmdDisplay));
		CPrintToChat(client, "%s %T", g_sServerPrefix, "MustVerify", client, sCmdDisplay);
		return Plugin_Stop;
	}
	return Plugin_Continue;
}
