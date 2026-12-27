-- Every price is the old round price minus .01 of its unit: 5M -> 4.99M, 17.5M -> 17.49M, 80K -> 79.99K, 1.2M -> 1.19M.
-- Coins up to 1,000 stay whole and end in 9 (99, 999).
create or replace function public._nine(n bigint) returns bigint language plpgsql immutable as $$
declare u bigint; h bigint; m bigint; step bigint := 100; v bigint; best bigint := null;
begin
  if n is null or n < 10 then return n; end if;
  u := case when n > 1000000000 then 1000000000 when n > 1000000 then 1000000 when n > 1000 then 1000 else 1 end;
  if u > 1 then
    h := u / 100; m := n / h;
    if n % h = 0 and m % 10 = 9 then return n; end if;
    if n % h = 0 and m % 10 = 0 then return n - h; end if;
    return (case when m % 10 = 0 then m - 1 else m / 10 * 10 + 9 end) * h;
  end if;
  if _ends_nine(n) then return n; end if;
  while step >= 1 loop
    v := ((n / step + 1) / 10) * 10 * step - step;
    if v > 0 and v <= n and _ends_nine(v) then
      if v >= n * 0.95 then return v; end if;
      best := greatest(coalesce(best, v), v);
    end if;
    step := step / 10;
  end loop;
  return coalesce(best, n);
end $$;

update public.app_settings set value = to_jsonb(x.v::bigint) from (values
  ('banner_gift_min',5990000), ('family_create_cost',9990000), ('lucky_jackpot_min',1990000), ('custom_min_coins',1990000), ('meme_premium_price',499990),
  ('meme_nowm_price',199990)) x(k, v) where key = x.k;

update public.fancy_ids set price_30 = x.v from (values
  ('888888',49990000), ('100',199990000), ('99',199990000), ('777777',39990000), ('666666',29990000),
  ('520520',19990000), ('999999',59990000), ('168168',14990000), ('10000',79990000), ('12345',29990000),
  ('55555',59990000), ('20202',19990000), ('88',499990000), ('707',199990000), ('121212',14990000),
  ('345345',9990000), ('111222',11990000), ('909090',17990000), ('123123',19990000), ('787878',14990000),
  ('7',199990000), ('8',199990000), ('1',199990000), ('9',199990000), ('10',199990000),
  ('2026',29990000), ('2020',29990000), ('1314',29990000), ('786',29990000), ('555',119990000),
  ('6666666',79990000), ('7860',29990000), ('8888',49990000), ('1111111',79990000), ('777',119990000),
  ('444',119990000), ('333',119990000), ('5555555',79990000), ('9999',49990000), ('3333333',79990000),
  ('1001',29990000), ('2222222',79990000), ('1971',29990000), ('9988',29990000), ('3333',49990000),
  ('4444444',79990000), ('7777',49990000), ('520',29990000), ('5555',49990000), ('1234',29990000),
  ('9999999',79990000), ('2580',29990000), ('1688',29990000), ('999',119990000), ('888',119990000),
  ('7777777',79990000), ('222',119990000), ('666',119990000), ('111',119990000), ('2222',49990000),
  ('4444',49990000), ('6666',49990000), ('8888888',79990000), ('5200',29990000), ('8899',29990000),
  ('1111',49990000), ('3636',29990000)) x(k, v) where fancy_ids.id::text = x.k;

