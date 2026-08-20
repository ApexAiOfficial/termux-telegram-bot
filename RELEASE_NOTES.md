# Telegram Bot Termux Kit v1.0.0 Release Notes

Release date: 2026-05-20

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
- no token in logs
- no token in state JSON
- no token in backups
- `.env` ignored by `.gitignore`
- service registration only after Telegram `getMe` passes
- polling-first default
- delete-webhook helper is delete-only

The bootstrap requires an operator-created `.env` and does not create one automatically. The service is not registered until the Telegram API check succeeds.

## Validation scope

Legacy pre-release validation material is internal historical evidence and does not attest to these final public bytes. The published GitHub Release notes are the authoritative record of the final tag/commit, reproducible checks run against that candidate, checksum results, and the Telegram API and physical Android/Termux live tests that were not performed.

Do not claim live validation unless it was actually executed.

## Checksum verification

From the kit directory, run:

```bash
cd termux-telegram-bot
sha256sum -c CHECKSUMS.sha256
```

All listed files should report `OK`.
