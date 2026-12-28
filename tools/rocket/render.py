"""Draws the Room Rocket launch videos from scene.html.
   python3 tools/rocket/render.py [still] [level ...]   (needs Chrome, playwright, ffmpeg)"""
import asyncio, base64, os, subprocess, sys
from playwright.async_api import async_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'app', 'assets', 'rocket')

async def one(b, l, still):
    pg = await b.new_page(viewport={'width': 720, 'height': 1440}); errs = []
    pg.on('pageerror', lambda e: errs.append(str(e)))
    await pg.goto(f'file://{HERE}/scene.html?l={l}')
    await pg.evaluate("document.fonts.load('40px J')"); await pg.wait_for_timeout(1200)
    if errs: sys.exit(f'level {l}: {errs}')
    async def jpg(t): return base64.b64decode((await pg.evaluate(f'frame({t})')).split(',')[1])
    if still:
        for i, t in enumerate([.8, 3.4, 5.6, 7.4, 8.4]):
            open(f'/tmp/st{l}_{i}.jpg', 'wb').write(await jpg(t))
    else:
        ff = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', '24', '-i', '-', '-c:v', 'libx264',
                               '-profile:v', 'main', '-crf', '25', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', f'{OUT}/launch{l}.mp4'], stdin=subprocess.PIPE)
        for i in range(int(9.6 * 24)): ff.stdin.write(await jpg(i / 24))
        ff.stdin.close(); ff.wait()
    if errs: sys.exit(f'level {l}: {errs}')
    await pg.close(); print('level', l, 'done', flush=True)

async def main():
    args = sys.argv[1:]; still = 'still' in args
    levels = [int(a) for a in args if a.isdigit()] or [1, 2, 3, 4, 5]
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--allow-file-access-from-files', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
        for l in levels: await one(b, l, still)
        await b.close()
asyncio.run(main())
