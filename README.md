# Pre-Trade Risk

**[Every Order, Every Microsecond, in q/KDB+](https://rohanshiloh.github.io/Pre-Trade-Risk/)**

*The Risk Trilogy: Day, Life & Order in q/KDB+*. I. Day: [Market Risk VaR](https://rohanshiloh.github.io/var-agg/). II. Life: [Counterparty Risk and xVA](https://rohanshiloh.github.io/xva-ccr/xVA.html). III. Order: this paper.

VaR is a quantile of yesterday's P&L, and xVA an expectation over every future date. Pre-trade risk is a yes or a no, per order, before it leaves the building, against state that every fill changes. This repo builds the gate in pure q:

- a session of 24,710 new, amend, cancel, confirm and fill events, on the VaR paper's generator
- twelve checks, one verb each: kill, rate, fat finger, notional, price collar, duplicate, wash, position, gross, net, credit, and a factor-model σ from B F Bᵀ + D
- reserve on send, release on fill or confirmed cancel, and the race in between
- a sixth client whose orders are the [Weights in Motion](https://rohanshiloh.github.io/port-opt-stack/) optimiser's own live run: the gate blocks the trades that took its long-only book short
- calibration by replay, an evidence row per refusal, utilisation, and recovery from the tickerplant log with `-11!`

## Files

| File | What it is |
|---|---|
| `index.html` | The paper |
| `ptr.q` | The engine: market, stream, risk model, checks, operations |
| `dump.q` | 49 tests, all passing in KDB-X 5.0 |
| `lat.q` | Latency per event and per check; writes `lat.json`, which the paper reads |
| `mirror.py` | `ptr.q` in NumPy, line for line: every number in the paper. Writes `res.json` |
| `ptr_check.py` | q against the mirror and NumPy, event by event, through PyKX |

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

## Status

`mirror.py` runs, and every number in the paper comes from it. `q dump.q` passes all 49 tests on KDB-X 5.0: q agrees with the mirror to 1e-15 or better. The latency table fills in once `lat.json` is committed.

## Related

- [Market Risk VaR](https://rohanshiloh.github.io/var-agg/): the generator, and the Euler allocation that the factor σ is split with
- [Counterparty Risk and xVA](https://rohanshiloh.github.io/xva-ccr/xVA.html): the second leg of the trilogy
- [Weights in Motion](https://rohanshiloh.github.io/port-opt-stack/): the optimiser whose trades are PORT's orders
- [Close to the Metal](https://rohanshiloh.github.io/close-to-the-metal/): pinning, NUMA and kernel bypass beneath the hot path
