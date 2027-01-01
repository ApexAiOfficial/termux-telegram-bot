#!/usr/bin/env python3
"""Beginner starter bot for the Telegram Bot Termux Kit.

This template intentionally keeps the bot small:
- /start replies with a friendly setup confirmation.
- /ping replies with "pong".
- the token is read from the environment, not hardcoded.
"""

from __future__ import annotations

# os reads environment variables such as BOT_TOKEN.
import os

# logging gives runit/service logs useful status lines without printing secrets.
import logging


class HideTokenFormatter(logging.Formatter):
    """Replace the bot token in every log line, error details included."""

    def format(self, record: logging.LogRecord) -> str:
        text = super().format(record)
        token = os.environ.get("BOT_TOKEN", "").strip()
        return text.replace(token, "[BOT_TOKEN]") if token else text


log_handler = logging.StreamHandler()
log_handler.setFormatter(HideTokenFormatter("%(asctime)s %(levelname)s %(name)s: %(message)s"))
logging.basicConfig(level=logging.INFO, handlers=[log_handler])
# httpx logs every request URL at INFO, and Bot API URLs contain the bot token.
# Keep it at WARNING: the log stays short, and the URLs stay out of it.
logging.getLogger("httpx").setLevel(logging.WARNING)
logger = logging.getLogger("telegram_bot_template")


def get_bot_token() -> str:
    """Return BOT_TOKEN from the environment or fail clearly.

    The token is intentionally read from the environment so it can live in a
    private .env file later. Hardcoding tokens in source code is unsafe because
    source files are easy to copy, back up, paste, or commit by mistake.

    RuntimeError is intentional here. A bot without a token cannot start safely,
    and failing early is clearer than entering a broken loop.
    """

    token = os.environ.get("BOT_TOKEN", "").strip()
    if not token:
        raise RuntimeError("BOT_TOKEN is required in the environment before the bot can start.")
    return token


async def start(update, context) -> None:
    """Handle /start with a small beginner-friendly reply."""

    if update.effective_message is not None:
        await update.effective_message.reply_text(
            "Hello. This Telegram Bot Termux Kit starter bot is running. "
            "Use /ping to check that replies work."
        )


async def ping(update, context) -> None:
    """Handle /ping as a tiny health check command."""

    if update.effective_message is not None:
        await update.effective_message.reply_text("pong")


def build_application(token: str):
    """Build the python-telegram-bot Application.

    The Telegram imports are kept here so a missing BOT_TOKEN produces the clean
    RuntimeError above before dependency loading. In a configured environment,
    these imports use python-telegram-bot v22+.

    Import notes for beginners:
    - telegram contains Telegram API object types.
    - telegram.ext contains the Application and handler system.
    """

    import telegram  # noqa: F401
    import telegram.ext
    from telegram.ext import Application, CommandHandler

    application = Application.builder().token(token).build()
    application.add_handler(CommandHandler("start", start))
    application.add_handler(CommandHandler("ping", ping))
    return application


def main() -> None:
    """Start the bot in the foreground.

    run_polling() blocks in the foreground. That is good for this kit because a
    later runit service can supervise the process directly: if the process exits,
    runit can restart it and capture logs.
    """

    token = get_bot_token()
    application = build_application(token)
    logger.info("Starter bot configured; starting long polling.")

    from telegram.error import InvalidToken

    try:
        application.run_polling()
    except InvalidToken:
        # The library puts the token into this error's text. End with our own text instead.
        raise SystemExit(
            "Telegram rejected BOT_TOKEN. Check it in .env, or get a new one from @BotFather."
        ) from None


if __name__ == "__main__":
    main()
