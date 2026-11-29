#!/usr/bin/env python3
# CLAUDE-AUTHORED independent spot-check (Python, separate from DeviceWatch's PowerShell code). Runs on a
# GitHub runner only. It reads public vendor sources for one public board model and prints what they say:
#   1. ASUS driver packages for the board: downloads them, unpacks, reads each INF's DriverVer for the given
#      public device IDs (vendor/device level), so the DeviceWatch ASUS INF map can be checked against them.
#   2. Microsoft Update Catalog entries for one device ID: version, products, architecture, and whether the
#      package lists the exact hardware ID.
#   3. Intel's Wi-Fi driver download page: which driver version the current package installs on which adapters.
# No private inventory is read. Nothing is installed or executed.
import io, json, re, sys, urllib.parse, urllib.request, zipfile

UA = 'DeviceWatch-independent-check'  # honest client name; no browser imitation
BOARD = 'ProArt Z790-CREATOR WIFI'
TARGETS = {  # public chipset/component IDs of this board model
    'Chipset LPC/eSPI 7A04': 'PCI\\VEN_8086&DEV_7A04', 'Chipset Shared SRAM 7A27': 'PCI\\VEN_8086&DEV_7A27',
    'Chipset SMBus 7A23': 'PCI\\VEN_8086&DEV_7A23', 'Chipset SPI 7A24': 'PCI\\VEN_8086&DEV_7A24',
    'PCIe RC A70D': 'PCI\\VEN_8086&DEV_A70D', 'PCIe RC A74D': 'PCI\\VEN_8086&DEV_A74D', 'PMT A77D': 'PCI\\VEN_8086&DEV_A77D',
    'Serial IO I2C 7A4C': 'PCI\\VEN_8086&DEV_7A4C', 'Serial IO I2C 7A4D': 'PCI\\VEN_8086&DEV_7A4D', 'Serial IO I2C 7A4E': 'PCI\\VEN_8086&DEV_7A4E',
    'Thunderbolt 1137': 'PCI\\VEN_8086&DEV_1137', 'I226-V 125C': 'PCI\\VEN_8086&DEV_125C', 'RST VMD A77F': 'PCI\\VEN_8086&DEV_A77F',
    'Marvell AQtion 94C0': 'PCI\\VEN_1D6A&DEV_94C0', 'Serial IO GPIO INTC1085': 'ACPI\\INTC1085', 'Realtek codec 1168': 'HDAUDIO\\FUNC_01&VEN_10EC&DEV_1168', 'Wi-Fi AX211 7A70': 'PCI\\VEN_8086&DEV_7A70',
    'USB-C ITE8853': 'ACPI\\ITE8853', 'USB-C PD INT3515': 'ACPI\\INT3515'}
NAMES = ['Serial IO GPIO Host Controller - INTC1085', 'Thunderbolt(TM) HSA Component', 'Thunderbolt(TM) Toast Component',
         'Management Engine WMI Provider', 'iCLS Client', 'Dynamic Application Loader Host Interface',
         'Realtek Asio Component', 'Realtek Audio Effects Component', 'Realtek Audio Universal Service', 'Realtek Hardware Support Application']
CATS = re.compile(r'^(LAN|Wireless|Audio|Thunderbolt|SATA|Chipset)$')
SKIP = re.compile(r'(?i)DTT|GNA|innovation platform')


def get(url, binary=False, timeout=120):
    url = urllib.parse.quote(url.strip(), safe=':/?=&%#+,;@')
    req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept-Language': 'en-US'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        data = r.read()
    return data if binary else data.decode('utf-8', 'replace')


def inf_text(raw):
    if raw[:2] in (b'\xff\xfe', b'\xfe\xff') or b'\x00' in raw[:200]:
        return raw.decode('utf-16', 'replace')
    return raw.decode('utf-8', 'replace')


def asus():
    print('== ASUS packages for', BOARD)
    api = 'https://www.asus.com/support/api/product.asmx/GetPDDrivers?website=global&model=' + urllib.parse.quote(BOARD) + '&osid=52'
    d = json.loads(get(api))
    found = {k: [] for k in TARGETS}
    named = {k: [] for k in NAMES}
    for g in d['Result']['Obj']:
        if not CATS.match(g.get('Name', '')):
            continue
        fams = {}
        for f in g.get('Files', []):
            if str(f.get('IsRelease')) != '1' or SKIP.search(f.get('Title', '')):
                continue
            fam = re.sub(r'(?i)\s*V\s*\d[\d.]*.*$', '', f.get('Title', '')).strip()
            fams.setdefault(fam, []).append(f)
        for fam, files in fams.items():
            for f in sorted(files, key=lambda x: x.get('ReleaseDate', ''), reverse=True)[:(2 if g['Name'] == 'Thunderbolt' else 1)]:  # ASUS lists two current Thunderbolt packages (host and USB-C components)
                url = (f.get('DownloadUrl') or {}).get('Global')
                size = f.get('FileSize', '')
                m = re.search(r'([\d.]+)\s*(MB|GB)', size)
                mb = float(m.group(1)) * (1024 if m and m.group(2) == 'GB' else 1) if m else 0
                if not url or mb > 700:
                    print('skip', g['Name'], f.get('Version'), size)
                    continue
                try:
                    z = zipfile.ZipFile(io.BytesIO(get(url, True, 900)))
                except Exception as e:
                    print('ERR', g['Name'], f.get('Version'), type(e).__name__)
                    continue
                n = 0
                for name in z.namelist():
                    if not name.lower().endswith('.inf'):
                        continue
                    t = inf_text(z.read(name)); n += 1
                    v = re.search(r'(?im)^\s*DriverVer\s*=\s*[^,\r\n]*,\s*([0-9.]+)', t)
                    if not v:
                        continue
                    ids = set(i.strip().upper() for i in re.findall(r'(?im)^[^;\r\n]*=[^,\r\n]+,\s*([^;\r\n]+)', t) for i in [i] for i in i.split(','))
                    low = t.lower()
                    for k in NAMES:
                        if k.lower() in low:
                            named[k].append((v.group(1), g['Name'], f.get('Version'), f.get('ReleaseDate'), name.split('/')[-1]))
                    for k, tid in TARGETS.items():
                        if any(i == tid or i.startswith(tid + '&') for i in ids):
                            found[k].append((v.group(1), g['Name'], f.get('Version'), f.get('ReleaseDate'), name.split('/')[-1]))
                print('read', g['Name'], '|', f.get('Title', '')[:70], '|', f.get('Version'), f.get('ReleaseDate'), 'infs=', n)
    for k, hits in named.items():
        best = sorted(set(hits), key=lambda h: [int(x) for x in h[0].split('.') if x.isdigit()], reverse=True)[:3]
        print('NAMED', k, '->', best if best else 'no INF in the newest packages names it')
    for k, hits in found.items():
        best = sorted(set(hits), key=lambda h: [int(x) for x in h[0].split('.') if x.isdigit()], reverse=True)[:3]
        print('TARGET', k, '->', best if best else 'not listed in the newest packages')


