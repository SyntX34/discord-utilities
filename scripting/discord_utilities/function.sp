void AccountsCheck()
{
	Action action = Plugin_Continue;
	Call_StartForward(g_hOnCheckedAccounts);
	Call_PushString(g_sBotToken);
	Call_PushString(g_sGuildID);
	Call_PushString(g_sTableName);
	Call_Finish(action);

	if (action >= Plugin_Handled)
	{
		return;
	}

	delete g_hFinalMemberList;
	Handle hData = json_object();
	g_hFinalMemberList = json_array();
	json_object_set_new(hData, "limit", json_integer(1000));
	json_object_set_new(hData, "after", json_string(""));
	GetMembers(hData);
}

void GetMembers(Handle hData = null)
{
	if (g_sGuildID[0] == '\0' && g_sVerificationChannelID[0] != '\0')
	{
		LogError("[Discord-Utilities] GuildID is not provided. Account verification check skipped.");
		delete hData;
		delete g_hFinalMemberList;
		return;
	}
	if (g_hBot == null)
	{
		delete hData;
		delete g_hFinalMemberList;
		return;
	}

	int limit = JsonObjectGetInt(hData, "limit");
	char after[DISCORD_ID_LENGTH];
	JsonObjectGetString(hData, "after", after, sizeof(after));

	char url[256];
	if (after[0] == '\0')
	{
		FormatEx(url, sizeof(url), "https://discord.com/api/guilds/%s/members?limit=%i", g_sGuildID, limit);
	}
	else
	{
		FormatEx(url, sizeof(url), "https://discord.com/api/guilds/%s/members?limit=%i&after=%s", g_sGuildID, limit, after);
	}

	char route[128];
	FormatEx(route, sizeof(route), "guild/%s/members", g_sGuildID);

	DiscordRequest request = new DiscordRequest(url, k_EHTTPMethodGET);
	if (request == null)
	{
		CreateTimer(2.0, SendGetMembers, hData, TIMER_FLAG_NO_MAPCHANGE);
		return;
	}
	request.SetCallbacks(HTTPCompleted, MembersDataReceive);
	request.SetBot(g_hBot);
	request.SetData(hData, route);
	request.Send(route);
}

public int HTTPCompleted(Handle request, bool failure, bool requestSuccessful, EHTTPStatusCode statuscode, any data, any data2)
{
	return 0;
}

public void MembersDataReceive(Handle request, bool failure, int offset, int statuscode, any dp)
{
	if (failure || statuscode != 200)
	{
		if (statuscode == 429 || statuscode == 500)
		{
			GetMembers(view_as<Handle>(dp));
			delete request;
			return;
		}
		delete g_hFinalMemberList;
		delete request;
		delete view_as<Handle>(dp);
		return;
	}
	SteamWorks_GetHTTPResponseBodyCallback(request, GetMembersData, dp);
	delete request;
}

public int GetMembersData(const char[] data, any dp)
{
	Handle hJson = json_load(data);
	Handle hData = view_as<Handle>(dp);

	if (hJson == null || !json_is_array(hJson))
	{
		delete hJson;
		delete hData;
		delete g_hFinalMemberList;
		return 0;
	}

	json_array_extend(g_hFinalMemberList, hJson);

	int size = json_array_size(hJson);
	int limit = JsonObjectGetInt(hData, "limit");

	if (limit == size && size > 0)
	{
		char userid[DISCORD_ID_LENGTH];
		DiscordGuildUser GuildUser = view_as<DiscordGuildUser>(json_array_get(hJson, limit - 1));
		DiscordUser user = GuildUser.GetUser();
		user.GetID(userid, sizeof(userid));
		delete user;
		delete GuildUser;
		delete hJson;

		json_object_set_new(hData, "after", json_string(userid));
		GetMembers(hData);
		return 0;
	}

	OnGetMembersAll(g_hFinalMemberList);

	delete hJson;
	delete hData;
	delete g_hFinalMemberList;
	return 0;
}

public void OnGetMembersAll(Handle hMemberList)
{
	if (hMemberList == null || g_hDB == null)
	{
		return;
	}

	char userid[DISCORD_ID_LENGTH];
	char sQuery[256];
	int memberCount = json_array_size(hMemberList);
	bool[] bUpdate = new bool[MaxClients + 1];

	for (int x = 1; x <= MaxClients; x++)
	{
		if (!IsClientInGame(x) || IsFakeClient(x) || !g_bMember[x])
		{
			continue;
		}

		bool found = false;
		for (int i = 0; i < memberCount; i++)
		{
			DiscordGuildUser GuildUser = view_as<DiscordGuildUser>(json_array_get(hMemberList, i));
			DiscordUser user = GuildUser.GetUser();
			user.GetID(userid, sizeof(userid));
			delete user;
			delete GuildUser;

			if (StrEqual(userid, g_sUserID[x]))
			{
				found = true;
				break;
			}
		}

		if (!found)
		{
			char steamid[32];
			GetClientAuthId(x, AuthId_Steam2, steamid, sizeof(steamid));
			if (g_bIsMySQL)
			{
				g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE `%s` SET `userid` = '', `member` = 0 WHERE `steamid` = '%s';", g_sTableName, steamid);
			}
			else
			{
				g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE %s SET userid = '', member = 0 WHERE steamid = '%s';", g_sTableName, steamid);
			}
			g_hDB.Query(SQLQuery_UpdatePlayer, sQuery);
			bUpdate[x] = true;
			CPrintToChat(x, "%s %T", g_sServerPrefix, "DiscordRevoked", x);

			Call_StartForward(g_hOnAccountRevoked);
			Call_PushCell(x);
			Call_PushString(g_sUserID[x]);
			Call_Finish();
		}
		else if (strlen(g_sRoleID) > 5 && !g_bRoleGiven[x])
		{
			ManagingRole(g_sUserID[x], g_sRoleID, k_EHTTPMethodPUT);
			g_bRoleGiven[x] = true;
		}
	}

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && bUpdate[i])
		{
			OnClientConnected(i);
			OnClientPostAdminCheck(i);
		}
	}
}

