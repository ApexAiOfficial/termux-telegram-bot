# Telegram Bot Termux Kit Troubleshooting

Use the section that matches the symptom. The goal is to fix the cause without exposing secrets.

Run the bootstrap commands below from the kit folder. If you are somewhere else, go there first:

```bash
cd ~/termux-telegram-bot
```

If you chose your own `--bot-path` or `--bot-name`, give the same options every time you run the bootstrap or a helper script. Without them the defaults are used: `~/telegram-bot` and `telegram-bot`.

## 1. Bootstrap fails before writing files

Run:

```bash
bash telegram-bot-termux-bootstrap.sh --dry-run
```

Dry run validates flags, bot path, bot name, and basic configuration without writing files.

## 2. Not running inside Termux

Real installation must run inside Termux. Dry run may be inspected elsewhere.

Check:

```bash
echo "$PREFIX"
```

In Termux, it should point under the Termux app prefix.

## 3. Invalid `BOT_PATH`

Use a normal directory under Termux home.

Good:

```bash
bash telegram-bot-termux-bootstrap.sh --bot-path "$HOME/telegram-bot" --dry-run
```

Avoid dangerous roots, the kit source directory, and shared storage.

## 4. `BOT_PATH` under `/sdcard` or shared storage

The bot directory can contain sensitive files. Do not put it under `/sdcard` or shared storage.

Use:

```bash
bash telegram-bot-termux-bootstrap.sh --bot-path "$HOME/telegram-bot" --dry-run
```

## 5. Invalid `BOT_NAME`

Use letters, numbers, hyphens, or underscores. Avoid spaces, slashes, shell metacharacters, and path traversal.

```bash
bash telegram-bot-termux-bootstrap.sh --bot-name my-bot --dry-run
```

## 6. Package install failure

Required package installation failure should stop the bootstrap before service registration.

Try:

```bash
pkg update
```

Then retry the bootstrap.

## 7. `pkg upgrade` warning

A package upgrade warning can happen because of mirrors or package state. Required package installation still decides whether the bootstrap can continue.

Check state later:

```bash
python -m json.tool "$HOME/.termux-kit/telegram-bot-termux-state.json"
```

## 8. venv creation failure

Check Python:

```bash
python --version
```

Check disk space:

```bash
df -h "$HOME"
```

Then rerun the bootstrap.

## 9. pip install failure

The service should not register if dependency installation fails.

Check package/network state, then retry:

```bash
python -m pip --version
```

## 10. Requirements mismatch

The template's dependency line is a range:

```text
python-telegram-bot>=22.0,<23.0
```

`bot-health.sh` checks the version installed in the venv. If it is not 22.x, reinstall with the update helper. If you edited `requirements.txt`, the helper keeps your copy; add `--replace-edited` to get the template back (your copy is backed up first).

## 11. Missing `.env`

Missing `.env` is normal before configuration.

Create it privately:

```bash
cd "$HOME/telegram-bot"
cp .env.example .env
chmod 600 .env
nano .env
```

Do not place the token in the shell command.

## 12. `.env` permission too open

Fix:

```bash
chmod 600 "$HOME/telegram-bot/.env"
```

Then rerun the API check.

## 13. `BOT_TOKEN` missing

Open `.env` privately:

```bash
nano "$HOME/telegram-bot/.env"
```

Set the token inside the file. Do not print it in the terminal.

## 14. `BOT_TOKEN` placeholder

If `.env` still has the placeholder value, replace it privately using an editor.

```bash
nano "$HOME/telegram-bot/.env"
```

## 15. `BOT_TOKEN` malformed

Recheck the value in BotFather and edit `.env` privately.

Do not paste the token into a command. Do not send it to anyone.

## 16. Telegram `getMe` fails

Run:

```bash
~/termux-telegram-bot/scripts/telegram-api-check.sh --bot-path "$HOME/telegram-bot"
```

Likely causes:

- missing `.env`
- placeholder token
- invalid token
- network unavailable
- Telegram unavailable

The helper should explain without exposing the token.

## 17. Network unavailable

Check basic connectivity with safe non-secret commands:

```bash
pkg update
```

Then retry the API check.

## 18. Telegram unavailable

If local network works but `getMe` fails, wait and retry. Do not remove the service gate. Service registration should wait for API success.

## 19. Service not registered because API gate failed

This is intentional. The kit refuses to create a crash-loop service until the token and API check pass.

Fix `.env` or network state, then rerun:

```bash
bash telegram-bot-termux-bootstrap.sh
```

## 20. runit service not starting

