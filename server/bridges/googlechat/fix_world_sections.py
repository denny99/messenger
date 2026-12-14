# Fix für mautrix/googlechat#119, siehe Dockerfile.
import mautrix_googlechat.user as user_module

path = user_module.__file__
source = open(path).read()
old = (
    "        if limit:\n"
    "            req.world_section_requests.append(googlechat.WorldSectionRequest(page_size=limit))\n"
)
new = (
    '        page_size = limit or self.config["bridge.initial_chat_sync"] or 50\n'
    "        req.world_section_requests.append(googlechat.WorldSectionRequest(page_size=page_size))\n"
)
assert source.count(old) == 1, "Stelle für den Fix nicht gefunden, Image hat sich geändert"
open(path, "w").write(source.replace(old, new))
print("Fix für #119 eingespielt:", path)
