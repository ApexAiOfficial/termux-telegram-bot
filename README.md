# Telegram Bot Termux Kit

The Telegram Bot Termux Kit is a focused Termux kit for deploying and operating one Python Telegram bot on Android.

It is Telegram-bot-specific. It is separate from the General Purpose Termux Kit. The General Purpose kit teaches broader Termux services and examples; this kit focuses on one polling-first Python Telegram bot with strict token safety and service-registration gates.

## What this kit is for

Use this kit when you want to:

- deploy one Python Telegram bot in Termux
- keep the bot token out of source code
- use a Python virtual environment
- validate the bot with Telegram `getMe`
- register a runit service only after the bot can authenticate
- check local bot status and health
- make backups that leave out `.env`
- update template-managed bot files safely

This kit is single-bot by default. It is polling-first by default. It does not install nginx, SSH, Node, Go, or broad service examples.

## Android and Termux constraints

Termux is not a VPS. Android can kill background apps. Termux:Boot may help later, but it does not guarantee uptime. Wake locks can help keep work alive, but they cost battery. This kit does not provide an uptime guarantee or service-level guarantee.

Use a real server for dependable always-on hosting.

## Included files

```text
termux-telegram-bot/
  VERSION
  CHANGELOG.md
  CHECKSUMS.sha256
  telegram-bot-termux-bootstrap.sh
  README.md
  telegram-bot-termux-master-guide.md
  telegram-bot-termux-quick-reference.md
  telegram-bot-termux-troubleshooting.md
  templates/
    python-telegram-bot/
      bot.py
      requirements.txt
      .env.example
      .gitignore
      README.md
  scripts/
    telegram-api-check.sh
    delete-webhook-helper.sh
    bot-status.sh
    bot-health.sh
    bot-backup.sh
    bot-update.sh
```

## Command, script, and template map

| Item | Purpose |
|---|---|
| 🚦 `telegram-bot-termux-bootstrap.sh --dry-run` | Preview the deployment plan without writing files. |
| 🚀 `telegram-bot-termux-bootstrap.sh` | Deploy the single Python Telegram bot after configuration is ready. |
| 📁 `--bot-path PATH` | Choose the deployed bot directory. |
| 🏷️ `--bot-name NAME` | Choose the logical service name. |
| 🧱 `--minimal` | Same as the default today: the kit installs only what the bot needs, with or without it. |
| ♻️ `--replace-edited` | Replace an edited `bot.py`, `requirements.txt` or `README.md` with the template (backed up first). Without it your edits are kept. |
| 🔎 `--allow-token-in-log` | Go on although your own `bot.py` may write the bot token to the service log. Use it only if you know it doesn't. |
| ❓ `--help` | Show flags, variables, token rules, service gate, and rollback limits. |
| 🤖 `templates/python-telegram-bot/bot.py` | Starter Python bot with `/start` and `/ping`. |
| 📌 `templates/python-telegram-bot/requirements.txt` | Python dependency range `python-telegram-bot>=22.0,<23.0` (any 22.x release). |
| 🔐 `templates/python-telegram-bot/.env.example` | Placeholder environment template only. |
| 🧹 `templates/python-telegram-bot/.gitignore` | Keeps `.env`, venv, caches, and logs out of source history. |
| 📘 `templates/python-telegram-bot/README.md` | Template-local explanation for safe bot setup. |
| ✅ `scripts/telegram-api-check.sh` | Safely checks `.env` and Telegram `getMe`. |
| 🧽 `scripts/delete-webhook-helper.sh` | Deletes webhook state so long polling can work. |
| 📋 `scripts/bot-status.sh` | Shows local file, service, and state status without reading token contents. |
| 🩺 `scripts/bot-health.sh` | Performs required runtime health checks, including API connectivity. |
| 💾 `scripts/bot-backup.sh` | Creates a backup in `~/telegram-bot-backups` that leaves out `.env`, venv, logs, and caches. |
| 🔄 `scripts/bot-update.sh` | Updates template files you have not edited and reinstalls requirements. |

## Beginner-safe installation flow

### 1. Get Termux

