import bag from "@/assets/bag.webp";
import calendar from "@/assets/calendar.webp";
import cash from "@/assets/cash.webp";
import check from "@/assets/check.webp";
import chest from "@/assets/chest.webp";
import coin from "@/assets/coin.webp";
import coinstack from "@/assets/coinstack.webp";
import controller from "@/assets/controller.webp";
import crown from "@/assets/crown.webp";
import crystal from "@/assets/crystal.webp";
import galaxy from "@/assets/galaxy.webp";
import gems from "@/assets/gems.webp";
import giftbox from "@/assets/giftbox.webp";
import handshake from "@/assets/handshake.webp";
import headset from "@/assets/headset.webp";
import jcrown from "@/assets/jcrown.webp";
import medal from "@/assets/medal.webp";
import megaphone from "@/assets/megaphone.webp";
import mic from "@/assets/mic.webp";
import receipt from "@/assets/receipt.webp";
import rocket from "@/assets/rocket.webp";
import shieldfam from "@/assets/shieldfam.webp";
import swords from "@/assets/swords.webp";
import trophy from "@/assets/trophy.webp";
import wallet from "@/assets/wallet.webp";
import warn from "@/assets/warn.webp";

export const ICONS: Record<string, string> = {
  "/": trophy.src,
  "/users/": medal.src,
  "/rooms/": mic.src,
  "/homepage/": bag.src,
  "/templates/": galaxy.src,
  "/reports/": swords.src,
  "/topups/": coinstack.src,
  "/agents/": handshake.src,
  "/payments/": cash.src,
  "/ledger/": receipt.src,
  "/payouts/": wallet.src,
  "/money/": chest.src,
  "/approvals/": check.src,
  "/transfers/": coin.src,
  "/staff/": shieldfam.src,
  "/bd/": crown.src,
  "/gifts/": giftbox.src,
  "/shop/": jcrown.src,
  "/packs/": gems.src,
  "/broadcast/": megaphone.src,
  "/music/": headset.src,
  "/reels/": controller.src,
  "/hosts/": mic.src,
  "/host-salary/": calendar.src,
  "/salary/": calendar.src,
  "/referrals/": handshake.src,
  "/levels/": rocket.src,
  "/game-income/": controller.src,
  "/settings/": crystal.src,
  "/audit/": receipt.src,
  "/verifications/": check.src,
  "/flags/": warn.src,
};
