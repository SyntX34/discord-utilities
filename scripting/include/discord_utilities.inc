#if defined _discord_utilities_included
 #endinput
#endif
#define _discord_utilities_included

typedef FetchedUserIdHandler = function void(const char[] szSteamId, const char[] discordId, bool member, any data);

typedef FetchedRoleIdHandler = function void(int client, bool found, any data);

/*
 * Called after a client's data has been retrieved from database.
 *
 * @param client        Client index of the loaded client.
 * @noreturn
 */
forward void DU_OnClientLoaded(int client);

/*
 * Called after a client has verified their Discord account.
 *
 * @param client        Client index of the verified client.
 * @param userid        Discord user ID of the client.
 * @param username      Discord username of the client.
 * @param discriminator Discord discriminator of the client (empty or "0" on modern accounts).
 * @noreturn
 */
forward void DU_OnLinkedAccount(int client, const char[] userid, const char[] username, const char[] discriminator);

/*
 * Called after a client's member status has been revoked.
 *
 * @param client        Client index.
 * @param userid        Discord user ID of the client.
 * @noreturn
 */
forward void DU_OnAccountRevoked(int client, const char[] userid);

/*
 * Called before checking accounts. Return Plugin_Handled to block checking.
 *
 * @param bottoken      Token of bot which will be checking accounts.
 * @param guildid       Guild ID of your Discord server.
 * @param tablename     Table name of database.
 * @return              Plugin_Continue to proceed, Plugin_Handled or higher to block.
 */
forward Action DU_OnCheckedAccounts(const char[] bottoken, const char[] guildid, const char[] tablename);

/*
 * Called before a blocked command is used by a client.
 *
 * @param client        Player who used the command.
 * @param command       Command used.
 * @return              Plugin_Continue to allow, Plugin_Handled to let plugin behave normally, Plugin_Stop to block.
 */
forward Action DU_OnBlockedCommandUse(int client, const char[] command);

/*
 * Refreshes every client online in the server (Steam avatar and database status).
 *
 * @noreturn
 */
native void DU_RefreshClients();

/*
 * Checks whether a client has been checked against the database.
 *
 * @param client        Client index.
 * @return              True if client was already checked for member status.
 */
native bool DU_IsChecked(int client);

/*
 * Checks whether a client is a verified member of the Discord server.
 *
 * @param client        Client index.
 * @return              True if client is a verified member, false otherwise.
 */
native bool DU_IsMember(int client);

/*
 * Retrieves a client's Discord user ID.
 *
 * @param client        Client index to get user ID from.
 * @param output        String buffer to store user ID in.
 * @param maxsize       Max size of buffer.
 * @return              True if retrieved, false otherwise.
 */
native bool DU_GetUserId(int client, char[] output, int maxsize);

/*
 * Retrieves a client's Discord user ID from the database by Steam2 ID.
 *
 * @param szSteamId     Steam2 ID string (e.g. STEAM_0:x:y or STEAM_1:x:y).
 * @param handler       Callback function when user ID is loaded.
 * @param data          Optional user data to pass to callback.
 * @noreturn
 */
native void DU_GetUserIdBySteamId(const char[] szSteamId, FetchedUserIdHandler handler, any data = 0);

/*
 * Retrieves DNS IP or real IP of server according to sm_du_dns_ip.
 *
 * @param output        String buffer to store server IP in.
 * @param maxsize       Max size of buffer.
 * @noreturn
 */
native void DU_GetIP(char[] output, int maxsize);

/*
 * Assigns a Discord role to a verified client.
 *
 * @param client        Client index to give role to.
 * @param roleid        Discord role ID string.
 * @noreturn
 */
native void DU_AddRole(int client, const char[] roleid);

/*
 * Removes a Discord role from a verified client.
 *
 * @param client        Client index to remove role from.
 * @param roleid        Discord role ID string.
 * @noreturn
 */
native void DU_DeleteRole(int client, const char[] roleid);

