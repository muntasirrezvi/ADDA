"""Prompts for every store frame/crown and gift (Cloudflare FLUX.2 klein). Prints SQL that queues them in art_jobs."""
FRAME = ("Luxury mobile game avatar frame: {d}. A perfect circular ring with an empty round hole in the middle, "
         "the hole is plain black and fills about two thirds of the width, the decorations sit around the ring and reach outward. "
         "Centered, symmetrical, front view, isolated on solid pure black background, ultra detailed glossy premium 3D digital painting, "
         "soft magical glow, sparkles, high-end game UI asset, no text, no people, no face inside")
CROWN = ("{d}, a single crown object, front three-quarter view, ultra detailed glossy premium 3D digital painting, "
         "polished metal and sparkling gems, soft rim light, luxury mobile game item, centered, isolated on solid pure black background, no text, no people")
GIFT = ("{d}, ultra detailed glossy premium 3D digital painting, luxury mobile game gift item, rich materials, soft magical glow and sparkles, "
        "centered, full object visible, isolated on solid pure black background, no text, no people, no logo")

FRAMES = {
  "frame_angel": "white angel wings and a golden halo around a gold and pearl ring, soft heavenly light, white feathers",
  "frame_diamond": "a ring of brilliant cut diamonds set in platinum, crystal spikes radiating outward, icy white sparkle",
  "frame_fire": "a gold ring wrapped in roaring orange phoenix fire, burning feathers and embers flying outward",
  "frame_galaxy": "a cosmic ring of deep blue and purple nebula, orbiting tiny planets and stars, glowing stardust",
  "frame_ice": "a frozen crystal ring of clear blue ice shards and snowflakes, frosty mist, cold blue glow",
  "frame_laurel": "a golden laurel wreath with emerald green leaves and small emerald gems, elegant gold ribbon at the bottom",
  "frame_rose": "a gold ring covered with lush red and pink roses, rose petals and green leaves, romantic pink glow",
  "frame_royal": "a royal gold ring set with rubies, sapphires and emeralds, a small jeweled crown on top, red velvet accents",
  "pframe_celestial": "a celestial silver and gold ring with a crescent moon and glowing stars, orbiting light trails, blue and gold starlight",
  "pframe_dragon": "a golden eastern dragon coiled around the ring, scales glinting, holding a glowing red pearl, golden clouds",
  "pframe_gold_flame": "a heavy gold VIP ring wrapped in golden flames, a red ruby at the bottom, golden sparks flying",
  "pframe_imperial": "an imperial gold ring with big golden wings on both sides, a ruby crown on top and a gold shield at the bottom",
  "pframe_inferno": "a dark gold ring with huge burning red and orange demon fire wings spreading out on both sides, lava glow",
  "frame_amethyst": "a glossy purple amethyst ring with gold filigree, lush violet feathers on both sides, a jeweled pink-gold crown on top, a masquerade mask at the bottom",
}
CROWNS = {
  "crown_emerald": "a gold royal crown with green velvet and large emerald gems",
  "crown_gold": "a classic solid gold royal crown with rubies and pearls",
  "crown_imperial": "a tall imperial crown with purple velvet, gold arches, a cross on top and many jewels",
  "crown_onyx": "a dark black onyx and gunmetal crown with sharp spikes and a glowing red gem",
  "crown_rose": "a rose gold crown decorated with pink roses and pink diamonds",
  "crown_silver": "a platinum crown completely covered in brilliant diamonds",
  "pcrown_celestial": "a celestial crown of silver and gold with a crescent moon and glowing star gems, blue starlight",
  "pcrown_dragon": "a golden crown shaped like two dragons facing each other, red pearl in the middle",
  "pcrown_emperor": "a massive emperor crown of gold with red velvet, a big sapphire, ermine trim and many jewels",
  "pcrown_tiara": "an elegant diamond tiara with a large pear shaped blue diamond in the center",
}
GIFTS = {
  "briefcase": "a luxury black leather CEO briefcase with gold clasps, slightly open with gold coins and banknotes glowing inside",
  "cake": "a three tier pink and white party cake with candles, sprinkles and frosting",
  "car": "a sleek red supercar hypercar, three-quarter front view, glossy paint, no brand logo",
  "castle": "a magical fairy tale castle with pink and lilac towers and glowing windows on a small cloud",
  "champagne": "a gold champagne bottle with two crystal flutes, bubbles and golden sparkles",
  "chocolate": "a heart shaped box of luxury chocolates with a red rose on top",
  "coffee": "a steaming cup of karak chai tea in an ornate gold and white cup on a saucer",
  "cp_cake": "a tall white wedding cake with roses, pearls and two hearts on top",
  "cp_castle": "a romantic pink castle shaped with hearts, glowing windows, floating hearts",
  "cp_letter": "a love letter envelope with a red wax heart seal, rose petals and floating hearts",
  "cp_lock": "a golden heart shaped love padlock with a small key, glowing pink",
  "cp_rings": "two interlocked gold wedding rings with diamonds on a red velvet heart cushion",
  "cp_swans": "two white swans facing each other forming a heart, on a calm glowing pond with petals",
  "crown": "a magnificent gold royal crown with red velvet and big rubies",
  "crown_shower": "a shower of small golden crowns falling with golden sparkles",
  "cruise": "a huge white royal cruise ship with lights at sea",
  "crystal_rose": "a glowing crystal rose made of blue diamond petals inside a glass dome, blue light",
  "diamond": "a huge brilliant cut blue diamond glowing on a velvet stand",
  "dolphin3d": "a happy blue dolphin jumping out of a splash of sparkling water",
  "dragon": "a majestic green jade eastern dragon with golden horns, coiled, glowing",
  "falcon": "a golden falcon with spread wings, polished gold feathers, ruby eyes",
  "ferris": "a colorful glowing ferris wheel with lights at night",
  "firework": "a big colorful firework burst with golden sparks",
  "friend_band": "a colorful braided friendship bracelet with small charms and hearts",
  "friend_boombox": "a retro gold party boombox with glowing speakers and music notes",
  "friend_cheers": "two frosty glasses of golden drink clinking together with splashes",
  "friend_trophy": "a shiny gold best friend trophy cup with a star on top",
  "galaxy_rocket": "a white and gold space rocket launching with blue flames and stars",
  "gold_bars": "a stack of shiny gold bars with gold coins",
  "handbag": "a luxury pink quilted designer handbag with a gold chain, no brand logo",
  "heart_balloons": "a bunch of red and pink heart shaped balloons with ribbons",
  "helicopter": "a sleek black and gold luxury helicopter, three-quarter view",
  "horse3d": "a majestic white horse with a flowing mane, standing proud, golden bridle",
  "jet": "a white private jet with gold stripes flying, three-quarter view",
  "kiss": "glossy red lips kiss mark with small floating hearts",
  "lipstick": "a luxury gold lipstick tube with red lipstick, open cap beside it",
  "lucky_box": "a magical red and gold lucky gift box with a gold ribbon, light bursting out",
  "lucky_clover": "a glowing green four leaf clover with gold edges and sparkles",
  "lucky_coin": "a big shiny gold lucky coin with a clover engraved, spinning, sparkles",
  "lucky_star": "a shining golden star with gems and sparkles",
  "moon": "a glowing golden crescent moon with a small star, soft night glow",
  "palace": "a grand white and gold palace with domes and fountains",
  "perfume": "an ornate crystal oud perfume bottle with gold cap and amber liquid",
  "phoenix": "a fiery phoenix bird with spread wings of flame, glowing embers",
  "ring": "a platinum diamond engagement ring with a big brilliant diamond, sparkling",
  "rose": "a single perfect red rose with dew drops",
  "snowflake": "a big glowing crystal snowflake made of ice and diamonds",
  "teddy": "a cute soft brown teddy bear holding a red heart, red bow tie",
  "throne": "a royal red velvet throne with a gold frame and jewels",
  "treasure": "an open treasure chest overflowing with gold coins, jewels and pearls, golden light",
  "trex3d": "a fierce green t-rex dinosaur roaring, detailed scales",
  "vip_car": "a matte black and gold luxury hypercar with gold rims, three-quarter view, no brand logo",
  "vip_crown": "a VIP emperor crown of gold with purple velvet and huge diamonds, golden light rays",
  "vip_palace": "a magnificent golden palace with towers on clouds, golden light rays",
  "vip_sceptre": "a golden royal sceptre with white angel wings and a glowing turquoise orb, golden light rays",
  "watch": "a luxury gold wristwatch with diamonds on the bezel, no brand logo",
  "whale3d": "a giant blue whale swimming through the sky among clouds and stars",
  "yacht": "a big white luxury yacht on blue water, three-quarter view",
}

def sql():
  rows = []
  for k, d in FRAMES.items(): rows.append((k, FRAME.format(d=d)))
  for k, d in CROWNS.items(): rows.append((k, CROWN.format(d=d)))
  for k, d in GIFTS.items(): rows.append((k, GIFT.format(d=d[0].upper() + d[1:])))
  vals = ",\n".join(f"('{k}', '{p.replace(chr(39), chr(39)*2)}', 'flux-2-klein', 21)" for k, p in rows)
  return f"insert into art_jobs(name, prompt, model, seed) values\n{vals};"

if __name__ == "__main__":
  print(sql())
