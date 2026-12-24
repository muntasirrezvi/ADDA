#!/usr/bin/env python3
"""Copy the free games (Ludo, Carrom, Card 29, Rang Cards, Hazari) out of the approved
prototype into app/assets/web, so the app shows exactly the same screens. They are
played against the computer on the phone: no coins, no network.
usage: build_web_games.py <prototype dir>"""
import os, re, shutil, sys

src = sys.argv[1]
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'app')
out = os.path.join(root, 'assets', 'web')
shutil.rmtree(out, ignore_errors=True)
os.makedirs(os.path.join(out, 'g'))
os.makedirs(os.path.join(out, 'f'))

html = open(os.path.join(src, 'index.html'), encoding='utf-8').read()

# the prototype's own note
html = re.sub(r'<div[^>]*>Sample content</div>', '', html)

# nothing is loaded from the internet
html = re.sub(r'<link[^>]+fonts\.(googleapis|gstatic)\.com[^>]*>', '', html)
html = re.sub(r'<script src="https://[^"]+"></script>', '', html)

faces = ''
for f in sorted(os.listdir(os.path.join(root, 'assets', 'fonts'))):
    m = re.match(r'(Cinzel|Jost)', f)
    if not m:
        continue
    shutil.copy(os.path.join(root, 'assets', 'fonts', f), os.path.join(out, 'f', f))
    w = re.search(r'(\d{3})', f)
    faces += "@font-face{font-family:'%s';src:url('f/%s');font-weight:%s}" % (m.group(1), f, w.group(1) if w else '400 900')
html = html.replace('<style>', '<style>' + faces, 1)

# this page only ever shows the one game it was opened for
guard = "const go=(to,back)=>{"
assert html.count(guard) == 1
html = html.replace(guard, guard + "if(window.ADDA&&to!==window.ADDA){window.AddaApp&&AddaApp.postMessage('exit');return}")

# the way in, placed where the games' own functions can be reached
hook = "window.zhFree=()=>{"
assert html.count(hook) == 1
html = html.replace(hook, """window.addaPlay=k=>{tgMode='ai';window.ADDA=null;go(k);window.ADDA=k;
 ({ludo:()=>luStart(),carrom:()=>crStart(),c29:()=>c9Start(true),rang:()=>rcStart(),hazari:()=>hzStart(true)})[k]()};
""" + hook)
# Carrom: fixes and easier controls on top of the prototype's game
here = os.path.dirname(os.path.abspath(__file__))
html += '<style>#crGo{display:none;flex:none;height:34px;padding:0 16px;border:0;border-radius:17px;font:800 13px Jost,sans-serif;letter-spacing:.6px;background:var(--gg);color:#231604;box-shadow:0 0 14px -2px #ffd666}#crGo.on{display:block}.cr9 .cr_pwb{height:16px;border-radius:9px;touch-action:none;cursor:pointer}</style>'
plus = open(os.path.join(here, 'carrom_plus.js'), encoding='utf-8').read()
plus += '\n' + open(os.path.join(here, 'rang_online.js'), encoding='utf-8').read()
# at the very end of the prototype's script block: after the game, and able to replace its functions
end = list(re.finditer(r'\n\}\s*</script>', html))
assert end, 'end of the prototype script not found'
at = end[-1].start()
html = html[:at] + '\n' + plus + html[at:]
# none of the prototype's pop-ups belong here
html += '<style>#wel,#tm4{display:none!important}</style>'
open(os.path.join(out, 'index.html'), 'w', encoding='utf-8').write(html)
for f in os.listdir(os.path.join(src, 'g')):
    shutil.copy(os.path.join(src, 'g', f), os.path.join(out, 'g', f))
print('ok', len(html))
