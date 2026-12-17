# Namen von Gruppenunterhaltungen (Direktnachrichten mit mehreren Personen) wie in Google Chat,
# sonst hieß der Raum „Gruppe mit …“. Siehe Dockerfile.
# 1. Selbst vergebene Namen („Web Dev“) schickt Google nur Clients, die named_gdms_support_level
#    (Feld 44 in ClientFeatureCapabilities, aus EionRobb/purple-googlechat) anmelden.
# 2. Ohne eigenen Namen kommt der angezeigte („Marvin, Rudolf“) als name_users.group_name; die
#    Bridge fragt ihn an (INCLUDE_DYNAMIC_GROUP_NAME), las ihn aber nicht.
import os

import mautrix_googlechat

BRIDGE = os.path.dirname(mautrix_googlechat.__file__)


def patch(name, old, new):
    path = os.path.join(BRIDGE, name)
    source = open(path).read()
    assert source.count(old) == 1, f"Stelle nicht eindeutig in {path}, Image hat sich geändert"
    open(path, "w").write(source.replace(old, new))


patch(
    "user.py",
    """            resp = await self.client.proto_get_group(
                googlechat.GetGroupRequest(
                    request_header=self.client.gc_request_header,
""",
    """            header = googlechat.RequestHeader()
            header.CopyFrom(self.client.gc_request_header)
            # named_gdms_support_level (44) = FULLY_SUPPORTED (2), fehlt im Protokoll der Bridge
            header.client_feature_capabilities.MergeFromString(b"\\xe0\\x02\\x02")
            resp = await self.client.proto_get_group(
                googlechat.GetGroupRequest(
                    request_header=header,
""",
)
patch(
    "portal.py",
    """            name = info.group.name
        else:
            return False
        return await self._update_name_direct(name)
""",
    """            name = info.group.name
        else:
            meta = info.group if isinstance(info, googlechat.GetGroupResponse) else info
            # Google mischt die Reihenfolge, sortiert bleibt der Raumname gleich.
            name = ", ".join(sorted(meta.name_users.group_name.strip().split(", ")))
            if not name:
                return False
        return await self._update_name_direct(name)
""",
)
print("Gruppennamen eingespielt:", BRIDGE)