void SendChatRelay(int client, const char[] sArgs, char[] url, bool bAdmin = true, bool bAllChat = false)
{
	if (!g_bChatRelayEnabled || url[0] == '\0')
	{
		return;
	}

	if (StrEqual(url, g_sChatRelay_Webhook))
	{
		for (int i = 0; i < sizeof(g_sChatRelay_BlockList); i++)
		{
			if (g_sChatRelay_BlockList[i][0] != '\0' && StrEqual(sArgs, g_sChatRelay_BlockList[i], false))
			{
				return;
			}
		}
	}
	else if (StrEqual(url, g_sAdminChatRelay_Webhook))
	{
		for (int i = 0; i < sizeof(g_sAdminChatRelay_BlockList); i++)
		{
			if (g_sAdminChatRelay_BlockList[i][0] != '\0' && StrEqual(sArgs, g_sAdminChatRelay_BlockList[i], false))
			{
				return;
			}
		}
	}

	char name[MAX_NAME_LENGTH * 2], timestamp[32], sMessage[256];
	GetClientName(client, name, sizeof(name));
	TrimString(name);
	Discord_EscapeString(name, sizeof(name), true);

	char auth[32];
	if (!GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth)))
	{
		return;
	}
	Format(name, sizeof(name), "%s [%s]", name, auth);

	strcopy(sMessage, sizeof(sMessage), sArgs);
	Discord_EscapeString(sMessage, sizeof(sMessage));
	RemoveColors(sMessage, sizeof(sMessage));

	if (g_cTimeStamps.BoolValue)
	{
		FormatTime(timestamp, sizeof(timestamp), "[%I:%M:%S %p] ", GetTime());
	}

	DiscordWebHook hook = new DiscordWebHook(url);
	hook.SlackMode = true;
	hook.SetUsername(name);
	if (g_sAvatarURL[client][0] != '\0')
	{
		hook.SetAvatar(g_sAvatarURL[client]);
	}

	char sPrivateToAdmins[32], sAllChat[32];
	FormatEx(sPrivateToAdmins, sizeof(sPrivateToAdmins), "%T", "ChatRelayPrivateToAdmins", LANG_SERVER);
	FormatEx(sAllChat, sizeof(sAllChat), "%T", "ChatRelayAllChat", LANG_SERVER);

	if (StrEqual(url, g_sAdminChatRelay_Webhook))
	{
		Format(sMessage, sizeof(sMessage), "%T", "AdminChatFormat", LANG_SERVER, timestamp, g_sServerName, bAdmin ? "" : sPrivateToAdmins, sMessage);
	}
	else
	{
		Format(sMessage, sizeof(sMessage), "%s%s%s", timestamp, bAllChat ? sAllChat : "", sMessage);
	}

	hook.SetContent(sMessage);
	hook.Send();
	delete hook;
}

void SendAdminLog(int client, const char[] sArgs)
{
	for (int i = 0; i < sizeof(g_sAdminLog_BlockList); i++)
	{
		if (g_sAdminLog_BlockList[i][0] != '\0' && StrContains(sArgs, g_sAdminLog_BlockList[i], false) != -1)
		{
			return;
		}
	}

	char name[MAX_NAME_LENGTH * 2], timestamp[32], sMessage[256], map[PLATFORM_MAX_PATH], mapdisplay[64];
	GetClientName(client, name, sizeof(name));
	TrimString(name);
	Discord_EscapeString(name, sizeof(name), true);

	char auth[32];
	if (!GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth)))
	{
		return;
	}
	Format(name, sizeof(name), "%s [%s]", name, auth);

	GetCurrentMap(map, sizeof(map));
	GetMapDisplayName(map, mapdisplay, sizeof(mapdisplay));

	strcopy(sMessage, sizeof(sMessage), sArgs);
	Discord_EscapeString(sMessage, sizeof(sMessage));
	RemoveColors(name, sizeof(name));
	RemoveColors(sMessage, sizeof(sMessage));

	if (g_cTimeStamps.BoolValue)
	{
		FormatTime(timestamp, sizeof(timestamp), "[%I:%M:%S %p] ", GetTime());
	}

	DiscordWebHook hook = new DiscordWebHook(g_sAdminLog_Webhook);
	hook.SlackMode = true;
	hook.SetUsername(name);
	if (g_sAvatarURL[client][0] != '\0')
	{
		hook.SetAvatar(g_sAvatarURL[client]);
	}

	Format(sMessage, sizeof(sMessage), "%T", "AdminLogFormat", LANG_SERVER, timestamp, g_sServerName, mapdisplay, sMessage);
	hook.SetContent(sMessage);
	hook.Send();
	delete hook;
}

bool SendDiscordMessage(char[] target, char[] message, bool isChannel = false)
{
	if (target[0] == '\0' || message[0] == '\0')
	{
		return false;
	}

	if (isChannel)
	{
		if (g_hBot == null)
		{
			return false;
		}
		g_hBot.SendMessageToChannelID(target, message);
		return true;
	}

	DiscordWebHook hook = new DiscordWebHook(target);
	hook.SlackMode = true;
	hook.SetContent(message);
	hook.Send();
	delete hook;
	return true;
}

bool SendDiscordEmbed(char[] webhook, const char[] title, const char[] description, const char[] color, const char[] footer, const char[] botName, const char[] botAvatar)
{
	if (webhook[0] == '\0')
	{
		return false;
	}

	DiscordWebHook hook = new DiscordWebHook(webhook);
	hook.SlackMode = true;
	if (botName[0] != '\0')
	{
		hook.SetUsername(botName);
	}
	if (botAvatar[0] != '\0')
	{
		hook.SetAvatar(botAvatar);
	}

	MessageEmbed embed = new MessageEmbed();
	if (title[0] != '\0')
	{
		embed.SetTitle(title);
	}
	if (description[0] != '\0')
	{
		embed.SetDescription(description);
	}
	embed.SetColor((color[0] == '#') ? color : DEFAULT_COLOR);
	if (footer[0] != '\0')
	{
		embed.SetFooter(footer);
	}

	hook.Embed(embed);
	hook.Send();
	delete hook;
	return true;
}

bool UnlinkClientAccount(int admin, int target)
{
	if (g_hDB == null || !IsClientInGame(target) || IsFakeClient(target))
	{
		return false;
	}

	char sSteamId[32];
	if (!GetClientAuthId(target, AuthId_Steam2, sSteamId, sizeof(sSteamId)))
	{
		return false;
	}

	char sQuery[512];
	if (g_bIsMySQL)
	{
		g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE `%s` SET `userid` = '', `member` = 0 WHERE `steamid` = '%s';", g_sTableName, sSteamId);
	}
	else
	{
		g_hDB.Format(sQuery, sizeof(sQuery), "UPDATE %s SET userid = '', member = 0 WHERE steamid = '%s';", g_sTableName, sSteamId);
	}

	DataPack pack = new DataPack();
	pack.WriteCell((admin > 0 && IsClientInGame(admin)) ? GetClientUserId(admin) : 0);
	pack.WriteCell(GetClientUserId(target));
	g_hDB.Query(SQLQuery_DeleteAccount, sQuery, pack);
	return true;
}

void ReloadPluginConfig()
{
	LoadCvars();
	LoadCommands();
	if (g_sBotToken[0] != '\0')
	{
		CreateBot();
	}
	else
	{
		KillBot();
	}
	StartVerificationTimer();
}

