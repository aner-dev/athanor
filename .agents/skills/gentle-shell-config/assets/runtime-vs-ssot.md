# Runtime vs SSOT File Mapping

| Purpose | Runtime (authoritative) | SSOT (versioned) |
| --- | --- | --- |
| Providers + model definitions | `~/.gentle-shell/agent/models.json` | `~/sysadmin/configs/gentle-shell-isolated/models.json` |
| Enabled models filter + defaults | `~/.gentle-shell/agent/settings.json` | `~/sysadmin/configs/gentle-shell-isolated/settings.json` |
| Agent profiles (subagents) | `~/.gentle-shell/config/gentle-ai/models.json` | `~/sysadmin/configs/pi-agent-profiles.json` |
| Agent settings (subagents) | `~/.gentle-shell/config/gentle-ai/settings.json` | `~/sysadmin/configs/pi-agent-settings.json` |
| Subagent defs | `~/.gentle-shell/agent/subagents.json` | `~/sysadmin/configs/gentle-shell-isolated/subagents.json` |

## Sync Rule

```
Edit runtime → test in new window → copy to SSOT → commit
```

Never edit SSOT alone. The running process never reads SSOT.