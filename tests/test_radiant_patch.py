"""Tests RadiantPatch.ps1 on throwaway copies only. It never touches an installed Radiant.
usage: python test_radiant_patch.py STOCK_RADIANT_MODTOOLS.EXE TEMP_FOLDER      (the exe is yours; it is not in this repository)"""
import ctypes, hashlib, os, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__)); PS1 = os.path.join(os.path.dirname(HERE), 'RadiantPatch.ps1')
STOCK, BIG, MORE, BOTH = ('b44c6d21426b9e33b4463345020671613efdc7678bd39e3b36d54634eb851091', '1b4e38b7bcbc35c03bf024e5ee26eb7bff30a300f4c3559eaa67c852b89c9e26',
                          '9ae83b19079d193595361fd6b686d11908bf96162ef19fafffa7e4ee273b5110', None)
E, B = r'\bin\Radiant_modtools.exe', r'\bin\Radiant_modtools.stock_backup.exe'
stock = open(sys.argv[1], 'rb').read(); assert hashlib.sha256(stock).hexdigest() == STOCK, 'that is not the stock Radiant_modtools.exe'
T = os.path.join(os.path.abspath(sys.argv[2]), "radiant patch test [x86] it's"); shutil.rmtree(T, ignore_errors=True); os.makedirs(T)
src = open(PS1, encoding='utf8', newline='').read(); BOTH = src.split("probes = $true;  name = '8K")[0].rsplit("'", 2)[1]; SWAP = '[IO.File]::Replace($tmp, $exe, $old)'; assert src.count(SWAP) == 1 and len(BOTH) == 64
sha = lambda f: hashlib.sha256(open(f, 'rb').read()).hexdigest() if os.path.exists(f) else 'missing'
left = lambda d: [f for f in os.listdir(d + r'\bin') if f.lower().endswith('.tmp')]


def new(name, data=stock, bak=None):
    d = os.path.join(T, name); os.makedirs(d + r'\bin')
    if data is not None: open(d + E, 'wb').write(data)
    if bak is not None: open(d + B, 'wb').write(bak)
    return d


