# Contributing to Discord Utilities

Thank you for considering contributing to this fork of Discord Utilities!

## How to Contribute

1. Fork the repository at [SyntX34/discord-utilities](https://github.com/SyntX34/discord-utilities).
2. Create a feature or fix branch from `main` (e.g. `fix/chat-relay` or `feat/new-native`).
3. Make your changes following the coding standards below.
4. Test compilation on SourceMod 1.11, 1.12, or 1.13.
5. Open a Pull Request describing what you changed and why.

## Coding Standards

- Use SourcePawn transitional syntax (`#pragma newdecls required` and `#pragma semicolon 1`).
- Use `/* ... */` block comments for code documentation.
- Keep modules separated cleanly inside `scripting/discord_utilities/`:
  - `global.sp` — Constants, ConVars, and global state.
  - `function.sp` — Helper functions, HTTP/Discord utilities, and timers.
  - `discordrequest.sp` — Rate-limited HTTP request wrapper.
  - `sql.sp` — MySQL and SQLite database queries.
  - `forwards.sp` — SourceMod forwards, commands, and ConVar hooks.
  - `modules.sp` — Feature integrations and Discord listeners.
  - `natives.sp` — Plugin natives.
  - `adminmenu.sp` — SourceMod Admin Menu integration.
- Always clean up handles (`DataPack`, `StringMap`, `ArrayList`, `KeyValues`, JSON handles) on every code path, including error returns.
- Never pass raw client indices across asynchronous callbacks (SQL queries, HTTP requests, timers); use `GetClientUserId()` and `GetClientOfUserId()`.

## Translations

- Base English phrases live in `translations/Discord-Utilities.phrases.txt`.
- Language-specific translations live in `translations/<lang>/Discord-Utilities.phrases.txt`.
- Keep all translation files UTF-8 encoded without BOM.
