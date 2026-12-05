import json
from pathlib import Path
root=Path(__file__).parent/'Game'
s=json.loads((root/'Story.json').read_text());d={n['id']:n for n in s};assert len(d)==len(s)
seen=set();endings=set();paths=[]
def visit(key,trail,words):
 assert key not in trail and key in d,key
 n=d[key];seen.add(key);assert (root/'Assets.xcassets'/(n['art']+'.imageset')/'art.jpg').is_file(),n['art']
 targets=[c['target'] for c in n.get('choices',[])] or ([n['next']] if n.get('next') else [])
 assert not (n.get('choices') and n.get('next'))
 words+=len(n['text'].split())
 if not targets: endings.add(key);paths.append(words)
 for t in targets:visit(t,trail+[key],words)
visit('start',[],0)
assert seen==set(d),set(d)-seen
assert endings=={'c2_true7','c2_trick7','c2_repair7'},endings
print(f'OK: {len(seen)} reachable nodes; {len(paths)} routes; {len(endings)} endings; {min(paths)}–{max(paths)} words')
