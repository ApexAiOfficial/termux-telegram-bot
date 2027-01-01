# Telegram Bot Termux Kit Master Guide

This guide teaches the Telegram Bot Termux Kit from beginner level to confident operator level.

Plain English first: this kit helps you run one Python Telegram bot in Termux without leaking the bot token or creating a broken service loop.

Technical version: it deploys a polling-first Python `python-telegram-bot` project, uses a virtual environment, validates an operator-created `.env`, requires Telegram `getMe` success, and only then registers a supervised runit service.

## 1. What a Telegram bot is

A Telegram bot is an automated account controlled by software. People send commands or messages to the bot, and your code decides how to reply.

In this kit, the starter bot is intentionally simple:

- `/start` confirms the bot is running
- `/ping` replies with `pong`

That proves the bot can receive updates and send replies without adding risky automation or complex admin features.

## 2. What BotFather is

BotFather is Telegram’s official bot used to create and manage bot accounts. At a high level, you use it to create a bot and receive a bot token.

The token is the bot’s private key. Anyone with that token can control the bot. This guide does not show token examples because fake examples can look like real secrets and encourage unsafe copying.

## 3. What Termux is

Termux is an Android app that provides a Linux-like terminal and package environment.

Termux can run Python, shell scripts, local services, and supervised processes. But Termux is still an Android app. Android can pause, stop, or restrict it to save battery.

That means this kit is useful for learning, small bots, personal workflows, field testing, and careful self-hosting. It is not a substitute for a reliable server when uptime matters.

## 4. This kit is separate from the General Purpose kit

This kit is not the General Purpose Termux Kit.

It does not install nginx, SSH, Node, Go, or broad local-service examples. It installs only what the Telegram Python bot path needs:

- Python
- pip
- git
- curl
- jq
- termux-services
- coreutils
- certificate support

## 5. Single-bot scope

This kit deploys exactly one bot by default. The service name is derived from `BOT_NAME`.

There is no multi-bot manager in this package. Keeping v1 focused reduces confusion and avoids unsafe service sprawl.

## 6. Polling-first design

Long polling means the bot process asks Telegram for updates. It does not require Telegram to call back into your phone through a public web address.

This is the safer default for Termux because phones are often behind mobile networks, Wi-Fi routers, changing IP addresses, and Android power management.

Webhook hosting is not implemented by default. The delete-webhook helper only clears webhook state so long polling can work.

## 7. Service registration gate

The most important safety rule is this:

The runit service is not registered until the bot can authenticate with Telegram.

The gate sequence is:

1. packages installed
2. template deployed
3. virtual environment created
4. requirements installed
5. operator-created `.env` exists
6. `BOT_TOKEN` validates safely
7. Telegram `getMe` passes
8. only then runit service is registered
9. the service is enabled, and started if the termux-services daemon is running

This prevents a reboot/startup crash loop where a service keeps restarting with a missing or invalid token.

## 8. Missing `.env` is normal at first

The bootstrap does not create `.env` automatically.

A missing `.env` means the bot is not configured yet. That is a normal pre-configuration state, not a service failure.

The safe sequence is:

```bash
cd ~/telegram-bot
cp .env.example .env
chmod 600 .env
nano .env
```

Then edit `.env` privately.

Do not put the token in the shell command. Do not print it.

## 9. Bootstrap flags

Run the bootstrap commands below from the kit folder. If you are somewhere else, go there first:

```bash
cd ~/termux-telegram-bot
```

If you chose your own `--bot-path` or `--bot-name`, give the same options every time you run the bootstrap or a helper script. Without them the defaults are used: `~/telegram-bot` and `telegram-bot`.

### `--bot-path PATH`

Sets the deployed bot directory.

```bash
bash telegram-bot-termux-bootstrap.sh --bot-path "$HOME/my-telegram-bot"
```

### `--bot-name NAME`

Sets the logical bot and service name.

```bash
bash telegram-bot-termux-bootstrap.sh --bot-name my-bot
```

The service name is derived safely from this value.

### `--minimal`

The same as the default today. The kit installs only what the Python bot needs, with or without this option.

```bash
bash telegram-bot-termux-bootstrap.sh --minimal
```

### `--replace-edited`

Rerunning the bootstrap keeps your edited `bot.py`, `requirements.txt` and `README.md`. Files you never
edited get the new template. Use this flag only when you want the template back over your edits; each
replaced file is backed up to `BOT_PATH/.telegram-kit-backups` first.

```bash
bash telegram-bot-termux-bootstrap.sh --replace-edited
```

### `--allow-token-in-log`

