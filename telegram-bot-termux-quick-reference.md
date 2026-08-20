# Telegram Bot Termux Kit Quick Reference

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
termux-telegram-bot/scripts/telegram-api-check.sh --bot-path "$HOME/telegram-bot"
```

## Delete webhook without dropping updates

```bash
termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot"
```

## Delete webhook with explicit pending-update drop

```bash
termux-telegram-bot/scripts/delete-webhook-helper.sh --bot-path "$HOME/telegram-bot" --drop-pending-updates
```

## Bot status

```bash
termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
```

## Bot health

```bash
termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

## Bot backup

```bash
termux-telegram-bot/scripts/bot-backup.sh --bot-path "$HOME/telegram-bot"
```

## Bot update

```bash
termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot"
```

## Bot update with service restart

```bash
termux-telegram-bot/scripts/bot-update.sh --bot-path "$HOME/telegram-bot" --restart-service
```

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

When viewing logs, do not paste private logs publicly until you review them.

## State JSON

```bash
python -m json.tool "$HOME/.termux-kit/telegram-bot-termux-state.json"
```

## Troubleshooting entry points

```bash
bash telegram-bot-termux-bootstrap.sh --dry-run
termux-telegram-bot/scripts/bot-status.sh --bot-path "$HOME/telegram-bot"
termux-telegram-bot/scripts/bot-health.sh --bot-path "$HOME/telegram-bot"
```

## Token safety reminders

Do not pass the token as a command argument. Do not print `.env`. Do not screenshot `.env`. Do not commit `.env`.

## Android caveat

Termux is not a VPS. Android can kill background apps. Termux:Boot may help later but does not guarantee uptime. Wake locks can help but cost battery.