void StartVerificationTimer()
{
	delete g_hVerifyTimer;
	if (g_cCheckInterval.FloatValue > 0.0)
	{
		g_hVerifyTimer = CreateTimer(g_cCheckInterval.FloatValue, VerifyAccounts, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

void ShowStatusToClient(int client)
{
	char sDbType[16];
	if (g_hDB == null)
	{
		strcopy(sDbType, sizeof(sDbType), "Disconnected");
	}
	else
	{
		strcopy(sDbType, sizeof(sDbType), g_bIsMySQL ? "MySQL" : "SQLite");
	}

	if (client == 0)
	{
		PrintToServer("[Discord-Utilities] Version: %s | Bot: %s | DB: %s | ChatRelay: %s",
			PLUGIN_VERSION,
			(g_hBot != null) ? "Active" : "Inactive",
			sDbType,
			g_bChatRelayEnabled ? "ON" : "OFF");
	}
	else
	{
		CPrintToChat(client, "%s Version: {green}%s{default} | Bot: {green}%s{default} | DB: {green}%s{default} | Relay: {green}%s",
			g_sServerPrefix,
			PLUGIN_VERSION,
			(g_hBot != null) ? "Active" : "Inactive",
			sDbType,
			g_bChatRelayEnabled ? "ON" : "OFF");
	}
}

void UpdatePlayer(int client)
{
	if (g_hDB == null || IsFakeClient(client))
	{
		return;
	}

	char steamid[32], szQuery[512];
	if (!GetClientAuthId(client, AuthId_Steam2, steamid, sizeof(steamid)))
	{
		return;
	}

	if (g_bIsMySQL)
	{
		g_hDB.Format(szQuery, sizeof(szQuery), "UPDATE `%s` SET `last_accountuse` = %d WHERE `steamid` = '%s';", g_sTableName, GetTime(), steamid);
	}
	else
	{
		g_hDB.Format(szQuery, sizeof(szQuery), "UPDATE %s SET last_accountuse = %d WHERE steamid = '%s';", g_sTableName, GetTime(), steamid);
	}
	g_hDB.Query(SQLQuery_UpdatePlayer, szQuery, GetClientUserId(client));
}

void GetLastMap(char[] sMap, int iSize)
{
	if (!FileExists(g_sLastMapPath))
	{
		File fFile = OpenFile(g_sLastMapPath, "w+");
		delete fFile;
		return;
	}

	File CfgFile = OpenFile(g_sLastMapPath, "r");
	if (CfgFile == null)
	{
		return;
	}

	char lines[64];
	while (!CfgFile.EndOfFile() && CfgFile.ReadLine(lines, sizeof(lines)))
	{
		if ((lines[0] == '/' && lines[1] == '/') || lines[0] == ';' || lines[0] == '\0')
		{
			continue;
		}
		TrimString(lines);
		if (strlen(lines) > 1)
		{
			strcopy(sMap, iSize, lines);
		}
	}
	delete CfgFile;
}

void UpdateLastMap()
{
	File CfgFile = OpenFile(g_sLastMapPath, "w+");
	if (CfgFile != null)
	{
		char map[PLATFORM_MAX_PATH], displayname[64];
		GetCurrentMap(map, sizeof(map));
		GetMapDisplayName(map, displayname, sizeof(displayname));
		CfgFile.WriteLine(displayname);
	}
	delete CfgFile;
}

stock int GetRealConnectedPlayers()
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientConnected(i) && !IsFakeClient(i) && !IsClientSourceTV(i))
		{
			count++;
		}
	}
	return count;
}

stock void RemoveColors(char[] text, int size)
{
	if (g_bShavit)
	{
		for (int i = 0; i < sizeof(gS_GlobalColorNames); i++)
		{
			ReplaceString(text, size, gS_GlobalColorNames[i], "");
		}
		for (int i = 0; i < sizeof(gS_GlobalColors); i++)
		{
			ReplaceString(text, size, gS_GlobalColors[i], "");
		}
		for (int i = 0; i < sizeof(gS_CSGOColorNames); i++)
		{
			ReplaceString(text, size, gS_CSGOColorNames[i], "");
		}
		for (int i = 0; i < sizeof(gS_CSGOColors); i++)
		{
			ReplaceString(text, size, gS_CSGOColors[i], "");
		}
	}
	else
	{
		for (int i = 0; i < sizeof(C_Tag); i++)
		{
			ReplaceString(text, size, C_Tag[i], "");
		}
		for (int i = 0; i < sizeof(C_TagCode); i++)
		{
			ReplaceString(text, size, C_TagCode[i], "");
		}
	}
}

