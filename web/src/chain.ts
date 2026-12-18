import { BaseError, ContractFunctionRevertedError, createPublicClient, createWalletClient, custom, formatUnits, http, UserRejectedRequestError } from "viem";
import { sepolia } from "viem/chains";
import "viem/window";
import { RPC } from "./config";

// Lesson 10: a PUBLIC client reads (free, no wallet)...
export const publicClient = createPublicClient({
  chain: sepolia,
  transport: http(RPC, { batch: true }),
  pollingInterval: 4_000,
});

// ...and a WALLET client signs, through MetaMask.
export function walletClient() {
  if (!window.ethereum) throw new Error("No wallet found. Install MetaMask.");
  return createWalletClient({ chain: sepolia, transport: custom(window.ethereum) });
}

export async function ensureSepolia() {
  const wallet = walletClient();
  if ((await wallet.getChainId()) !== sepolia.id) await wallet.switchChain({ id: sepolia.id });
  return wallet;
}

export function money(v: bigint, decimals = 18) {
  const n = Number(formatUnits(v, decimals));
  return n.toLocaleString("en-US", { maximumFractionDigits: n < 100 ? 2 : 0 });
}

// Custom errors from the contract, in plain words.
const ERRORS: Record<string, string> = {
  UnitTaken: "Someone already reserved this apartment.",
  SalesClosed: "The sale is closed.",
  SalesStillOpen: "The sale is still open.",
  PartyCannotBuy: "The developer and the inspector can't buy apartments.",
  NotInspector: "Only the inspector can approve a stage.",
  NotDeveloper: "Only the developer can withdraw.",
  NotABuyer: "Only buyers with a deposit can do this.",
  EmptyReport: "Write the inspection report first.",
  StageNotPending: "This stage is already under review or released.",
  StageNotUnderReview: "Nothing is under review right now.",
  StageDeadlinePassed: "Too late: this stage's deadline has passed.",
  ReviewOpen: "The objection window is still open.",
  ReviewClosed: "The objection window has closed.",
  AlreadyObjected: "You already objected in this round.",
  CannotFailYet: "The deadline hasn't passed, or a stage is under review.",
  AlreadyRefunded: "You already took your refund.",
  NothingToWithdraw: "Nothing new to withdraw.",
  WrongState: "Not possible in the project's current phase.",
  ReentrancyGuardReentrantCall: "Blocked by the re-entrancy guard.",
  ERC20InsufficientBalance: "Not enough tGEL. Use the faucet first.",
  ERC20InsufficientAllowance: "The escrow isn't approved to take your tGEL yet.",
};

export function explain(err: unknown): string {
  if (err instanceof BaseError) {
    if (err.walk((e) => e instanceof UserRejectedRequestError)) return "You cancelled in the wallet.";
    const revert = err.walk((e) => e instanceof ContractFunctionRevertedError) as ContractFunctionRevertedError | null;
    const name = revert?.data?.errorName;
    if (name) return ERRORS[name] ?? name;
    return err.shortMessage;
  }
  return err instanceof Error ? err.message : String(err);
}
