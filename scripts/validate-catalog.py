"""Fast structural check of the catalog JSON. Mirrors Kit/Tests/CatalogTests plus copy-style rules.

Usage: python3 -I scripts/validate-catalog.py [--quiet]
Exit code 1 when any error is found. Warnings never fail.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Kit/Sources/Catalog/Resources"

KINDS = {"spirit", "liqueur", "wine", "bitters", "soda", "juice", "syrup", "dairy", "fruit", "herb", "pantry", "tea"}
VESSELS = {"tallBottle", "squareBottle", "roundBottle", "squatBottle", "slimBottle", "wineBottle", "dasher", "can",
           "smallBottle", "carton", "syrupBottle", "fruit", "leaf", "jar", "egg"}
GLASSES = {"coupe", "martini", "nickAndNora", "rocks", "highball", "collins", "copperMug", "wine", "flute", "hurricane",
           "tiki", "shot", "margarita", "snifter", "irishCoffee", "julep", "teacup"}
METHODS = {"shake", "stir", "build", "blend", "layer", "muddle", "whipShake"}
ICES = {"none", "cubes", "bigCube", "sphere", "crushed", "hot"}
GARNISHES = {"lemonWheel", "lemonWedge", "lemonTwist", "limeWheel", "limeWedge", "orangeWheel", "orangeTwist",
             "orangeSlice", "grapefruitSlice", "cherry", "olive", "mint", "cucumber", "pineapple", "strawberry",
             "berries", "coffeeBeans", "nutmeg", "saltRim", "sugarRim", "umbrella", "rosemary", "cinnamon",
             "appleSlice", "celery", "flower", "lychee", "jasmine", "limeTwist", "candiedGinger"}
FLAVORS = {"refreshing", "sour", "sweet", "bitter", "citrus", "fruity", "tropical", "herbal", "floral", "creamy",
           "coffee", "chocolate", "nutty", "smoky", "spicy", "fizzy", "tea", "strong", "light"}
OCCASIONS = {"solo", "date", "party", "afterDinner", "aperitif", "summer", "winter", "brunch"}
SOURCES = {"iba", "classic", "original"}
UNITS = {"drop", "scoop", "cm", "ml", "dash", "barspoon", "tsp", "piece", "slice", "wedge", "leaf", "sprig", "pinch", "cube", "topUp"}
STAPLES = {"water", "ice"}
HEX = re.compile(r"^#[0-9A-Fa-f]{6}$")
ID = re.compile(r"^[a-z0-9]+(_[a-z0-9]+)*$")
# Amounts in the catalog's words are read in ounces where the reader asks for them, one number at a time.
ML_RANGE = re.compile(r"\d+(?:\.\d+)?\s*(?:到|至|-|–|~|〜)\s*\d+(?:\.\d+)?\s*ml")
BANNED_WORDS = ["绝绝子", "神仙", "yyds", "神器", "灌醉", "干杯到底", "解酒", "养生", "助眠", "治愈失眠", "不醉不归", "一口闷"]


def gb2312_ok(ch):
    if ord(ch) < 128:
        return True
    try:
        ch.encode("gb2312")
        return True
    except UnicodeEncodeError:
        return ch in "·—…“”‘’《》、。，！？；：（）【】～×％"


def main():
    quiet = "--quiet" in sys.argv
    errors, warnings = [], []
    ingredients = json.loads((RES / "ingredients.json").read_text(encoding="utf-8"))
    products_path = RES / "products.json"
    products = json.loads(products_path.read_text(encoding="utf-8")) if products_path.exists() else []
    recipe_files = sorted(RES.glob("recipes-*.json"))
    recipes = []
    for f in recipe_files:
        try:
            batch = json.loads(f.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            errors.append(f"{f.name}: invalid JSON: {e}")
            continue
        for r in batch:
            r["_file"] = f.name
        recipes.extend(batch)

    ing = {}
    for i in ingredients:
        iid = i.get("id", "?")
        if iid in ing:
            errors.append(f"duplicate ingredient id {iid}")
        ing[iid] = i
        for key in ("id", "name", "nameEn", "kind", "vessel", "color"):
            if not i.get(key):
                errors.append(f"ingredient {iid}: missing {key}")
        if not ID.match(iid):
            errors.append(f"ingredient {iid}: id must be snake_case")
        if i.get("kind") not in KINDS:
            errors.append(f"ingredient {iid}: bad kind {i.get('kind')}")
        if i.get("vessel") not in VESSELS:
            errors.append(f"ingredient {iid}: bad vessel {i.get('vessel')}")
        if not HEX.match(i.get("color", "")):
            errors.append(f"ingredient {iid}: bad color")
        abv = i.get("abv")
        if abv is not None and not (0 <= abv <= 0.96):
            errors.append(f"ingredient {iid}: abv must be a fraction")
        if i.get("note") and len(i["note"]) > 30:
            warnings.append(f"ingredient {iid}: note longer than 30 chars")
    names = {}
    for iid, i in ing.items():
        if i.get("parent") and i["parent"] not in ing:
            errors.append(f"ingredient {iid}: parent {i['parent']} not found")
        for s in i.get("substitutes", []):
            if s.get("id") not in ing:
                errors.append(f"ingredient {iid}: substitute {s.get('id')} not found")
        for p in i.get("provides", []):
            if p not in ing:
                errors.append(f"ingredient {iid}: provides {p} not found")
        depth, cur, seen = 0, iid, set()
        while ing.get(cur, {}).get("parent"):
            if cur in seen:
                errors.append(f"ingredient {iid}: parent cycle")
                break
            seen.add(cur)
            cur = ing[cur]["parent"]
            depth += 1
        if depth > 3:
            errors.append(f"ingredient {iid}: hierarchy deeper than 3")
        if i.get("name") in names:
            warnings.append(f"ingredient name {i.get('name')} used by {names[i.get('name')]} and {iid}")
        names[i.get("name")] = iid

    pids = set()
    for p in products:
        pid = p.get("id", "?")
        if pid in pids:
            errors.append(f"duplicate product id {pid}")
        pids.add(pid)
        if p.get("ingredient") not in ing:
            errors.append(f"product {pid}: ingredient {p.get('ingredient')} not found")
        kws = p.get("keywords") or []
        if not kws:
            errors.append(f"product {pid}: no keywords")
        for k in kws:
            if k != k.lower():
                errors.append(f"product {pid}: keyword '{k}' must be lowercase")
            if len(k) < 3 and not re.search(r"[一-鿿]", k):
                warnings.append(f"product {pid}: keyword '{k}' is short and may misfire")

    def contains_alcohol(iid):
        """An ABV anywhere up the lineage, or bitters (alcohol-based even without a listed ABV)."""
        cur, seen = iid, set()
        while cur in ing and cur not in seen:
            seen.add(cur)
            if (ing[cur].get("abv") or 0) > 0 or ing[cur].get("kind") == "bitters":
                return True
            cur = ing[cur].get("parent")
        return False

    rids, rnames, alcohol_free = {}, {}, {}
    for r in recipes:
        rid, f = r.get("id", "?"), r["_file"]
        where = f"{f}:{rid}"
        if rid in rids:
            errors.append(f"duplicate recipe id {rid} ({rids[rid]} and {f})")
        rids[rid] = f
        if r.get("name") in rnames and rnames[r.get("name")][1] != r.get("cocktailID", rid):
            errors.append(f"duplicate recipe name {r.get('name')} ({rnames[r.get('name')]} and {rid})")
        rnames[r.get("name")] = (rid, r.get("cocktailID", rid))
        for key in ("id", "name", "nameEn", "tagline", "items", "method", "glass", "ice", "steps", "flavors", "look", "source"):
            if key not in r or r[key] in (None, "", []):
                errors.append(f"{where}: missing {key}")
        if not ID.match(rid):
            errors.append(f"{where}: id must be snake_case")
        if r.get("base") and r["base"] not in ing:
            errors.append(f"{where}: base {r['base']} not found")
        if r.get("method") not in METHODS:
            errors.append(f"{where}: bad method")
        if r.get("glass") not in GLASSES:
            errors.append(f"{where}: bad glass")
        if r.get("ice") not in ICES:
            errors.append(f"{where}: bad ice")
        if r.get("source") not in SOURCES:
            errors.append(f"{where}: bad source")
        for g in r.get("garnish", []):
            if g not in GARNISHES:
                errors.append(f"{where}: bad garnish {g}")
        for fl in r.get("flavors", []):
            if fl not in FLAVORS:
                errors.append(f"{where}: bad flavor {fl}")
        for o in r.get("occasions", []):
            if o not in OCCASIONS:
                errors.append(f"{where}: bad occasion {o}")
        if not (1 <= r.get("difficulty", 1) <= 3):
            errors.append(f"{where}: difficulty 1-3")
        if len(r.get("tagline", "")) > 40:
            errors.append(f"{where}: tagline longer than 40 chars")
        if r.get("story") and len(r["story"]) > 90:
            warnings.append(f"{where}: story longer than 90 chars")
        if not (1 <= len(r.get("steps", [])) <= 6):
            warnings.append(f"{where}: expected 1-6 steps")
        flagged = r.get("nonAlcoholic", False)
        if not isinstance(flagged, bool):
            errors.append(f"{where}: nonAlcoholic must be true or false")
        cid = r.get("cocktailID", rid)
        if alcohol_free.setdefault(cid, flagged) != flagged:
            errors.append(f"{where}: every version of {cid} must agree on nonAlcoholic")
        alcoholic = []
        for it in r.get("items", []):
            iid = it.get("ingredient")
            if iid not in ing and iid not in STAPLES:
                errors.append(f"{where}: ingredient {iid} not found")
            amt = it.get("amount", {})
            if amt.get("unit") not in UNITS:
                errors.append(f"{where}: bad unit for {iid}")
            if not isinstance(amt.get("value"), (int, float)) or amt.get("value", 0) <= 0:
                errors.append(f"{where}: bad amount for {iid}")
            if contains_alcohol(iid):
                alcoholic.append(iid)
        if flagged and alcoholic:
            # Strictly 0%: optional lines too, and no bitters or alcohol-based extracts.
            errors.append(f"{where}: marked nonAlcoholic but uses {', '.join(alcoholic)}")
        if not flagged and not alcoholic:
            errors.append(f"{where}: contains no alcohol (mark nonAlcoholic: true if that is intended)")
        look = r.get("look", {})
        cols = look.get("colors", [])
        if not cols or not all(HEX.match(c) for c in cols):
            errors.append(f"{where}: bad look colors")
        if not (0.2 <= look.get("fill", 0.8) <= 1):
            errors.append(f"{where}: look.fill 0.2-1")
        if not (0 <= look.get("opacity", 0.85) <= 1):
            errors.append(f"{where}: look.opacity 0-1")
        text = " ".join([r.get("name", ""), r.get("tagline", ""), r.get("story") or ""] + r.get("steps", []) + r.get("tips", []))
        text += " ".join(it.get("note") or "" for it in r.get("items", []))
        for w in BANNED_WORDS:
            if w in text:
                errors.append(f"{where}: banned word '{w}'")
        bad = sorted({c for c in text if not gb2312_ok(c)})
        if bad:
            warnings.append(f"{where}: characters outside GB2312 font subset: {''.join(bad)}")
        if re.search(r"[\U0001F300-\U0001FAFF]", text):
            errors.append(f"{where}: emoji not allowed")
        if ML_RANGE.search(text + " " + r.get("tagline", "")):
            errors.append(f"{where}: write one amount in ml, not a range (it is read in ounces too)")

    famous = json.loads((RES / "famous.json").read_text(encoding="utf-8"))
    drinks = {r.get("cocktailID", r.get("id")) for r in recipes}
    for fid in famous:
        if fid not in drinks:
            errors.append(f"famous.json: {fid} is not a drink in the catalog")
    if len(set(famous)) != len(famous):
        errors.append("famous.json: duplicate ids")

    for i in ingredients:
        text = " ".join([i.get("name", ""), i.get("note") or ""])
        if ML_RANGE.search(" ".join([i.get("note") or ""] + [s.get("note") or "" for s in i.get("substitutes", [])])):
            errors.append(f"ingredient {i.get('id')}: write one amount in ml, not a range (it is read in ounces too)")
        bad = sorted({c for c in text if not gb2312_ok(c)})
        if bad:
            warnings.append(f"ingredient {i.get('id')}: characters outside GB2312 subset: {''.join(bad)}")

    if not quiet:
        for w in warnings:
            print("WARN ", w)
    for e in errors:
        print("ERROR", e)
    print(f"{len(ingredients)} ingredients, {len(products)} products, {len(recipes)} recipes in {len(recipe_files)} files: "
          f"{len(errors)} errors, {len(warnings)} warnings")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