void CreateCvars()
{
#if defined USE_AutoExecConfig
	AutoExecConfig_SetFile("Discord-Utilities");
	AutoExecConfig_SetCreateFile(true);

	g_cCallAdmin_Webhook = AutoExecConfig_CreateConVar("sm_du_calladmin_webhook", "", "Webhook for calladmin reports and report handled print. Blank to disable.", FCVAR_PROTECTED);
	g_cCallAdmin_BotName = AutoExecConfig_CreateConVar("sm_du_calladmin_botname", "Discord Utilities", "BotName for calladmin. Blank to use webhook name.");
	g_cCallAdmin_BotAvatar = AutoExecConfig_CreateConVar("sm_du_calladmin_avatar", "", "Avatar link for calladmin bot. Blank to use webhook avatar.");
	g_cCallAdmin_Color = AutoExecConfig_CreateConVar("sm_du_calladmin_color", "#ff9911", "Color for embed message of calladmin.");
	g_cCallAdmin_Content = AutoExecConfig_CreateConVar("sm_du_calladmin_content", "When in-game type !calladmin_handle <ReportID> in chat to handle this report.", "Content for embed message of calladmin. Blank to disable.");
	g_cCallAdmin_FooterIcon = AutoExecConfig_CreateConVar("sm_du_calladmin_footericon", "", "Link to footer icon for calladmin. Blank for no footer icon.");

	g_cBugReport_Webhook = AutoExecConfig_CreateConVar("sm_du_bugreport_webhook", "", "Webhook for bugreport reports. Blank to disable.", FCVAR_PROTECTED);
	g_cBugReport_BotName = AutoExecConfig_CreateConVar("sm_du_bugreport_botname", "Discord Utilities", "BotName for bugreport. Blank to use webhook name.");
	g_cBugReport_BotAvatar = AutoExecConfig_CreateConVar("sm_du_bugreport_avatar", "", "Avatar link for bugreport bot. Blank to use webhook avatar.");
	g_cBugReport_Color = AutoExecConfig_CreateConVar("sm_du_bugreport_color", "#ff9911", "Color for embed message of bugreport.");
	g_cBugReport_Content = AutoExecConfig_CreateConVar("sm_du_bugreport_content", "", "Content for embed message of bugreport. Blank to disable.");
	g_cBugReport_FooterIcon = AutoExecConfig_CreateConVar("sm_du_bugreport_footericon", "", "Link to footer icon for bugreport. Blank for no footer icon.");

	g_cSourceBans_Webhook = AutoExecConfig_CreateConVar("sm_du_sourcebans_webhook", "", "Webhook for Sourcebans or Sourcebans Material Admin. Blank to disable.", FCVAR_PROTECTED);
	g_cSourceBans_BotName = AutoExecConfig_CreateConVar("sm_du_sourcebans_botname", "Discord Utilities", "BotName for Sourcebans or Sourcebans Material Admin. Blank to use webhook name.");
	g_cSourceBans_BotAvatar = AutoExecConfig_CreateConVar("sm_du_sourcebans_avatar", "", "Avatar link for Sourcebans or Sourcebans Material Admin bot. Blank to use webhook avatar.");
	g_cSourceBans_Color = AutoExecConfig_CreateConVar("sm_du_sourcebans_color", "#0E40E6", "Color for embed message of Sourcebans or Sourcebans Material Admin.");
	g_cSourceBans_PermaColor = AutoExecConfig_CreateConVar("sm_du_sourcebans_perma_color", "#f00000", "Color for embed message of Sourcebans or Sourcebans Material Admin when permanently banned.");
	g_cSourceBans_Content = AutoExecConfig_CreateConVar("sm_du_sourcebans_content", "", "Content for embed message of Sourcebans or Sourcebans Material Admin. Blank to disable.");
	g_cSourceBans_FooterIcon = AutoExecConfig_CreateConVar("sm_du_sourcebans_footericon", "", "Link to footer icon for Sourcebans or Sourcebans Material Admin. Blank for no footer icon.");

	g_cSourceComms_Webhook = AutoExecConfig_CreateConVar("sm_du_sourcecomms_webhook", "", "Webhook for Sourcecomms or Sourcecomms Material Admin. Blank to disable.", FCVAR_PROTECTED);
	g_cSourceComms_BotName = AutoExecConfig_CreateConVar("sm_du_sourcecomms_botname", "Discord Utilities", "BotName for Sourcecomms or Sourcecomms Material Admin. Blank to use webhook name.");
	g_cSourceComms_BotAvatar = AutoExecConfig_CreateConVar("sm_du_sourcecomms_avatar", "", "Avatar link for Sourcecomms or Sourcecomms Material Admin bot. Blank to use webhook avatar.");
	g_cSourceComms_Color = AutoExecConfig_CreateConVar("sm_du_sourcecomms_color", "#FF69B4", "Color for embed message of Sourcecomms or Sourcecomms Material Admin.");
	g_cSourceComms_PermaColor = AutoExecConfig_CreateConVar("sm_du_sourcecomms_perma_color", "#f00000", "Color for embed message of Sourcecomms or Sourcecomms Material Admin when permanently banned.");
	g_cSourceComms_Content = AutoExecConfig_CreateConVar("sm_du_sourcecomms_content", "", "Content for embed message of Sourcecomms or Sourcecomms Material Admin. Blank to disable.");
	g_cSourceComms_FooterIcon = AutoExecConfig_CreateConVar("sm_du_sourcecomms_footericon", "", "Link to footer icon for Sourcecomms or Sourcecomms Material Admin. Blank for no footer icon.");

	g_cMap_Webhook = AutoExecConfig_CreateConVar("sm_du_map_webhook", "", "Webhook for map notification. Blank to disable.", FCVAR_PROTECTED);
	g_cMap_BotName = AutoExecConfig_CreateConVar("sm_du_map_botname", "Discord Utilities", "BotName for map notification. Blank to use webhook name.");
	g_cMap_BotAvatar = AutoExecConfig_CreateConVar("sm_du_map_avatar", "", "Avatar link for map notification bot. Blank to use webhook avatar.");
	g_cMap_Color = AutoExecConfig_CreateConVar("sm_du_map_color", "#6a0dad", "Color for embed message of map notification.");
	g_cMap_Content = AutoExecConfig_CreateConVar("sm_du_map_content", "", "Content for embed message of map notification. Blank to disable.");
	g_cMap_Delay = AutoExecConfig_CreateConVar("sm_du_map_delay", "25", "Seconds to wait after mapstart to send the map notification webhook. 0 for no delay.");
	g_cMap_Thumbnail = AutoExecConfig_CreateConVar("sm_du_map_thumbnail", "https://image.gametracker.com/images/maps/160x120/csgo/MAPNAME.jpg", "Thumbnail link for map notification. Make sure \"MAPNAME\" is added in the link. Blank for none.");

	g_cChatRelay_Enabled = AutoExecConfig_CreateConVar("sm_du_chat_enabled", "1", "Enable or disable chat relay globally (0 = disabled, 1 = enabled).", _, true, 0.0, true, 1.0);
	g_cChatRelay_Webhook = AutoExecConfig_CreateConVar("sm_du_chat_webhook", "", "Webhook for game server => discord server chat messages. Blank to disable.", FCVAR_PROTECTED);
	g_cChatRelay_BlockList = AutoExecConfig_CreateConVar("sm_du_chat_blocklist", "rtv, nominate", "Text that shouldn't appear in gameserver => discord server chat messages. Separate with \", \"");
	g_cAdminChatRelay_Mode = AutoExecConfig_CreateConVar("sm_du_adminchat_mode", "0b", "0 - Only \"say_team with @ / sm_chat\"\n0b - \"say_team with @ / sm_chat\" with discord to game server chat to admin.\nAny admin flag - Show messages of specific flag in channel.");
	g_cAdminChatRelay_Webhook = AutoExecConfig_CreateConVar("sm_du_adminchat_webhook", "", "Webhook for game server => discord server admin chat messages. Blank to disable.", FCVAR_PROTECTED);
	g_cAdminChatRelay_BlockList = AutoExecConfig_CreateConVar("sm_du_adminchat_blocklist", "rtv, nominate", "Text that shouldn't appear in admin chat relay. Separate with \", \"");
	g_cAdminLog_Webhook = AutoExecConfig_CreateConVar("sm_du_adminlog_webhook", "", "Webhook for channel where all admin commands are logged. Blank to disable.", FCVAR_PROTECTED);
	g_cAdminLog_BlockList = AutoExecConfig_CreateConVar("sm_du_adminlog_blocklist", "slapped, firebombed", "Log with this string will be ignored. Separate with \", \"");

	g_cVerificationChannelID = AutoExecConfig_CreateConVar("sm_du_verfication_channelid", "", "Channel ID for verification. Blank to disable.");
	g_cChatRelayChannelID = AutoExecConfig_CreateConVar("sm_du_chat_channelid", "", "Channel ID for discord server => game server messages. Blank to disable.");
	g_cAdminChatRelayChannelID = AutoExecConfig_CreateConVar("sm_du_adminchat_channelid", "", "Channel ID for discord server => game server messages only of admins. Blank to disable.");
	g_cAdminCommandChannelID = AutoExecConfig_CreateConVar("sm_du_admincommand_channelid", "", "Channel ID for executing admin commands. Blank to disable.");
	g_cGuildID = AutoExecConfig_CreateConVar("sm_du_verification_guildid", "", "Guild ID of your discord server. Blank to disable. Needed for verification module.");
	g_cRoleID = AutoExecConfig_CreateConVar("sm_du_verification_roleid", "", "Role ID to give to user when user is verified. Blank to give no role.");

	g_cAPIKey = AutoExecConfig_CreateConVar("sm_du_apikey", "", "Steam API Key (https://steamcommunity.com/dev/apikey). Blank will show default Discord avatar.", FCVAR_PROTECTED);
	g_cBotToken = AutoExecConfig_CreateConVar("sm_du_bottoken", "", "Bot Token. Needed for discord server => gameserver and/or verification module.", FCVAR_PROTECTED);
	g_cDNSServerIP = AutoExecConfig_CreateConVar("sm_du_dns_ip", "", "DNS IP address of your game server. Blank to use real IP.");
	g_cCheckInterval = AutoExecConfig_CreateConVar("sm_du_accounts_check_interval", "300", "Time in seconds between verifying accounts. 0 for no check.");
	g_cMessageCheckInterval = AutoExecConfig_CreateConVar("sm_du_message_check_interval", "1.5", "Interval in seconds for polling new Discord messages.", _, true, 0.5, true, 30.0);
	g_cUseSWGM = AutoExecConfig_CreateConVar("sm_du_use_swgm_file", "0", "Use SWGM config file for restricting commands.");
	g_cTimeStamps = AutoExecConfig_CreateConVar("sm_du_display_timestamps", "0", "Display timestamps in gameserver => discord server relay and AdminLog.");
	g_cServerID = AutoExecConfig_CreateConVar("sm_du_server_id", "1", "Unique server ID to prevent duplicate bot replies in verification channel.");
	g_cPrimaryServer = AutoExecConfig_CreateConVar("sm_du_server_primary", "1", "Is this the primary server in the verification channel?");

	g_cLinkCommand = AutoExecConfig_CreateConVar("sm_du_link_command", "!link", "Command to use in Discord verification channel.");
	g_cViewIDCommand = AutoExecConfig_CreateConVar("sm_du_viewid_command", "sm_viewid", "In-game command to view verification code.");
	g_cInviteLink = AutoExecConfig_CreateConVar("sm_du_link", "https://discord.gg/yourinvite", "Invite link of your discord server.");

	g_cDiscordPrefix = AutoExecConfig_CreateConVar("sm_du_discord_prefix", "[{lightgreen}Discord{default}]", "Prefix for discord messages.");
	g_cServerPrefix = AutoExecConfig_CreateConVar("sm_du_server_prefix", "[{lightgreen}Discord-Utilities{default}]", "Prefix for chat messages.");

	g_cDatabaseName = AutoExecConfig_CreateConVar("sm_du_database_name", "du", "Section name in databases.cfg (falls back to SQLite if missing).");
	g_cTableName = AutoExecConfig_CreateConVar("sm_du_table_name", "du_users", "Database table name.");
	g_cPruneDays = AutoExecConfig_CreateConVar("sm_du_prune_days", "60", "Prune unverified players inactive for X days. 0 to disable.");

	AutoExecConfig_ExecuteFile();
	AutoExecConfig_CleanFile();
#else
	AutoExecConfig(true, "Discord-Utilities");
#endif

	g_cCallAdmin_Webhook.AddChangeHook(OnSettingsChanged);
	g_cCallAdmin_BotName.AddChangeHook(OnSettingsChanged);
	g_cCallAdmin_BotAvatar.AddChangeHook(OnSettingsChanged);
	g_cCallAdmin_Color.AddChangeHook(OnSettingsChanged);
	g_cCallAdmin_Content.AddChangeHook(OnSettingsChanged);
	g_cCallAdmin_FooterIcon.AddChangeHook(OnSettingsChanged);

	g_cBugReport_Webhook.AddChangeHook(OnSettingsChanged);
	g_cBugReport_BotName.AddChangeHook(OnSettingsChanged);
	g_cBugReport_BotAvatar.AddChangeHook(OnSettingsChanged);
	g_cBugReport_Color.AddChangeHook(OnSettingsChanged);
	g_cBugReport_Content.AddChangeHook(OnSettingsChanged);
	g_cBugReport_FooterIcon.AddChangeHook(OnSettingsChanged);

	g_cSourceBans_Webhook.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_BotName.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_BotAvatar.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_Color.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_PermaColor.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_Content.AddChangeHook(OnSettingsChanged);
	g_cSourceBans_FooterIcon.AddChangeHook(OnSettingsChanged);

	g_cSourceComms_Webhook.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_BotName.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_BotAvatar.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_Color.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_PermaColor.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_Content.AddChangeHook(OnSettingsChanged);
	g_cSourceComms_FooterIcon.AddChangeHook(OnSettingsChanged);

	g_cMap_Webhook.AddChangeHook(OnSettingsChanged);
	g_cMap_BotName.AddChangeHook(OnSettingsChanged);
	g_cMap_BotAvatar.AddChangeHook(OnSettingsChanged);
	g_cMap_Color.AddChangeHook(OnSettingsChanged);
	g_cMap_Content.AddChangeHook(OnSettingsChanged);

	g_cChatRelay_Enabled.AddChangeHook(OnSettingsChanged);
	g_cChatRelay_Webhook.AddChangeHook(OnSettingsChanged);
	g_cChatRelay_BlockList.AddChangeHook(OnSettingsChanged);
	g_cAdminChatRelay_Mode.AddChangeHook(OnSettingsChanged);
	g_cAdminChatRelay_Webhook.AddChangeHook(OnSettingsChanged);
	g_cAdminChatRelay_BlockList.AddChangeHook(OnSettingsChanged);
	g_cAdminLog_Webhook.AddChangeHook(OnSettingsChanged);
	g_cAdminLog_BlockList.AddChangeHook(OnSettingsChanged);

	g_cVerificationChannelID.AddChangeHook(OnSettingsChanged);
	g_cChatRelayChannelID.AddChangeHook(OnSettingsChanged);
	g_cAdminChatRelayChannelID.AddChangeHook(OnSettingsChanged);
	g_cAdminCommandChannelID.AddChangeHook(OnSettingsChanged);
	g_cGuildID.AddChangeHook(OnSettingsChanged);
	g_cRoleID.AddChangeHook(OnSettingsChanged);

	g_cAPIKey.AddChangeHook(OnSettingsChanged);
	g_cBotToken.AddChangeHook(OnSettingsChanged);
	g_cDNSServerIP.AddChangeHook(OnSettingsChanged);
	g_cCheckInterval.AddChangeHook(OnSettingsChanged);
	g_cMessageCheckInterval.AddChangeHook(OnSettingsChanged);

	g_cLinkCommand.AddChangeHook(OnSettingsChanged);
	g_cViewIDCommand.AddChangeHook(OnSettingsChanged);
	g_cInviteLink.AddChangeHook(OnSettingsChanged);

	g_cDiscordPrefix.AddChangeHook(OnSettingsChanged);
	g_cServerPrefix.AddChangeHook(OnSettingsChanged);

	g_cDatabaseName.AddChangeHook(OnSettingsChanged);
	g_cTableName.AddChangeHook(OnSettingsChanged);
}

