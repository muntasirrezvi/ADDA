"""Probe: can free Pollinations (no key) draw Viya-style luxe assets? Saves raw PNGs + timing."""
import os, sys, time, urllib.parse, urllib.request, json
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
P = {
  "frame_amethyst": "ornate round avatar frame for a mobile game, glossy purple amethyst ring with gold trim, purple and pink feathers, small jeweled crown on top, venetian mask at the bottom, sparkles, soft magical glow, empty transparent center, isolated on pure white background, high detail digital painting, game UI asset, centered, symmetrical",
  "gift_scepter": "golden angel scepter with big white feathered wings and a glowing turquoise orb, divine light rays, floating feathers, magic circle behind, luxury mobile game gift item, high detail digital painting, centered, isolated on black background",
  "gift_rose": "glowing crystal rose with diamond petals and blue light, luxury mobile game gift icon, high detail digital painting, sparkles, centered, isolated on black background",
  "frame_phoenix": "ornate round avatar frame, golden phoenix wings of fire wrapping a glossy gold ring, red rubies, flames and embers, magical glow, empty center, isolated on pure white background, high detail digital painting, mobile game UI asset, centered, symmetrical",
}
res = {}
for name, prompt in P.items():
  for model in ["flux"]:
    q = urllib.parse.urlencode({"width": 1024, "height": 1024, "model": model, "nologo": "true", "seed": 7, "private": "true"})
    url = f"https://image.pollinations.ai/prompt/{urllib.parse.quote(prompt)}?{q}"
    t = time.time()
    try:
      r = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "adda-art"}), timeout=240)
      data = r.read()
      open(f"{OUT}/{name}_{model}.jpg", "wb").write(data)
      res[f"{name}_{model}"] = {"ok": True, "bytes": len(data), "secs": round(time.time() - t, 1), "type": r.headers.get("content-type")}
    except Exception as e:
      res[f"{name}_{model}"] = {"ok": False, "err": str(e)[:300], "secs": round(time.time() - t, 1)}
    print(name, model, res[f"{name}_{model}"], flush=True)
    time.sleep(6)
json.dump(res, open(f"{OUT}/result.json", "w"), indent=1)
