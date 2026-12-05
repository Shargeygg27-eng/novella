import json
from pathlib import Path
root = Path(__file__).parent / "Game"
story = json.loads((root / "Story.json").read_text())
nodes = {n["id"]: n for n in story}
assert len(nodes) == len(story)
seen, endings, pending = set(), set(), ["start"]
while pending:
    key = pending.pop()
    if key in seen:
        continue
    n = nodes[key]
    seen.add(key)
    assert (root / "Assets.xcassets" / (n["art"] + ".imageset") / "art.jpg").is_file()
    targets = [c["target"] for c in n.get("choices", [])]
    if n.get("next"):
        targets.append(n["next"])
    if not targets:
        endings.add(key)
    pending.extend(targets)
assert seen == set(nodes)
assert endings == {"endLove", "endHorror", "endTeam"}
print(f"OK: {len(seen)} reachable nodes, {len(endings)} endings")