void LoadCvars()
{
	g_cCallAdmin_Webhook.GetString(g_sCallAdmin_Webhook, sizeof(g_sCallAdmin_Webhook));
	g_cCallAdmin_BotName.GetString(g_sCallAdmin_BotName, sizeof(g_sCallAdmin_BotName));
	g_cCallAdmin_BotAvatar.GetString(g_sCallAdmin_BotAvatar, sizeof(g_sCallAdmin_BotAvatar));
	g_cCallAdmin_Color.GetString(g_sCallAdmin_Color, sizeof(g_sCallAdmin_Color));
	g_cCallAdmin_Content.GetString(g_sCallAdmin_Content, sizeof(g_sCallAdmin_Content));
	g_cCallAdmin_FooterIcon.GetString(g_sCallAdmin_FooterIcon, sizeof(g_sCallAdmin_FooterIcon));

	g_cBugReport_Webhook.GetString(g_sBugReport_Webhook, sizeof(g_sBugReport_Webhook));
	g_cBugReport_BotName.GetString(g_sBugReport_BotName, sizeof(g_sBugReport_BotName));
	g_cBugReport_BotAvatar.GetString(g_sBugReport_BotAvatar, sizeof(g_sBugReport_BotAvatar));
	g_cBugReport_Color.GetString(g_sBugReport_Color, sizeof(g_sBugReport_Color));
	g_cBugReport_Content.GetString(g_sBugReport_Content, sizeof(g_sBugReport_Content));
	g_cBugReport_FooterIcon.GetString(g_sBugReport_FooterIcon, sizeof(g_sBugReport_FooterIcon));

	g_cSourceBans_Webhook.GetString(g_sSourceBans_Webhook, sizeof(g_sSourceBans_Webhook));
	g_cSourceBans_BotName.GetString(g_sSourceBans_BotName, sizeof(g_sSourceBans_BotName));
	g_cSourceBans_BotAvatar.GetString(g_sSourceBans_BotAvatar, sizeof(g_sSourceBans_BotAvatar));
	g_cSourceBans_Color.GetString(g_sSourceBans_Color, sizeof(g_sSourceBans_Color));
	g_cSourceBans_PermaColor.GetString(g_sSourceBans_PermaColor, sizeof(g_sSourceBans_PermaColor));
	g_cSourceBans_Content.GetString(g_sSourceBans_Content, sizeof(g_sSourceBans_Content));
	g_cSourceBans_FooterIcon.GetString(g_sSourceBans_FooterIcon, sizeof(g_sSourceBans_FooterIcon));

	g_cSourceComms_Webhook.GetString(g_sSourceComms_Webhook, sizeof(g_sSourceComms_Webhook));
	g_cSourceComms_BotName.GetString(g_sSourceComms_BotName, sizeof(g_sSourceComms_BotName));
	g_cSourceComms_BotAvatar.GetString(g_sSourceComms_BotAvatar, sizeof(g_sSourceComms_BotAvatar));
	g_cSourceComms_Color.GetString(g_sSourceComms_Color, sizeof(g_sSourceComms_Color));
	g_cSourceComms_PermaColor.GetString(g_sSourceComms_PermaColor, sizeof(g_sSourceComms_PermaColor));
	g_cSourceComms_Content.GetString(g_sSourceComms_Content, sizeof(g_sSourceComms_Content));
	g_cSourceComms_FooterIcon.GetString(g_sSourceComms_FooterIcon, sizeof(g_sSourceComms_FooterIcon));

	g_cMap_Webhook.GetString(g_sMap_Webhook, sizeof(g_sMap_Webhook));
	g_cMap_BotName.GetString(g_sMap_BotName, sizeof(g_sMap_BotName));
	g_cMap_BotAvatar.GetString(g_sMap_BotAvatar, sizeof(g_sMap_BotAvatar));
	g_cMap_Color.GetString(g_sMap_Color, sizeof(g_sMap_Color));
	g_cMap_Content.GetString(g_sMap_Content, sizeof(g_sMap_Content));

	g_bChatRelayEnabled = g_cChatRelay_Enabled.BoolValue;

	char sBlockList[PLATFORM_MAX_PATH];
	g_cChatRelay_Webhook.GetString(g_sChatRelay_Webhook, sizeof(g_sChatRelay_Webhook));
	g_cChatRelay_BlockList.GetString(sBlockList, sizeof(sBlockList));
	ParseBlockList(sBlockList, g_sChatRelay_BlockList, MAX_BLOCKLIST_LIMIT, 64);

	g_cAdminChatRelay_Mode.GetString(g_sAdminChatRelay_Mode, sizeof(g_sAdminChatRelay_Mode));
	g_cAdminChatRelay_Webhook.GetString(g_sAdminChatRelay_Webhook, sizeof(g_sAdminChatRelay_Webhook));
	g_cAdminChatRelay_BlockList.GetString(sBlockList, sizeof(sBlockList));
	ParseBlockList(sBlockList, g_sAdminChatRelay_BlockList, MAX_BLOCKLIST_LIMIT, 64);

	g_cAdminLog_Webhook.GetString(g_sAdminLog_Webhook, sizeof(g_sAdminLog_Webhook));
	g_cAdminLog_BlockList.GetString(sBlockList, sizeof(sBlockList));
	ParseBlockList(sBlockList, g_sAdminLog_BlockList, MAX_BLOCKLIST_LIMIT, 64);

	g_cVerificationChannelID.GetString(g_sVerificationChannelID, sizeof(g_sVerificationChannelID));
	TrimString(g_sVerificationChannelID);
	g_cChatRelayChannelID.GetString(g_sChatRelayChannelID, sizeof(g_sChatRelayChannelID));
	TrimString(g_sChatRelayChannelID);
	g_cAdminChatRelayChannelID.GetString(g_sAdminChatRelayChannelID, sizeof(g_sAdminChatRelayChannelID));
	TrimString(g_sAdminChatRelayChannelID);
	g_cAdminCommandChannelID.GetString(g_sAdminCommandChannelID, sizeof(g_sAdminCommandChannelID));
	TrimString(g_sAdminCommandChannelID);
	g_cGuildID.GetString(g_sGuildID, sizeof(g_sGuildID));
	TrimString(g_sGuildID);
	g_cRoleID.GetString(g_sRoleID, sizeof(g_sRoleID));
	TrimString(g_sRoleID);

	g_cAPIKey.GetString(g_sAPIKey, sizeof(g_sAPIKey));
	g_cBotToken.GetString(g_sBotToken, sizeof(g_sBotToken));
	TrimString(g_sBotToken);
	g_cDNSServerIP.GetString(g_sServerIP, sizeof(g_sServerIP));
	ServerIP(g_sServerIP, sizeof(g_sServerIP));

	g_cLinkCommand.GetString(g_sLinkCommand, sizeof(g_sLinkCommand));
	g_cViewIDCommand.GetString(g_sViewIDCommand, sizeof(g_sViewIDCommand));
	g_cInviteLink.GetString(g_sInviteLink, sizeof(g_sInviteLink));

	g_cDiscordPrefix.GetString(g_sDiscordPrefix, sizeof(g_sDiscordPrefix));
	g_cServerPrefix.GetString(g_sServerPrefix, sizeof(g_sServerPrefix));
}

