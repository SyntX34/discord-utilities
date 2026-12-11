void ConnectToDatabase()
{
	char sDTB[64];
	g_cDatabaseName.GetString(sDTB, sizeof(sDTB));
	g_cTableName.GetString(g_sTableName, sizeof(g_sTableName));

	if (SQL_CheckConfig(sDTB))
	{
		Database.Connect(SQLQuery_Connect, sDTB);
	}
	else
	{
		/* Fall back to local SQLite database when databases.cfg entry is absent */
		char sError[256];
		Database db = SQLite_UseDatabase(sDTB[0] != '\0' ? sDTB : "discord_utilities", sError, sizeof(sError));
		if (db == null)
		{
			LogError("[DU-Connect] SQLite fallback failed: %s", sError);
			return;
		}
		SQLQuery_Connect(db, "", 0);
	}
}

public void SQLQuery_Connect(Database db, const char[] error, any data)
{
	if (db == null)
	{
		LogError("[DU-Connect] Database failure: %s", error);
		return;
	}

	delete g_hDB;
	g_hDB = db;

	char sIdent[32];
	g_hDB.Driver.GetIdentifier(sIdent, sizeof(sIdent));
	g_bIsMySQL = StrEqual(sIdent, "mysql", false);

	char sQuery[512];
	if (g_bIsMySQL)
	{
		g_hDB.Format(sQuery, sizeof(sQuery),
			"CREATE TABLE IF NOT EXISTS `%s` (`ID` bigint(20) NOT NULL AUTO_INCREMENT, `userid` varchar(32) COLLATE utf8mb4_bin NOT NULL DEFAULT '', `steamid` varchar(32) COLLATE utf8mb4_bin NOT NULL, `member` int(11) NOT NULL DEFAULT 0, `last_accountuse` bigint(20) NOT NULL DEFAULT 0, PRIMARY KEY (`ID`), UNIQUE KEY `steamid` (`steamid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;",
			g_sTableName);
	}
	else
	{
		g_hDB.Format(sQuery, sizeof(sQuery),
			"CREATE TABLE IF NOT EXISTS %s (userid VARCHAR(32) NOT NULL DEFAULT '', steamid VARCHAR(32) PRIMARY KEY NOT NULL, member INTEGER NOT NULL DEFAULT 0, last_accountuse INTEGER NOT NULL DEFAULT 0);",
			g_sTableName);
	}

	g_hDB.SetCharset("utf8mb4");
	g_hDB.Query(SQLQuery_ConnectCallback, sQuery);
	PruneDatabase();

	/* Refresh connected clients on late load or reconnect */
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && !IsFakeClient(client) && !g_bChecked[client])
		{
			OnClientPostAdminCheck(client);
		}
	}
}

public void SQLQuery_ConnectCallback(Database db, DBResultSet results, const char[] error, any data)
{
	if (db == null || results == null)
	{
		LogError("[DU-ConnectCallback] Database failure: %s", error);
	}
}

public void PruneDatabase()
{
	if (g_hDB == null)
	{
		LogError("[DU-PruneDatabase] Database is not connected.");
		return;
	}

	if (g_cPruneDays.IntValue <= 0)
	{
		return;
	}

	int maxLastUse = GetTime() - (g_cPruneDays.IntValue * 86400);
	char sQuery[512];

	if (g_bIsMySQL)
	{
		g_hDB.Format(sQuery, sizeof(sQuery),
			"DELETE FROM `%s` WHERE `last_accountuse` < %d AND `last_accountuse` > 0 AND `member` = 0;",
			g_sTableName, maxLastUse);
	}
	else
	{
		g_hDB.Format(sQuery, sizeof(sQuery),
			"DELETE FROM %s WHERE last_accountuse < %d AND last_accountuse > 0 AND member = 0;",
			g_sTableName, maxLastUse);
	}

	g_hDB.Query(SQLQuery_PruneDatabase, sQuery);
}

public void SQLQuery_PruneDatabase(Database db, DBResultSet results, const char[] error, any data)
{
	if (db == null || results == null)
	{
		LogError("[DU-PruneDatabase] Query failure: %s", error);
	}
}

public void SQLQuery_GetUserData(Database db, DBResultSet results, const char[] error, any userid)
{
	int client = GetClientOfUserId(userid);
	if (client == 0 || !IsClientInGame(client))
	{
		return;
	}

	if (db == null || results == null)
	{
		LogError("[DU-GetUserData] Query failure: %s", error);
		return;
	}

	if (results.RowCount == 0)
	{
		char szSteamId[32];
		if (!GetClientAuthId(client, AuthId_Steam2, szSteamId, sizeof(szSteamId)))
		{
			return;
		}

		char sQuery[256];
		if (g_bIsMySQL)
		{
			g_hDB.Format(sQuery, sizeof(sQuery),
				"INSERT IGNORE INTO `%s` (`userid`, `steamid`, `member`, `last_accountuse`) VALUES ('', '%s', 0, %d);",
				g_sTableName, szSteamId, GetTime());
		}
		else
		{
			g_hDB.Format(sQuery, sizeof(sQuery),
				"INSERT OR IGNORE INTO %s (userid, steamid, member, last_accountuse) VALUES ('', '%s', 0, %d);",
				g_sTableName, szSteamId, GetTime());
		}

		g_hDB.Query(SQLQuery_InsertNewPlayer, sQuery, userid);
		return;
	}

	if (results.FetchRow())
	{
		results.FetchString(0, g_sUserID[client], sizeof(g_sUserID[]));
		g_bMember[client] = (results.FetchInt(1) != 0);
	}

	FinalizeClientLoad(client);
}

