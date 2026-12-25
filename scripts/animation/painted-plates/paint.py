"""Paint a drink plate per recipe with the image tool built into Codex. Those in
first-edition.txt were painted by hand prompts before; their old plate is attached as the study to paint from.

    python3 scripts/animation/painted-plates/paint.py <output dir> [--stop 85] [--jobs 5] [id ...]

Everything in a prompt comes from the recipe: glass, ice, garnish, colours, foam, bubbles, how full. Pictures go to
<output dir>/<id>.png; one that is already there is skipped, so a stopped run picks up where it left off. It uses the
signed-in plan's own allowance and stops once that much of it (in percent) is spent.
"""
import argparse, colorsys, glob, json, os, re, subprocess, sys, tempfile, threading
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../../..')
ART = ROOT + '/Kit/Sources/Ink/Resources/Coast/'
STYLE = """Use your built-in image_gen tool exactly once to paint ONE square 1:1 picture, then reply "done". Do not run anything else.
The attached images are paintings from the same recipe book: match their hand, paper, line and glass drawing exactly, not their drink, colour or garnish.
STYLE: natural observational sketchbook watercolour. Fine lively broken graphite and dark grey fountain-pen contours that swell, thin and sometimes stop; transparent colour overlaps, uneven wet edges, gentle granular washes, reserved white paper for highlights, visible refraction and soft glints. Stems and feet of glass stay nearly white paper: a few confident thin concentric ellipses, no radiating wedges, no grey fill. Soft daylight, eye level just above the rim, near front-on. Delicious, beautifully seen, imperfect. No cartoon, no vector, no glossy 3D, no photography, no hatching texture over the picture.
Behind the glass one faint sparse translucent swash of the drink's tint and 4 to 6 tiny irregular flecks, and the faintest cool grey-green contact shadow right under the base. Pure near-white paper beyond.
LAYOUT: the whole glass with its garnish centred, upright, 78 to 84 percent of the picture height, base near 88 percent. White margin all round, nothing cropped. No text, border, label, signature, table, hands, napkin or extra ingredient. Paint exactly what is listed and nothing more.
SUBJECT: """
STUDY = """The LAST attached image is an earlier, rougher study of this very drink. Keep what it shows: the kind of glass or mug, foam, ice, layers, every garnish and where it sits, and the colours. Paint it afresh in the finer hand of the first image, sharper and more transparent, in the layout above. """
GLASS = {
    'coupe': 'Shallow rounded coupe on a slim clear stem', 'martini': 'Sharp V-shaped martini glass on a slim clear stem',
    'highball': 'Tall straight clear highball', 'collins': 'Very tall slender straight clear collins glass, taller and narrower than a highball',
    'rocks': 'Low wide rocks tumbler with a thick heavy base', 'wine': 'Round-bowled clear wine glass on a stem',
    'nickAndNora': 'Small deep bell-shaped Nick and Nora glass with a gently closing rim, on a slim clear stem',
    'flute': 'Tall narrow champagne flute on a slim clear stem', 'shot': 'Small thick-bottomed shot glass, squat and simple',
    'margarita': 'Classic wide stepped margarita glass on a slim clear stem'}
ICE = {'none': 'No ice.', 'cubes': 'Several clear ice cubes, partly under the surface.', 'crushed': 'Packed with pearly crushed ice.',
       'bigCube': 'ONE large clear square ice cube.'}
GARNISH = {
    'lemonTwist': 'one thin twist of lemon peel at the rim', 'orangeTwist': 'one thin twist of orange peel at the rim',
    'limeWedge': 'one lime wedge on the rim', 'lemonWedge': 'one lemon wedge on the rim', 'orangeSlice': 'one half slice of fresh orange at the rim',
    'grapefruitSlice': 'one half slice of pink grapefruit at the rim', 'mint': 'one generous fresh mint sprig at the top',
    'cherry': 'one dark cocktail cherry in the drink', 'lemonWheel': 'one thin lemon wheel at the rim', 'limeWheel': 'one thin lime wheel at the rim',
    'orangeWheel': 'one thin whole orange wheel at the rim', 'saltRim': 'an uneven crust of coarse white salt on the rim',
    'sugarRim': 'an uneven sparkling crust of white sugar on the rim', 'berries': 'two or three fresh berries on top',
    'coffeeBeans': 'three coffee beans in the middle of the foam'}
