# Eigene Emojis aus Google Chat (Workspace), siehe Dockerfile. Wird als Modul
# mautrix_googlechat/custom_emoji.py ins Image kopiert, fix_custom_emoji.py hängt es ein.
from __future__ import annotations

from html import escape
import asyncio
import logging

from maugclib import googlechat_pb2 as googlechat

log = logging.getLogger("mau.gc_custom_emoji")

# Kennung in der Reaktions-Tabelle und bei client.react: "custom:<uuid>"
PREFIX = "custom:"
_mxc_by_uuid: dict[str, str] = {}
_uuid_by_mxc: dict[str, str] = {}


async def get_mxc(source, emoji: googlechat.CustomEmoji) -> str | None:
    """Lädt das Bild einmal je Emoji nach Matrix hoch. None, wenn das nicht klappt."""
    if emoji.uuid in _mxc_by_uuid:
        return _mxc_by_uuid[emoji.uuid]
    if not emoji.ephemeral_url:
        log.warning("Emoji %s kommt ohne Bildadresse", emoji.shortcode)
        return None
    from . import portal as po

    url = emoji.ephemeral_url
    if url.startswith("//"):
        url = f"https:{url}"
    try:
        data, mime, _ = await asyncio.wait_for(
            source.client.download_attachment(url, po.Portal.matrix.media_config.upload_size), 20
        )
        if not mime.startswith("image/"):
            raise ValueError(f"kein Bild, sondern {mime}")
        # Unverschlüsselt: <img> und Reaktionen können in Matrix nur auf offene Bilder zeigen.
        mxc = await po.Portal.bridge.az.intent.upload_media(
            data, mime_type=mime, filename=emoji.shortcode.strip(":") or "emoji"
        )
    except Exception as e:
        log.warning("Bild zu Emoji %s nicht geladen: %s %s", emoji.shortcode, type(e).__name__, e)
        return None
    _mxc_by_uuid[emoji.uuid] = mxc
    _uuid_by_mxc[mxc] = emoji.uuid
    return mxc


def name(emoji: googlechat.CustomEmoji) -> str:
    return f":{emoji.shortcode.strip(':') or 'emoji'}:"


async def preload(source, annotations) -> None:
    for annotation in annotations:
        if annotation.HasField("custom_emoji_metadata"):
            await get_mxc(source, annotation.custom_emoji_metadata.custom_emoji)


def is_only_emoji(text: str, annotations) -> bool:
    """Besteht die Nachricht nur aus eigenen Emojis? Dann werden sie groß gezeigt."""
    covered = sum(a.length for a in annotations if a.HasField("custom_emoji_metadata"))
    return covered > 0 and len("".join(text.split())) <= covered


def to_html(emoji: googlechat.CustomEmoji, big: bool) -> str:
    label = escape(name(emoji))
    mxc = _mxc_by_uuid.get(emoji.uuid)
    if not mxc:
        return label
    size = 96 if big else 28
    return (
        f'<img data-mx-emoticon src="{mxc}" alt="{label}" title="{label}"'
        f' width="{size}" height="{size}">'
    )


def db_key(emoji: googlechat.Emoji) -> str:
    return PREFIX + emoji.custom_emoji.uuid if emoji.HasField("custom_emoji") else emoji.unicode


async def reaction_key(source, emoji: googlechat.Emoji) -> str | None:
    """Schlüssel der Matrix-Reaktion für ein eigenes Emoji, None bei normalen."""
    if not emoji.HasField("custom_emoji"):
        return None
    return await get_mxc(source, emoji.custom_emoji) or name(emoji.custom_emoji)


def from_matrix(reaction: str) -> str:
    """Tippt man in Matrix auf eine Reaktion mit eigenem Emoji, geht sie auch als solche zurück."""
    uuid = _uuid_by_mxc.get(reaction)
    return PREFIX + uuid if uuid else reaction


def to_proto(emoji: str) -> googlechat.Emoji:
    if emoji.startswith(PREFIX):
        return googlechat.Emoji(
            custom_emoji=googlechat.CustomEmoji(uuid=emoji[len(PREFIX) :])
        )
    return googlechat.Emoji(unicode=emoji)
