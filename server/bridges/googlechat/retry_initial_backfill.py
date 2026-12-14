# Holt den ersten Abruf des Verlaufs nach, wenn er beim Anlegen des Raums gescheitert ist.
# Upstream versucht das nie wieder: ohne gespeicherten Stand (revision) überspringt der
# Abgleich beim Start den Chat, und der Raum bleibt leer. Siehe Dockerfile.
import mautrix_googlechat.user as user_module

path = user_module.__file__
source = open(path).read()
old = (
    "                if portal.revision and info.group_revision.timestamp > portal.revision:\n"
    "                    msg_count = await portal.backfill(\n"
    "                        self, info.group_revision.timestamp, read_state=info.read_state\n"
    "                    )\n"
)
new = (
    "                if not portal.revision:\n"
    "                    msg_count = await portal.backfill(\n"
    "                        self,\n"
    "                        info.group_revision.timestamp,\n"
    "                        read_state=info.read_state,\n"
    "                        is_initial=True,\n"
    "                    )\n"
    "                    if msg_count > 0:\n"
    "                        backfilled_count += 1\n"
    "                elif info.group_revision.timestamp > portal.revision:\n"
    "                    msg_count = await portal.backfill(\n"
    "                        self, info.group_revision.timestamp, read_state=info.read_state\n"
    "                    )\n"
)
assert source.count(old) == 1, "Stelle für den Fix nicht gefunden, Image hat sich geändert"
open(path, "w").write(source.replace(old, new))
print("Erster Abruf wird nachgeholt:", path)