# What a study shows and the brush has lost before: said in words for these.
KEEP = {
    'archangel': 'The glass is a round-bowled wine glass on a stem, NOT a coupe.',
    'final_ward': 'The glass is a small deep Nick and Nora with a closing rim, NOT a coupe. A dark cherry at the bottom.',
    'strawberry_daiquiri': 'The glass is a small conical cocktail glass with a short stem, NOT a coupe.',
    'zombie': 'The vessel is an opaque carved brown wooden-looking tiki mug with a fierce face, NOT glass: no drink shows through it, only crushed ice above its rim.',
    'jungle_bird': 'The drink is deep crimson red, not orange.',
    'lychee_martini': 'Two peeled white lychees on a gold pick rest across the rim. The drink is milky pearl white with a breath of pink.',
    'sherry_cobbler': 'The vessel is an opaque polished silver julep cup, cool grey metal, NOT glass: no drink shows through it.'}
LIKE = {'coupe': 'daiquiri', 'martini': 'dry_martini', 'highball': 'gin_tonic', 'rocks': 'negroni', 'wine': 'spritz', 'margarita': 'margarita'}

# What a bartender reads from the pour, where a swatch alone has misled the brush.
COLOUR = json.load(open(os.path.dirname(os.path.abspath(__file__)) + '/colour.json'))
WRONG = 'Its COLOUR is wrong and must not be kept: change the drink itself, and the swash behind it, to what follows. '

def recipes():
    out = {}
    for f in sorted(glob.glob(ROOT + '/Kit/Sources/Catalog/Resources/recipes-*.json')):
        d = json.load(open(f))
        for r in d if isinstance(d, list) else d.get('recipes', []): out[r['id']] = r
    return out

def tint(code):
    r, g, b = (int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)); h, s, v = colorsys.rgb_to_hsv(r, g, b); h *= 360
    if s < .10 and v > .8: return 'almost colourless, faint cool and straw reflections'
    if v < .32: return 'very dark brown' if h < 60 or h > 330 else 'very dark'
    if s < .10: return 'soft grey'
    name = ('red' if h < 12 or h >= 345 else 'orange-red' if h < 22 else 'orange' if h < 34 else 'amber' if h < 43 else 'golden yellow' if h < 54
            else 'lemon yellow' if h < 66 else 'yellow-green' if h < 95 else 'green' if h < 160 else 'turquoise' if h < 195 else 'blue' if h < 250
            else 'violet' if h < 300 else 'pink')
    if v < .72 and h < 45: name = 'russet brown' if h < 24 else 'whiskey brown'
    if s < .38: name = 'rose pink' if name in ('red', 'orange-red', 'pink') and v > .7 else 'peach' if name == 'orange' else 'pale ' + name
    return ('' if v > .6 else 'deep ') + name

def subject(r):
    look, garnish = r['look'], r.get('garnish') or []
    colors, clear = look['colors'], look.get('opacity', .6)
    text = (r.get('nameEn') or r['id']).upper() + '. ' + GLASS[r['glass']] + '. '
    if len(colors) > 1 and look.get('layered'): text += 'Two layers that do not mix: %s (%s) below, %s (%s) above. ' % (tint(colors[0]), colors[0], tint(colors[-1]), colors[-1])
    elif len(colors) > 1: text += 'The drink runs from %s (%s) at the bottom to %s (%s) near the top. ' % (tint(colors[0]), colors[0], tint(colors[-1]), colors[-1])
    else: text += 'The drink is %s, close to %s. ' % (tint(colors[0]), colors[0])
    if r['id'] not in COLOUR: text += 'It is %s. ' % ('crystal clear' if clear < .45 else 'transparent and glowing' if clear < .85 else 'opaque')
    text += 'Filled to about %d percent of the bowl. ' % round(100 * look.get('fill', .78))
    if look.get('foam'): text += 'A smooth pale foam on top. '
    if look.get('bubbles'): text += 'Fine lively bubbles. '
    text += ICE[r.get('ice') or 'none'] + ' '
    text += 'Garnish: ' + ', '.join(GARNISH[g] for g in garnish) + '; nothing else.' if garnish else 'No garnish at all: no fruit, no peel, no herb, no pick.'
    if not look.get('straw'): text += ' No straw.'
    if r['id'] in COLOUR: text += ' THE DRINK, above all: ' + COLOUR[r['id']]
    return text

