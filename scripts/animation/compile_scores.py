#!/usr/bin/env python3
"""Compile editorial preparation profiles into language-independent animation scores.

Run after editing the profiles below; --check fails if the committed resource is stale.
Text is inspected only by this offline authoring tool. The app never parses translated steps.
Each generated operation retains the original written step. Special multi-vessel recipes
have explicit scores below, rather than falling through to a method-only animation.
"""
import argparse, collections, json, pathlib, re
ROOT = pathlib.Path(__file__).resolve().parents[2]
RES = ROOT / 'Kit/Sources/Catalog/Resources'
recipes = sorted(sum((json.loads(p.read_text()) for p in RES.glob('recipes-*.json')), []), key=lambda r:r['id'])
ingredients = {i['id']:i for i in json.loads((RES/'ingredients.json').read_text())}
CARBONATED = set('soda_water tonic_water ginger_beer ginger_ale cola lemon_lime_soda grapefruit_soda champagne prosecco sparkling_wine sparkling_rose beer sparkling_water bitter_lemon white_peach_soda peach_sparkling_water'.split())
FLOATS = {
 'zombie_fruit':['overproof_rum'], 'bramble':['creme_de_mure'], 'swimming_pool':['blue_curacao'],
 'penicillin':['islay_scotch'], 'new_york_sour':['red_wine'], 'dark_n_stormy':['dark_rum'],
 'white_russian':['cream'], 'harvey_wallbanger':['galliano'], 'tequila_sunrise':['grenadine'],
 'treacle':['apple_juice'], 'keoke_coffee':['cream'], 'espresso_tonic':['espresso'],
 'skeleton_key':['angostura_bitters'], 'queens_park_swizzle':['angostura_bitters'], 'juliet_romeo':['rose_water','angostura_bitters'],
 'pisco_sour':['angostura_bitters'], 'cynar_flip':['angostura_bitters'],
}
SIDE = {'porn_star_martini':['champagne'],'porn_star_martini_iba':['champagne'],'pickleback':['pickle_brine']}
DRY = set('amaretto_sour bourbon_lift coffee_cocktail green_eyes prado rattlesnake pisco_sour eggnog cynar_flip'.split())
DUMP = set('mai_tai_iba port_light suffering_bastard caipirinha_caipirosca lava_flow_royal_hawaiian bahama_mama'.split())
ROLL = {'virgin_mary','bloody_caesar'}
PAN = set('mulled_wine quentao agua_de_jamaica tamar_hindi thai_iced_tea mors uzvar hot_spiked_cider'.split())
SOLID_IDS = set('sugar vanilla_sugar brown_sugar salt black_salt celery_salt black_pepper cumin cardamom nutmeg cinnamon instant_coffee rice cranberries dried_fruit thai_tea_mix dried_hibiscus allspice clove star_anise butter marmalade orange_marmalade vanilla_ice_cream ice_cream lemon_sorbet'.split())

