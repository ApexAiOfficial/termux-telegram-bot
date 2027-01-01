# Changelog

## v1.0.3 — 2027-01-01

To update: `cd ~/termux-telegram-bot`, `git pull`, then run the bootstrap again. It writes the service again, which the log fix below needs.

### Fixed

- `telegram-api-check.sh` and `delete-webhook-helper.sh` ended with an error after a successful check, and left a temporary file with the bot token behind (readable only by Termux). `bot-health.sh` uses the first one, so it always reported a failure. If you ran them before, delete the leftover files: `grep -lF api.telegram.org "$TMPDIR"/tmp.* | xargs -r rm -f`
- `bot-health.sh` stopped without a result when the log was older than one hour. It now gives a warning and goes on.
- `bot-backup.sh` failed every time a folder inside the bot folder had its own `.env`. A `.env` in any folder is now left out.
- A backup that was broken off kept the normal name of a finished one. The archive now ends in `.partial` until it is complete and checked.
- The bot's own messages never reached the service log. Python writes its log messages to stderr, and the service passed on only stdout. The service now passes on both.
- With that change, a kept `bot.py` of your own could write the bot token to the service log: at `INFO`, the `httpx` library logs every request URL, and those URLs contain the token (the template quiets it since v1.0.1). The bootstrap now looks for the usual ways to set up logging, not for every possible one. It stops before it registers or restarts the service and shows the line to add. If it finds a setup that it can't judge, it stops too; `--allow-token-in-log` makes it go on.
- When Telegram rejected the token, python-telegram-bot wrote that token into its error text. The template now ends with a plain message, and it replaces the token in everything it logs. A `bot.py` you edited keeps its old code. For this change, take the new template with `--replace-edited` (your copy is backed up first) and put your edits back in.
- The `.gitignore` entry for logs did not match the service log. It is now `logs/`.
- With `--bot-name`, the state file and the summary showed the `BOT_NAME` from `.env` instead.

### Docs

- The helper commands start with `~/termux-telegram-bot/`, so they work from any folder, and the guides say where to run the bootstrap.
- New: how to update the kit, where the service log is, what to do about a second running copy of the bot (`Conflict` in the log), what the three `Conflict` texts mean, and that your own `--bot-path` and `--bot-name` are needed on every run.
- `--minimal` does the same as the default. The docs now say so.
- The release notes are for this version. They stopped at v1.0.0 and said that no token gets into the logs, but that version's template printed it in its log output.

### Not tested

No Android device run. Checks were `bash -n`, the scripts against stand-ins for `curl`, `jq` and `sv`, and the bot template on Linux with python-telegram-bot 22.8 against a local stand-in for the Bot API, before and after each fix.

## v1.0.2 — 2026-12-23

### Fixed

- `bot-backup.sh` no longer keeps a broken archive. It treated an archive it couldn't read back as one without `.env` and reported success. Now an archive that can't be read back, or that tar failed to write, is deleted and the script ends with an error.
- The path checks follow symlinks. Termux's own `~/storage/downloads` points to shared storage, so a bot folder there was accepted and a backup there got no warning.
- A bot path with an apostrophe is refused. It broke the generated service script.
- Running the bootstrap again restarts a bot that is already running, so it picks up a new token or `bot.py`. Before, the old process kept running.
- The README said no token ends up in a backup. What the script does is leave out `.env`, so a token you put in another file is still in the archive.

### Not tested

No Android device run. Checks were `bash -n`, shellcheck (no new findings), the backup script against broken archives and symlinked folders, and the service start against a stand-in for `sv`.

## v1.0.1 — 2026-12-17

### Fixed

- The bot template no longer writes the bot token to the service logs. With the root logger at `INFO`, `httpx` logged every Bot API request URL, and those URLs contain the token. The template now sets the `httpx` logger to `WARNING`, as the python-telegram-bot examples do. Bots already installed from v1.0.0 get the fix by adding the same line to their `bot.py`, or from `bot-update.sh` if their `bot.py` is unedited.
- The quickstart now starts from a fresh Termux: where to get Termux (F-Droid or GitHub, not mixed), `pkg install git python nano`, and where to clone the kit. The bootstrap checks Python before its path checks and says how to install it instead of failing on a missing `python`.
- Registering the runit service didn't start it. The bootstrap now enables the service the way `sv-enable` does and starts it when the termux-services daemon is running. Otherwise it says to open a new Termux session (the daemon starts there). The docs end setup with `sv status` and a private `/ping`, since `getMe` only proves the token.
- Rerunning the bootstrap or `bot-update.sh` overwrote an edited `bot.py`, `requirements.txt` or `README.md`. Both now keep edited files and only replace files that match a template the kit shipped. `--replace-edited` replaces them anyway, after a backup.
- `requirements.txt` is a version range (`>=22.0,<23.0`), not a pin; the docs now say so. `bot-health.sh` checks the python-telegram-bot version installed in the venv instead of the text of `requirements.txt`.
- `bot-backup.sh` wrote to shared storage by default and needed `/sdcard` even for a private folder. The default is now `~/telegram-bot-backups`; `/sdcard` is only needed when you pick shared storage, and the script warns that other apps can read it there. It refuses a backup folder inside the bot folder and sets the archive to mode 600. The docs list exactly what a backup leaves out and say to look through an archive before sharing it.
- The docs say `.env` is read by the shell, so it should hold only `KEY=value` lines you wrote.
- Review-annotation comments (`# AICR:`) are gone from the bootstrap; the useful ones are plain comments now.
- The state JSON takes its version from `VERSION` instead of a hardcoded `1.0.0`.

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