def main():
    ask = argparse.ArgumentParser(); ask.add_argument('out'); ask.add_argument('ids', nargs='*')
    ask.add_argument('--stop', type=float, default=85); ask.add_argument('--jobs', type=int, default=5); ask.add_argument('--model', default='gpt-6-luna')
    ask.add_argument('--show', action='store_true', help='print the prompts and stop')
    a = ask.parse_args(); all_ = recipes(); done = set(open(ROOT + '/scripts/animation/painted-plates/first-edition.txt').read().split())
    out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True)
    ids = [i for i in (a.ids or list(all_)) if not os.path.exists(out + '/' + i + '.png')]
    if a.show:
        for i in ids: print(i, '|', subject(all_[i]))
        return
    work, spent, lock = tempfile.mkdtemp(), [0.], threading.Lock()

    def reference(name):
        """Codex reads png; a finished painting of the same glass teaches its shape."""
        png = out + '/' + name + '.png'
        if os.path.exists(png): return png
        src = next(p for p in (ART + 'plates/' + name + '.webp', ART + name + '.webp', ART + name + '.jpg') if os.path.exists(p))
        png = work + '/' + name + '.png'
        with lock:
            if not os.path.exists(png): subprocess.run(['sips', '-s', 'format', 'png', src, '--out', png], capture_output=True, check=True)
        return png

    def paint(i):
        if spent[0] >= a.stop: return
        r = all_[i]; like = LIKE.get(r['glass'])
        refs = [reference('rusty_nail'), reference(like if like and like != i else 'glass-' + r['glass'])]
        if i in done: refs = [reference(like if like and like != i else 'sidecar'), reference(i)]  # the same glass, or it drifts to a coupe
        images = [x for p in refs for x in ('-i', p)]
        for _ in range(2):
            run = subprocess.run(['codex', 'exec', '--skip-git-repo-check', '-s', 'read-only', '-m', a.model, '-c', 'model_reasoning_effort=low', '-C', work] + images + ['--', '-'],
                                 input=STYLE + (STUDY + (WRONG if i in COLOUR else '') + KEEP.get(i, '') + ' ' + r.get('nameEn', i) + '. ' + COLOUR.get(i, r.get('tagline', '')) if i in done else subject(r)), capture_output=True, text=True, timeout=900)
            session = re.search(r'session id: (\S+)', run.stdout + run.stderr)
            if not session: continue
            home = os.path.expanduser('~/.codex/')
            for log in glob.glob(home + 'sessions/*/*/*/*%s.jsonl' % session.group(1)):
                used = re.findall(r'"used_percent":([\d.]+)', open(log).read())
                if used: spent[0] = max(spent[0], float(used[-1]))
            made = sorted(glob.glob(home + 'generated_images/%s/*.png' % session.group(1)), key=os.path.getmtime)
            if made:
                subprocess.run(['cp', made[-1], out + '/' + i + '.png'], check=True); print(i, 'ok', spent[0], flush=True); return
        print(i, 'FAILED', (run.stdout + run.stderr)[-300:].replace('\n', ' '), flush=True)

    with ThreadPoolExecutor(a.jobs) as pool: list(pool.map(paint, ids))
    left = [i for i in ids if not os.path.exists(out + '/' + i + '.png')]
    print('left', len(left), 'spent', spent[0], flush=True)

if __name__ == '__main__': main()
