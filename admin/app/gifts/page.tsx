"use client";
import Catalog from "@/components/Catalog";
import { Page } from "@/components/ui";

export default function Gifts() {
  return (
    <Page title="Gifts" sub="Prices are in coins. Tab decides where the gift shows: Lucky gifts can pay the sender up to ×500, Friend and CP gifts can only go to close friends or a CP, VIP gifts need active VIP premium.">
      <Catalog table="gifts" title="gift" cols={[
        { key: "icon_url", label: "Icon", type: "image", bucket: "gifts" },
        { key: "id", label: "ID", required: true, hint: "Short code, e.g. rose" },
        { key: "name", label: "Name", required: true },
        { key: "price", label: "Price (coins)", type: "number", required: true },
        { key: "tier", label: "Tier", type: "select", options: ["classic", "luxury", "exclusive", "event"] },
        { key: "category", label: "Tab", type: "select", options: ["gift", "lucky", "friend", "cp", "vip", "country"] },
        { key: "min_vip", label: "Needs VIP level", type: "number", hint: "Only for the VIP tab. 0 = any VIP" },
        { key: "animation_url", label: "Full-screen animation (SVGA, Lottie JSON, WebP or MP4)", type: "file", bucket: "gifts", accept: ".svga,.json,.webp,.gif,.mp4,application/json,image/*,video/mp4", list: false },
        { key: "starts_at", label: "Available from", type: "datetime", list: false },
        { key: "ends_at", label: "Available until", type: "datetime" },
        { key: "sort", label: "Order", type: "number" },
        { key: "active", label: "Active", type: "bool" },
      ]} />
    </Page>
  );
}
