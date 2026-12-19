import type { Address } from "viem";

// Which building to show. `?escrow=0x...` in the URL switches buildings
// without rebuilding the site (one deploy per demo building).
const params = new URLSearchParams(window.location.search);
export const ESCROW = (params.get("escrow") ??
  import.meta.env.VITE_ESCROW ??
  "0x82fa79060cB8c85DF883BE214124B844Be131Eef") as Address;

// A big "Building A / B" label for Demo Day, so two buildings that look alike
// can't be mixed up on stage. `?building=A` sets it; known addresses get one anyway.
const KNOWN: Record<string, string> = { "0x59e54280c8c2fcf67546a957695f2b9c38e1fc81": "B" };
const NOTES: Record<string, string> = { A: "Veto demo", B: "Refund demo" };
const letter = (params.get("building") ?? KNOWN[ESCROW.toLowerCase()] ?? "").trim().toUpperCase().slice(0, 1);
export const BUILDING = /^[A-Z]$/.test(letter) ? { id: letter, note: NOTES[letter] ?? "" } : null;

// `?rpc=http://127.0.0.1:8545` points the page at a local anvil chain (Lesson 4).
export const RPC: string = params.get("rpc") ?? import.meta.env.VITE_RPC ?? "https://ethereum-sepolia-rpc.publicnode.com";
export const EXPLORER = "https://sepolia.etherscan.io";

export type Role = "developer" | "inspector" | "buyer";

// The demo accounts. Public addresses only.
export const PEOPLE: Record<string, { name: string; role: Role }> = {
  "0x48ed9f4005252df946d682b3e5529b2b87cc9ece": { name: "Developer", role: "developer" },
  "0x0a1c10484feba085fe1af31999b3b8572c69706c": { name: "Inspector", role: "inspector" },
  "0x77d8d8fd751238f57229eec888ca048be4f6741b": { name: "Oto", role: "buyer" },
  "0x14d58257b45fac8c0d57faec1d7461258b0807c4": { name: "Avto", role: "buyer" },
  "0x1f3a97f76617f5b6897e35b3153e8db5c8a70452": { name: "Kato", role: "buyer" },
};

export function nameOf(a?: string) {
  if (!a) return "";
  return PEOPLE[a.toLowerCase()]?.name ?? short(a);
}

export function short(a: string) {
  return `${a.slice(0, 6)}…${a.slice(-4)}`;
}

export const STAGES = [
  { name: "Foundation", ka: "საძირკველი" },
  { name: "Frame", ka: "კარკასი" },
  { name: "Roof & facade", ka: "სახურავი და ფასადი" },
  { name: "Keys", ka: "გასაღებები" },
];

// Sample listing details for the demo building (not on-chain).
export const UNITS = [
  { label: "Apt 1", detail: "2 rooms · 58 m² · floor 2" },
  { label: "Apt 2", detail: "2 rooms · 64 m² · floor 3" },
  { label: "Apt 3", detail: "3 rooms · 78 m² · floor 4" },
  { label: "Apt 4", detail: "1 room · 46 m² · floor 5" },
];

// A fictional demo building (no real developer or project).
export const PROJECT = { name: "Demo block, Saburtalo", ka: "სადემონსტრაციო კორპუსი" };