def run(*a, script=PS1, cwd=None, stdin=None):
    r = subprocess.run(['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, *a], capture_output=True, text=True, cwd=cwd, input=stdin, creationflags=0x08000000)
    return r.returncode, (r.stdout + r.stderr).strip()[-260:]


def broken(name, body):
    p = os.path.join(T, name + '.ps1'); open(p, 'w', encoding='utf8', newline='').write(src.replace(SWAP, body)); return p


def normal():
    o = []; d = new('normal'); r = run('-Action', 'status', '-Bo3', d); o.append(('status says stock', r[0] == 0 and 'stock' in r[1], r))
    r = run('-Action', 'on', '-Bo3', d); o.append(('on: the known 8K file, stock kept, nothing left over', r[0] == 0 and sha(d + E) == BIG and sha(d + B) == STOCK and not left(d), r))
    r = run('-Action', 'on', '-Bo3', d); o.append(('on twice changes nothing', r[0] == 0 and 'Nothing' in r[1] and sha(d + E) == BIG, r))
    open(d + E, 'wb').write(stock); r = run('-Action', 'on', '-Bo3', d); o.append(('on again after Steam put stock back', r[0] == 0 and sha(d + E) == BIG and sha(d + B) == STOCK, r))
    r = run('-Action', 'off', '-Bo3', d); o.append(('off: exactly stock, backup gone', r[0] == 0 and sha(d + E) == STOCK and sha(d + B) == 'missing' and not left(d), r)); return o


def probes():
    o = []; d = new('probes'); r = run('-Action', 'on', '-Probes', '-Bo3', d); o.append(('8K + probes: the known file', r[0] == 0 and sha(d + E) == BOTH and sha(d + B) == STOCK, r))
    r = run('-Action', 'on', '-Bo3', d); o.append(('from both to 8K only, backup still stock', r[0] == 0 and sha(d + E) == BIG and sha(d + B) == STOCK and not left(d), r))
    r = run('-Action', 'on', '-Probes', '-Bo3', d); os.remove(d + B); r = run('-Action', 'off', '-Bo3', d); o.append(('off without a backup: stock is worked out', r[0] == 0 and sha(d + E) == STOCK and sha(d + B) == 'missing', r)); return o


def refuse():
    o = []; x = bytearray(stock); x[5000000] ^= 1; d = new('other', bytes(x)); h = sha(d + E); r = run('-Action', 'on', '-Bo3', d); o.append(('an unknown Radiant is left alone', r[0] == 3 and sha(d + E) == h and sha(d + B) == 'missing', r))
    d = new('short', stock[:1000]); r = run('-Action', 'on', '-Bo3', d); o.append(('a cut-off file is left alone', r[0] == 3 and os.path.getsize(d + E) == 1000, r))
    d = new('none', None); r = run('-Action', 'on', '-Bo3', d); o.append(('no Radiant is said', r[0] == 2, r))
    d = new('ro'); os.chmod(d + E, 0o444); r = run('-Action', 'on', '-Bo3', d); o.append(('read-only: asks for rights', r[0] == 4 and 'administrator' in r[1] and sha(d + E) == STOCK, r)); os.chmod(d + E, 0o666)
    k = ctypes.WinDLL('kernel32'); k.CreateFileW.restype = ctypes.c_void_p; d = new('locked'); h = k.CreateFileW(d + E, 0x80000000, 1 | 4, None, 3, 0, None)
    r = run('-Action', 'on', '-Bo3', d); k.CloseHandle(ctypes.c_void_p(h)); o.append(('Radiant open: says so, untouched', r[0] == 4 and 'open' in r[1] and sha(d + E) == STOCK and sha(d + B) == 'missing', r)); return o


def faults():
    o = []; d = new('f1'); r = run('-Action', 'on', '-Bo3', d, script=broken('gone', 'Remove-Item -LiteralPath $exe -Force; throw "simulated"')); o.append(('the swap fails and the file is gone: Radiant comes back', r[0] == 6 and sha(d + E) in (STOCK, BIG) and not left(d), r))
    d = new('f2'); r = run('-Action', 'on', '-Bo3', d, script=broken('early', 'throw "simulated"')); o.append(('the swap is refused: untouched', r[0] == 6 and sha(d + E) == STOCK and not left(d), r))
    d = new('f3', None, stock); r = run('-Action', 'off', '-Bo3', d); o.append(('Radiant missing: off brings it back', r[0] == 0 and sha(d + E) == STOCK, r)); return o


def finding():
    o = []; lib = os.path.join(T, 'lib two'); d = new(r'lib two\steamapps\common\Call of Duty Black Ops III'); st = os.path.join(T, 'steam'); os.makedirs(st + r'\steamapps')
    open(st + r'\steamapps\libraryfolders.vdf', 'w').write('"libraryfolders"\n{\n "0"\n {\n  "path"  "%s"\n }\n "1"\n {\n  "path"  "%s"\n }\n}\n' % (st.replace('\\', '\\\\'), lib.replace('\\', '\\\\')))
    r = run('-Action', 'on', '-Steam', st); o.append(('found in the second Steam library', r[0] == 0 and sha(d + E) == BIG, r))
    r = run('-Steam', st, stdin='3\n'); o.append(('menu: 3 = back to stock', r[0] == 0 and sha(d + E) == STOCK, r)); r = run('-Steam', st, stdin='\n'); o.append(('menu: Enter changes nothing', r[0] == 0 and 'Nothing was changed' in r[1] and sha(d + E) == STOCK, r))
    d = new('rel'); r = run('-Action', 'on', '-Bo3', 'rel', cwd=T); o.append(('a relative folder', r[0] == 0 and sha(d + E) == BIG, r)); d = new('slash'); r = run('-Action', 'on', '-Bo3', d + '\\'); o.append((r'a folder with \ at the end', r[0] == 0 and sha(d + E) == BIG, r)); return o


t = time.time(); ok = n = 0
with ThreadPoolExecutor(4) as ex:
    for g in ex.map(lambda f: f(), (normal, probes, refuse, faults, finding)):
        for name, c, x in g: n += 1; ok += bool(c); print('PASS' if c else 'FAIL', name, '' if c else x)
print('%d of %d, %.0f s' % (ok, n, time.time() - t)); shutil.rmtree(T, ignore_errors=True); sys.exit(ok != n)
