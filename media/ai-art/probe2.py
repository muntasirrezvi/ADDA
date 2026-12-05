"""Which free Pollinations calls still work without a key?"""
import os, sys, time, urllib.parse, urllib.request
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
p = urllib.parse.quote("golden angel scepter with white feathered wings, glowing turquoise orb, digital painting")
tests = {
  "plain": f"https://image.pollinations.ai/prompt/{p}",
  "w512": f"https://image.pollinations.ai/prompt/{p}?width=512&height=512",
  "flux512_seed": f"https://image.pollinations.ai/prompt/{p}?width=512&height=512&model=flux&seed=3",
  "nologo": f"https://image.pollinations.ai/prompt/{p}?width=512&height=512&nologo=true",
  "turbo": f"https://image.pollinations.ai/prompt/{p}?width=512&height=512&model=turbo",
  "gen_anon": f"https://gen.pollinations.ai/image/{p}?width=512&height=512&model=flux",
}
for k, u in tests.items():
  t = time.time()
  try:
    r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"}), timeout=180)
    d = r.read(); open(f"{OUT}/{k}.jpg", "wb").write(d)
    print(k, "OK", len(d), r.headers.get("content-type"), round(time.time()-t,1), flush=True)
  except urllib.error.HTTPError as e:
    print(k, "HTTP", e.code, e.read()[:200], flush=True)
  except Exception as e:
    print(k, "ERR", str(e)[:200], flush=True)
  time.sleep(8)
