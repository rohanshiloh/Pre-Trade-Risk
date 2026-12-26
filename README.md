# Pre-Trade Risk

**[Every Order, Every Microsecond, in q/KDB+](https://rohanshiloh.github.io/Pre-Trade-Risk/)**

*Day, Life, Order, Path & Cash in q/KDB+*. I. Day: [Market Risk VaR](https://rohanshiloh.github.io/var-agg/). II. Life: [Counterparty Risk and xVA](https://rohanshiloh.github.io/xva-ccr/xVA.html). III. Order: this paper. IV. Path: in preparation. V. Cash: [Intraday Liquidity](https://rohanshiloh.github.io/intraday-liquidity/).

VaR is a quantile of yesterday's P&L, and xVA an expectation over every future date. Pre-trade risk is a yes or a no, per order, before it leaves the building, against state that every fill changes. This repo builds the gate in pure q:

- a session of 24,710 new, amend, cancel, confirm and fill events, on the VaR paper's generator
- thirteen checks, one verb each: kill, rate, fat finger, notional, price collar, duplicate, self-cross, position, gross, net, credit, liquidity (days at 10% of ADV), and a factor-model σ from B F Bᵀ + D
- reserve on send, release on fill or confirmed cancel, and the race in between
- a sixth client whose orders are the [Weights in Motion](https://rohanshiloh.github.io/port-opt-stack/) optimiser's own live run: the gate blocks the trades that took its long-only book short
- calibration by replay, an evidence row per refusal, utilisation, a limits log that shows which limit was in force, and recovery from the tickerplant log with `-11!`

## Files

| File | What it is |
|---|---|
| `index.html` | The paper |
| `ptr.q` | The engine: market, stream, risk model, checks, operations |
| `dump.q` | 58 tests, PASS or FAIL |
| `limits.q` | Which limit was in force: a log of changes with two times. Shared with Intraday Liquidity |
| `gov.q` | The governance record, and the refusals it has to explain |
| `lat.q` | Latency per event and per check; writes `lat.json`, which the paper reads |
| `mirror.py` | `ptr.q` in NumPy, line for line: every number in the paper. Writes `res.json` |
| `ptr_check.py` | q against the mirror and NumPy, event by event, through PyKX |
| `sym.q` | The tickerplant's schema: `quote`, `ord`, `risk` |
| `feed.q` | Plays the session into the tickerplant, each second's NBBO before its orders |
| `risk.q` | The gate, live: subscribes, checks every order, publishes each decision; replays the log on restart |
| `mon.q` | The desk's console: refusals, evidence, utilisation, books, σ, the kill switch, live = batch |
| `setup.sh`, `warp.yaml` | Fetch the KX tickerplant; start the stack, one process per tab |

## Run

`ptr.q` loads two files from the companion repos. Copy them in; `.gitignore` keeps them out of commits.

```
cd ~/Code/pre-trade-risk && cp ../var-agg/var.q ../port-opt-stack/bench/live_single.csv .
cd ~/Code/pre-trade-risk && q dump.q
cd ~/Code/pre-trade-risk && q lat.q
cd ~/Code/pre-trade-risk && python3 mirror.py
cd ~/Code/pre-trade-risk && python3 ptr_check.py
```

- `q dump.q` and `q lat.q` need kdb+ 4.0 or later, or KDB-X.
- `mirror.py` needs only NumPy and `live_single.csv`.
- `ptr_check.py` needs `pip install pykx numpy`, and a licensed PyKX so q runs embedded.

## Live

The same engine, behind a tickerplant. `setup.sh` fetches KX's `tick.q`, `u.q` and `r.q` (not redistributed here) and links `sym.q` as the schema. One process per tab, or `warp.yaml`:

```
cd ~/Code/pre-trade-risk && ./setup.sh
cd ~/Code/pre-trade-risk && q tick.q sym ./log -p 5020
cd ~/Code/pre-trade-risk && q tick/r.q :5020 -p 5021
cd ~/Code/pre-trade-risk && q risk.q :5020 -p 5022
cd ~/Code/pre-trade-risk && q feed.q :5020 -speed 30
cd ~/Code/pre-trade-risk && q mon.q
```

In `mon.q`: `rej[]`, `ev 10`, `util[]`, `` book`PORT ``, `` sigma`PORT ``, `` kill`PROP ``, `` unkill`PROP ``, and `same[]`, which checks every live decision against the batch run. Kill `risk.q` mid-session and start it again: it replays the log, publishes nothing until it has caught up, and carries on.

## Status

`mirror.py` runs, and every number in the paper comes from it. `q dump.q` passes all 58 tests on KDB-X 5.0: q agrees with the mirror to 1e-15 or better. The latency table fills in once `lat.json` is committed.

## Related

- [Market Risk VaR](https://rohanshiloh.github.io/var-agg/): the generator, and the Euler allocation that the factor σ is split with
- [Counterparty Risk and xVA](https://rohanshiloh.github.io/xva-ccr/xVA.html): the second leg of the trilogy
- [Weights in Motion](https://rohanshiloh.github.io/port-opt-stack/): the optimiser whose trades are PORT's orders
- [Close to the Metal](https://rohanshiloh.github.io/close-to-the-metal/): pinning, NUMA and kernel bypass beneath the hot path
