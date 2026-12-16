# Changelog

## Unreleased

### Fixed

- The bot template no longer writes the bot token to the service logs. With the root logger at `INFO`, `httpx` logged every Bot API request URL, and those URLs contain the token. The template now sets the `httpx` logger to `WARNING`, as the python-telegram-bot examples do. Bots already installed from v1.0.0 get the fix by adding the same line to their `bot.py`.

## Telegram Bot Termux Kit v1.0.0 — 2026-05-20

### Summary

This release finalizes the Telegram Bot Termux Kit as a standalone, polling-first, single-bot Termux package for deploying one Python Telegram bot with strict token handling.

The kit is separate from the General Purpose Termux Kit. It does not install the General Kit service examples.

### Included release contents

- Telegram Bot Termux bootstrap.
- Python Telegram bot template.
- Telegram helper scripts.
- Telegram Bot Kit README.
- Telegram Bot Kit master guide.
- Telegram Bot Kit quick reference.
- Telegram Bot Kit troubleshooting guide.
- Kit-local checksum file.

### Token safety summary

The bot token is kept out of source code, command-line arguments, service names, state JSON, logs, and backups. The operator-created `.env` file is protected by `.gitignore` and is not created automatically by the bootstrap.

### API and service-registration gate summary

The runit service is registered only after the required packages, template deployment, virtual environment setup, dependency installation, operator-created `.env` validation, and Telegram `getMe` check succeed.

### Android and Termux caveat

Termux is not a VPS. Android may pause or kill background apps. Long polling is the default because it is safer for this environment than mobile webhook hosting, but it still does not create an uptime guarantee.

### Release boundary

This release does not claim live Telegram-token or physical-device validation. Final-byte checks and untested limitations are recorded with the published GitHub release.