update public.gifts set price = x.v from (values
  ('coffee',39990), ('kiss',99990), ('perfume',199990), ('teddy',399990), ('ring',999990),
  ('00001',9990000), ('car',3990000), ('falcon',9990000), ('yacht',19990000), ('throne',15990000),
  ('helicopter',29990000), ('castle',59990000), ('cruise',119990000), ('lucky_clover',3990), ('lucky_box',19990),
  ('lucky_star',99990), ('friend_cheers',39990), ('friend_band',199990), ('friend_trophy',1990000), ('friend_boombox',5990000),
  ('cp_letter',99990), ('cp_lock',599990), ('crown',99990), ('chocolate',119990), ('champagne',299990),
  ('handbag',599990), ('gold_bars',2990000), ('ferris',7990000), ('treasure',11990000), ('star_postman',79990),
  ('star_moon_box',78990), ('cp_rings',2990000), ('cp_swans',9990000), ('cp_cake',19990000), ('cp_castle',99990000),
  ('vip_crown',3990000), ('vip_sceptre',59990000), ('dolphin3d',5990000), ('whale3d',15990000), ('horse3d',39990000),
  ('trex3d',59990000), ('crown_shower',9990000), ('crystal_rose',1990000), ('heart_balloons',3990000), ('celestial_angel',9990000),
  ('angel_wings',2990000), ('pegasus',4990000), ('diamond_swan',3990000), ('peacock_throne',5990000), ('1',9990000),
  ('pink_heart_rocket',5990000), ('11',99990000), ('73',99990000), ('cupid_love',999990), ('pink_lips',199990),
  ('love_witch',2990000), ('vip_palace',199990000), ('star',9990), ('diamond',499990), ('vip_car',19990000),
  ('galaxy_rocket',299990000), ('rocket',999990), ('royal_carriage',9990000), ('love',4990), ('galaxy',2990000),
  ('mystery',19990), ('couple_hearts',19990), ('plus_orb',49990), ('plus_heart',499990), ('plus_castle',4990000),
  ('jet',39990000), ('palace',99990000), ('dragon',199990000), ('phoenix',399990000), ('snowflake',59990),
  ('moon',599990), ('firework',2990000), ('lipstick',59990), ('cake',159990)) x(k, v) where gifts.id::text = x.k;

update public.room_themes set price = x.v from (values
  ('palace',9990000), ('galaxy',15990000), ('sakura',15990000), ('love',19990000), ('aurora',23990000),
  ('neon',23990000), ('diamond',39990000), ('castle_night',29990000), ('sea_palace',29990000), ('sky_lounge',35990000),
  ('zodiac',39990000), ('ocean_reef',11990000), ('royal_hall',4990000), ('desert_night',5990000), ('neon_city',3990000)) x(k, v) where room_themes.id::text = x.k;

update public.store_items set price_30 = x.v from (values
  ('frame_golden_wing',10490000), ('frame_rose_ring',6990000), ('frame_sapphire_crown',8790000), ('pframe_inferno',22390000), ('pframe_celestial',25190000),
  ('pframe_imperial',27990000), ('pframe_dragon',33590000), ('ent_royal',69990000), ('ent_yacht',55990000), ('ent_rocket',83990000),
  ('frame_amethyst',30790000), ('pframe_amethyst_crown',41990000), ('frame_seraph',34990000), ('frame_sakura',27990000), ('frame_serpent',41990000),
  ('ent_tiger',48990000), ('frame_peacock',41990000), ('frame_rosequeen',34990000), ('ent_premium_3d',69990000), ('ent_special_vip',83990000),
  ('ent_gold',41990000), ('pcrown_tiara',25190000), ('pcrown_celestial',27990000), ('pcrown_dragon',30790000), ('pcrown_emperor',36390000),
  ('frame_diamond',13990000), ('ent_silver',10490000), ('ent_ruby',17490000), ('ent_black',27990000), ('ent_flame_car',13990000),
  ('pframe_gold_flame',10490000), ('ent_fox',20990000), ('ent_heli',31490000), ('ent_jet',41990000), ('ent_super_bike',17490000),
  ('ent_yellow_ferrari',27990000), ('crown_gold',6990000), ('crown_emerald',10490000), ('crown_silver',17490000), ('crown_onyx',20990000),
  ('crown_imperial',34990000), ('ent_red_dragon',13990000), ('ent_white_swan',13990000), ('frame_diamond_wings',17490000), ('frame_stardust',13990000),
  ('ent_sky_eagle',34990000), ('ent_golden_bike',20990000), ('frame_phoenix_flame',13990000), ('frame_black_dragon',17490000), ('frame_galaxy_amethyst',12290000),
  ('frame_neon_pulse',8790000), ('frame_frost_sapphire',6990000), ('frame_emerald_wreath',5290000), ('frame_rose_love',4390000), ('frame_arabian_gold',15790000),
  ('ent_p_supercar',52490000), ('ent_p_carriage',69990000), ('ent_p_jet',139990000), ('ent_p_yacht',104990000), ('ent_p_chopper',17490000),
  ('ent_p_pink',27990000), ('ent_p_balloon',17490000), ('ent_p_suv',34990000), ('frame_rich',17490000)) x(k, v) where store_items.id::text = x.k;

