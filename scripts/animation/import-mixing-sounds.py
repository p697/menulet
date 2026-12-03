#!/usr/bin/env python3
"""Import the approved V6 mix's isolated CC0 Foley events; never normalize these clips.
Usage: python3 scripts/animation/import-mixing-sounds.py <cocktail-shorts-lab directory>
"""
from pathlib import Path
import json,subprocess,sys,hashlib
root=Path(__file__).resolve().parents[2]
lab=Path(sys.argv[1]).resolve();out=root/'Kit/Sources/Ink/Resources/Sounds/Mixing'
out.mkdir(parents=True,exist_ok=True)
log=json.loads((lab/'stage-v5/edit-decisions.json').read_text());records=[]
def export(name,film,event):
    dest=out/(name+'.m4a');src=lab/'stage-v6'/f'{film}-soft.mp4'
    subprocess.run(['ffmpeg','-v','error','-y','-ss',str(event['at']),'-i',str(src),'-t',str(event['duration']),'-vn','-ar','48000','-ac','2','-c:a','aac','-b:a','192k',str(dest)],check=True)
    records.append({'asset':dest.name,'source':event['source'],'source_range':event['source_range'],'approved_film':src.name,'film_start':event['at'],'duration':event['duration'],'sha256':hashlib.sha256(dest.read_bytes()).hexdigest()})
for i,e in enumerate([e for e in log['A'] if e['action']=='pour'][:4]):export(f'pour-{i+1}','A',e)
for i,e in enumerate([e for e in log['A'] if e['action']=='ice contact']):export(f'ice-{i+1}','A',e)
for key,action in [('shake','shaker phrase'),('seal','seal'),('unseal','unseal'),('strain','filter')]:
    export(key,'A',next(e for e in log['A'] if e['action']==action))
export('stir','D',next(e for e in log['D'] if e['action'].startswith('stir:')))
(out/'credits.json').write_text(json.dumps({'license':'CC0 1.0','license_url':'https://creativecommons.org/publicdomain/zero/1.0/','notes':'Extracted from the approved V6 edit. Pour and strain are 16 dB below V5; no individual or global normalization. Source downloads are public HQ MP3 previews, not original recordings by this project.','sources':json.loads((lab/'stage-v5/credits.json').read_text()),'clips':records},ensure_ascii=False,indent=2)+'\n')
print(len(records),'approved Foley clips imported')
