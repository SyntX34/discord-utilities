# Security Policy

## Supported Versions

Only the latest release of this fork (v3.x) targeting SourceMod 1.11–1.13 receives security updates.

## Reporting a Vulnerability

If you discover a security issue (such as SQL injection, command injection via Discord admin commands, token exposure, or privilege escalation):

1. **Do not** open a public GitHub issue with exploit details.
2. Report it privately using GitHub Security Advisories on [SyntX34/discord-utilities](https://github.com/SyntX34/discord-utilities/security/advisories).
3. Include steps to reproduce, affected SourceMod version, and any suggested fix.

## Security Best Practices for Server Owners

- Never commit `cfg/sourcemod/Discord-Utilities.cfg` containing your `sm_du_bottoken`, `sm_du_apikey`, or webhook URLs to a public repository.
- Restrict the Discord channel configured for `sm_du_admincommand_channelid` strictly to trusted server administrators.
- Keep `sm_du_bottoken` and webhook ConVars protected (`FCVAR_PROTECTED`).