`termux-services` starts its service daemon from a new Termux session. If it was installed in this
session, open a new session first. Then enable and check the service:

```bash
sv-enable telegram-telegram-bot
sv status telegram-telegram-bot
```

Check service status by path:

```bash
sv status "$PREFIX/var/service/telegram-telegram-bot"
```

For a custom name, use the derived service name:

```bash
sv status "$PREFIX/var/service/telegram-my-bot"
```

## 21. Bot process exits

Run health checks:

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

Check whether `.env`, venv, requirements, service status, and API connectivity pass.

Then read the last lines of the service log. A Python error there says why the bot stopped:

```bash
tail -n 50 ~/telegram-bot/logs/telegram-telegram-bot/current
```

If the log is empty and you installed the kit before v1.0.3, get the new version and run the bootstrap again. Older versions did not pass the bot's messages on to the log.

## 22. Bot does not respond

Check:

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot"
```

A webhook conflict can prevent long polling from receiving updates. The delete helper clears webhook state.

## 23. Webhook conflict or long polling conflict

The service log shows `Conflict`. Its text tells you which case it is.

`terminated by other getUpdates request` means a second copy of the bot is running with the same token: on a computer, in another Termux session, or as a second service. Stop the other copy. If you changed `--bot-name`, the service with the old name is still on. Turn it off:

```bash
sv-disable telegram-telegram-bot
```

`terminated by setWebhook request` means that something set a webhook for this bot while it was polling: another program, a hosting service or a command with the same token. `can't use getUpdates method while webhook is active` means that this webhook is still set.

Restart the bot. python-telegram-bot deletes the webhook when polling starts:

```bash
sv restart telegram-telegram-bot
```

If the message comes back, something sets the webhook again. Find that program and stop it. To delete the webhook without a restart, use the delete-only helper:

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot"
```

Only drop pending updates when you explicitly accept losing queued updates:

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot" --drop-pending-updates
```

## 24. Understanding `bot-status.sh`

Run:

```bash
~/termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
```

It shows file presence, `.env` mode, service directory status, log metadata, and state JSON presence. It does not read token contents.

## 25. Understanding `bot-health.sh`

Run:

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

A healthy result requires required local files, private `.env`, valid-looking token, API connectivity, and service checks.

## 26. Log freshness and restart loop caveat

Fresh logs do not prove the bot is healthy. Restart loops can also create fresh logs.

Use health checks and service status together.

## 27. Backup fails because `/sdcard` is unavailable

This only matters if you chose shared storage with `--backup-dir`. The default, `~/telegram-bot-backups`,
needs no storage permission. For shared storage, run:

```bash
termux-setup-storage
ls -lah /sdcard
```

Then rerun backup.

## 28. What a backup leaves out

Backups leave out `.env`, `__pycache__`, `*.pyc` and `*.pyo` in any folder, and `venv`, `logs`, `build`, `dist` and `.telegram-kit-backups` at the top of the bot folder. Everything else in the bot folder goes in. Check an archive with `tar -tzf FILE` before you share it.

Run:

```bash
~/termux-telegram-bot/scripts/bot-backup.sh --bot-path "$HOME/telegram-bot"
```

The archive verification checks final path components so `.env.example` is permitted but `.env` is not.

A file that ends in `.partial` is a backup that was broken off. Delete it and run the backup again.

## 29. Update fails

Run:

```bash
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot"
```

If it fails, read the error. Managed file rollback is attempted where safe.

## 30. Update pip failure rollback

If pip install fails, managed files are restored where possible. Dependency uninstall is not guaranteed.

Fix the pip/network problem, then retry.

## 31. `.gitignore` append-only behavior

The update helper appends required secret-protection entries without deleting operator-added lines.

Expected protected entries include `.env`, venv, caches, bytecode, and logs.

## 32. State JSON missing or invalid

Dry run writes no state.

For real runs:

```bash
python -m json.tool "$HOME/.termux-kit/telegram-bot-termux-state.json"
```

If invalid or missing after a real run, check bootstrap output and rerun only after fixing the earlier failure.

## 33. Android kills Termux

This is an Android behavior. Try reducing background load, checking battery settings, keeping the device charged, and avoiding unnecessary services.

For dependable always-on hosting, use a real server.

## 34. Termux:Boot limitations

Termux:Boot may help later after reboot, but it does not guarantee uptime. Android power settings can still interfere.

## 35. Rollback limitations

Rollback is file restore only.

It does not uninstall packages, uninstall dependencies, remove services, revoke tokens, or undo Android settings.

If a token leaks, revoke it through BotFather and replace it privately.
