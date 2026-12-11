#define PLUGIN_VERSION "3.0.0"

#define PLUGIN_NAME "Discord Utilities"
#define PLUGIN_AUTHOR "Cruze, SyntX34"
#define PLUGIN_DESC "Utilities to integrate a Source game server with a Discord server."
#define PLUGIN_URL "https://github.com/SyntX34/discord-utilities"

#define DEFAULT_COLOR "#00FF00"

#define MAX_BLOCKLIST_LIMIT 20
#define MAX_ARGUMENTS 15
#define DISCORD_ID_LENGTH 32

#define USE_AutoExecConfig

ConVar g_cCallAdmin_Webhook, g_cCallAdmin_BotName, g_cCallAdmin_BotAvatar, g_cCallAdmin_Color, g_cCallAdmin_Content, g_cCallAdmin_FooterIcon;
ConVar g_cBugReport_Webhook, g_cBugReport_BotName, g_cBugReport_BotAvatar, g_cBugReport_Color, g_cBugReport_Content, g_cBugReport_FooterIcon;
ConVar g_cSourceBans_Webhook, g_cSourceBans_BotName, g_cSourceBans_BotAvatar, g_cSourceBans_Color, g_cSourceBans_PermaColor, g_cSourceBans_Content, g_cSourceBans_FooterIcon;
ConVar g_cSourceComms_Webhook, g_cSourceComms_BotName, g_cSourceComms_BotAvatar, g_cSourceComms_Color, g_cSourceComms_PermaColor, g_cSourceComms_Content, g_cSourceComms_FooterIcon;
ConVar g_cMap_Webhook, g_cMap_BotName, g_cMap_Color, g_cMap_BotAvatar, g_cMap_Content, g_cMap_Delay, g_cMap_Thumbnail;
ConVar g_cChatRelay_Enabled, g_cChatRelay_Webhook, g_cChatRelay_BlockList, g_cAdminChatRelay_Mode, g_cAdminChatRelay_Webhook, g_cAdminChatRelay_BlockList, g_cAdminLog_Webhook, g_cAdminLog_BlockList;
ConVar g_cVerificationChannelID, g_cChatRelayChannelID, g_cAdminChatRelayChannelID, g_cAdminCommandChannelID, g_cGuildID, g_cRoleID;
ConVar g_cAPIKey, g_cBotToken, g_cDNSServerIP, g_cCheckInterval, g_cMessageCheckInterval, g_cUseSWGM, g_cTimeStamps, g_cServerID;
ConVar g_cLinkCommand, g_cViewIDCommand, g_cInviteLink;
ConVar g_cDiscordPrefix, g_cServerPrefix;
ConVar g_cDatabaseName, g_cTableName, g_cPruneDays;
ConVar g_cPrimaryServer;

char g_sCallAdmin_Webhook[256], g_sCallAdmin_BotName[64], g_sCallAdmin_BotAvatar[256], g_sCallAdmin_Color[8], g_sCallAdmin_Content[256], g_sCallAdmin_FooterIcon[256];
char g_sBugReport_Webhook[256], g_sBugReport_BotName[64], g_sBugReport_BotAvatar[256], g_sBugReport_Color[8], g_sBugReport_Content[256], g_sBugReport_FooterIcon[256];
char g_sSourceBans_Webhook[256], g_sSourceBans_BotName[64], g_sSourceBans_BotAvatar[256], g_sSourceBans_Color[8], g_sSourceBans_PermaColor[8], g_sSourceBans_Content[256], g_sSourceBans_FooterIcon[256];
char g_sSourceComms_Webhook[256], g_sSourceComms_BotName[64], g_sSourceComms_BotAvatar[256], g_sSourceComms_Color[8], g_sSourceComms_PermaColor[8], g_sSourceComms_Content[256], g_sSourceComms_FooterIcon[256];
char g_sMap_Webhook[256], g_sMap_BotName[64], g_sMap_BotAvatar[256], g_sMap_Color[8], g_sMap_Content[256];
char g_sChatRelay_Webhook[256], g_sChatRelay_BlockList[MAX_BLOCKLIST_LIMIT][64], g_sAdminChatRelay_Mode[16], g_sAdminChatRelay_Webhook[256], g_sAdminChatRelay_BlockList[MAX_BLOCKLIST_LIMIT][64], g_sAdminLog_Webhook[256], g_sAdminLog_BlockList[MAX_BLOCKLIST_LIMIT][64];
char g_sVerificationChannelID[DISCORD_ID_LENGTH], g_sChatRelayChannelID[DISCORD_ID_LENGTH], g_sAdminChatRelayChannelID[DISCORD_ID_LENGTH], g_sAdminCommandChannelID[DISCORD_ID_LENGTH], g_sGuildID[DISCORD_ID_LENGTH], g_sRoleID[DISCORD_ID_LENGTH];
char g_sAPIKey[128], g_sBotToken[196], g_sServerIP[128];
char g_sLinkCommand[32], g_sViewIDCommand[32], g_sInviteLink[128];
char g_sDiscordPrefix[128], g_sServerPrefix[128];
char g_sTableName[64];

char g_sVerificationChannelName[64];

int g_iLastReportID;
bool g_bChatRelayEnabled = true;

char g_sServerName[128];

ArrayList g_aCallAdmin_ReportedList = null;

bool g_bCallAdmin, g_bSourceBans, g_bSourceComms, g_bShavit, g_bBugReport, g_bBaseComm, g_bMaterialAdmin;

char g_sLastMapPath[PLATFORM_MAX_PATH];

char g_sAvatarURL[MAXPLAYERS + 1][256];
bool g_bChecked[MAXPLAYERS + 1];
bool g_bMember[MAXPLAYERS + 1];
bool g_bRoleGiven[MAXPLAYERS + 1];
char g_sUserID[MAXPLAYERS + 1][DISCORD_ID_LENGTH];
char g_sUniqueCode[MAXPLAYERS + 1][48];

GlobalForward g_hOnCheckedAccounts = null;
GlobalForward g_hOnLinkedAccount = null;
GlobalForward g_hOnAccountRevoked = null;
GlobalForward g_hOnClientLoaded = null;
GlobalForward g_hOnBlockedCommandUse = null;

DiscordBot g_hBot = null;

Database g_hDB = null;
bool g_bIsMySQL = false;

bool g_bLateLoad = false;

StringMap g_smRateLimit = null;
StringMap g_smRateReset = null;
StringMap g_smRateLeft = null;

Handle g_hFinalMemberList = null;
Handle g_hVerifyTimer = null;

TopMenu g_hAdminMenu = null;
TopMenuObject g_hAdminCategory = INVALID_TOPMENUOBJECT;