Install Termux from [F-Droid](https://f-droid.org/packages/com.termux/) or the
[official GitHub releases](https://github.com/termux/termux-app/releases). Don't mix
the two: Termux and its add-ons (like Termux:Boot) need to come from the same place. The Google Play
version is a separate, experimental build; this kit was written for the F-Droid and GitHub ones.

### 2. Install the basics and get the kit

The bootstrap uses Python before it installs anything else, so install it first:

```bash
pkg update
pkg install git python nano
cd ~
git clone https://github.com/ApexAiOfficial/termux-telegram-bot.git
cd ~/termux-telegram-bot
```

The kit lives in `~/termux-telegram-bot`; run the bootstrap from there.

### 3. Dry run, then the first pass

```bash
bash telegram-bot-termux-bootstrap.sh --dry-run
bash telegram-bot-termux-bootstrap.sh
```

The first pass installs packages, deploys the template to `~/telegram-bot` and builds the venv. It stops
before the token check because `.env` doesn't exist yet. That's expected.

### 4. Add your token

```bash
cd ~/telegram-bot
cp .env.example .env
chmod 600 .env
nano .env
```

Put the BotFather token inside `.env` privately. Do not paste it into a shell command.

### 5. Second pass

```bash
cd ~/termux-telegram-bot
bash telegram-bot-termux-bootstrap.sh
```

This time it checks `.env`, runs Telegram `getMe`, and registers the runit service only after that passes.
Rerunning it is safe: if you edited `bot.py`, `requirements.txt` or the bot's `README.md`, your copies are
kept (add `--replace-edited` if you really want the template back; your copy is backed up first).

If you chose your own `--bot-path` or `--bot-name`, give the same options every time you run the bootstrap or a helper script. Without them the defaults are used: `~/telegram-bot` and `telegram-bot`.

### 6. Start the service and test the bot

Writing service files doesn't start them. `termux-services` runs its service daemon from a new Termux
session, so if it was installed in this session, open a new session first (or close Termux and open it
again). Then:

```bash
sv-enable telegram-telegram-bot
sv status telegram-telegram-bot
```

If the bootstrap found the daemon already running, it started the service for you; `sv status` should
show `run:`. The service name is `telegram-` plus your `--bot-name` (default `telegram-bot`).

Now the real test: open your bot in Telegram, in a private chat, and send `/ping`. It should answer
`pong`. `getMe` only proves the token works; `/ping` proves the bot is running and receiving messages.

### 7. Update later

Get the new version of the kit, then run the bootstrap again. It updates the files you have not edited,
writes the service again and restarts the bot:

```bash
cd ~/termux-telegram-bot
git pull
bash telegram-bot-termux-bootstrap.sh
```

## Token safety model

The bot token is treated as a secret.

Rules:

- no token in source code
- no token in command-line arguments
- no token in logs
- no token in state JSON
- `.env`, where the token lives, is left out of backup archives
- `.env` is ignored by `.gitignore`
- `.env.example` is placeholder-only
- scripts do not print the full Telegram API URL
- service registration waits until `getMe` succeeds

`.env` is read by the shell (`. .env`), so treat it like a script: keep only `KEY=value` lines you wrote yourself.

Do not run commands that print `.env`. Do not screenshot `.env`. Do not paste the token into support chats.

## Long polling default

This kit uses long polling by default because it is the simplest safe mode for a Termux-hosted bot. The bot runs in the foreground, and runit can supervise that foreground process.

Webhook hosting is not the default because Android and mobile networks are not ideal for stable public inbound webhook service.

`delete-webhook-helper.sh` is delete-only. It clears webhook state when returning to long polling. It does not implement webhook hosting.

## Backup and restore note

`bot-backup.sh` writes its archive to `~/telegram-bot-backups`, which only Termux can read. You can pick shared storage with `--backup-dir /sdcard/TermuxBackups` (after `termux-setup-storage`), but other apps with storage access can read it there.

The archive leaves out `.env`, `__pycache__` and `*.pyc`/`*.pyo` files in any folder, and `venv`, `logs`, `build`, `dist` and the kit's own backup folder (`.telegram-kit-backups`) at the top of the bot folder. Everything else in the bot folder goes in, including any database or session file your bot creates. Look through an archive with `tar -tzf FILE` before you share or upload it.

A file that ends in `.partial` is a backup that was broken off, for example because Android stopped Termux. Delete it and run the backup again.

Restore is manual. No automatic restore script is included.

## License

Copyright (c) 2026 ApexAiOfficial.

This software is licensed under the **MIT License** (SPDX: `MIT`). See [`LICENSE`](LICENSE).
