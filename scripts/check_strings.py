"""Check simple one-line .strings entries and required format arguments."""
import json
from pathlib import Path
import re

required = {"money.krw": "%@", "money.usd": "%@", "dashboard.month.other": "%@", "calendar.count": "%lld"}
source = "\n".join(p.read_text() for p in Path("App").glob("*.swift"))
keys = set(re.findall(r'(?:String\(localized:|LocalizedStringResource =|@Parameter\(title:|shortTitle:)\s*"([^"]+)"', source))
for path in Path("App/Resources").glob("*.lproj/Localizable.strings"):
    values = {}
    for n, line in enumerate(path.read_text().splitlines(), 1):
        if not line.strip() or line.strip().startswith(("/*", "//")):
            continue
        key, value = line.strip().removesuffix(";").split("=", 1)
        key, value = json.loads(key.strip()), json.loads(value.strip())
        if key in values or not value.strip():
            raise ValueError(f"{path}:{n}: duplicate or empty {key}")
        values[key] = value
    if keys - values.keys():
        raise ValueError(f"{path}: missing {keys - values.keys()}")
    for key, fmt in required.items():
        plain = values[key].replace("%%", "")
        if plain.count("%") != 1 or fmt not in plain:
            raise ValueError(f"{path}: keep one {fmt} in {key}")
    print(f"{path}: {len(values)} strings verified")