/*
 * Checks whether a verified client has a specific Discord role.
 *
 * @param client        Client index to check.
 * @param roleid        Discord role ID string.
 * @param handler       Callback function receiving the result.
 * @param data          Optional user data to pass to callback.
 * @noreturn
 */
native void DU_CheckRole(int client, const char[] roleid, FetchedRoleIdHandler handler, any data = 0);

/*
 * Sends a plain text message to a Discord webhook URL or channel ID (via Bot).
 *
 * @param target        Webhook URL (when isChannel is false) or Channel ID (when isChannel is true).
 * @param message       Message content to send.
 * @param isChannel     If true, sends via DiscordBot to channel ID; otherwise sends via webhook.
 * @return              True if dispatched, false if invalid target or bot unavailable.
 */
native bool DU_SendMessage(const char[] target, const char[] message, bool isChannel = false);

/*
 * Sends a rich embed message to a Discord webhook URL.
 *
 * @param webhook       Discord webhook URL.
 * @param title         Embed title.
 * @param description   Embed description.
 * @param color         Hex color string (e.g. "#00FF00").
 * @param footer        Optional footer text.
 * @param botName       Optional webhook username override.
 * @param botAvatar     Optional webhook avatar URL override.
 * @return              True if dispatched, false if webhook is empty.
 */
native bool DU_SendEmbed(const char[] webhook, const char[] title, const char[] description, const char[] color = "#00FF00", const char[] footer = "", const char[] botName = "", const char[] botAvatar = "");

/*
 * Retrieves a client's current verification code.
 *
 * @param client        Client index.
 * @param output        String buffer to store verification code.
 * @param maxsize       Max size of buffer.
 * @return              True if code is available, false otherwise.
 */
native bool DU_GetUniqueCode(int client, char[] output, int maxsize);

/*
 * Retrieves a client's cached Steam avatar URL.
 *
 * @param client        Client index.
 * @param output        String buffer to store avatar URL.
 * @param maxsize       Max size of buffer.
 * @return              True if avatar URL is available, false otherwise.
 */
native bool DU_GetAvatarURL(int client, char[] output, int maxsize);

/*
 * Checks whether the Discord Bot instance is currently active.
 *
 * @return              True if bot is initialized, false otherwise.
 */
native bool DU_IsBotConnected();

/*
 * Unlinks a connected client's Discord account from the database and revokes member status.
 *
 * @param client        Client index.
 * @return              True if unlink query was queued, false otherwise.
 */
native bool DU_UnlinkAccount(int client);

/*
 * Dynamically reloads plugin ConVars, command listeners, and bot channel listeners.
 *
 * @noreturn
 */
native void DU_ReloadConfig();

public SharedPlugin __pl_discord_utilities =
{
	name = "DiscordUtilities",
	file = "discord_utilities.smx",
#if defined REQUIRE_PLUGIN
	required = 1,
#else
	required = 0,
#endif
};

#if !defined REQUIRE_PLUGIN
public void __pl_discord_utilities_SetNTVOptional()
{
	MarkNativeAsOptional("DU_IsChecked");
	MarkNativeAsOptional("DU_IsMember");
	MarkNativeAsOptional("DU_GetUserId");
	MarkNativeAsOptional("DU_GetUserIdBySteamId");
	MarkNativeAsOptional("DU_RefreshClients");
	MarkNativeAsOptional("DU_GetIP");
	MarkNativeAsOptional("DU_AddRole");
	MarkNativeAsOptional("DU_DeleteRole");
	MarkNativeAsOptional("DU_CheckRole");
	MarkNativeAsOptional("DU_SendMessage");
	MarkNativeAsOptional("DU_SendEmbed");
	MarkNativeAsOptional("DU_GetUniqueCode");
	MarkNativeAsOptional("DU_GetAvatarURL");
	MarkNativeAsOptional("DU_IsBotConnected");
	MarkNativeAsOptional("DU_UnlinkAccount");
	MarkNativeAsOptional("DU_ReloadConfig");
}
#endif
