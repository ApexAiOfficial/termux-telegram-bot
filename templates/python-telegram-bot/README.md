# Python Telegram Bot Template

This directory is the Python Telegram bot template for the Telegram Bot Termux Kit.

The Telegram Bot Termux Kit bootstrap copies this template into the deployed bot directory. This template is only the starter scaffold; it is not the bootstrap, a service installer, or the full operations guide.

## Files

```text
bot.py
requirements.txt
.env.example
.gitignore
README.md
```

## Token handling

The bot token belongs in a private `.env` file in the deployed bot directory.

The safe pattern is:

1. Copy `.env.example` to `.env` in the deployed bot directory.
2. Replace `replace_me` with the token from BotFather.
3. Keep `.env` private.
4. Never commit `.env`.
5. Never paste the token into screenshots, logs, shell history, support chats, or source files.

`bot.py` reads `BOT_TOKEN` from the environment. It does not accept the token as a command-line argument and does not print the token.

## Why the token is not inside bot.py

Source files are easy to copy, back up, paste, or commit by mistake. A bot token is a secret. Keeping it outside `bot.py` reduces the chance that it leaks.

## Long polling default

This starter bot uses long polling by default. Long polling is the simplest beginner-safe mode for a Termux service because the bot process can run in the foreground.

Webhook mode is not the default in this template.

## Commands

`/start` replies with a short confirmation that the starter bot is running.

`/ping` replies with `pong`.

Those two commands are intentionally small. They prove the bot can receive an update and send a reply without adding admin complexity, broadcast behavior, or unsafe automation.

## Service registration later

Service registration happens later through the Telegram Bot Termux Kit bootstrap after API connectivity passes with a valid `.env`.

That later bootstrap step is responsible for creating the supervised service. This template only provides the Python starter bot files.

## Logs later

When the bot is deployed as a supervised Termux service later, logs are expected to be collected by the service supervisor/logging setup created by the kit bootstrap. The template itself does not invent a separate log path.

## Safety rules

Do not put secrets in source code.

Do not pass the token as a command-line argument.

Do not print the token.

Do not commit `.env`.

Do not use this starter to send spam, mass messages, credential collection flows, scraping abuse, or evasive automation.