public void SQLQuery_InsertNewPlayer(Database db, DBResultSet results, const char[] error, any userid)
{
	if (db == null || results == null)
	{
		LogError("[DU-InsertNewPlayer] Query failure: %s", error);
		return;
	}

	int client = GetClientOfUserId(userid);
	if (client == 0 || !IsClientInGame(client))
	{
		return;
	}

	g_sUserID[client][0] = '\0';
	g_bMember[client] = false;
	FinalizeClientLoad(client);
}

void FinalizeClientLoad(int client)
{
	char steamid[32];
	GetClientAuthId(client, AuthId_SteamID64, steamid, sizeof(steamid));
	int uniqueNum = GetRandomInt(100000, 999999);
	FormatEx(g_sUniqueCode[client], sizeof(g_sUniqueCode[]), "%i-%i-%s", g_cServerID.IntValue, uniqueNum, steamid);

	g_bChecked[client] = true;

	Call_StartForward(g_hOnClientLoaded);
	Call_PushCell(client);
	Call_Finish();
}

public void SQLQuery_CheckUserData(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	pack.Reset();
	int clientUserId = pack.ReadCell();
	char szUserId[DISCORD_ID_LENGTH], szUserName[64], szDiscriminator[8];
	pack.ReadString(szUserId, sizeof(szUserId));
	pack.ReadString(szUserName, sizeof(szUserName));
	pack.ReadString(szDiscriminator, sizeof(szDiscriminator));
	delete pack;

	if (db == null || results == null)
	{
		LogError("[DU-CheckUserData] Query failure: %s", error);
		return;
	}

	int client = GetClientOfUserId(clientUserId);
	if (client == 0 || !IsClientInGame(client))
	{
		return;
	}

	char szUserIdDB[DISCORD_ID_LENGTH];
	if (results.FetchRow())
	{
		results.FetchString(0, szUserIdDB, sizeof(szUserIdDB));
	}

	char szReply[512];
	if (!StrEqual(szUserIdDB, szUserId))
	{
		if (strlen(g_sRoleID) > 5)
		{
			ManagingRole(szUserId, g_sRoleID, k_EHTTPMethodPUT);
		}

		CPrintToChat(client, "%s %T", g_sServerPrefix, "DiscordVerified", client, szUserName, szDiscriminator);
		g_bMember[client] = true;

		strcopy(g_sUserID[client], sizeof(g_sUserID[]), szUserId);
		FormatEx(szReply, sizeof(szReply), "%T", "DiscordLinked", LANG_SERVER, szUserId);
		if (g_hBot != null)
		{
			g_hBot.SendMessageToChannelID(g_sVerificationChannelID, szReply);
		}

		char szSteamId[32];
		GetClientAuthId(client, AuthId_Steam2, szSteamId, sizeof(szSteamId));

		char sQuery[512];
		if (g_bIsMySQL)
		{
			g_hDB.Format(sQuery, sizeof(sQuery),
				"UPDATE `%s` SET `userid` = '%s', `member` = 1 WHERE `steamid` = '%s';",
				g_sTableName, szUserId, szSteamId);
		}
		else
		{
			g_hDB.Format(sQuery, sizeof(sQuery),
				"UPDATE %s SET userid = '%s', member = 1 WHERE steamid = '%s';",
				g_sTableName, szUserId, szSteamId);
		}
		g_hDB.Query(SQLQuery_LinkedAccount, sQuery);

		Call_StartForward(g_hOnLinkedAccount);
		Call_PushCell(client);
		Call_PushString(szUserId);
		Call_PushString(szUserName);
		Call_PushString(szDiscriminator);
		Call_Finish();
	}
	else
	{
		FormatEx(szReply, sizeof(szReply), "%T", "DiscordAlreadyLinked", LANG_SERVER, szUserId);
		if (g_hBot != null)
		{
			g_hBot.SendMessageToChannelID(g_sVerificationChannelID, szReply);
		}
	}
}

public void SQLQuery_LinkedAccount(Database db, DBResultSet results, const char[] error, any data)
{
	if (db == null || results == null)
	{
		LogError("[DU-LinkedAccount] Query failure: %s", error);
	}
}

public void SQLQuery_UpdatePlayer(Database db, DBResultSet results, const char[] error, any data)
{
	if (db == null || results == null)
	{
		LogError("[DU-UpdatePlayer] Query failure: %s", error);
	}
}

public void SQLQuery_DeleteAccount(Database db, DBResultSet results, const char[] error, DataPack pack)
{
	pack.Reset();
	int adminUserId = pack.ReadCell();
	int targetUserId = pack.ReadCell();
	delete pack;

	if (db == null || results == null)
	{
		LogError("[DU-DeleteAccount] Query failure: %s", error);
		return;
	}

	int target = (targetUserId > 0) ? GetClientOfUserId(targetUserId) : 0;
	if (target > 0 && IsClientInGame(target))
	{
		char sOldId[DISCORD_ID_LENGTH];
		strcopy(sOldId, sizeof(sOldId), g_sUserID[target]);
		g_bMember[target] = false;
		g_sUserID[target][0] = '\0';

		if (sOldId[0] != '\0')
		{
			Call_StartForward(g_hOnAccountRevoked);
			Call_PushCell(target);
			Call_PushString(sOldId);
			Call_Finish();
		}
	}

	int admin = (adminUserId > 0) ? GetClientOfUserId(adminUserId) : 0;
	if (admin > 0 && IsClientInGame(admin))
	{
		CPrintToChat(admin, "%s %T", g_sServerPrefix, "AccountDeleted", admin);
	}
}
