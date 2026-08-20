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
- make backups that exclude secrets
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
| 🧱 `--minimal` | Keep setup to the required Python bot foundation. |
| ❓ `--help` | Show flags, variables, token rules, service gate, and rollback limits. |
| 🤖 `templates/python-telegram-bot/bot.py` | Starter Python bot with `/start` and `/ping`. |
| 📌 `templates/python-telegram-bot/requirements.txt` | Python dependency pin for `python-telegram-bot>=22.0,<23.0`. |
| 🔐 `templates/python-telegram-bot/.env.example` | Placeholder environment template only. |
| 🧹 `templates/python-telegram-bot/.gitignore` | Keeps `.env`, venv, caches, and logs out of source history. |
| 📘 `templates/python-telegram-bot/README.md` | Template-local explanation for safe bot setup. |
| ✅ `scripts/telegram-api-check.sh` | Safely checks `.env` and Telegram `getMe`. |
| 🧽 `scripts/delete-webhook-helper.sh` | Deletes webhook state so long polling can work. |
| 📋 `scripts/bot-status.sh` | Shows local file, service, and state status without reading token contents. |
| 🩺 `scripts/bot-health.sh` | Performs required runtime health checks, including API connectivity. |
| 💾 `scripts/bot-backup.sh` | Creates a backup that excludes `.env`, venv, logs, and caches. |
| 🔄 `scripts/bot-update.sh` | Updates template-managed files and reinstalls requirements safely. |

## Beginner-safe installation flow

Start with a dry run:

```bash
cd termux-telegram-bot
bash telegram-bot-termux-bootstrap.sh --dry-run
```

Run the bootstrap once to deploy the template and prepare the bot directory. If `.env` is not present yet, that is normal. The bootstrap should stop before service registration and tell you what to do next.

```bash
bash telegram-bot-termux-bootstrap.sh
```

Go to the deployed bot directory:

```bash
cd ~/telegram-bot
```

Create your private `.env` from the placeholder template:

```bash
cp .env.example .env
chmod 600 .env
nano .env
```

Place the BotFather token inside `.env` privately. Do not paste it into a shell command.

Rerun the bootstrap after `.env` is configured:

```bash
cd ~/termux-telegram-bot
bash telegram-bot-termux-bootstrap.sh
```

The bootstrap validates `.env`, performs Telegram `getMe`, and registers the runit service only after the API check passes.

## Token safety model

The bot token is treated as a secret.

Rules:

- no token in source code
- no token in command-line arguments
- no token in logs
- no token in state JSON
- no token in backup archives
- `.env` is ignored by `.gitignore`
- `.env.example` is placeholder-only
- scripts do not print the full Telegram API URL
- service registration waits until `getMe` succeeds

Do not run commands that print `.env`. Do not screenshot `.env`. Do not paste the token into support chats.

## Long polling default

This kit uses long polling by default because it is the simplest safe mode for a Termux-hosted bot. The bot runs in the foreground, and runit can supervise that foreground process.

Webhook hosting is not the default because Android and mobile networks are not ideal for stable public inbound webhook service.

`delete-webhook-helper.sh` is delete-only. It clears webhook state when returning to long polling. It does not implement webhook hosting.

## Backup and restore note

`bot-backup.sh` creates a backup archive that excludes `.env`, venv, logs, caches, bytecode files, and local backup folders. Restore is manual and documented. No automatic restore script is included.

## License

Copyright (c) 2026 ApexAiOfficial.

This software is licensed under the **MIT License** (SPDX: `MIT`). See [`LICENSE`](LICENSE).
