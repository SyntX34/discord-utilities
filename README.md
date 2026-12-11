# Discord Utilities (Modified Fork)

SourceMod plugin to integrate Source game servers with Discord (chat relay, admin chat relay, admin logs, account verification, role management, map notifications, CallAdmin, BugReport, SourceBans++, SourceComms++, and MaterialAdmin).

> **Notice:** The original stable version of this plugin is maintained in the original author's repository: [Cruze03/discord-utilities](https://github.com/Cruze03/discord-utilities).
> This repository ([SyntX34/discord-utilities](https://github.com/SyntX34/discord-utilities)) contains a modified and modernized fork updated for SourceMod 1.11–1.13. It may not be compatible with every legacy setup.

## What's Changed in This Fork (v3.0.0)

- **SourcePawn 2 / SourceMod 1.13 support**: Full transitional syntax (`#pragma newdecls required`), `StringMap` / `GlobalForward` / `PrivateForward` methodmaps, and clean compilation on SM 1.11, 1.12, and 1.13.
- **Fixed Discord → Server Chat Relay**: Expanded Discord snowflake ID buffers (`32` chars instead of `20` which truncated 19–20 digit IDs), fixed `CreateBot()` channel checks, dynamic ConVar reload handling, and modern Discord username formatting (omitting `#0` discriminators).
- **Fixed Steam Avatar Fetching**: Moved avatar lookup to `OnClientPostAdminCheck` (preventing `OnClientPutInServer` from wiping the cached URL) and switched from VDF to JSON (`format=json`) via `smjansson`.
- **Memory & Handle Leak Fixes**: Fixed leaked `ArrayList` on map change, leaked `DataPack` on `CreateDataTimer` and SQL error paths, removed invalid `delete hSource` in `OnLogAction`, and replaced raw client indices with `GetClientUserId()` across async callbacks.
- **MySQL & SQLite Support**: Full support for both MySQL and SQLite with automatic SQLite fallback if the configured `databases.cfg` entry is missing.
- **Admin Menu Integration**: Adds a **Discord Utilities** category to SourceMod's Admin Menu (`sm_admin`) for status, toggling chat relay, reloading config, restarting the bot, refreshing clients, verifying accounts, unlinking players, and pruning the database.
- **New Natives**: `DU_SendMessage`, `DU_SendEmbed`, `DU_GetUniqueCode`, `DU_GetAvatarURL`, `DU_IsBotConnected`, `DU_UnlinkAccount`, and `DU_ReloadConfig`.
- **Modular Codebase**: Split cleanly into `global.sp`, `function.sp`, `discordrequest.sp`, `sql.sp`, `forwards.sp`, `modules.sp`, `natives.sp`, and `adminmenu.sp`.
- **Multi-Language Translations**: Split translation folders for `ar`, `de`, `da`, `es`, `fr`, `fi`, `hu`, `ru`, `zh-tw`, `ja`, `ko`, and `no` alongside base English.

## Requirements

- SourceMod 1.11 / 1.12 / 1.13
- [SteamWorks](https://github.com/KyleSanderson/SteamWorks)
- [SMJansson](https://github.com/thraaawn/SMJansson)
- [Discord-API](https://github.com/Deathknife/sourcemod-discord) by Deathknife
- *(Optional)* SourceBans++, SourceComms++, MaterialAdmin, CallAdmin, BugReport, Shavit's bhoptimer

## Installation

1. Download the release archive matching your SourceMod version from [Releases](https://github.com/SyntX34/discord-utilities/releases).
2. Extract `addons/` to your game server directory.
3. Configure `cfg/sourcemod/Discord-Utilities.cfg` (auto-generated on first load).
4. *(Optional)* Add a `"du"` section to `addons/sourcemod/configs/databases.cfg` for MySQL. If omitted, the plugin automatically uses local SQLite.
5. For Discord → Server chat relay, ensure your Discord bot has the **Message Content Intent** enabled in the Discord Developer Portal.

## Admin Commands

- `sm_du_status` — Show plugin version, bot state, database driver, and chat relay state.
- `sm_du_reload` — Dynamically reload configuration, command listeners, and Discord bot channels.
- `sm_deleteaccount <player|STEAMID>` — Unlink a player's Discord account from the database.
- `sm_checkrole <roleid>` / `sm_addrole <roleid>` / `sm_deleterole <roleid>` — Manage Discord roles.

## Credits

- **Original Author:** [Cruze03](https://github.com/Cruze03/discord-utilities) — Creator of Discord Utilities.
- **Fork Maintainer:** [SyntX34](https://github.com/SyntX34/discord-utilities)
- **Original Contributors & Dependencies:**
  - `.#Zipcore` (CallAdmin Discord code)
  - `Impact` (CallAdmin & AutoExecConfig)
  - `Bara` (Discord Map Notification & Multi-Colors)
  - `Nexd` (Discord Server Manager base code)
  - `Deathknife` (Discord API)
  - `Nano` (Admin chat relay and Admin logs)
  - `Scai` & `xSL0W` (Original memory leak fixes)
