import { useCallback, useEffect, useRef, useState } from "react";
import type { Address, Hash } from "viem";
import { escrowAbi, tokenAbi } from "./abi";
import { publicClient } from "./chain";
import { ESCROW } from "./config";

export const STATE = ["Selling", "Building", "Completed", "Failed"] as const;
export const STAGE_STATUS = ["Pending", "UnderReview", "Released"] as const;

export type Stage = {
  bps: number;
  deadline: number;
  reviewEnds: number;
  round: number;
  status: number;
  reportHash: Hash;
  objections: bigint;
};

export type Unit = { id: number; price: bigint; buyer: Address };

export type Me = {
  address: Address;
  deposit: bigint;
  refunded: boolean;
  balance: bigint;
  allowance: bigint;
  objected: boolean;
  refund: bigint;
};

export type Project = {
  token: Address;
  nft: Address;
  developer: Address;
  inspector: Address;
  goal: bigint;
  salesDeadline: number;
  reviewPeriod: number;
  state: number;
  currentStage: number;
  unitsSold: number;
  totalDeposits: bigint;
  released: bigint;
  withdrawn: bigint;
  refundPool: bigint;
  refundedTotal: bigint;
  symbol: string;
  decimals: number;
  stages: Stage[];
  units: Unit[];
  me?: Me;
};

export type Activity = {
  key: string;
  name: string;
  args: Record<string, any>;
  block: bigint;
  tx: Hash;
  time?: number;
};

const escrow = { address: ESCROW, abi: escrowAbi } as const;
const SCALARS = [
  "token", "nft", "developer", "inspector", "goal", "salesDeadline", "reviewPeriod", "state",
  "currentStage", "unitsSold", "totalDeposits", "released", "withdrawn", "refundPool",
  "refundedTotal", "unitCount", "stageCount",
] as const;

/// Parallel reads. The http transport batches them into one JSON-RPC request,
/// so this needs no Multicall3 contract (works on anvil too).
async function readAll(calls: any[]): Promise<any[]> {
  return Promise.all(calls.map((c) => publicClient.readContract(c)));
}

async function load(account?: Address): Promise<Project> {
  const r = await readAll(SCALARS.map((functionName) => ({ ...escrow, functionName })));
  const v = Object.fromEntries(SCALARS.map((k, i) => [k, r[i]])) as any;
  const unitCount = Number(v.unitCount);
  const stageCount = Number(v.stageCount);
  const stage = v.state as number;
  const current = Number(v.currentStage);

  const token = { address: v.token as Address, abi: tokenAbi } as const;
  const calls: any[] = [
    { ...token, functionName: "symbol" },
    { ...token, functionName: "decimals" },
  ];
  for (let i = 0; i < stageCount; i++) calls.push({ ...escrow, functionName: "stage", args: [BigInt(i)] });
  for (let i = 0; i < unitCount; i++) {
    calls.push({ ...escrow, functionName: "priceOf", args: [BigInt(i)] });
    calls.push({ ...escrow, functionName: "buyerOf", args: [BigInt(i)] });
  }
  const r2 = await readAll(calls);
  const stages: Stage[] = r2.slice(2, 2 + stageCount).map((s: any) => ({
    bps: Number(s.bps),
    deadline: Number(s.deadline),
    reviewEnds: Number(s.reviewEnds),
    round: Number(s.round),
    status: Number(s.status),
    reportHash: s.reportHash,
    objections: s.objections,
  }));
  const units: Unit[] = [];
  for (let i = 0; i < unitCount; i++) {
    units.push({ id: i, price: r2[2 + stageCount + i * 2], buyer: r2[3 + stageCount + i * 2] });
  }

  let me: Me | undefined;
  if (account) {
    const round = stages[current]?.round ?? 0;
    const r3 = await readAll([
        { ...escrow, functionName: "deposits", args: [account] },
        { ...escrow, functionName: "refunded", args: [account] },
        { ...token, functionName: "balanceOf", args: [account] },
        { ...token, functionName: "allowance", args: [account, ESCROW] },
        { ...escrow, functionName: "hasObjected", args: [BigInt(current), round, account] },
        { ...escrow, functionName: "refundOf", args: [account] },
    ]);
    me = { address: account, deposit: r3[0], refunded: r3[1], balance: r3[2], allowance: r3[3], objected: r3[4], refund: r3[5] };
  }

  return {
    token: v.token, nft: v.nft, developer: v.developer, inspector: v.inspector,
    goal: v.goal, salesDeadline: Number(v.salesDeadline), reviewPeriod: Number(v.reviewPeriod),
    state: stage, currentStage: current, unitsSold: Number(v.unitsSold),
    totalDeposits: v.totalDeposits, released: v.released, withdrawn: v.withdrawn,
    refundPool: v.refundPool, refundedTotal: v.refundedTotal,
    symbol: r2[0], decimals: Number(r2[1]), stages, units, me,
  };
}

