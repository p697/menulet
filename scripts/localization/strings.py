"""Extract Swift display strings, including nested string interpolation, without comments."""
import re,json,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[2]
def quoted(s,start):
 i=start+1; parts=['']; expressions=[]
 while i<len(s):
  if s[i]=='"':return i+1,parts,expressions
  if s[i:i+2]=='\\(':
   j=i+2; depth=1; begin=j
   while depth:
    if s[j]=='"':j=quoted(s,j)[0];continue
    if s[j]=='(':depth+=1
    elif s[j]==')':depth-=1
    j+=1
   expressions.append(s[begin:j-1]);parts.append('');i=j;continue
  if s[i]=='\\' and i+1<len(s):
   parts[-1]+= {'n':'\n','t':'\t','r':'\r','"':'"','\\':'\\'}.get(s[i+1],s[i:i+2]);i+=2
  else:parts[-1]+=s[i];i+=1
 raise ValueError('Unclosed string')
def tokens(s):
 i=0
 while i<len(s):
  if s[i:i+2]=='//':
   i=s.find('\n',i);i=len(s) if i<0 else i;continue
  if s[i:i+2]=='/*':
   end=s.find('*/',i+2);i=end+2;continue
  if s[i]=='"':
   end,parts,args=quoted(s,i)
   yield i,end,parts,args;i=end
  else:i+=1
def swift(s):return json.dumps(s,ensure_ascii=False).replace('\\/','/')
def key(parts):return ''.join(p+(f'{{{i}}}' if i<len(parts)-1 else '') for i,p in enumerate(parts))
def files():
 for folder in ('App/Sources','App/Widget','App/Shared','Kit/Sources/Screens','Kit/Sources/Engine','Kit/Sources/Ink','Kit/Sources/Scan','Kit/Sources/Catalog'):
  yield from (ROOT/folder).rglob('*.swift')
if __name__=='__main__':
 result={}
 for p in files():
  s=p.read_text()
  for start,end,parts,args in tokens(s):
   k=key(parts)
   if re.search('[\u3400-\u9fff]',k):
    v=result.setdefault(k,{'source':k,'contexts':[]})
    v['contexts'].append(f'{p.relative_to(ROOT)}:{s[:start].count(chr(10))+1}')
    if args:v['arguments']=args
 pathlib.Path('/tmp/menulet-l10n/sources/ui.json').write_text(json.dumps(list(result.values()),ensure_ascii=False,indent=2))
 print(len(result),'UI strings')