update public.store_items set price_7 = x.v from (values
  ('frame_golden_wing',2990000), ('frame_rose_ring',1990000), ('pframe_celestial',7190000), ('pframe_imperial',7990000), ('ent_royal',19990000),
  ('ent_yacht',15990000), ('ent_rocket',23990000), ('pframe_amethyst_crown',11990000), ('frame_seraph',9990000), ('frame_sakura',7990000),
  ('frame_serpent',11990000), ('ent_tiger',13990000), ('frame_peacock',11990000), ('frame_rosequeen',9990000), ('ent_premium_3d',19990000),
  ('ent_special_vip',23990000), ('ent_gold',11990000), ('pcrown_tiara',7190000), ('pcrown_celestial',7990000), ('pcrown_emperor',10390000),
  ('frame_royal',599990), ('frame_laurel',799990), ('frame_rose',999990), ('frame_diamond',3990000), ('ent_silver',2990000),
  ('ent_ruby',4990000), ('ent_black',7990000), ('ent_flame_car',3990000), ('pframe_gold_flame',2990000), ('ent_spark',999990),
  ('ent_fox',5990000), ('ent_heli',8990000), ('ent_jet',11990000), ('ent_super_bike',4990000), ('ent_yellow_ferrari',7990000),
  ('crown_gold',1990000), ('crown_emerald',2990000), ('crown_silver',4990000), ('crown_onyx',5990000), ('crown_imperial',9990000),
  ('ent_red_dragon',3990000), ('ent_white_swan',3990000), ('frame_diamond_wings',4990000), ('frame_stardust',3990000), ('ent_sky_eagle',9990000),
  ('ent_golden_bike',5990000), ('frame_phoenix_flame',3990000), ('frame_black_dragon',4990000), ('frame_frost_sapphire',1990000), ('frame_rose_love',1290000),
  ('ent_p_supercar',14990000), ('ent_p_carriage',19990000), ('ent_p_jet',39990000), ('ent_p_yacht',29990000), ('ent_p_chopper',4990000),
  ('ent_p_pink',7990000), ('ent_p_balloon',4990000), ('ent_p_suv',9990000), ('frame_rich',4990000)) x(k, v) where store_items.id::text = x.k;

update public.style_items set price_30 = x.v from (values
  ('mic_royal',34990000), ('bubble_king',20990000), ('float_crown',27990000), ('mic_phoenix',12590000), ('mic_galaxy',16790000),
  ('float_petals',6990000), ('float_bubbles',4890000), ('bubble_gold',6990000), ('bubble_love',5290000), ('bubble_ocean',8790000),
  ('bubble_neon',10490000), ('mic_crystal',27990000), ('mic_rose',13990000), ('mic_neon',10490000), ('mic_emerald',17490000)) x(k, v) where style_items.id::text = x.k;

update public.style_items set price_7 = x.v from (values
  ('mic_royal',9990000), ('bubble_king',5990000), ('float_crown',7990000), ('float_petals',1990000), ('bubble_gold',1990000),
  ('bubble_neon',2990000), ('mic_crystal',7990000), ('mic_rose',3990000), ('mic_neon',2990000), ('mic_emerald',4990000)) x(k, v) where style_items.id::text = x.k;