function toActivity(log: any, time?: number): Activity {
  return {
    key: `${log.transactionHash}-${log.logIndex}`,
    name: log.eventName,
    args: log.args ?? {},
    block: log.blockNumber,
    tx: log.transactionHash,
    time,
  };
}

/// Reads the whole building from the chain and keeps it fresh:
/// Lesson 10 `watchContractEvent` pushes new events; a slow poll covers the rest.
export function useProject(account?: Address) {
  const [project, setProject] = useState<Project>();
  const [error, setError] = useState<string>();
  const [activity, setActivity] = useState<Activity[]>([]);
  const accountRef = useRef(account);
  accountRef.current = account;

  const refresh = useCallback(async () => {
    try {
      setProject(await load(accountRef.current));
      setError(undefined);
    } catch (e) {
      setError(e instanceof Error ? e.message.split("\n")[0] : String(e));
    }
  }, []);

  useEffect(() => {
    refresh();
  }, [account, refresh]);

  useEffect(() => {
    const id = setInterval(refresh, 8_000);
    return () => clearInterval(id);
  }, [refresh]);

  // History (last ~16h of blocks), with timestamps for the newest entries.
  useEffect(() => {
    let dead = false;
    (async () => {
      try {
        const latest = await publicClient.getBlockNumber();
        const logs = await publicClient.getContractEvents({ ...escrow, fromBlock: latest > 5000n ? latest - 5000n : 0n });
        const recent = logs.slice(-30);
        const blocks = [...new Set(recent.map((l) => l.blockNumber))];
        const times = new Map<bigint, number>();
        await Promise.all(
          blocks.map(async (b) => times.set(b, Number((await publicClient.getBlock({ blockNumber: b })).timestamp))),
        );
        if (!dead) setActivity(recent.map((l) => toActivity(l, times.get(l.blockNumber))).reverse());
      } catch {
        /* history is optional */
      }
    })();
    return () => {
      dead = true;
    };
  }, []);

  useEffect(() => {
    return publicClient.watchContractEvent({
      ...escrow,
      poll: true,
      onLogs: (logs) => {
        const now = Math.floor(Date.now() / 1000);
        setActivity((prev) => {
          const seen = new Set(prev.map((a) => a.key));
          const fresh = logs.map((l) => toActivity(l, now)).filter((a) => !seen.has(a.key)).reverse();
          return [...fresh, ...prev].slice(0, 40);
        });
        refresh();
      },
    });
  }, [refresh]);

  return { project, error, activity, refresh };
}

/// Seconds since epoch, ticking every second (for countdowns).
export function useNow() {
  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000));
  useEffect(() => {
    const id = setInterval(() => setNow(Math.floor(Date.now() / 1000)), 1000);
    return () => clearInterval(id);
  }, []);
  return now;
}

export function countdown(seconds: number) {
  if (seconds <= 0) return "now";
  const d = Math.floor(seconds / 86400);
  const h = Math.floor((seconds % 86400) / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  const s = seconds % 60;
  if (d > 0) return `${d}d ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  return m > 0 ? `${m}m ${String(s).padStart(2, "0")}s` : `${s}s`;
}