void ParseBlockList(const char[] source, char[][] dest, int maxItems, int maxLen)
{
	for (int i = 0; i < maxItems; i++)
	{
		dest[i][0] = '\0';
	}
	int count = ExplodeString(source, ",", dest, maxItems, maxLen);
	for (int i = 0; i < count; i++)
	{
		TrimString(dest[i]);
	}
}

void FetchClientSteamAvatar(int client)
{
	if (g_sAPIKey[0] == '\0' || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	char szSteamID64[32];
	if (!GetClientAuthId(client, AuthId_SteamID64, szSteamID64, sizeof(szSteamID64)))
	{
		return;
	}

	char sRequest[256];
	FormatEx(sRequest, sizeof(sRequest), "https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=%s&steamids=%s&format=json", g_sAPIKey, szSteamID64);
	Handle hRequest = SteamWorks_CreateHTTPRequest(k_EHTTPMethodGET, sRequest);
	if (hRequest == null
		|| !SteamWorks_SetHTTPRequestContextValue(hRequest, GetClientUserId(client))
		|| !SteamWorks_SetHTTPCallbacks(hRequest, OnTransferCompleted)
		|| !SteamWorks_SendHTTPRequest(hRequest))
	{
		delete hRequest;
	}
}

public int OnTransferCompleted(Handle hRequest, bool bFailure, bool bRequestSuccessful, EHTTPStatusCode eStatusCode, int userid)
{
	if (bFailure || !bRequestSuccessful || eStatusCode != k_EHTTPStatusCode200OK)
	{
		LogError("[Discord-Utilities] SteamAPI HTTP Response failed: %d", eStatusCode);
		delete hRequest;
		return 0;
	}

	int client = GetClientOfUserId(userid);
	if (client == 0 || !IsClientInGame(client))
	{
		delete hRequest;
		return 0;
	}

	int iBodyLength = 0;
	SteamWorks_GetHTTPResponseBodySize(hRequest, iBodyLength);
	if (iBodyLength <= 0)
	{
		delete hRequest;
		return 0;
	}

	char[] sData = new char[iBodyLength + 1];
	SteamWorks_GetHTTPResponseBodyData(hRequest, sData, iBodyLength);
	sData[iBodyLength] = '\0';
	delete hRequest;

	APIWebResponse(sData, client);
	return 0;
}

public void APIWebResponse(const char[] sData, int client)
{
	Handle hRoot = json_load(sData);
	if (hRoot == null)
	{
		LogError("[Discord-Utilities] Failed to parse SteamAPI JSON response.");
		return;
	}

	Handle hResponse = json_object_get(hRoot, "response");
	if (hResponse == null)
	{
		delete hRoot;
		return;
	}

	Handle hPlayers = json_object_get(hResponse, "players");
	if (hPlayers != null && json_is_array(hPlayers) && json_array_size(hPlayers) > 0)
	{
		Handle hPlayer = json_array_get(hPlayers, 0);
		if (hPlayer != null)
		{
			if (!JsonObjectGetString(hPlayer, "avatarfull", g_sAvatarURL[client], sizeof(g_sAvatarURL[])) || g_sAvatarURL[client][0] == '\0')
			{
				if (!JsonObjectGetString(hPlayer, "avatarmedium", g_sAvatarURL[client], sizeof(g_sAvatarURL[])) || g_sAvatarURL[client][0] == '\0')
				{
					JsonObjectGetString(hPlayer, "avatar", g_sAvatarURL[client], sizeof(g_sAvatarURL[]));
				}
			}
			delete hPlayer;
		}
	}

	delete hPlayers;
	delete hResponse;
	delete hRoot;
}

void CheckingRole(const char[] userid, const char[] roleid, EHTTPMethod method, any data = 0)
{
	Handle hData = json_object();
	json_object_set_new(hData, "userid", json_string(userid));
	json_object_set_new(hData, "roleid", json_string(roleid));
	json_object_set_new(hData, "method", json_integer(view_as<int>(method)));

	if (data != 0)
	{
		DataPack dPack = view_as<DataPack>(data);
		dPack.Reset();
		Handle plugin = dPack.ReadCell();
		Function fCallback = dPack.ReadFunction();
		int clientUserId = dPack.ReadCell();
		any dataR = dPack.ReadCell();
		delete dPack;

		json_object_set_new(hData, "client_role", json_integer(clientUserId));
		json_object_set_new(hData, "data1", json_integer(view_as<int>(dataR)));
		PrivateForward fwd = new PrivateForward(ET_Ignore, Param_Cell, Param_Cell, Param_Cell);
		fwd.AddFunction(plugin, fCallback);
		json_object_set_new(hData, "callback", json_integer(view_as<int>(fwd)));
	}
	CheckRole(hData);
}

void CheckRole(Handle hData)
{
	if (g_sGuildID[0] == '\0' || g_hBot == null)
	{
		LogError("[Discord-Utilities] GuildID or Bot is not configured. Role check skipped.");
		CleanupRoleData(hData);
		return;
	}

	char userid[DISCORD_ID_LENGTH], roleid[DISCORD_ID_LENGTH];
	if (!JsonObjectGetString(hData, "userid", userid, sizeof(userid)) || !JsonObjectGetString(hData, "roleid", roleid, sizeof(roleid)))
	{
		CleanupRoleData(hData);
		return;
	}

	EHTTPMethod method = view_as<EHTTPMethod>(JsonObjectGetInt(hData, "method"));
	char url[256], route[128];
	FormatEx(url, sizeof(url), "https://discord.com/api/guilds/%s/members/%s", g_sGuildID, userid);
	FormatEx(route, sizeof(route), "guild/%s/members/%s", g_sGuildID, userid);

	DiscordRequest request = new DiscordRequest(url, method);
	if (request == null)
	{
		CreateTimer(2.0, SendCheckRole, hData, TIMER_FLAG_NO_MAPCHANGE);
		return;
	}
	request.SetCallbacks(HTTPCompleted, OnCheckRoleSent);
	request.SetContentSize();
	request.SetBot(g_hBot);
	request.SetData(hData, route);
	request.Send(route);
}

void CleanupRoleData(Handle hData)
{
	if (hData == null)
	{
		return;
	}
	Handle fwd = view_as<Handle>(JsonObjectGetInt(hData, "callback"));
	delete fwd;
	delete hData;
}

public void OnCheckRoleSent(Handle request, bool failure, int offset, int statuscode, any dp)
{
	if (failure || statuscode != 200)
	{
		if (statuscode == 429 || statuscode == 500)
		{
			CheckRole(view_as<Handle>(dp));
			delete request;
			return;
		}
		LogError("[DU-OnCheckRoleSent] Status Code: %i | Failure: %i", statuscode, failure);
		delete request;
		CleanupRoleData(view_as<Handle>(dp));
		return;
	}
	SteamWorks_GetHTTPResponseBodyCallback(request, GetRoleData, dp);
	delete request;
}

public int GetRoleData(const char[] data, any dp)
{
	Handle hJson = json_load(data);
	Handle hData = view_as<Handle>(dp);
	Handle fwd = view_as<Handle>(JsonObjectGetInt(hData, "callback"));

	char szRoleId[DISCORD_ID_LENGTH];
	JsonObjectGetString(hData, "roleid", szRoleId, sizeof(szRoleId));

	bool found = false;
	if (hJson != null)
	{
		Handle hRoles = json_object_get(hJson, "roles");
		if (hRoles != null)
		{
			if (json_is_array(hRoles))
			{
				int count = json_array_size(hRoles);
				for (int i = 0; i < count; i++)
				{
					char szTmpRoleId[DISCORD_ID_LENGTH];
					json_array_get_string(hRoles, i, szTmpRoleId, sizeof(szTmpRoleId));
					if (StrEqual(szRoleId, szTmpRoleId))
					{
						found = true;
						break;
					}
				}
			}
			delete hRoles;
		}
	}

	any data1 = JsonObjectGetInt(hData, "data1");
	int client = GetClientOfUserId(JsonObjectGetInt(hData, "client_role"));

	if (fwd != null)
	{
		Call_StartForward(fwd);
		Call_PushCell(client);
		Call_PushCell(found);
		Call_PushCell(data1);
		Call_Finish();
	}

	delete hJson;
	delete hData;
	delete fwd;
	return 0;
}

void ManagingRole(const char[] userid, const char[] roleid, EHTTPMethod method)
{
	Handle hData = json_object();
	json_object_set_new(hData, "userid", json_string(userid));
	json_object_set_new(hData, "roleid", json_string(roleid));
	json_object_set_new(hData, "method", json_integer(view_as<int>(method)));
	ManageRole(hData);
}

void ManageRole(Handle hData)
{
	if (g_sGuildID[0] == '\0' || g_hBot == null)
	{
		delete hData;
		return;
	}

	char userid[DISCORD_ID_LENGTH], roleid[DISCORD_ID_LENGTH];
	if (!JsonObjectGetString(hData, "userid", userid, sizeof(userid)) || !JsonObjectGetString(hData, "roleid", roleid, sizeof(roleid)))
	{
		delete hData;
		return;
	}

	EHTTPMethod method = view_as<EHTTPMethod>(JsonObjectGetInt(hData, "method"));
	char url[256], route[128];
	FormatEx(url, sizeof(url), "https://discord.com/api/guilds/%s/members/%s/roles/%s", g_sGuildID, userid, roleid);
	FormatEx(route, sizeof(route), "guild/%s/members", g_sGuildID);

	DiscordRequest request = new DiscordRequest(url, method);
	if (request == null)
	{
		CreateTimer(2.0, SendManageRole, hData, TIMER_FLAG_NO_MAPCHANGE);
		return;
	}
	request.SetCallbacks(HTTPCompleted, OnManageRoleSent);
	request.SetContentSize();
	request.SetBot(g_hBot);
	request.SetData(hData, route);
	request.Send(route);
}

public void OnManageRoleSent(Handle request, bool failure, int offset, int statuscode, any dp)
{
	if (failure || (statuscode != 200 && statuscode != 204))
	{
		if (statuscode == 429 || statuscode == 500)
		{
			ManageRole(view_as<Handle>(dp));
			delete request;
			return;
		}
	}
	delete request;
	delete view_as<Handle>(dp);
}

void LoadCommands()
{
	char sBuffer[PLATFORM_MAX_PATH];
	if (g_cUseSWGM.BoolValue)
	{
		KeyValues kv = new KeyValues("Command_Listener");
		BuildPath(Path_SM, sBuffer, sizeof(sBuffer), "configs/swgm/command_listener.ini");
		if (!kv.ImportFromFile(sBuffer))
		{
			delete kv;
			LogError("[Discord-Utilities] Missing config file %s. Set 'sm_du_use_swgm_file' to 0 if not using SWGM.", sBuffer);
			return;
		}
		if (kv.GotoFirstSubKey())
		{
			do
			{
				if (kv.GetSectionName(sBuffer, sizeof(sBuffer)))
				{
					AddCommandListener(Check, sBuffer);
				}
			}
			while (kv.GotoNextKey());
		}
		delete kv;
		return;
	}

	BuildPath(Path_SM, sBuffer, sizeof(sBuffer), "configs/du/command_listener.ini");
	if (!FileExists(sBuffer))
	{
		File fCreate = OpenFile(sBuffer, "w+");
		if (fCreate != null)
		{
			fCreate.WriteLine("// Separate each command on its own line without leading spaces. Example:");
			fCreate.WriteLine("//sm_shop");
			fCreate.WriteLine("//sm_store");
			delete fCreate;
		}
		return;
	}

	File fFile = OpenFile(sBuffer, "r");
	if (fFile == null)
	{
		return;
	}

	char sReadBuffer[128];
	while (!fFile.EndOfFile() && fFile.ReadLine(sReadBuffer, sizeof(sReadBuffer)))
	{
		if ((sReadBuffer[0] == '/' && sReadBuffer[1] == '/') || IsCharSpace(sReadBuffer[0]))
		{
			continue;
		}

		TrimString(sReadBuffer);
		if (strlen(sReadBuffer) < 3)
		{
			continue;
		}

		AddCommandListener(Check, sReadBuffer);
	}
	delete fFile;
}

stock void RefreshClients()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			OnClientPostAdminCheck(i);
		}
	}
}

