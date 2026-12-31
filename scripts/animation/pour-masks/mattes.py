"""The mattes of the drinks from beginning to end, in the one order that works.

    python scripts/animation/pour-masks/mattes.py <proof dir> [--from <commit>] [id ...]

cut.py cuts the picture into glass, room and garnish; patch.py mends by hand what it cannot know; place.py reads off where ice
and fruit lie; garnish.py draws every garnish out whole and lays the boxes round whole pieces. Each learns from the one before
it, so none is run again by itself on what is already there. cut.py and place.py need scipy and opencv.
--from takes the first cut and the boxes from a commit instead of cutting anew, and then needs only numpy and pillow. That is
the way to put together two branches that both changed the mattes: merge patches.json, shapes.json and the lists in garnish.py,
then run it from the commit both began with.
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + '/../../..'); ART = 'Kit/Sources/Ink/Resources/Coast/'

# Cream that stands on the glass and ends at its mouth: followed further down it would take the top of the wall along.
CREAM = {'bourbon_lift'}

def run(script, *args): subprocess.run([sys.executable, f'{HERE}/{script}', *args], check=True)
def old(commit, path): return subprocess.run(['git', '-C', ROOT, 'show', f'{commit}:{ART}{path}'], check=True, capture_output=True).stdout

if __name__ == '__main__':
    args = sys.argv[1:]; commit = None
    if '--from' in args: at = args.index('--from'); commit = args[at + 1]; del args[at:at + 2]
    proof, ids = args[0], args[1:]; book = f'{ROOT}/{ART}rest.json'
    if commit:
        first = json.loads(old(commit, 'rest.json')); patches = json.load(open(HERE + '/patches.json')); text = open(book).read()
        ids = ids or sorted({i for i in first if first[i].get('fruit')} | {*patches['open'], *patches['fill']})
        for i in ids:
            open(f'{ROOT}/{ART}pour/{i}.webp', 'wb').write(old(commit, f'pour/{i}.webp'))
            if not first[i].get('fruit'): continue
            at = text.index('"fruit":', text.index(f'"{i}":')); end = min(text.index(e, at) + len(e) for e in (']]', '[]') if e in text[at:at + 400])
            text = text[:at] + '"fruit":' + json.dumps(first[i]['fruit'], separators=(',', ':')) + text[end:]
        open(book, 'w').write(text)
    else: run('cut.py', proof, '--write', *ids)
    run('patch.py', *ids)
    if not commit: run('../pour-rest/place.py', proof, '--write', *ids)
    rest = json.load(open(book)); dressed = [i for i in (ids or sorted(rest)) if rest[i].get('fruit') and i not in CREAM]
    if dressed: run('garnish.py', proof, '--write', *dressed)
