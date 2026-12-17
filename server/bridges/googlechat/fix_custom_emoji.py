# Eigene Emojis (Workspace) aus Google Chat anzeigen statt "?", in Nachrichten und Reaktionen.
# Upstream kennt den Annotation-Typ 25 und Emoji.custom_emoji nicht. Feldnummern aus
# EionRobb/purple-googlechat (googlechat.proto). Siehe Dockerfile.
import os
import shutil

from google.protobuf import descriptor_pb2 as d
import maugclib.googlechat_pb2 as pb
import mautrix_googlechat

SITE = os.path.dirname(os.path.dirname(mautrix_googlechat.__file__))
# maugclib liegt doppelt im Image; gestartet wird aus /opt/mautrix-googlechat, dessen Kopie gewinnt.
LIBS = [f"{SITE}/maugclib", "/opt/mautrix-googlechat/maugclib"]
BRIDGE = f"{SITE}/mautrix_googlechat"


def patch(path, *pairs):
    source = open(path).read()
    for old, new in pairs:
        assert source.count(old) == 1, f"Stelle nicht eindeutig in {path}, Image hat sich geändert: {old}"
        source = source.replace(old, new)
    open(path, "w").write(source)


# 1. Protokoll erweitern
F = d.FieldDescriptorProto
file = d.FileDescriptorProto.FromString(pb.DESCRIPTOR.serialized_pb)
messages = {m.name: m for m in file.message_type}


def field(msg, name, number, type_, type_name=None, oneof=None):
    assert all(f.number != number and f.name != name for f in msg.field), f"{msg.name}.{name} gibt es schon"
    f = msg.field.add(name=name, number=number, type=type_, label=F.LABEL_OPTIONAL)
    if type_name:
        f.type_name = type_name
    if oneof is not None:
        f.oneof_index = oneof


custom = file.message_type.add(name="CustomEmoji")
for name, number in (("uuid", 1), ("shortcode", 3), ("blob_id", 7), ("read_token", 9), ("ephemeral_url", 11), ("content_type", 12)):
    field(custom, name, number, F.TYPE_STRING)
meta = file.message_type.add(name="CustomEmojiMetadata")
field(meta, "custom_emoji", 1, F.TYPE_MESSAGE, ".CustomEmoji")
field(messages["Emoji"], "custom_emoji", 2, F.TYPE_MESSAGE, ".CustomEmoji", 0)
annotation = messages["Annotation"]
oneof = next(f.oneof_index for f in annotation.field if f.name == "url_metadata")
field(annotation, "custom_emoji_metadata", 26, F.TYPE_MESSAGE, ".CustomEmojiMetadata", oneof)
types = next(e for e in file.enum_type if e.name == "AnnotationType")
assert all(v.number != 25 for v in types.value)
types.value.add(name="CUSTOM_EMOJI", number=25)

code = f'''# Erzeugt von fix_custom_emoji.py aus der Fassung von upstream.
from google.protobuf import descriptor_pool as _pool
from google.protobuf.internal import builder as _builder

DESCRIPTOR = _pool.Default().AddSerializedFile({file.SerializeToString()!r})
_builder.BuildMessageAndEnumDescriptors(DESCRIPTOR, globals())
_builder.BuildTopDescriptorsAndMessages(DESCRIPTOR, "maugclib.googlechat_pb2", globals())
'''
for lib in LIBS:
    open(f"{lib}/googlechat_pb2.py", "w").write(code)
    patch(
        f"{lib}/client.py",
        ("emoji=googlechat_pb2.Emoji(unicode=emoji),", "emoji=_emoji_to_proto(emoji),"),
        (
            "\nclass Client:",
            "\ndef _emoji_to_proto(emoji):\n"
            "    from mautrix_googlechat.custom_emoji import to_proto\n\n"
            "    return to_proto(emoji)\n\n"
            "\nclass Client:",
        ),
    )

# 2. Nachrichten
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "custom_emoji.py"), BRIDGE)
patch(
    f"{BRIDGE}/formatter/from_googlechat.py",
    ("from .. import portal as po,", "from .. import custom_emoji, portal as po,"),
    ("    if annotations:\n", "    await custom_emoji.preload(source, evt.annotations)\n    if annotations:\n"),
    (
        "    annotations = _normalize_annotations(annotations)\n",
        "    if big is None:\n"
        "        big = custom_emoji.is_only_emoji(text, annotations)\n"
        "    annotations = _normalize_annotations(annotations)\n",
    ),
    ("    length: int = None,\n) -> str:", "    length: int = None,\n    big: bool | None = None,\n) -> str:"),
    ("            length=annotation.length,\n        )", "            length=annotation.length,\n            big=big,\n        )"),
    (
        "        elif annotation.chip_render_type != googlechat.Annotation.DO_NOT_RENDER:\n",
        "        elif (\n"
        "            annotation.chip_render_type != googlechat.Annotation.DO_NOT_RENDER\n"
        '            and not annotation.HasField("custom_emoji_metadata")\n'
        "        ):\n",
    ),
    (
        '        elif annotation.HasField("url_metadata"):\n',
        '        elif annotation.HasField("custom_emoji_metadata"):\n'
        "            html.append(custom_emoji.to_html(annotation.custom_emoji_metadata.custom_emoji, big))\n"
        '        elif annotation.HasField("url_metadata"):\n',
    ),
)

# 3. Reaktionen
portal = f"{BRIDGE}/portal.py"
patch(
    portal,
    ("from . import formatter as fmt,", "from . import custom_emoji, formatter as fmt,"),
    (
        "await self.handle_googlechat_reaction(evt.body.message_reaction)",
        "await self.handle_googlechat_reaction(source, evt.body.message_reaction)",
    ),
    (
        "        reaction = variation_selector.remove(reaction)\n",
        "        reaction = custom_emoji.from_matrix(variation_selector.remove(reaction))\n",
    ),
    (
        "    async def handle_googlechat_reaction(self, evt: googlechat.MessageReactionEvent) -> None:\n",
        "    async def handle_googlechat_reaction(\n"
        "        self, source: u.User, evt: googlechat.MessageReactionEvent\n"
        "    ) -> None:\n",
    ),
    (
        "            evt.emoji.unicode, sender.gcid, target.gcid,",
        "            custom_emoji.db_key(evt.emoji), sender.gcid, target.gcid,",
    ),
    (
        "            matrix_reaction = variation_selector.add(evt.emoji.unicode)\n",
        "            matrix_reaction = await custom_emoji.reaction_key(\n"
        "                source, evt.emoji\n"
        "            ) or variation_selector.add(evt.emoji.unicode)\n",
    ),
    ("                emoji=evt.emoji.unicode,\n", "                emoji=custom_emoji.db_key(evt.emoji),\n"),
)
print("Eigene Emojis eingespielt:", BRIDGE, *LIBS)