bool HasAnyBotChannelConfigured()
{
	return (g_sChatRelayChannelID[0] != '\0'
		|| g_sVerificationChannelID[0] != '\0'
		|| g_sAdminChatRelayChannelID[0] != '\0'
		|| g_sAdminCommandChannelID[0] != '\0'
		|| g_sGuildID[0] != '\0');
}

stock void CreateBot()
{
	if (g_sBotToken[0] == '\0' || !HasAnyBotChannelConfigured())
	{
		return;
	}

	KillBot();
	g_hBot = new DiscordBot(g_sBotToken);
	g_hBot.MessageCheckInterval = g_cMessageCheckInterval.FloatValue;
	CreateTimer(2.0, Timer_GuildList, _, TIMER_FLAG_NO_MAPCHANGE);
}

stock void KillBot()
{
	if (g_hBot != null)
	{
		g_hBot.StopListeningToChannels();
		g_hBot.StopListening();
		delete g_hBot;
	}
}

stock int GetClientFromUniqueCode(const char[] unique)
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && StrEqual(g_sUniqueCode[i], unique))
		{
			return i;
		}
	}
	return -1;
}

stock void FormatCommandDisplay(const char[] input, char[] output, int maxlen)
{
	strcopy(output, maxlen, input);
	ReplaceString(output, maxlen, "sm_", "!");
}