# Ingredient aliases used by the editorial source text, not by the application at runtime.
MENTIONS = {
 'sparkling_wine':['普罗塞克','起泡桃红葡萄酒','起泡酒'], 'simple_syrup':['糖浆'],
 'angostura_bitters':['安格式苦精','安高天娜苦精','苦精'], 'peychauds_bitters':['佩肖苦精'],
 'red_wine':['红酒','红葡萄酒'], 'creme_de_cassis':['黑加仑利口酒'], 'peach_sparkling_water':['白桃气泡水'], 'light_aroma_baijiu':['白酒'], 'baijiu':['白酒'], 'ginger_ale':['干姜水'], 'white_wine':['白葡萄酒'], 'scotch':['苏格兰威士忌'],
 'irish_whiskey':['爱尔兰威士忌'], 'rye_whiskey':['黑麦','黑麦威士忌'],
 'sugar':['白砂糖','砂糖','方糖','糖'], 'cream':['奶油'], 'coffee':['热咖啡','咖啡'],
 'white_rum':['白朗姆','朗姆酒'], 'gold_rum':['金朗姆'], 'dark_rum':['黑朗姆','深色朗姆'],
 'elderflower_liqueur':['圣日耳曼','接骨木花利口酒'], 'cognac':['干邑'],
 'grapefruit_soda':['廷汽水'], 'jamaican_overproof_rum':['白朗姆酒'],
 'soda_water':['苏打'], 'gin':['杜松子酒'], 'vodka':['伏特加'], 'whiskey':['威士忌'],
 'sweet_vermouth':['甜味美思','甜味美思酒'], 'dry_vermouth':['干味美思','干味美思酒'],
 'orange_curacao':['橙味利口酒'], 'triple_sec':['橙味利口酒','君度'], 'lime_juice':['青柠汁'],
 'lemon_juice':['柠檬汁'], 'lemon_lime_soda':['雪碧','柠檬汽水'], 'islay_scotch':['艾雷岛威士忌'],
 'water':['清水','冷水','热水','冰水','水'], 'mint':['薄荷'], 'egg_white':['蛋白','蛋清'],
}
GARNISH_WORDS = {
 '薄荷':'mint','罗勒':'basil','柠檬皮':'lemonTwist','橙皮':'orangeTwist','西柚皮':'grapefruitTwist','葡萄柚皮':'grapefruitTwist',
 '柠檬角':'lemonWedge','柠檬片':'lemonWheel','青柠角':'limeWedge','青柠片':'limeWheel','青柠皮':'limeTwist',
 '橙片':'orangeSlice','樱桃':'cherry','黄瓜':'cucumber','菠萝':'pineapple','草莓':'strawberry','黑莓':'berries',
 '肉豆蔻':'nutmeg','咖啡豆':'coffeeBeans','肉桂':'cinnamon','西芹':'celery','芹菜':'celery','橄榄':'olive',
 '荔枝':'lychee','苹果':'appleSlice','莓果':'berries','兰花':'flower','辣椒':'chili','洋葱':'onion','百香果':'passionFruit','葡萄':'grapes','香菜':'coriander','片柠檬':'lemonWheel','片青柠':'limeWheel','片橙子':'orangeSlice','橙皮扭饰':'orangeTwist',
}

def signature(r):
    fields=[r['method'],r['glass'],r['ice']]+[i['ingredient']+':'+i['amount']['unit'] for i in r['items']]+r['steps']+r.get('garnish',[])
    h=14695981039346656037
    for b in '\n'.join(fields).encode(): h=((h^b)*1099511628211)&((1<<64)-1)
    return format(h,'x')

def is_solid(item):
    return item['amount']['unit'] not in ['ml','topUp','dash','drop','barspoon','tsp'] or item['ingredient'] in SOLID_IDS

