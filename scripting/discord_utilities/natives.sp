public int Native_IsChecked(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients)
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	return g_bChecked[client];
}

public int Native_IsDiscordMember(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (!g_bChecked[client])
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N hasn't been checked. Call this in OnClientPostAdminCheck or DU_OnClientLoaded.", client);
	}
	return g_bMember[client];
}

public int Native_GetUserId(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (!g_bChecked[client])
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N hasn't been checked. Call this in OnClientPostAdminCheck or DU_OnClientLoaded.", client);
	}
	if (!g_bMember[client] || g_sUserID[client][0] == '\0')
	{
		return false;
	}

	SetNativeString(2, g_sUserID[client], GetNativeCell(3));
	return true;
}

public int Native_GetUserIdBySteamId(Handle plugin, int numparams)
{
	char szSteamId[32];
	GetNativeString(1, szSteamId, sizeof(szSteamId));

	if (szSteamId[0] == '\0' || StrContains(szSteamId, "STEAM_") == -1)
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid SteamID: %s.", szSteamId);
	}

	if (g_hDB == null)
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Database is not connected.");
	}

	any data = GetNativeCell(3);

	DataPack dPack = new DataPack();
	dPack.WriteCell(plugin);
	dPack.WriteFunction(GetNativeFunction(2));
	dPack.WriteString(szSteamId);
	dPack.WriteCell(data);

	char sQuery[512];
	g_hDB.Format(sQuery, sizeof(sQuery), "SELECT userid, member FROM %s WHERE steamid = '%s'", g_sTableName, szSteamId);
	g_hDB.Query(SQLQuery_CheckUserDataNative, sQuery, dPack);
	return 0;
}

public void SQLQuery_CheckUserDataNative(Database db, DBResultSet results, const char[] error, DataPack dPack)
{
	dPack.Reset();
	Handle plugin = dPack.ReadCell();
	Function callback = dPack.ReadFunction();
	char szSteamId[32];
	dPack.ReadString(szSteamId, sizeof(szSteamId));
	any data = dPack.ReadCell();
	delete dPack;

	if (db == null || results == null)
	{
		LogError("[DU-SQLQuery_CheckUserDataNative] Query failure: %s", error);
		return;
	}

	char szUserIdDB[DISCORD_ID_LENGTH];
	bool member = false;

	if (results.RowCount >= 1 && results.FetchRow())
	{
		results.FetchString(0, szUserIdDB, sizeof(szUserIdDB));
		member = (results.FetchInt(1) != 0);
	}

	Call_StartFunction(plugin, callback);
	Call_PushString(szSteamId);
	Call_PushString(szUserIdDB);
	Call_PushCell(member);
	Call_PushCell(data);
	Call_Finish();
}

public int Native_RefreshClients(Handle plugin, int numparams)
{
	RefreshClients();
	return 0;
}

public int Native_GetIP(Handle plugin, int numparams)
{
	SetNativeString(1, g_sServerIP, GetNativeCell(2));
	return 0;
}

public int Native_CheckRole(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (!g_bChecked[client])
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N hasn't been checked.", client);
	}
	if (!g_bMember[client] || g_sUserID[client][0] == '\0')
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N isn't verified.", client);
	}

	char roleid[DISCORD_ID_LENGTH];
	GetNativeString(2, roleid, sizeof(roleid));
	any data = GetNativeCell(4);

	DataPack dPack = new DataPack();
	dPack.WriteCell(plugin);
	dPack.WriteFunction(GetNativeFunction(3));
	dPack.WriteCell(GetClientUserId(client));
	dPack.WriteCell(data);

	CheckingRole(g_sUserID[client], roleid, k_EHTTPMethodGET, dPack);
	return 0;
}

public int Native_AddRole(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (!g_bChecked[client] || !g_bMember[client] || g_sUserID[client][0] == '\0')
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N isn't verified.", client);
	}

	char roleid[DISCORD_ID_LENGTH];
	GetNativeString(2, roleid, sizeof(roleid));
	ManagingRole(g_sUserID[client], roleid, k_EHTTPMethodPUT);
	return 0;
}

public int Native_DeleteRole(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (!g_bChecked[client] || !g_bMember[client] || g_sUserID[client][0] == '\0')
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] %N isn't verified.", client);
	}

	char roleid[DISCORD_ID_LENGTH];
	GetNativeString(2, roleid, sizeof(roleid));
	ManagingRole(g_sUserID[client], roleid, k_EHTTPMethodDELETE);
	return 0;
}

public int Native_SendMessage(Handle plugin, int numparams)
{
	char sTarget[256], sMessage[1024];
	GetNativeString(1, sTarget, sizeof(sTarget));
	GetNativeString(2, sMessage, sizeof(sMessage));
	bool isChannel = view_as<bool>(GetNativeCell(3));

	return SendDiscordMessage(sTarget, sMessage, isChannel);
}

public int Native_SendEmbed(Handle plugin, int numparams)
{
	char sWebhook[256], sTitle[256], sDesc[1024], sColor[16], sFooter[256], sBotName[64], sBotAvatar[256];
	GetNativeString(1, sWebhook, sizeof(sWebhook));
	GetNativeString(2, sTitle, sizeof(sTitle));
	GetNativeString(3, sDesc, sizeof(sDesc));
	GetNativeString(4, sColor, sizeof(sColor));
	GetNativeString(5, sFooter, sizeof(sFooter));
	GetNativeString(6, sBotName, sizeof(sBotName));
	GetNativeString(7, sBotAvatar, sizeof(sBotAvatar));

	return SendDiscordEmbed(sWebhook, sTitle, sDesc, sColor, sFooter, sBotName, sBotAvatar);
}

public int Native_GetUniqueCode(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (g_sUniqueCode[client][0] == '\0')
	{
		return false;
	}
	SetNativeString(2, g_sUniqueCode[client], GetNativeCell(3));
	return true;
}

public int Native_GetAvatarURL(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	if (g_sAvatarURL[client][0] == '\0')
	{
		return false;
	}
	SetNativeString(2, g_sAvatarURL[client], GetNativeCell(3));
	return true;
}

public int Native_IsBotConnected(Handle plugin, int numparams)
{
	return (g_hBot != null);
}

public int Native_UnlinkAccount(Handle plugin, int numparams)
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients || !IsClientInGame(client))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "[Discord-Utilities] Invalid client index %d.", client);
	}
	return UnlinkClientAccount(0, client);
}

public int Native_ReloadConfig(Handle plugin, int numparams)
{
	ReloadPluginConfig();
	return 0;
}
