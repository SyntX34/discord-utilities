public void OnAdminMenuReady(Handle aTopMenu)
{
	TopMenu topmenu = TopMenu.FromHandle(aTopMenu);
	if (topmenu == g_hAdminMenu)
	{
		return;
	}

	g_hAdminMenu = topmenu;
	g_hAdminCategory = g_hAdminMenu.FindCategory("DiscordUtilities");
	if (g_hAdminCategory == INVALID_TOPMENUOBJECT)
	{
		g_hAdminCategory = g_hAdminMenu.AddCategory("DiscordUtilities", AdminMenu_CategoryHandler, "sm_du_reload", ADMFLAG_GENERIC);
	}

	if (g_hAdminCategory != INVALID_TOPMENUOBJECT)
	{
		g_hAdminMenu.AddItem("du_status", AdminMenu_Status, g_hAdminCategory, "sm_du_status", ADMFLAG_GENERIC);
		g_hAdminMenu.AddItem("du_toggle_relay", AdminMenu_ToggleRelay, g_hAdminCategory, "sm_du_reload", ADMFLAG_CONFIG);
		g_hAdminMenu.AddItem("du_reload", AdminMenu_Reload, g_hAdminCategory, "sm_du_reload", ADMFLAG_CONFIG);
		g_hAdminMenu.AddItem("du_restart_bot", AdminMenu_RestartBot, g_hAdminCategory, "sm_du_reload", ADMFLAG_ROOT);
		g_hAdminMenu.AddItem("du_refresh_clients", AdminMenu_RefreshClients, g_hAdminCategory, "sm_du_reload", ADMFLAG_GENERIC);
		g_hAdminMenu.AddItem("du_verify_now", AdminMenu_VerifyNow, g_hAdminCategory, "sm_du_reload", ADMFLAG_ROOT);
		g_hAdminMenu.AddItem("du_unlink_player", AdminMenu_UnlinkPlayer, g_hAdminCategory, "sm_deleteaccount", ADMFLAG_ROOT);
		g_hAdminMenu.AddItem("du_prune_db", AdminMenu_PruneDB, g_hAdminCategory, "sm_du_reload", ADMFLAG_ROOT);
	}
}

public void AdminMenu_CategoryHandler(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayTitle || action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuTitle", param);
	}
}

public void AdminMenu_Status(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuStatus", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		ShowStatusToClient(param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_ToggleRelay(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T: %s", "AdminMenuToggleRelay", param, g_bChatRelayEnabled ? "ON" : "OFF");
	}
	else if (action == TopMenuAction_SelectOption)
	{
		g_bChatRelayEnabled = !g_bChatRelayEnabled;
		g_cChatRelay_Enabled.BoolValue = g_bChatRelayEnabled;
		CPrintToChat(param, "%s %T", g_sServerPrefix, g_bChatRelayEnabled ? "ChatRelayEnabled" : "ChatRelayDisabled", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_Reload(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuReload", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		ReloadPluginConfig();
		CPrintToChat(param, "%s %T", g_sServerPrefix, "ConfigReloaded", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_RestartBot(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuRestartBot", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		CreateBot();
		CPrintToChat(param, "%s %T", g_sServerPrefix, "BotRestarted", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_RefreshClients(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuRefreshClients", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		RefreshClients();
		CPrintToChat(param, "%s %T", g_sServerPrefix, "ClientsRefreshed", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_VerifyNow(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuVerifyNow", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		AccountsCheck();
		CPrintToChat(param, "%s %T", g_sServerPrefix, "VerificationStarted", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_PruneDB(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuPruneDB", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		PruneDatabase();
		CPrintToChat(param, "%s %T", g_sServerPrefix, "DatabasePruned", param);
		topmenu.Display(param, TopMenuPosition_LastCategory);
	}
}

public void AdminMenu_UnlinkPlayer(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		FormatEx(buffer, maxlength, "%T", "AdminMenuUnlinkPlayer", param);
	}
	else if (action == TopMenuAction_SelectOption)
	{
		DisplayUnlinkPlayerMenu(param);
	}
}

void DisplayUnlinkPlayerMenu(int client)
{
	Menu menu = new Menu(MenuHandler_UnlinkPlayer);
	menu.SetTitle("%T", "AdminMenuUnlinkPlayer", client);
	menu.ExitBackButton = true;

	char sUserId[16], sDisplay[64];
	int count = 0;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || IsFakeClient(i) || !g_bMember[i])
		{
			continue;
		}
		IntToString(GetClientUserId(i), sUserId, sizeof(sUserId));
		FormatEx(sDisplay, sizeof(sDisplay), "%N (%s)", i, g_sUserID[i]);
		menu.AddItem(sUserId, sDisplay);
		count++;
	}

	if (count == 0)
	{
		char sNone[64];
		FormatEx(sNone, sizeof(sNone), "%T", "AdminMenuNoLinkedPlayers", client);
		menu.AddItem("", sNone, ITEMDRAW_DISABLED);
	}

	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_UnlinkPlayer(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	else if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack && g_hAdminMenu != null)
	{
		g_hAdminMenu.Display(param1, TopMenuPosition_LastCategory);
	}
	else if (action == MenuAction_Select)
	{
		char sUserId[16];
		menu.GetItem(param2, sUserId, sizeof(sUserId));
		int target = GetClientOfUserId(StringToInt(sUserId));
		if (target > 0 && IsClientInGame(target))
		{
			UnlinkClientAccount(param1, target);
		}
		DisplayUnlinkPlayerMenu(param1);
	}
	return 0;
}
