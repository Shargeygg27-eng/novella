import json, hashlib
from pathlib import Path
root=Path(__file__).parent
p=root/'Game'
s=json.loads((p/'Story.json').read_text());d={n['id']:n for n in s};assert len(d)==len(s),'duplicate scene IDs'
art={n['art'] for n in s};assert len(art)==80,f'{len(art)} story images, expected 80'
manifest=json.loads((root/'shot_manifest.json').read_text());assert {x['art'] for x in manifest}==art
assert {n.get('chapter',1) for n in s}=={1,2,3}
assert 'cover_clean' not in art
hashes={}
for name in art|{'cover_clean'}:
 folder=p/'Assets.xcassets'/(name+'.imageset'); img=folder/'art.jpg'; assert img.is_file() and img.stat().st_size>10000,name
 assert any(x.get('filename')=='art.jpg' for x in json.loads((folder/'Contents.json').read_text())['images']),name
 h=hashlib.sha256(img.read_bytes()).hexdigest();assert h not in hashes,(name,hashes.get(h));hashes[h]=name
seen=set();endings=set();paths=[]
def visit(key,trail,words,prev=None,run=0,changes=0,unique=frozenset()):
 assert key not in trail and key in d,key
 n=d[key];seen.add(key);name=n['art'];targets=[c['target'] for c in n.get('choices',[])] or ([n['next']] if n.get('next') else [])
 assert not (n.get('choices') and n.get('next'))
 words+=len(n['text'].split()); run=run+1 if name==prev else 1;changes+=int(name!=prev);unique=unique|{name};assert run<=4,(key,run)
 if not targets:endings.add(key);paths.append((words,changes,len(unique)))
 for t in targets:
  assert t in d,(key,t);assert d[t].get('chapter',1)>=n.get('chapter',1),(key,t)
  visit(t,trail+[key],words,name,run,changes,unique)
visit('start',[],0)
assert seen==set(d),set(d)-seen
assert endings=={'c3_truth8','c3_show8','c3_exit8'},endings
print(f'OK: {len(seen)} reachable nodes; {len(paths)} routes; {len(endings)} endings; {len(art)} unique story images + cover; {min(x[0] for x in paths)}–{max(x[0] for x in paths)} words; {min(x[1] for x in paths)}–{max(x[1] for x in paths)} shot appearances; {min(x[2] for x in paths)}–{max(x[2] for x in paths)} distinct art per route')