void ServerIP(char[] sIP, int size)
{
	if (sIP[0] != '\0')
	{
		return;
	}
	int ip[4];
	int iServerPort = FindConVar("hostport").IntValue;
	if (SteamWorks_GetPublicIP(ip))
	{
		FormatEx(sIP, size, "%d.%d.%d.%d:%d", ip[0], ip[1], ip[2], ip[3], iServerPort);
	}
	else
	{
		int iServerIP = FindConVar("hostip").IntValue;
		FormatEx(sIP, size, "%d.%d.%d.%d:%d",
			(iServerIP >> 24) & 0xFF,
			(iServerIP >> 16) & 0xFF,
			(iServerIP >> 8) & 0xFF,
			iServerIP & 0xFF,
			iServerPort);
	}
}

stock void GetGuilds()
{
	if (g_hBot != null)
	{
		g_hBot.GetGuilds(GuildList, _, true);
	}
}

stock void DU_DeleteMessageID(DiscordMessage discordmessage)
{
	if (g_hBot == null)
	{
		return;
	}
	char channelid[DISCORD_ID_LENGTH], msgid[DISCORD_ID_LENGTH];
	discordmessage.GetChannelID(channelid, sizeof(channelid));
	discordmessage.GetID(msgid, sizeof(msgid));
	g_hBot.DeleteMessageID(channelid, msgid);
}

stock void Discord_EscapeString(char[] string, int maxlen, bool name = false)
{
	if (name)
	{
		ReplaceString(string, maxlen, "everyone", "everyonｅ");
		ReplaceString(string, maxlen, "here", "herｅ");
		ReplaceString(string, maxlen, "discordtag", "dｉscordtag");
	}
	ReplaceString(string, maxlen, "#", "＃");
	ReplaceString(string, maxlen, "@", "＠");
	ReplaceString(string, maxlen, "_", "ˍ");
	ReplaceString(string, maxlen, "'", "＇");
	ReplaceString(string, maxlen, "`", "＇");
	ReplaceString(string, maxlen, "~", "∽");
	ReplaceString(string, maxlen, "\"", "＂");
}

bool CheckAdminFlags(int client, int iFlag)
{
	int iUserFlags = GetUserFlagBits(client);
	return ((iUserFlags & ADMFLAG_ROOT) != 0 || (iUserFlags & iFlag) == iFlag);
}

/* Format Discord author display cleanly for both legacy (#1234) and modern (#0 / empty) accounts */
stock void FormatDiscordAuthor(const char[] username, const char[] discriminator, char[] output, int maxlen)
{
	if (discriminator[0] != '\0' && !StrEqual(discriminator, "0") && !StrEqual(discriminator, "0000"))
	{
		FormatEx(output, maxlen, "%s#%s", username, discriminator);
	}
	else
	{
		strcopy(output, maxlen, username);
	}
}

/* Timers */

public Action VerifyAccounts(Handle timer)
{
	AccountsCheck();
	return Plugin_Continue;
}

public Action SendGetMembers(Handle timer, any data)
{
	GetMembers(view_as<Handle>(data));
	return Plugin_Stop;
}

public Action SendManageRole(Handle timer, any data)
{
	ManageRole(view_as<Handle>(data));
	return Plugin_Stop;
}

public Action SendCheckRole(Handle timer, any data)
{
	CheckRole(view_as<Handle>(data));
	return Plugin_Stop;
}

public Action SendRequestAgain(Handle timer, DataPack dp)
{
	dp.Reset();
	Handle request = dp.ReadCell();
	char route[128];
	dp.ReadString(route, sizeof(route));
	delete dp;
	DiscordSendRequest(request, route);
	return Plugin_Stop;
}

public Action Timer_RefreshClients(Handle timer)
{
	RefreshClients();
	return Plugin_Stop;
}

public Action Timer_GuildList(Handle timer)
{
	GetGuilds();
	return Plugin_Stop;
}
