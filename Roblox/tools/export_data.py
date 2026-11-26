"""Unity 데이터 에셋(건물·업그레이드·설정)을 로블록스용 Luau 모듈로 옮긴다.
Unity 쪽 값을 고친 뒤 다시 실행하면 Roblox/src/shared/GameData.luau가 새로 만들어진다.
실행: python Roblox/tools/export_data.py
"""
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DATA = os.path.join(ROOT, 'Assets', 'CookieClicker', 'Data')
OUT = os.path.join(ROOT, 'Roblox', 'src', 'shared', 'GameData.luau')


def scalar(raw):
    raw = raw.strip()
    if raw.startswith('{'):
        return dict(re.findall(r'(\w+): ([^,}]+)', raw)) | {
            k: float(v) for k, v in re.findall(r'\b([rgbaxy]): ([-\d.e]+)', raw)}
    if raw.startswith('"'):
        body = re.sub(r'\\x([0-9A-Fa-f]{2})', r'\\u00\1', raw)
        return json.loads(body)
    if raw.startswith("'"):
        return raw[1:-1].replace("''", "'")
    if re.fullmatch(r'-?\d+', raw):
        return int(raw)
    if re.fullmatch(r'-?[\d.]+(e[-+]?\d+)?', raw):
        return float(raw)
    return raw


def load(path):
    """Unity가 쓰는 단순한 YAML(MonoBehaviour 한 개)만 읽는다. 외부 라이브러리 없이."""
    lines = open(path, encoding='utf-8').read().split('\n')
    result, key, buf, items = {}, None, None, None
    for line in lines + ['  __end__: 0']:
        m = re.match(r'^  (\w+):(.*)$', line)
        if m or re.match(r'^  - ', line):
            if key is not None and buf is not None:
                # 여러 줄로 접힌 문자열은 줄바꿈을 공백 하나로 바꿔 잇는다 (YAML 접기 규칙).
                result[key] = scalar(re.sub(r'\s*\n\s*', ' ', buf))
            buf = None
        if re.match(r'^  - ', line):
            items.append(scalar(line[4:]))
            continue
        if m:
            key, value = m.group(1), m.group(2).strip()
            if value == '':
                items = result[key] = []
                buf = None
            else:
                buf = value
        elif buf is not None and line.startswith('    '):
            buf += '\n' + line
    return result


def guid_of(path):
    return re.search(r'guid: (\w+)', open(path + '.meta', encoding='utf-8').read()).group(1)


def ref_list(config, key):
    return [item['guid'] for item in config[key]]


def by_guid(folder):
    table = {}
    for name in os.listdir(folder):
        if name.endswith('.asset'):
            path = os.path.join(folder, name)
            table[guid_of(path)] = load(path)
    return table


def lua(value, indent=1):
    pad = '\t' * indent
    if isinstance(value, dict):
        lines = [f'{pad}{k} = {lua(v, indent + 1).lstrip()},' for k, v in value.items()]
        return '{\n' + '\n'.join(lines) + '\n' + '\t' * (indent - 1) + '}'
    if isinstance(value, list):
        lines = [f'{pad}{lua(v, indent + 1).lstrip()},' for v in value]
        return '{\n' + '\n'.join(lines) + '\n' + '\t' * (indent - 1) + '}'
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, (int, float)):
        return repr(value)
    if value is None:
        return 'nil'
    return json.dumps(str(value), ensure_ascii=False)


def color(c):
    return [round(c['r'], 3), round(c['g'], 3), round(c['b'], 3)]


config = load(os.path.join(DATA, 'GameConfig.asset'))
buildings_by_guid = by_guid(os.path.join(DATA, 'Buildings'))
upgrades_by_guid = by_guid(os.path.join(DATA, 'Upgrades'))
building_guids = ref_list(config, 'buildings')

buildings = []
for g in building_guids:
    b = buildings_by_guid[g]
    buildings.append({
        'id': b['id'], 'name': b['displayName'], 'nameEn': b.get('displayNameEn') or b['displayName'],
        'description': b['description'], 'descriptionEn': b.get('descriptionEn') or b['description'],
        'baseCost': b['baseCost'], 'baseCps': b['baseCps'], 'color': color(b['iconColor']),
    })


def building_index(ref):
    g = ref.get('guid') if ref else None
    return building_guids.index(g) + 1 if g in building_guids else None


upgrades = []
for g in ref_list(config, 'upgrades'):
    u = upgrades_by_guid[g]
    upgrades.append({
        'id': u['id'], 'name': u['displayName'], 'nameEn': u.get('displayNameEn') or u['displayName'],
        'description': u['description'], 'descriptionEn': u.get('descriptionEn') or u['description'],
        'cost': u['cost'], 'color': color(u['iconColor']), 'rarity': u.get('rarity', 0),
        'effect': 'BuildingMultiplier' if u['effectType'] == 0 else 'ClickCpsPercent',
        'target': building_index(u.get('targetBuilding')), 'multiplier': u['multiplier'],
        'alsoAffectsClick': bool(u.get('alsoAffectsClick')), 'clickCpsPercent': u.get('clickCpsPercent', 0),
        'requiredBuilding': building_index(u.get('requiredBuilding')), 'requiredCount': u.get('requiredCount', 1),
        'requiredHandmade': u.get('requiredHandmadeCookies', 0),
    })

data = {
    'currencyName': config['currencyName'],
    'costGrowth': config['costGrowth'],
    'revealCostRatio': config['revealCostRatio'],
    'goldenSpawnInterval': [config['goldenSpawnInterval']['x'], config['goldenSpawnInterval']['y']],
    'goldenLifetime': config['goldenLifetime'],
    'frenzyDuration': config['frenzyDuration'],
    'frenzyMultiplier': config['frenzyMultiplier'],
    'luckyBankRatio': config['luckyBankRatio'],
    'luckyMaxCpsSeconds': config['luckyMaxCpsSeconds'],
    'buildings': buildings,
    'upgrades': upgrades,
}

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
    f.write('--!strict\n-- 자동 생성 파일: Roblox/tools/export_data.py (Unity Data 에셋에서 옮김). 직접 고치지 말 것.\n')
    f.write('return table.freeze(' + lua(data) + ')\n')
print(f'{len(buildings)} buildings, {len(upgrades)} upgrades -> {OUT}')