def compile_recipe(r):
    rid=r['id']; items=r['items']; steps=r['steps']; text=' '.join(steps); method=r['method']; ops=[]
    def step_for(pattern, default=0):
        return next((i for i,s in enumerate(steps) if re.search(pattern,s)),min(default,len(steps)-1))
    def op(kind,step=0,item=None,target=None,portion=None,technique=None):
        if kind in ['pour','float'] and item is not None and items[item]['amount']['unit'] in ['dash','drop']:kind='dose'
        x={'kind':kind,'step':min(step,len(steps)-1)}
        if item is not None:x['ingredient']=item
        if target:x['target']=target
        if portion is not None:x['portion']=portion
        if technique:x['technique']=technique
        if kind=='pour':
            a=items[item]['amount'];x['measured']=a['unit']=='ml' and 10<=a['value']<=90 and items[item]['ingredient'] not in CARBONATED
        ops.append(x)
    def addition_step(i,default=0):
        ident=items[i]['ingredient']; ing=ingredients.get(ident,{})
        words=set([ing.get('name','')]+ing.get('aliases',[])+MENTIONS.get(ident,[]))-{''}
        parent=ing.get('parent')
        while parent:
            ancestor=ingredients[parent]
            words.update([ancestor.get('name','')]+ancestor.get('aliases',[])+MENTIONS.get(parent,[]))
            parent=ancestor.get('parent')
        # An explicit ingredient mention has precedence over a broad 'all ingredients' instruction.
        candidates=[]
        for j,line in enumerate(steps):
            if not re.search('倒|加入|再加|加满|加廷|放|冲|舀|滴|淋|拌|混合|原料|材料|补',line):continue
            if re.search('除.*(?:以外|外)',line) and any(w in line.split('外')[0] for w in words):continue
            ingredient_text=re.sub(r'(?:香槟|葡萄酒|鸡尾酒|马天尼)杯','杯',line)
            score=max([len(w) for w in words if w in ingredient_text] or [0])
            if score:candidates.append((score,j))
        if candidates:return sorted(candidates,key=lambda x:(-x[0],x[1]))[0][1]
        return default
    def add(i,step=0,target=None,portion=None):
        op('add' if is_solid(items[i]) else 'pour',step,i,target,portion)
    def index(name):return next(i for i,x in enumerate(items) if x['ingredient']==name)
    def named(names,step=0,target=None):
        for name in names.split(): add(index(name),step,target)
    def fill(excluded=(),step=0,target=None):
        for i in range(len(items)):
            if i not in excluded:add(i,addition_step(i,step),target)
    def ice(step=0,target=None):op('ice',step,target=target)
    def wetshake(step):op('seal',step);op('shake',step);op('open',step)
    garnish_list=list(r.get('garnish',[]))
    if not garnish_list:
        garnish_text=' '.join(s for s in steps if re.search('装饰|饰以|为饰|扭饰|挤压.*皮|拧.*皮|杯面',s))
        garnish_list=list(dict.fromkeys(g for word,g in GARNISH_WORDS.items() if word in garnish_text and not (word=='葡萄' and '葡萄柚' in garnish_text)))[:3]
    def garnish():
        if garnish_list:op('garnish',len(steps)-1,target='serving')
    vessel='serving'
    if method in ['shake','whipShake']:vessel='shaker'
    elif method=='stir' and ('滤' in text or '调酒杯' in text or '搅拌杯' in text):vessel='mixingGlass'
    elif method=='muddle' and ('摇' in text or '摇酒' in text):vessel='shaker'
    elif method=='blend':vessel='blender'
    if rid=='archangel':vessel='mixingGlass'
    if rid in ROLL:vessel='pitcher'
    if rid in PAN:vessel='saucepan'
    if rid=='sangria':vessel='pitcher'
    if rid=='poncha':vessel='mixingGlass'
    if rid=='dalgona_coffee' or rid=='tom_and_jerry':vessel='bowl'
    if rid=='garibaldi':vessel='blender'
    if rid=='coquito':vessel='saucepan'
    # Explicit multi-stage scores. Source steps include kitchen preparation and are kept visible.
    if rid=='daiquiri':
        fill(step=0);ice(0,'mixing');op('seal',1);op('shake',1);op('open',2);op('strain',2)
    elif rid=='negroni':
        ice(0,'serving');fill(step=1);op('stir',2,target='serving')
        for operation in ops:
            if operation['kind']=='pour':operation['step']=1
    elif rid=='mojito':
        named('mint lime_juice simple_syrup',0,'serving');op('muddle',0,target='serving')
        add(index('soda_water'),1,'serving',.12);ice(1,'serving');named('white_rum',2,'serving');add(index('soda_water'),2,'serving',.88);op('stir',3,target='serving')
    elif rid=='cynar_flip':
        named('egg',0);wetshake(0);named('cynar simple_syrup',1);ice(1,'mixing');wetshake(1);op('strain',2)
    elif rid=='bourbon_lift':
        fill([index('soda_water')],0);wetshake(0);ice(1,'mixing');wetshake(1);op('strain',2)
        add(index('soda_water'),2,'serving',.85);op('rest',3,technique='cool');add(index('soda_water'),3,'serving',.15)
        op('prep',4,technique='straw')
    elif rid=='picante_de_la_casa':
        op('prep',0,technique='cutFruit');named('chili',0);op('muddle',0)
        op('prep',1,technique='clapHerb');named('cilantro',1);named('reposado_tequila agave_syrup lime_juice',2)
        ice(2,'mixing');wetshake(2);ice(2,'serving');op('strain',2,technique='doubleStrain')
    elif rid=='wisconsin_old_fashioned':
        op('chill',0);named('simple_syrup angostura_bitters orange cocktail_cherry',0,'serving');op('muddle',0,target='serving')
        named('brandy',1,'serving');op('stir',1,target='serving');ice(2,'serving')
    elif rid=='white_russian':
        ice(0,'serving');named('vodka coffee_liqueur',0,'serving');op('stir',0,target='serving')
        op('prep',1,technique='whipCream');op('float',2,index('cream'),'serving')
    elif rid=='espresso_martini':
        op('prep',0,technique='coffeeFilter');op('rest',0,technique='cool');op('chill',1)
        fill(step=2);ice(2,'mixing');wetshake(2);op('strain',3)
    elif rid=='espresso_tonic':
        op('prep',0,technique='coffeeFilter');op('rest',0,technique='cool');op('chill',1)
        named('tonic_water simple_syrup',1,'serving');ice(1,'serving');op('float',2,index('espresso'),'serving')
    elif rid=='miami_vice':
        named('strawberry',0,'serving');op('muddle',0,target='serving');op('ice',0,target='serving',portion=.75)
        fill([index('strawberry')],1,'mixing');ice(1,'mixing');wetshake(1);op('strain',2);op('ice',2,target='serving',portion=.25)
    elif rid=='ward_eight':
        op('chill',0);fill([index('soda_water')],0);ice(0,'mixing');wetshake(0);op('strain',0)
        op('ice',1,target='serving',portion=1/6);named('soda_water',1,'serving')
    elif rid=='old_fashioned':
        named('sugar angostura_bitters',0,'serving');op('muddle',0,target='serving');ice(1,'serving');named('bourbon',1,'serving');op('stir',2,target='serving')
    elif rid=='garibaldi':
        named('orange_juice',0,'mixing');op('blend',0);ice(1,'serving');named('campari',1,'serving');op('dump',2);op('stir',2,target='serving')
    elif rid=='bellini':
        op('chill',0);ice(1,'mixing');named('peach_puree',1);named('prosecco',2);op('stir',2);op('strain',3)
    elif rid=='keoke_coffee':
        op('chill',0,technique='warmGlass');named('creme_de_cacao_dark brandy simple_syrup',0,'serving');named('coffee',1,'serving');op('prep',2,technique='whipCream');op('float',2,index('cream'),'serving')
    elif rid=='caipirinha':
        op('prep',0,technique='cutFruit');named('lime sugar',0,'serving');op('muddle',1,target='serving');ice(2,'serving');named('cachaca',2,'serving');op('stir',3,target='serving')
    elif rid=='caipirinha_caipirosca':
        named('lime brown_sugar',0);op('muddle',0);named('vodka lime_juice',1);op('stir',1);ice(2,'mixing');wetshake(2);op('dump',3)
    elif rid=='poncha':
        op('chill',0);named('lemon sugar',1);op('muddle',1);named('rhum_agricole lemon_juice orange_juice honey',2);op('stir',3,technique='swizzle');op('strain',4)
    elif rid=='canchanchara':
        named('honey water lime_juice',0,'serving');op('stir',0,target='serving');op('prep',1,technique='swirlGlass');ice(2,'serving');named('white_rum',2,'serving');op('stir',3,target='serving')
    elif rid in ['mint_julep','basil_julep','coffee_julep','queens_park_swizzle']:
        herb='basil' if rid=='basil_julep' else 'mint'
        first=[i for i,it in enumerate(items) if it['ingredient'] in [herb,'sugar','water','lime_juice','simple_syrup','demerara_syrup']]
        for i in first:add(i,0,'serving')
        op('muddle',0,target='serving');op('ice',1,target='serving',portion=.72)
        last=[i for i,it in enumerate(items) if 'bitters' in it['ingredient']]
        for i in range(len(items)):
            if i not in first+last:add(i,1,'serving')
        op('stir',min(2,len(steps)-1),target='serving');op('ice',len(steps)-1,target='serving',portion=.28)
        for i in last:op('pour',len(steps)-1,i,'serving')
    elif rid=='virgin_mojito_ginger':
        named('lime_juice simple_syrup',0,'serving');op('ice',0,target='serving',portion=.5);named('mint',1,'serving');op('stir',1,target='serving');op('ice',2,target='serving',portion=.5);named('ginger_beer',2,'serving');op('stir',2,target='serving')
    elif rid in ['whisky_highball','whisky_cola','lemon_sour','oolong_hai']:
        ice(0,'serving');op('stir',0,target='serving');op('prep',0,technique='discardMeltwater')
        mixer={'whisky_highball':'soda_water','whisky_cola':'cola','lemon_sour':'soda_water','oolong_hai':'oolong_tea'}[rid]
        for i,it in enumerate(items):
            if it['ingredient']!=mixer:add(i,1,'serving')
        op('stir',1,target='serving');op('pour',2,index(mixer),'serving',technique='alongSpoon');op('stir',min(3,len(steps)-1),target='serving')
    elif rid=='white_peach_fizz':
        ice(0,'serving');named('gin lemon_juice',1,'serving');op('stir',1,target='serving');op('pour',2,index('peach_sparkling_water'),'serving',technique='alongSpoon');op('stir',2,target='serving')
    elif rid=='baijiu_tonic':
        ice(0,'serving');named('cucumber',0,'serving');named('light_aroma_baijiu',1,'serving');op('pour',2,index('tonic_water'),'serving',technique='alongSpoon');op('stir',2,target='serving')
    elif rid=='sazerac':
        op('chill',0);named('sugar peychauds_bitters',1);op('muddle',1);named('rye_whiskey',2);ice(2,'mixing');op('stir',2);op('rinse',3,index('pastis'),'serving');op('strain',4)
    elif rid=='sazerac_iba':
        op('rinse',0,index('absinthe'),'serving');op('chill',0);named('sugar peychauds_bitters',1);op('muddle',1);named('cognac',2);ice(2,'mixing');op('stir',2);op('strain',3)
    elif rid=='lemon_mint':
        named('lemon mint',0);add(index('sugar'),0,portion=.5);add(index('water'),0,portion=.5)
        op('blend',0);op('strain',1);op('prep',1,technique='returnPulp')
        add(index('sugar'),2,portion=.5);add(index('water'),2,portion=.5);op('blend',2);op('strain',2)
        op('returnToMixing',3);ice(3,'mixing');op('blend',3);op('dump',3)
    elif rid=='lava_flow':
        named('strawberry coconut_liqueur white_rum',0);op('blend',0);op('dump',0)
        op('prep',1,technique='rinseTool');named('banana pineapple_juice cream_of_coconut',1)
        op('blend',1);op('dump',2)
    elif rid=='dalgona_coffee':
        named('instant_coffee sugar water',0);op('whisk',1);ice(2,'serving');named('milk',2,'serving');op('dump',3)
    elif rid=='quentao':
        named('sugar ginger cinnamon clove',0);op('heat',0,technique='caramelize');named('water',1)
        named('cachaca orange lime',2);op('heat',2);op('rest',3,technique='simmer');op('strain',4);named('apple',4,'serving')
    elif rid=='tom_and_jerry':
        named('egg sugar butter',0);op('whisk',0);op('prep',1,technique='whipEggWhite');named('allspice cinnamon clove vanilla_extract',1)
        op('whisk',1);op('prep',2,technique='warmMilk');op('dump',3);named('brandy aged_rum',3,'serving');named('milk',4,'serving');op('stir',4,target='serving')
    elif rid=='coquito':
        named('coconut_milk cinnamon clove star_anise allspice',0);op('heat',0);op('rest',0,technique='simmer');op('rest',0,technique='cool')
        ops.append({'kind':'decant','step':0,'vessel':'blender'})
        named('gold_rum cream_of_coconut condensed_milk',1);op('blend',1);op('rest',2,technique='refrigerate');op('dump',3)
    elif rid=='horchata':
        named('rice water cinnamon',0);op('rest',0,technique='soak');named('milk sugar',1);op('blend',1);ice(2,'serving');op('strain',2)
    elif rid=='agua_de_jamaica':
        add(0,0);add(1,0);op('heat',0);op('prep',1,technique='coolAndStrain');add(2,2);add(3,2);op('stir',2);op('rest',2,technique='refrigerate')
        ice(3,'serving');op('strain',3);add(4,3,'serving');op('stir',3,target='serving')
    elif rid=='thai_iced_tea':
        named('thai_tea_mix water sugar',0);op('heat',0);op('rest',1,technique='steep');op('prep',1,technique='strainSolids')
        named('condensed_milk',2);op('stir',2);op('rest',2,technique='refrigerate');ice(3,'serving');op('strain',3);named('evaporated_milk',3,'serving');op('stir',3,target='serving')
    elif rid=='mors':
        named('cranberries water',0);op('heat',0);op('muddle',1);op('heat',1);named('honey lemon_juice',2);op('rest',2,technique='cool');ice(3,'serving');op('strain',3)
    elif rid=='uzvar':
        named('dried_fruit water',0);op('rest',0,technique='soak');op('heat',1);op('rest',1,technique='simmer');named('honey',2);op('stir',2);op('strain',3)
    elif rid=='tamar_hindi':
        named('tamarind water sugar',0);op('heat',1);op('rest',2,technique='cool');ice(3,'serving');op('strain',3);named('rose_water',3,'serving')
    elif rid=='hot_spiked_cider':
        add(index('apple_juice'),0);op('heat',0);op('chill',1,technique='warmGlass');
        fill([index('apple_juice')],2,'serving');op('dump',2)
    elif rid=='irish_coffee':
        op('chill',0,technique='warmGlass');named('coffee irish_whiskey sugar',1,'serving');op('stir',1,target='serving')
        op('prep',2,technique='whipCream');op('float',3,index('cream'),'serving')
    elif rid=='ca_phe_sua_da':
        named('condensed_milk',0);op('prep',1,technique='coffeeFilter');named('coffee',2);op('rest',2,technique='coffeeDrip');op('stir',3);ice(3,'serving')
    elif rid=='sangria':
        named('orange apple simple_syrup brandy triple_sec',0);named('red_wine orange_juice',1);op('stir',1);op('rest',1,technique='refrigerate');ice(2,'serving');op('dump',2)
        for i,it in enumerate(items):
            if not any(o.get('ingredient')==i for o in ops): add(i,3,'serving')
    else:
        rims=any(g in ['saltRim','sugarRim'] for g in r.get('garnish',[])) or bool(re.search('杯口.*(盐|糖)|杯.*蘸',text))
        if rims:op('rim',step_for('杯口|杯.*蘸'),target='serving')
        if steps and re.search('提前冰|提前冷|冰镇|预热|先用热水|放冰箱',steps[0]):op('chill',0,technique='warmGlass' if r['ice']=='hot' else 'chillGlass')
        rinse_indices=[i for i,it in enumerate(items) if it['ingredient'] in ['absinthe','pastis'] and re.search('涮|覆满内壁|转动杯子让酒|喷洒',text)]
        for i in rinse_indices:op('rinse',step_for('涮|覆满内壁|转动杯子让酒|喷洒'),i,'serving')
        late=set(FLOATS.get(rid,[])+SIDE.get(rid,[]))
        if rid=='pisco_punch':late.add('white_wine')
        if rid=='lone_ranger':late.add('rose_wine')
        # Carbonation goes in after the closed-vessel operation. The Gin Gin Mule source permits
        # uncarbonated homemade ginger beer; our cabinet ingredient is carbonated, so add it last.
        if vessel in ['shaker','mixingGlass','blender','pitcher']:
            late|={it['ingredient'] for it in items if it['ingredient'] in CARBONATED and rid!='bellini'}
        late_indices={i for i,it in enumerate(items) if it['ingredient'] in late}
        excluded=set(rinse_indices)|late_indices
        muddle=bool(re.search('捣|轻压|压碎|压出',text)) and method!='blend'
        solid_indices=[i for i,it in enumerate(items) if is_solid(it) and i not in excluded]
        prep_step=step_for('倒.*壶|放.*壶|加入.*壶|调酒杯|所有.*料|原料',0)
        mix_step=step_for('用力摇|摇和|摇匀|摇至|摇[0-9一十]|短摇|再摇|搅拌|搅打|打到|打至',prep_step)
        strain_step=step_for('滤',step_for('连冰.*倒|倒进.*杯|倒入.*杯',len(steps)-1))
        if muddle:
            sweet=[i for i,it in enumerate(items) if ('syrup' in it['ingredient'] or it['ingredient'] in ['honey','water','lime_juice','lemon_juice','angostura_bitters','peychauds_bitters']) and i not in excluded]
            for i in solid_indices+sweet:add(i,step_for('捣|轻压|压碎|压出'))
            excluded|=set(solid_indices+sweet);op('muddle',step_for('捣|轻压|压碎|压出'))
        serving_ice_prepared=vessel!='serving' and r['ice'] not in ['none','hot'] and bool(re.search('杯.*(?:装满冰|装满碎冰|大冰)',steps[0]))
        if serving_ice_prepared:ice(0,'serving')
        if vessel=='serving' and r['ice'] not in ['none','hot']:
            ice(step_for('冰'), 'serving')
        fill(excluded,prep_step)
        for added in ops:
            if added['kind'] in ['pour','add'] and added.get('target','mixing' if vessel!='serving' else 'serving')=='mixing':
                added['step']=min(added['step'],mix_step)
        if vessel=='shaker':
            if rid in DRY:wetshake(step_for('干摇|不加冰'))
            wet_step=next((j for j,line in enumerate(steps) if re.search('加.*冰|冰块|装冰|碎冰',line) and not re.search('不加冰|提前|先.*冰镇',line) and re.search('壶|摇|搅拌杯|调酒杯',line)),mix_step)
            if rid in DRY:wet_step=max(wet_step,step_for('再摇|加.*冰',1))
            ice(wet_step,'mixing');op('seal',wet_step);op('shake',max(mix_step,wet_step));op('open',strain_step)
            if rid=='ramos_gin_fizz':
                op('strain',2);op('discardIce',2);op('returnToMixing',3);wetshake(3);strain_step=4
            if r['ice'] not in ['none','hot'] and rid not in DUMP and not serving_ice_prepared:ice(strain_step,'serving')
            op('dump' if rid in DUMP else 'strain',strain_step)
        elif vessel=='mixingGlass' or rid in ROLL:
            if r['ice']!='hot' and rid!='poncha':ice(mix_step,'mixing')
            op('roll' if rid in ROLL else 'stir',step_for('来回|倒回来',mix_step) if rid in ROLL else mix_step)
            if r['ice'] not in ['none','hot'] and not serving_ice_prepared:ice(strain_step,'serving')
            op('strain',strain_step)
        elif vessel=='blender':
            if r['ice'] in ['crushed','cubes']:ice(mix_step,'mixing')
            op('blend',mix_step)
            if '滤' in text:
                if r['ice'] in ['cubes','bigCube']:ice(strain_step,'serving')
                op('strain',strain_step)
            else:op('dump',strain_step)
        elif vessel=='saucepan':
            op('heat',step_for('加热|煮'));op('strain',strain_step)
        elif method=='layer':
            # Rebuild layer sequence: first liquid at bottom, following ingredients over spoon.
            ops=[o for o in ops if o['kind'] in ['chill','ice','rim']]
            for i in range(len(items)):
                if i in late_indices:continue
                op('pour' if i==0 else 'float',min(i+1,len(steps)-1),i,'serving')
        elif '搅' in text or method in ['stir','muddle']:
            op('stir',step_for('搅'),target='serving')
        for i in sorted(late_indices):
            it=items[i];target='sidecar' if it['ingredient'] in SIDE.get(rid,[]) else 'serving'
            if it['ingredient'] in FLOATS.get(rid,[]):op('float',addition_step(i,step_for('沿.*勺|淋|泡沫上滴',len(steps)-1)),i,target)
            else:add(i,addition_step(i,step_for('补|再加|加入.*香槟|旁边|配在',len(steps)-1)),target)
    if vessel=='serving' and method=='build' and rid not in ['canchanchara','keoke_coffee','white_peach_fizz','baijiu_tonic','whisky_highball','whisky_cola','lemon_sour','oolong_hai','virgin_mojito_ginger','tom_and_jerry','ca_phe_sua_da','white_russian']:
        ops=[o for o in ops if o['kind']!='stir']
        for j,line in enumerate(steps):
            if re.search('搅|拌|提拉',line) and not re.search('不要搅|不用搅|喝之前',line):op('stir',j,target='serving')
        ops.sort(key=lambda o:o['step'])
    if rid=='cantaritos':ops.insert(0,{'kind':'chill','step':0,'technique':'chillGlass'})
    if rid=='mango_lassi':ops.insert(0,{'kind':'prep','step':0,'technique':'cutFruit'})
    if rid=='mulled_wine':
        position=next(i for i,o in enumerate(ops) if o['kind']=='strain')
        ops.insert(position,{'kind':'prep','step':2,'technique':'taste'})
    if rid in ['brandy_crusta','horses_neck']:
        lemon=index('lemon')
        # The optional whole lemon is used for its peel, never muddled into the drink.
        ops=[o for o in ops if o.get('ingredient')!=lemon]
        position=next((i for i,o in enumerate(ops) if o['kind'] not in ['chill','rim']),len(ops))
        ops.insert(position,{'kind':'prep','step':1 if rid=='brandy_crusta' else 0,'technique':'peel','ingredient':lemon})
        if rid=='brandy_crusta':
            sugar=index('sugar');ops=[o for o in ops if o.get('ingredient')!=sugar]
            next(o for o in ops if o['kind']=='rim')['ingredient']=sugar
    if rid in ['brandy_crusta','horses_neck']:
        position=next(i for i,o in enumerate(ops) if o.get('technique')=='peel')+1
        ops.insert(position,{'kind':'garnish','step':1,'target':'serving'})
    else:garnish()
    if vessel in ['mixingGlass','pitcher']:
        fitted=[]
        for operation in ops:
            if operation['kind']=='strain':fitted.append({'kind':'fitStrainer','step':operation['step']})
            fitted.append(operation)
        ops=fitted
    for operation in ops:
        if operation['kind']=='strain' and (vessel in ['blender','saucepan'] or re.search('双重|二次|细滤|细滤网',steps[operation['step']])):operation['technique']='doubleStrain'
    # Preserve the original recipe's step order in the compact tutorial. The complete film is
    # ordered by physical dependencies; a cooling/prep step may overlap mise-en-place.
    return {'vessel':vessel,'signature':signature(r),'operations':ops,'garnishes':garnish_list,'servingStep':{'white_russian':3,'raki_water':2,'pickleback':1}.get(rid)}

scores={r['id']:compile_recipe(r) for r in recipes}
# Compact operation objects keep each score readable without a 40,000-line generated diff.
out='{\n'+',\n'.join('  '+json.dumps(k)+': '+json.dumps(v,ensure_ascii=False,separators=(',',':')) for k,v in scores.items())+'\n}\n'
path=RES/'mixing-programs.json'
parser=argparse.ArgumentParser();parser.add_argument('--check',action='store_true');args=parser.parse_args()
if args.check:
    assert path.read_text()==out,'Preparation programs need regeneration'
else:path.write_text(out)
for r in recipes:
    score=scores[r['id']];uses=collections.Counter(o['ingredient'] for o in score['operations'] if 'ingredient' in o)
    missing=set(range(len(r['items'])))-set(uses)
    assert not missing,(r['id'],'missing items',missing)
    represented={o['step'] for o in score['operations']}|{score.get('servingStep')}
    omitted_steps=set(range(len(r['steps'])))-represented
    assert not omitted_steps,(r['id'],'unrepresented source steps',omitted_steps)
print(f'{len(scores)} recipes; {sum(len(s["operations"]) for s in scores.values())} operations')
