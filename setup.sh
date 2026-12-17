#!/bin/sh
# pre-trade-risk : fetch the KX tickerplant, which this repository does not redistribute, and the two companion files.
# Run once, from the repository root:   ./setup.sh
set -e
tmp=$(mktemp -d)
git clone --depth 1 https://github.com/KxSystems/kdb-tick "$tmp/kdb-tick"
mkdir -p tick log
cp "$tmp/kdb-tick/tick.q" .
cp "$tmp/kdb-tick/tick/u.q" "$tmp/kdb-tick/tick/r.q" tick/
ln -sf ../sym.q tick/sym.q      # tick.q loads its schema from tick/
rm -rf "$tmp"
[ -f var.q ] || cp ../var-agg/var.q .
[ -f live_single.csv ] || cp ../port-opt-stack/bench/live_single.csv .
echo "ready: tick.q, tick/u.q, tick/r.q, tick/sym.q -> ../sym.q, log/, var.q, live_single.csv"