def catalog(dev='PCI\\VEN_1D6A&DEV_94C0', exact='PCI\\VEN_1D6A&DEV_94C0&SUBSYS_00000000'):
    print('== Microsoft Update Catalog for', dev)
    ids = []
    for page in range(0, 3):
        html = get('https://www.catalog.update.microsoft.com/Search.aspx?q=' + urllib.parse.quote(dev) + ('&p=' + str(page) if page else ''))
        ids += [i for i in dict.fromkeys(re.findall(r'<tr id="([0-9a-f-]{36})_R\d+"', html)) if i not in ids]
    shown = False
    print('results on page 1:', len(ids))
    seen = 0
    for uid in ids[:60]:
        det = get('https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=' + uid)
        title = re.search(r'id="ScopedViewHandler_titleText"[^>]*>([^<]+)<', det)
        ver = re.search(r'id="ScopedViewHandler_version"[^>]*>([^<]+)<', det)
        prod = re.search(r'id="productsDiv"[^>]*>(.*?)</div>\s*</div>', det, re.S)
        arch = re.search(r'id="archDiv"[^>]*>(.*?)</div>', det, re.S)
        hw = re.search(r'id="driverhwidsDiv"[^>]*>(.*?)</div>\s*</div>', det, re.S)
        clean = lambda m: re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', m.group(1))).strip() if m else ''
        hwids = clean(hw).upper().replace('&AMP;', '&')
        hwm = re.search(r'id="driverhwIDs"[^>]*>(.*?)</div>\s*</div>\s*</div>', det, re.S)
        if hwm:
            hwids = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', hwm.group(1))).upper().replace('&AMP;', '&')
        if not hwids:
            hwids = re.sub(r'<[^>]+>', ' ', det).upper()
        if not shown:
            k = det.upper().find('VEN_1D6A')
            print('DETAIL-SAMPLE', re.sub(r'\s+', ' ', det[max(0, k - 400):k + 200]) if k >= 0 else 'no VEN_1D6A in detail page')
            shown = True
        subsys = sorted(set(re.findall(re.escape(dev.upper()) + r'&SUBSYS_[0-9A-F]{8}', hwids)))
        forms = sorted(set(re.findall(re.escape(dev.upper()) + r'(?:&[A-Z]+_[0-9A-F]+)*', hwids)))
        if (clean(ver) or '').startswith('3.1.1'):
            print('CATALOG-FORMS', clean(ver), '|', ' '.join(forms)[:600])
        print('CATALOG', clean(ver) or '?', '|', (title.group(1).strip() if title else '?')[:70], '| arch:', clean(arch)[:40], '| products:', clean(prod)[:110], '| exact SUBSYS listed:', exact.upper() in hwids, '| device listed:', dev.upper() in hwids, '| subsys:', ','.join(x[-8:] for x in subsys)[:160])
        seen += 1
    if not seen:
        print('CATALOG no parsable rows')


def intel():
    print('== Intel Wi-Fi package page')
    url = 'https://www.intel.com/content/www/us/en/download/19351/intel-wireless-wi-fi-drivers-for-windows-10-and-windows-11.html'
    try:
        t = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', get(url)))
    except Exception as e:
        print('INTEL fetch failed:', type(e).__name__, e)
        return
    for m in re.finditer(r'The ([\d.]+) package installs the Wi-Fi driver version ([\d.]+) for the following Intel. Wireless Adapters:(.{0,900})', t):
        print('INTEL package', m.group(1), 'driver', m.group(2), '| AX211 listed:', 'AX211' in m.group(3), '| text:', m.group(3)[:300])
    for m in re.finditer(r'(\d+\.\d+\.\d+\.\d+) for ((?:[A-Z]{1,2}\d{3,4}, )+[A-Z]{1,2}\d{3,4})', t):
        print('INTEL per-adapter', m.group(1), 'for', m.group(2))


if __name__ == '__main__':
    for step in (intel, catalog, asus):
        try:
            step()
        except Exception as e:
            print('STEP', step.__name__, 'failed:', type(e).__name__, e)
    sys.exit(0)