At `INFO` level, the `httpx` library logs every request URL, and those URLs contain the bot token. The
template prevents that. If you keep your own `bot.py`, the bootstrap reads it before it registers the
service. When the token would end up in the service log, or when it can't tell, it stops and shows the line
to add:

```python
logging.getLogger("httpx").setLevel(logging.WARNING)
```

Use this flag only if you know that your `bot.py` keeps the token out of the log in another way.

```bash
bash telegram-bot-termux-bootstrap.sh --allow-token-in-log
```

### `--dry-run`

Shows the plan without writing files, installing packages, creating a venv, making an API call, or creating a service.

```bash
bash telegram-bot-termux-bootstrap.sh --dry-run
```

### `--help`

Shows supported flags, variables, token rules, service gate, and rollback limits.

```bash
bash telegram-bot-termux-bootstrap.sh --help
```

## 10. Environment variables

### `BOT_PATH`

Used when `--bot-path` is not supplied.

```bash
BOT_PATH="$HOME/my-telegram-bot" bash telegram-bot-termux-bootstrap.sh --dry-run
```

### `BOT_NAME`

Used when `--bot-name` is not supplied.

```bash
BOT_NAME=my-bot bash telegram-bot-termux-bootstrap.sh --dry-run
```

### `HTTP_TIMEOUT`

Controls curl timeout for Telegram API checks.

```bash
HTTP_TIMEOUT=12 bash telegram-bot-termux-bootstrap.sh --dry-run
```

## 11. Safe `BOT_PATH` rules

The deployed bot directory should live under your Termux home directory.

Good pattern:

```bash
bash telegram-bot-termux-bootstrap.sh --bot-path "$HOME/telegram-bot"
```

Rejected patterns include:

- `/sdcard`
- shared storage
- `/`
- `$HOME` itself
- `$PREFIX` itself
- `/data`
- `/data/data`
- the kit source directory itself
- a directory inside the kit source directory

Why: the bot directory can contain secrets, venv files, service files, and logs. Shared storage is too easy for other apps or humans to access.

## 12. Safe `BOT_NAME` rules

Use a short service-safe name with letters, numbers, hyphens, or underscores.

Good:

```bash
bash telegram-bot-termux-bootstrap.sh --bot-name field-helper
```

Bad ideas include names with spaces, slashes, shell metacharacters, or path traversal.

The token is never used in the service name.

## 13. Package model

The bootstrap installs the required Telegram/Python bot foundation:

- `python`
- `python-pip`
- `git`
- `curl`
- `jq`
- `termux-services`
- `coreutils`
- `ca-certificates`

It does not install broad General Purpose kit extras.

## 14. Python virtual environment model

A Python virtual environment keeps the bot’s Python dependencies inside the bot directory.

Expected venv path:

```bash
~/telegram-bot/venv
```

The bootstrap installs requirements inside that venv, not globally.

## 15. Requirements range

The template requirement is a version range, not an exact pin:

```text
python-telegram-bot>=22.0,<23.0
```

pip installs the newest 22.x release. That keeps the bot on the v22 API family while avoiding accidental migration to a future incompatible major version. `bot-health.sh` checks the version that is actually installed in the venv.

## 16. Template files

The template directory contains:

- `bot.py`
- `requirements.txt`
- `.env.example`
- `.gitignore`
- `README.md`

`bot.py` is the starter bot. `requirements.txt` sets the library's version range. `.env.example` is only a placeholder template. `.gitignore` protects local secrets and runtime files. The template README explains safe local setup.

## 17. How `bot.py` works

The starter bot uses the v22-style Application API.

It reads `BOT_TOKEN` from the environment instead of hardcoding it.

It registers:

- `/start`
- `/ping`

It calls `run_polling()` as the foreground entry point.

Foreground behavior matters because runit supervises foreground processes well. If the bot exits, runit can notice and restart it.

## 18. `.env` handling

`.env` is operator-created only.

The bootstrap does not create it automatically. It does not overwrite it. It corrects permissions to `600` where safe.

The service run script loads `.env` with a POSIX-compatible pattern:

```sh
set -a
. "$ENV_FILE"
set +a
```

The token is never printed.

Because the shell reads `.env`, treat it like a script: keep only `KEY=value` lines you wrote yourself.

## 19. Telegram API `getMe` check

`getMe` confirms that the token belongs to a valid bot.

The bootstrap requires `getMe` success before service registration.

The helper script also performs this check:

```bash
~/termux-telegram-bot/scripts/telegram-api-check.sh --bot-path "$HOME/telegram-bot"
```

The helper does not print the full API URL.

## 20. runit service model

The runit service is registered only after the gate passes.

