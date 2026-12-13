import json, struct, sys
def load(p):
    b = open(p,'rb').read()
    l = struct.unpack('<I', b[12:16])[0]
    return json.loads(b[20:20+l]), b
for p in sys.argv[1:]:
    j,_ = load(p)
    print("==", p)
    print(" nodes:", [n['name'] for n in j['nodes']])
    print(" materials:", [(m['name'], list(m.get('pbrMetallicRoughness',{}).keys()), 'normal' if 'normalTexture' in m else '-') for m in j.get('materials',[])])
    for a in j.get('animations', []):
        mx = 0
        for s in a['samplers']:
            acc = j['accessors'][s['input']]
            mx = max(mx, acc['max'][0])
        print(f"  anim {a['name']!r}: {len(a['channels'])} channels, {mx:.3f}s")
