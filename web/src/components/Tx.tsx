import { AnimatePresence, motion } from "motion/react";
import { createContext, useCallback, useContext, useState, type ReactNode } from "react";
import type { Abi, Address, Hash } from "viem";
import { ensureSepolia, explain, publicClient } from "../chain";
import { EXPLORER, short } from "../config";

export type Call = { label: string; address: Address; abi: Abi; functionName: string; args?: readonly unknown[] };
type Toast = { id: number; title: string; step: string; status: "wallet" | "pending" | "done" | "error"; hash?: Hash; detail?: string };

const Ctx = createContext<{ run: (title: string, account: Address, calls: Call[]) => Promise<boolean>; busy: boolean }>({
  run: async () => false,
  busy: false,
});
export const useTx = () => useContext(Ctx);

let seq = 0;

/// Every write goes through here: simulate (so a revert shows its reason BEFORE
/// the wallet opens), sign in MetaMask, wait for the receipt. Lesson 10 flow.
export function TxProvider({ children, onDone }: { children: ReactNode; onDone: () => void }) {
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [busy, setBusy] = useState(false);
  const patch = (id: number, p: Partial<Toast>) => setToasts((ts) => ts.map((t) => (t.id === id ? { ...t, ...p } : t)));
  const drop = (id: number, ms: number) => setTimeout(() => setToasts((ts) => ts.filter((t) => t.id !== id)), ms);

  const run = useCallback(
    async (title: string, account: Address, calls: Call[]) => {
      const id = ++seq;
      setBusy(true);
      setToasts((ts) => [...ts, { id, title, step: calls[0].label, status: "wallet" }]);
      try {
        const wallet = await ensureSepolia();
        for (const c of calls) {
          patch(id, { step: c.label, status: "wallet", hash: undefined });
          const { request } = await publicClient.simulateContract({ ...c, account } as any);
          const hash = await wallet.writeContract(request as any);
          patch(id, { status: "pending", hash });
          const receipt = await publicClient.waitForTransactionReceipt({ hash });
          if (receipt.status !== "success") throw new Error("The transaction reverted.");
        }
        patch(id, { status: "done", step: "Confirmed on Sepolia" });
        drop(id, 6000);
        onDone();
        return true;
      } catch (e) {
        patch(id, { status: "error", detail: explain(e) });
        drop(id, 9000);
        return false;
      } finally {
        setBusy(false);
      }
    },
    [onDone],
  );

  return (
    <Ctx.Provider value={{ run, busy }}>
      {children}
      <div className="toasts" aria-live="polite">
        <AnimatePresence>
          {toasts.map((t) => (
            <motion.div
              key={t.id}
              layout
              className={`toast ${t.status}`}
              initial={{ opacity: 0, y: 30, scale: 0.96 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, x: 60, transition: { duration: 0.25 } }}
              transition={{ type: "spring", stiffness: 300, damping: 26 }}
            >
              <b>{t.title}</b>
              <span>
                {t.status === "wallet" && `${t.step}: confirm in MetaMask…`}
                {t.status === "pending" && `${t.step}: waiting for a block…`}
                {t.status === "done" && t.step}
                {t.status === "error" && t.detail}
              </span>
              {t.hash && (
                <a href={`${EXPLORER}/tx/${t.hash}`} target="_blank" rel="noreferrer">
                  {short(t.hash)} ↗
                </a>
              )}
              {t.status === "pending" && (
                <motion.i className="toastbar" initial={{ scaleX: 0 }} animate={{ scaleX: 0.92 }} transition={{ duration: 12, ease: "easeOut" }} />
              )}
            </motion.div>
          ))}
        </AnimatePresence>
      </div>
    </Ctx.Provider>
  );
}
