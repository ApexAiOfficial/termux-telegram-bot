# Telegram Bot Termux Kit Quick Reference

## First time

```bash
pkg update
pkg install git python nano
cd ~
git clone https://github.com/ApexAiOfficial/termux-telegram-bot.git
cd ~/termux-telegram-bot
```

The bootstrap commands below need this folder. Come back with `cd ~/termux-telegram-bot` if you have left it.

If you chose your own `--bot-path` or `--bot-name`, give the same options every time you run the bootstrap or a helper script. Without them the defaults are used: `~/telegram-bot` and `telegram-bot`.

## Dry run

```bash
bash telegram-bot-termux-bootstrap.sh --dry-run
```

## Bootstrap with defaults

```bash
bash telegram-bot-termux-bootstrap.sh
```

## Bootstrap with custom bot path

```bash
bash telegram-bot-termux-bootstrap.sh --bot-path "$HOME/my-telegram-bot"
```

## Bootstrap with custom bot name

```bash
bash telegram-bot-termux-bootstrap.sh --bot-name my-bot
```

## Minimal mode

The same as the default today.

```bash
bash telegram-bot-termux-bootstrap.sh --minimal
```

## Custom HTTP timeout

```bash
HTTP_TIMEOUT=12 bash telegram-bot-termux-bootstrap.sh
```

## `.env` setup sequence

```bash
cd "$HOME/telegram-bot"
cp .env.example .env
chmod 600 .env
nano .env
```

Put the BotFather token inside `.env` privately. Do not paste the token into a shell command.

## API check

```bash
~/termux-telegram-bot/scripts/telegram-api-check.sh --bot-path "$HOME/telegram-bot"
```

## Delete webhook without dropping updates

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot"
```

## Delete webhook with explicit pending-update drop

```bash
~/termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot" --drop-pending-updates
```

## Bot status

```bash
~/termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
```

## Bot health

```bash
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

## Bot backup

```bash
~/termux-telegram-bot/scripts/bot-backup.sh --bot-path "$HOME/telegram-bot"
```

## Bot update

Get the new version of the kit, then update. Your edited `bot.py`, `requirements.txt` and `README.md` are kept:

```bash
git -C ~/termux-telegram-bot pull
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot"
```

Replace edited files with the template (backed up first):

```bash
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot" --replace-edited
```

## Bot update with service restart

```bash
~/termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot" --restart-service
```

## Start the service

Open a new Termux session first if `termux-services` was just installed.

```bash
sv-enable telegram-telegram-bot
sv status telegram-telegram-bot
```

Then send `/ping` to your bot in a private chat. It should answer `pong`.

## Service status

Default service name:

```bash
sv status "$PREFIX/var/service/telegram-telegram-bot"
```

Custom service name pattern:

```bash
sv status "$PREFIX/var/service/telegram-my-bot"
```

## Safe log guidance

Prefer service status and metadata first:

```bash
ls -lah "$HOME/telegram-bot/logs"
```

The last lines of the log:

```bash
tail -n 50 "$HOME/telegram-bot/logs/telegram-telegram-bot/current"
```

When viewing logs, do not paste private logs publicly until you review them.

## State JSON

```bash
python -m json.tool "$HOME/.termux-kit/telegram-bot-termux-state.json"
```

## Troubleshooting entry points

```bash
cd ~/termux-telegram-bot
bash telegram-bot-termux-bootstrap.sh --dry-run
~/termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
~/termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

## Token safety reminders

Do not pass the token as a command argument. `.env` is read by the shell, so keep only `KEY=value` lines you wrote. Do not print `.env`. Do not screenshot `.env`. Do not commit `.env`.

## Android caveat

Termux is not a VPS. Android can kill background apps. Termux:Boot may help later but does not guarantee uptime. Wake locks can help but cost battery.
