# Telegram Bot Termux Kit v1.0.3 Release Notes

Release date: 2027-01-01

## What changed in v1.0.3

- The API check, the webhook helper and the health check no longer report a failure when all is well, and no temporary file with the token stays behind.
- Backups work when a folder inside the bot folder has its own `.env`, and a broken-off backup can no longer be taken for a finished one.
- The bot's own messages now reach the service log.

To update, run `git pull` in `~/termux-telegram-bot` and then the bootstrap again. `CHANGELOG.md` has the full list and the earlier versions.

## What this kit is for

The Telegram Bot Termux Kit is for deploying and operating one Python Telegram bot in Termux with a polling-first design, a Python virtual environment, helper scripts, and strict token safety.

## Included major components

- Telegram bootstrap
- Python Telegram bot template
- helper scripts
- README
- master guide
- quick reference
- troubleshooting guide
- checksums

## Security and safety notes

- no token in source
- no token in CLI args
- the template keeps the token out of the logs (since v1.0.1; the v1.0.0 template let `httpx` log request URLs, which contain the token)
- no token in state JSON
- `.env`, where the token lives, is left out of backups
- `.env` ignored by `.gitignore`
- service registration only after Telegram `getMe` passes
- polling-first default
- delete-webhook helper is delete-only

The bootstrap requires an operator-created `.env` and does not create one automatically. The service is not registered until the Telegram API check succeeds.

## Validation scope

The published GitHub Release notes are the authoritative record of the final tag/commit, reproducible checks run against that candidate, checksum results, and the Telegram API and physical Android/Termux live tests that were not performed.

Do not claim live validation unless it was actually executed.

## Checksum verification

```bash
cd ~/termux-telegram-bot
sha256sum -c CHECKSUMS.sha256
```

All listed files should report `OK`.
