import { useCallback, useEffect, useState } from "react";
import { getAddress, type Address } from "viem";
import { ensureSepolia } from "./chain";

/// The connected MetaMask account. Follows account switches live, so the demo
/// can hop between Oto, Avto, Kato, the inspector and the developer.
export function useWallet() {
  const [account, setAccount] = useState<Address>();
  const [connecting, setConnecting] = useState(false);

  useEffect(() => {
    const eth = window.ethereum;
    if (!eth) return;
    eth.request({ method: "eth_accounts" }).then((a: any) => a?.[0] && setAccount(getAddress(a[0])));
    const onChange = (a: any) => setAccount(a?.[0] ? getAddress(a[0]) : undefined);
    eth.on?.("accountsChanged", onChange);
    return () => eth.removeListener?.("accountsChanged", onChange);
  }, []);

  const connect = useCallback(async () => {
    setConnecting(true);
    try {
      const wallet = await ensureSepolia();
      const [a] = await wallet.requestAddresses();
      setAccount(a);
    } finally {
      setConnecting(false);
    }
  }, []);

  return { account, connect, connecting, hasWallet: typeof window !== "undefined" && !!window.ethereum };
}
