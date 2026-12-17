"""ptr_check.py — ptr.q against mirror.py and NumPy, through PyKX. Every line ends PASS or FAIL.
Needs: pykx (licensed, so q runs embedded), numpy. Run from the project folder, beside ptr.q, var.q, live_single.csv, mirror.py."""
import numpy as np, pykx as kx, time
import mirror as M

kx.q('system "l ptr.q"')
def q(e): return kx.q(e).py()
def report(name, a, b, tol):
    d = float(np.max(np.abs(np.asarray(a, float) - np.asarray(b, float)))) if np.size(a) else 0.
    print(f'{name:<52} {d:10.3g}  {"PASS" if d <= tol else "FAIL"}')

# 1 · the market and the stream, digit for digit
report('NBBO mids: q = mirror', np.array(q('.ptr.MID')), M.MID, 1e-9)
E = {c: np.array(q(f'.ptr.E`{c}')) for c in ('t', 'side', 'qty', 'px', 'oid')}
for c in E: report(f'events {c}: q = mirror', E[c], M.E[c], 1e-9)
report('events client: q = mirror', np.array(q('.ptr.CL?.ptr.E`cl')), M.E['cl'], 0)
ks = M.EVN != 'kil'; ks &= M.EVN != 'unk'
report('events name: q = mirror', np.array(q('.ptr.SYM?.ptr.E`sym'))[ks], M.E['sym'][ks], 0)
report('PORT opening book: q = mirror', np.array(q('.ptr.POS0')), M.POS0, 0)

# 2 · the risk model, and sigma against NumPy's own algebra
report('F: q = mirror', np.array(q('.ptr.F')), M.FH, 1e-15)
report('D: q = mirror', np.array(q('.ptr.D')), M.DH, 1e-15)
S = np.array(q('.ptr.SIG')); report('B F B\' + D: q = mirror', S, M.SIG, 1e-15)
x = np.array(q('(((.ptr.pos 5)+.ptr.rb 5)-.ptr.rs 5)*.ptr.MID[;3599]'))
report('sigma, PORT at the close: q vs numpy', [q('.ptr.frisk[(((.ptr.pos 5)+.ptr.rb 5)-.ptr.rs 5)*.ptr.MID[;3599]]')], [np.sqrt(x @ M.SIG @ x)], 1e-6)
report('Euler contributions: q vs mirror', q('(.ptr.eod[] 5)`contrib'), M.euler(x)['contrib'], 1e-6)

# 3 · every decision, event by event
R, St = M.run()
report('reason codes, every event: q = mirror', np.array(q('.ptr.R`rsn')), R['rsn'], 0)
report('failure masks, every event: q = mirror', np.array(q('.ptr.R`msk')), R['msk'], 0)
Uq = np.array(q('.ptr.R`u'), float); m = ~np.isnan(R['U'][:, 0])
report('utilisations, every checked order: q = mirror', Uq[m], R['U'][m], 1e-9)
report('positions at the close: q = mirror', np.array(q('.ptr.pos')), St['pos'], 0)

# 4 · latency: q times the handler; q's nearest-rank percentiles against numpy's inverted_cdf on the same timings
kx.q('.ptr.reset[.ptr.LIM;1b]; LT:{a:.z.n; .ptr.on x; "j"$.z.n-a} each .ptr.E')
L = np.array(q('LT'))
p = [.5, .9, .99, .999]
report('percentiles: q .ptr.pct = numpy inverted_cdf', q(f'.ptr.pct[{" ".join(map(str, p))};LT]'), np.quantile(L, p, method='inverted_cdf'), 0)
print(f'{"handler, ns: p50 p99 p99.9":<52} {np.quantile(L, p, method="inverted_cdf")[[0, 2, 3]]}')
