import { motion, MotionConfig } from "motion/react";
import { Actions } from "./components/Actions";
import { Building } from "./components/Building";
import { CourseMap } from "./components/CourseMap";
import { Feed } from "./components/Feed";
import { Figures } from "./components/Figures";
import { Logo } from "./components/Logo";
import { Timeline } from "./components/Timeline";
import { TxProvider } from "./components/Tx";
import { Units } from "./components/Units";
import { BUILDING, ESCROW, EXPLORER, PEOPLE, PROJECT, short } from "./config";
import { STATE, useProject } from "./useProject";
import { useWallet } from "./useWallet";

const STATE_TEXT = ["Selling apartments", "Under construction", "Completed", "Failed: refunds open"];

export default function App() {
  const { account, connect, connecting, hasWallet } = useWallet();
  const { project, error, activity, refresh } = useProject(account);
  const who = account ? PEOPLE[account.toLowerCase()] : undefined;
  const released = project ? project.stages.filter((s) => s.status === 2).length : 0;

  return (
    <MotionConfig reducedMotion="user">
      <TxProvider onDone={refresh}>
        <header className="top">
          <div className="brand">
            <Logo size={34} filled={project ? released : 4} />
            <span>
              Bina<b>Key</b>
            </span>
          </div>
          <div className="topright">
            <span className="net">
              <i /> Sepolia
            </span>
            {account ? (
              <span className="acct">
                <b>{who?.name ?? short(account)}</b>
                {who && <em>{who.role}</em>}
              </span>
            ) : (
              <motion.button className="btn" whileTap={{ scale: 0.96 }} onClick={() => connect().catch(() => {})} disabled={!hasWallet || connecting}>
                {hasWallet ? (connecting ? "Connecting…" : "Connect wallet") : "Install MetaMask"}
              </motion.button>
            )}
          </div>
        </header>

        <main>
          <section className="hero band">
            <div className="art">
              <Building project={project} />
            </div>
            <div className="side">
              {BUILDING && (
                <motion.p className="bldg" initial={{ opacity: 0, y: -8 }} animate={{ opacity: 1, y: 0 }}>
                  <b>Building {BUILDING.id}</b>
                  {BUILDING.note && <span>{BUILDING.note}</span>}
                </motion.p>
              )}
              <motion.p className="state" key={project?.state} initial={{ opacity: 0, y: 6 }} animate={{ opacity: 1, y: 0 }}>
                <i className={`pill s${project?.state ?? 0}`} />
                {project ? STATE_TEXT[project.state] : "Connecting to Sepolia…"}
              </motion.p>
              <h1>
                {PROJECT.name}
                <span lang="ka">{PROJECT.ka}</span>
              </h1>
              <p className="lede">
                Buyers pay into a contract, not to the developer. Money moves stage by stage, only after inspection and only if buyers don't block it. Miss a
                deadline and everything still locked goes back.
              </p>
              <Figures project={project} />
              {error && <p className="err">Can't read the chain right now: {error}</p>}
            </div>
          </section>

          <section className="band grid2">
            <div>
              <h2>Stages</h2>
              <Timeline project={project} />
            </div>
            <div>
              <h2>Your move</h2>
              <Actions project={project} account={account} />
            </div>
          </section>

          <section className="band">
            <h2>Apartments</h2>
            <Units project={project} account={account} />
          </section>

          <section className="band grid2 lower">
            <div>
              <h2>Site log</h2>
              <Feed activity={activity} project={project} />
            </div>
            <div>
              <h2>Who can lose what</h2>
              <ul className="loser">
                <li>
                  <b>Buyer</b> at most the stages already released, never the money still locked.
                </li>
                <li>
                  <b>Developer</b> can't take money early: every lari needs an inspection and no buyer majority against it.
                </li>
                <li>
                  <b>Inspector</b> is the one trusted party, an oracle. A bribed approval is caught by the buyers' veto.
                </li>
                <li>
                  <b>Limit</b> one wallet isn't one person. Votes weigh money, and the developer and inspector can't buy, but a developer buying through other
                  wallets would still be a risk.
                </li>
              </ul>
            </div>
          </section>

          <section className="band">
            <h2>Built from the course</h2>
            <p className="lede narrow">Each part of BinaKey comes from one lecture of the HIGGS × TSU Ethereum & Smart Contracts course.</p>
            <CourseMap />
          </section>
        </main>

        <footer className="band foot">
          <div className="brand">
            <Logo size={26} />
            <span>
              Bina<b>Key</b>
            </span>
          </div>
          <p>
            Contract{" "}
            <a href={`${EXPLORER}/address/${ESCROW}#code`} target="_blank" rel="noreferrer">
              {short(ESCROW)} ↗
            </a>
            {project && (
              <>
                {" · "}token{" "}
                <a href={`${EXPLORER}/address/${project.token}#code`} target="_blank" rel="noreferrer">
                  {short(project.token)} ↗
                </a>
                {" · "}NFT{" "}
                <a href={`${EXPLORER}/address/${project.nft}#code`} target="_blank" rel="noreferrer">
                  {short(project.nft)} ↗
                </a>
              </>
            )}
          </p>
          <p className="muted">Unaudited. Sepolia testnet only. Test lari has no value. State: {project ? STATE[project.state] : "…"}</p>
        </footer>
      </TxProvider>
    </MotionConfig>
  );
}