Registering is not starting. `termux-services` starts its service daemon from a new Termux session, so
right after `pkg install termux-services` nothing is running yet. If the daemon is already running, the
bootstrap starts the service and checks it. Otherwise open a new Termux session, then:

```bash
sv-enable telegram-telegram-bot
sv status telegram-telegram-bot
```

The real acceptance test is a private `/ping` to your bot: it should answer `pong`. `getMe` only proves
the token.

The service runs:

- venv Python
- `bot.py`
- foreground polling

It does not pass the token as a command-line argument.

If `.env` disappears later, the service run script fails clearly instead of silently starting in a broken state.

## 21. Logs

Logs help diagnose process behavior. Logs are not the token safety mechanism. Token safety comes from not printing the token in the first place.

The service log is the file `current` in `logs/<service name>` inside the bot folder:

```bash
tail -n 50 ~/telegram-bot/logs/telegram-telegram-bot/current
```

The starter bot writes a few lines when it starts and then only when something goes wrong, so a quiet log is normal.

The kit avoids logging the token. When using logs, inspect status and metadata first. Do not paste private log files publicly without reviewing them.

## 22. State JSON

State JSON records deployment status without secrets.

It can include:

- kit name
- version
- bot path
- bot name
- service name
- Python version
- requirements status
- template deployment status
- API connectivity status
- service registration status
- warnings
- generation timestamp

It must not include `BOT_TOKEN`.

## 23. Backups

`bot-backup.sh` creates a timestamped archive under `~/telegram-bot-backups` by default. Only Termux can
read that folder. Shared storage works too (`--backup-dir /sdcard/TermuxBackups` after
`termux-setup-storage`), but other apps with storage access can read it there.

It leaves out exactly these:

- in any folder: `.env`, `__pycache__`, `*.pyc`, `*.pyo`
- at the top of the bot folder: `venv`, `logs`, `build`, `dist`, `.telegram-kit-backups`

Everything else in the bot folder goes in, including databases or session files your bot creates. Look
through an archive with `tar -tzf FILE` before you share or upload it.

`.env.example` is allowed because it contains only placeholder structure.

The archive gets its real name only when it is complete and checked. A file that ends in `.partial` is a backup that was broken off, for example because Android stopped Termux. Delete it and run the backup again.

## 24. Rollback limitations

Rollback is limited.

The bootstrap and update script can try file restore for managed files they backed up.

Rollback does not:

- uninstall packages
- uninstall dependencies
- remove services
- revoke tokens
- undo Android settings

If a token leaks, revoke and replace it through BotFather.

## 25. Helper scripts

### `telegram-api-check.sh`

Checks `.env`, validates token shape privately, and confirms Telegram `getMe`.

```bash
~/termux-telegram-bot/scripts/telegram-api-check.sh --bot-path "$HOME/telegram-bot"
```

### `delete-webhook-helper.sh`

Clears webhook state so long polling can work.

Default behavior does not drop pending updates.

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot"
```

Only use pending-update drop when you explicitly choose that tradeoff:

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot" --drop-pending-updates
```

### `bot-status.sh`

Shows local files, service status, state path, and log metadata without reading token contents.

```bash
~/termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
```

### `bot-health.sh`

Performs required health checks, including Telegram API connectivity through the adjacent API helper.

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

Recent logs do not prove the bot is healthy. Restart loops can also create fresh logs.

### `bot-backup.sh`

Creates a backup that leaves out `.env`, venv, logs and caches:

```bash
~/termux-telegram-bot/scripts/bot-backup.sh --bot-path "$HOME/telegram-bot"
```

### `bot-update.sh`

Updates template files you have not edited and reinstalls requirements in the venv. Edited `bot.py`,
`requirements.txt` and `README.md` are kept unless you add `--replace-edited`. The new templates come
with the kit, so get its new version first:

```bash
git -C ~/termux-telegram-bot pull
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot"
```

The helper does not touch the service itself. Run the bootstrap again when a new version changes the service (the changelog says so).

Restart only when explicitly requested:

```bash
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot" --restart-service
```

## 26. What to do after installation

Check service status (open a new Termux session first if `termux-services` was just installed):

```bash
sv status "$PREFIX/var/service/telegram-telegram-bot"
```

Send `/ping` to your bot in a private chat. A `pong` reply means it works.

Run health checks:

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

Back up safe files:

```bash
~/termux-telegram-bot/scripts/bot-backup.sh --bot-path "$HOME/telegram-bot"
```

Inspect state:

```bash
python -m json.tool "$HOME/.termux-kit/telegram-bot-termux-state.json"
```

If the bot does not respond, use the troubleshooting guide by symptom.
