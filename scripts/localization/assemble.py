#!/usr/bin/env python3
"""Validate complete translation batches and assemble the offline app's language resources.
Usage: assemble.py /tmp/menulet-l10n --locale en [--locale ja]
Without --locale all 18 translated languages are required. No automatic machine fallback is generated.
Every run also writes Simplified Chinese's .lproj tables; it is the source language, so they need no translation.
"""
import argparse,json,pathlib,re
ROOT=pathlib.Path(__file__).resolve().parents[2]
LANGUAGES=['en','zh-Hant','ja','ko','de','es','tr','fr-FR','pt-BR','ru-RU','uk-UA','vi-VN','th-TH','hi-IN','es-419','it-IT','pt-PT','ar']
def read(p):return json.loads(p.read_text())
def placeholders(s):return sorted(re.findall(r'\{\d+\}',s))
def quoted(s):return json.dumps(s,ensure_ascii=False)
# The system's own strings, keyed by their Simplified Chinese source.
PERMISSIONS={
 'NSCameraUsageDescription':'拍摄调好的酒记进手帐，或拍摄酒瓶进行云端识别。',
 'NSPhotoLibraryUsageDescription':'选一张照片记进调酒手帐，或者从相册里识别酒瓶。',
 'NSPhotoLibraryAddUsageDescription':'把分享卡片保存到你的相册。'}
# App Intents metadata uses Bundle.main, whereas native screens use the shared Catalog table.
INTENT_KEYS=['今晚能调什么','看看家里的酒今晚能调哪几杯。','打开今晚的酒单','今晚的酒单','配方','查看配方','酒名']
SHORTCUT_KEYS=['{0}今晚能调什么','用{0}看看今晚喝什么','{0}今晚喝什么','打开{0}的酒单','用{0}查看{1}']
def native_tables(locale,tr):
 """The .lproj tables iOS reads itself (home-screen name, permission prompts, App Intents), as {path: text}.
 tr translates a source string; Simplified Chinese passes the source through."""
 name={'zh-Hans':'小酒单','zh-Hant':'小酒單'}.get(locale,'Menulet')
 info={'CFBundleDisplayName':name,**{k:tr(v) for k,v in PERMISSIONS.items()}}
 token=lambda value:value.replace('{0}','${applicationName}').replace('{1}','${target}')
 table=lambda pairs:''.join(f'{quoted(k)} = {quoted(v)};\n' for k,v in pairs)
 return {f'App/Resources/{locale}.lproj/InfoPlist.strings':table(info.items()),
  f'App/Resources/{locale}.lproj/Localizable.strings':table((k,tr(k)) for k in INTENT_KEYS),
  f'App/Resources/{locale}.lproj/AppShortcuts.strings':table((token(k),token(tr(k))) for k in SHORTCUT_KEYS),
  f'App/Widget/Resources/{locale}.lproj/InfoPlist.strings':table([('CFBundleDisplayName',name)])}
def write_native(locale,tr):
 for path,text in native_tables(locale,tr).items():
  (ROOT/path).parent.mkdir(parents=True,exist_ok=True);(ROOT/path).write_text(text)
def main():
 parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('input',type=pathlib.Path);parser.add_argument('--locale',action='append',choices=LANGUAGES)
 args=parser.parse_args();manifest=ROOT/'docs/localization'
 sources={kind:{x['source'] for x in read(manifest/name)} for kind,name in [('catalog','catalog.json'),('ui','ui.json'),('supplement','ui-supplement.json'),('review','review.json'),('finishing','finishing.json')]}
 for locale in args.locale or LANGUAGES:
  merged={}
  for kind in ['catalog','ui','supplement','plurals','review','finishing']:
   paths=list(args.input.glob(f'team-*/{locale}-{kind}.json'))
   if len(paths)!=1:raise SystemExit(f'{locale}-{kind}: expected one complete file, found {len(paths)}')
   table=read(paths[0]);expected=sources.get(kind)
   if kind=='plurals':
    categories=['other'] if locale in ['ja','ko','zh-Hant','th-TH','vi-VN'] else ['one','other']
    if locale in ['ru-RU','uk-UA']:categories=['one','few','many','other']
    if locale=='ar':categories=['zero','one','two','few','many','other']
    expected={key+'|'+category for key in read(manifest/'plurals.json')['sources'] for category in categories}
   if expected and expected-set(table):raise SystemExit(f'{locale}-{kind}: missing {len(expected-set(table))} keys')
   for key,value in table.items():
    if not isinstance(value,str) or not value.strip():raise SystemExit(f'{locale}: blank {key}')
    if placeholders(key)!=placeholders(value):raise SystemExit(f'{locale}: placeholder mismatch {key} => {value}')
   # UI terms intentionally take precedence for short shared labels. Only what the source lists still ask for is kept:
   # a batch may hold strings that have since been reworded or dropped.
   merged.update({key:value for key,value in table.items() if key in expected})
  merged.update(read(manifest/'native-ui.json')[locale])
  output=ROOT/'Kit/Sources/Catalog/Resources'/f'locale-{locale}.json'
  output.write_text(json.dumps(merged,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
  write_native(locale,merged.__getitem__)
  print(locale,len(merged),'strings assembled')
 write_native('zh-Hans',lambda source:source)
if __name__=='__main__':main()
