"""ptr.q in NumPy and plain Python, line for line: every figure in the paper. Needs no q.
The draws are the VaR paper's: Park–Miller and Box–Muller. The sixth client's orders are the portfolio optimiser's
own trades, read from port-opt-stack's bench/live_single.csv. The engine is the same fold, event by event."""
import numpy as np, json, math, csv, os

# ======================= lab data: the VaR paper's generator =======================
def u(s, n):
    o = np.empty(n); x = s
    for i in range(n): x = 16807*x % 2147483647; o[i] = x
    return o/2147483647
def z(s, n): v = u(s, 2*n); return np.sqrt(-2*np.log(v[:n]))*np.cos(2*np.pi*v[n:])

# ======================= the market: the optimiser's eight names, NBBO once a second =======================
SYM = ['AAPL', 'MSFT', 'NVDA', 'AMZN', 'TSLA', 'META', 'GOOGL', 'JPM']; NSY = 8
P0 = np.array([182.4, 418.1, 121.7, 178.9, 244.3, 503.6, 166.2, 201.8])      # opt.q's last prices
VOL = np.array([.25, .22, .45, .30, .55, .32, .28, .22])                     # annual
SECS = 3600; NS = 1_000_000_000; T = SECS*NS                                 # one hour of session, in nanoseconds
SG = VOL/math.sqrt(252*23400)                                                # per-second vol
HW = .0002                                                                   # half spread, 2bp
ADV = np.array([5.5e7, 2.2e7, 2.5e8, 4.5e7, 9e7, 1.4e7, 2.8e7, 9e6])  # average daily volume, shares
# two factors drive the names: market, and a style factor (growth long, value short), plus specific moves
BETA = np.array([[1.1, .5], [1., .5], [1.6, 1.], [1.2, .7], [1.8, 1.], [1.25, .8], [1.05, .6], [.9, -1.]])
FV = np.array([.15, .08])/math.sqrt(252*23400)                               # true factor vols, per second
SV = np.sqrt(SG*SG - (BETA*BETA) @ (FV*FV))                                  # specific vols: total vol is VOL
def market():
    Z = z(5, (2 + NSY)*SECS).reshape(2 + NSY, SECS)
    r = (BETA @ (FV[:, None]*Z[:2])) + SV[:, None]*Z[2:]
    mid = P0[:, None]*np.exp(np.cumsum(r, 1))
    bid = .01*np.floor((100*mid)*(1 - HW)); ask = .01*np.ceil((100*mid)*(1 + HW))
    return bid, ask
BID, ASK = market(); MID = (BID + ASK)/2
def tick(x): return .01*np.floor(.5 + 100*np.asarray(x))

# ======================= the risk model: estimated as a vendor would, B known =======================
def riskmodel(st=60, hz=23400):
    r = np.diff(np.log(MID[:, ::st]), axis=1)                    # names x periods
    f = np.linalg.inv(BETA.T @ BETA) @ (BETA.T @ r)              # cross-sectional OLS: factor returns
    e = r - BETA @ f; fc = f - f.mean(1, keepdims=True)
    return (fc @ fc.T/f.shape[1])*(hz/st), e.var(1)*(hz/st)     # F and D, one day ahead
FH, DH = riskmodel(); SIG = BETA @ (FH @ BETA.T) + np.diag(DH)  # B F B' + D
def frisk(x): return math.sqrt(x @ (SIG @ x))
def dvar(x, s, d):
    """The variance after adding d dollars of name s, in O(k): g = F B'x is cached once per client."""
    g = FH @ (BETA.T @ x); bs = BETA[s]
    return (x @ (SIG @ x)) + 2*d*((bs @ g) + DH[s]*x[s]) + d*d*((bs @ (FH @ bs)) + DH[s])
def euler(x):
    v = SIG @ x; s = math.sqrt(x @ v)
    return dict(total=s, factor=math.sqrt(x @ (BETA @ (FH @ (BETA.T @ x)))), specific=math.sqrt((DH*x*x).sum()), contrib=x*v/s)

# ======================= the order stream =======================
CL = ['ALGO', 'HFND', 'PENS', 'RETL', 'PROP', 'PORT']; NCL = 6; CW = np.array([.3, .5, .65, .8])
N = 6000; NAV = 5e8; T0 = 600*NS                                             # PORT: the optimiser's book, from ten minutes in
EV = ['new', 'amd', 'cxl', 'cxd', 'fil', 'kil', 'unk']
COLS = ['t', 'cl', 'sym', 'side', 'qty', 'px', 'ev', 'oid']
def blk(t, cl, sy, sd, q, px, ev, oid):
    t = np.atleast_1d(np.asarray(t, np.int64)); n = len(t); f = lambda a, d: np.broadcast_to(np.asarray(a, d), n).copy()
    return dict(t=t, cl=f(cl, np.int64), sym=f(sy, np.int64), side=f(sd, np.int64),
                qty=f(q, float), px=f(px, float), ev=f(EV.index(ev), np.int64), oid=f(oid, np.int64))
def sub(X, i, dt, ev, **kw):
    Y = {c: X[c][i].copy() for c in COLS}; Y['t'] = Y['t'] + dt; Y['ev'][:] = EV.index(ev)
    for k, v in kw.items(): Y[k] = v
    return Y
def tns(s):                                                      # "0D16:00:12.389702000" -> nanoseconds
    d, h = s.split('D'); hh, mm, ss = h.split(':'); a, b = ss.split('.')
    return ((int(d)*24 + int(hh))*3600 + int(mm)*60 + int(a))*NS + int(b)
def optbook(f='live_single.csv'):
    """The optimiser's book through its live run: h0 (held) and h (target), one row per name per snapshot."""
    R = list(csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f))))
    t = np.array([tns(r['time']) for r in R[::NSY]]); H0 = np.array([float(r['h0']) for r in R]).reshape(-1, NSY)
    H = np.array([float(r['h']) for r in R]).reshape(-1, NSY)
    return T0 + (t - t[0]), H0, H
OT, OH0, OH = optbook()
def portflow():
    """Each move in the optimiser's h0 is a fill; the order behind it left 1ms after the snapshot before."""
    d = np.diff(OH0, axis=0); k, s = np.where(np.abs(d) > 1e-6)
    t = OT[k] + 1_000_000; m = MID[s, t//NS]; sd = np.where(d[k, s] > 0, 1, -1)
    q = np.floor(.5 + (np.abs(d[k, s])*NAV)/m); px = tick(m*(1 + sd*.001)); keep = q > 0
    k, s, t, sd, q, px = k[keep], s[keep], t[keep], sd[keep], q[keep], px[keep]; oid = 4*N + np.arange(len(t))
    return blk(t, 5, s, sd, q, px, 'new', oid), blk(OT[k + 1] - 1_000_000, 5, s, sd, q, px, 'fil', oid)
POS0 = np.zeros((NCL, NSY)); POS0[5] = np.floor(.5 + (OH0[0]*NAV)/MID[:, T0//NS])   # PORT opens holding the first h0
def orders():
    U = u(17, 12*N).reshape(12, N)
    t = np.floor(U[0]*T).astype(np.int64); cl = (U[1][None, :] > CW[:, None]).sum(0)
    sy = np.floor(U[2]*NSY).astype(np.int64); sd = np.where(U[3] < .5, 1, -1)
    fat = U[10] < .004; bad = (U[10] >= .004) & (U[10] < .010); sw = (~bad) & (U[11] < .03)
    du = (U[10] >= .010) & (U[10] < .018); wa = (U[10] >= .018) & (U[10] < .024)
    m = MID[sy, t//NS]
    off = np.where(bad, .03 + .12*U[11], np.where(sw, ((2.5*SG[sy])*60)*U[5], -(.002*U[5])))   # passive, sweep, bad
    px = tick(m*(1 + sd*off)); q = 200*(1 + np.floor(U[4]*10)); q = np.where(fat, 100*q, q)
    d = 1_000_000_000 + np.floor(U[7]*29e9).astype(np.int64)
    f1 = U[6] < .25; f2 = (U[6] >= .25) & (U[6] < .40); cx = ((U[6] >= .40) & (U[6] < .70)) | (U[6] >= .85)
    am = (U[6] >= .70) & (U[6] < .85); late = cx & (U[8] < .10)
    aq = 200*(1 + np.floor(U[8]*10)); apx = tick(px*(1 + (sd*(U[9] - .5))*.002)); af = am & (U[9] < .5)
    X = dict(t=t, cl=cl, sym=sy, side=sd, qty=q, px=px, ev=np.zeros(N, np.int64), oid=np.arange(N))
    A = dict(X, qty=aq, px=apx); w = np.where
    B = [X]
    i = w(f1)[0]; B.append(sub(X, i, d[i], 'fil'))
    i = w(f2)[0]; B.append(sub(X, i, d[i]//2, 'fil', qty=q[i]/2)); B.append(sub(X, i, d[i], 'fil', qty=q[i]/2))
    i = w(cx)[0]; B.append(sub(X, i, d[i], 'cxl'))
    i = w(late)[0]; B.append(sub(X, i, 1_000_000 + d[i], 'fil'))
    i = w(cx & ~late)[0]; B.append(sub(X, i, 2_000_000 + d[i], 'cxd'))
    i = w(am)[0]; B.append(sub(A, i, d[i]//2, 'amd'))
    i = w(af)[0]; B.append(sub(A, i, d[i], 'fil'))
    i = w(am & ~af)[0]; B.append(sub(A, i, d[i], 'cxl')); B.append(sub(A, i, 2_000_000 + d[i], 'cxd'))
    i = w(du)[0]; B.append(sub(X, i, 50_000_000, 'new', oid=N + i))                       # a duplicate, 50ms on
    i = w(wa)[0]; B.append(sub(X, i, 100_000_000, 'new', side=-sd[i], oid=2*N + i))         # the other side, 100ms on
    j = np.arange(400); bt = 1800*NS + j*500_000; bs = j % NSY; bd = np.where(j % 2 == 0, 1, -1)   # ALGO's burst
    bpx = tick(MID[bs, bt//NS]*(1 - bd*.001)); bq = 100. + j//NSY
    B += [blk(bt, 0, bs, bd, bq, bpx, 'new', 3*N + j), blk(bt + 5*NS, 0, bs, bd, bq, bpx, 'cxl', 3*N + j),
          blk(bt + 2_000_000 + 5*NS, 0, bs, bd, bq, bpx, 'cxd', 3*N + j)]
    B += list(portflow())
    B += [blk(2400*NS, 4, 0, 0, 0., 0., 'kil', -1), blk(2700*NS, 4, 0, 0, 0., 0., 'unk', -1)]
    E = {c: np.concatenate([b[c] for b in B]) for c in COLS}
    o = np.argsort(E['t'], kind='stable'); E = {c: v[o] for c, v in E.items()}
    E['t'] = np.minimum(E['t'], T - 1)                          # a follow-up past the close is stamped at the close
    return E, dict(fat=w(fat)[0], bad=w(bad)[0], sweep=w(sw)[0], dup=w(du)[0], cross=w(wa)[0])
E, INJ = orders(); NE = len(E['t'])
EVN = np.array([EV[x] for x in E['ev']]); ISN = EVN == 'new'

# ======================= limits =======================
LIM = dict(
    maxq=np.array([25000., 25000., 25000., 25000., 25000., 1e5]),             # shares per order
    maxn=np.array([2e6, 2e6, 3e6, 7e5, 2e6, 1e7]),                            # notional per order
    coll=np.full(NSY, .025),                                                   # price collar, fraction of NBBO mid
    posl=np.array([6e6, 6.5e6, 2.7e6, 3.2e6, 4e6, 1.5e8]),                      # long $ per name, worst case
    poss=np.array([6e6, 6.5e6, 2.7e6, 3.2e6, 4e6, 1.]),                         # short $ per name: PORT is long-only
    gross=np.array([2.3e7, 2.45e7, 1.3e7, 1.5e7, 1.8e7, 5.5e8]),                     # positions plus open orders, $
    net=np.array([1.15e7, 4.2e6, 4.5e6, 1.2e7, 7e6, 5.5e8]),                     # signed, $
    cred=np.array([3.8e6, 3.3e6, 2.4e6, 2e6, 2.8e6, 3e7]),                      # open-order notional, $
    fact=np.array([2.38e5, 1.5e5, 1.14e5, 1.8e5, 1.3e5, 9e6]),                   # one-day sigma of B F B' + D, $
    liq=np.array([.01, .01, .01, .01, .01, .4]),                              # days to liquidate at 10% of ADV
    rate=np.array([100, 50, 50, 50, 50, 50]),                                 # messages per trailing second
    dupw=NS, ratew=NS)
RS = ['ok', 'kill', 'rate', 'qty', 'notional', 'collar', 'dup', 'cross', 'pos', 'gross', 'net', 'credit', 'factor', 'liquidity', 'unknown']

# ======================= the engine: one fold over the stream =======================
def run(L=LIM, cons=True, upto=None, snaps=None):
    """cons: hold the reservation until the venue confirms the cancel (cxd), or a fill uses it up."""
    n = NE if upto is None else upto
    pos = POS0.copy(); rb = np.zeros((NCL, NSY)); rs = np.zeros((NCL, NSY)); rn = np.zeros(NCL)
    O = {}; K = {}                               # oid -> [cl, sym, side, rem, px, live, reserved]; K: killed
    msgs = [[] for _ in range(NCL)]; recent = [[] for _ in range(NCL)]; kill = np.zeros(NCL, bool)
    ok = np.zeros(n, bool); rsn = np.zeros(n, np.int64); msk = np.zeros(n, np.int64)
    val = np.zeros(n); lim = np.zeros(n); HID = np.zeros(n); U = np.full((n, 6), np.nan); PP = np.zeros((n, NSY))
    def res(o, sg):
        c, s, sd, rem, px = o[0], o[1], o[2], o[3], o[4]
        if sd == 1: rb[c, s] += sg*rem
        else: rs[c, s] += sg*rem
        rn[c] += sg*(rem*px)
    for e in range(n):
        t = E['t'][e]; c = E['cl'][e]; s = E['sym'][e]; sd = E['side'][e]; q = E['qty'][e]; px = E['px'][e]
        ev = EVN[e]; oid = E['oid'][e]
        if ev in ('new', 'amd', 'cxl'):
            msgs[c] = [x for x in msgs[c] if x > t - L['ratew']] + [t]
        if ev == 'kil':
            kill[c] = True; ok[e] = True
            for k_ in [k_ for k_, o in O.items() if o[0] == c]:
                o = O.pop(k_); o[5] = False; K[k_] = o  # parked, still reserved: it can fill until the venue confirms
        elif ev == 'unk': kill[c] = False; ok[e] = True
        elif ev == 'fil':
            if oid in K:                                # the venue filled it before the mass cancel landed
                o = K[oid]; f = min(q, o[3]); pos[o[0], o[1]] += f*o[2]
                if o[6]: res(o, -1)
                o[3] -= f
                if o[6]: res(o, 1)
                if o[3] <= 0:                           # done: release, and forget it
                    if o[6]: res(o, -1)
                    del K[oid]
                ok[e] = True
            elif oid not in O: rsn[e] = 14              # never reached the venue
            else:
                o = O[oid]; f = min(q, o[3]); pos[o[0], o[1]] += f*o[2]
                if o[6]: res(o, -1)
                o[3] -= f
                if o[6]: res(o, 1)
                if o[3] <= 0:
                    if o[6]: res(o, -1)
                    del O[oid]
                ok[e] = True
        elif ev == 'cxd':
            if oid in K:                                # the mass cancel confirmed: release, and forget it
                o = K.pop(oid)
                if o[6]: res(o, -1)
                ok[e] = True
            elif oid not in O: rsn[e] = 14
            else:
                o = O.pop(oid)
                if o[6]: res(o, -1)
                ok[e] = True
        elif ev == 'cxl':
            o = O.get(oid)
            if o is None or not o[5]: rsn[e] = 14
            else:
                o[5] = False
                if not cons: res(o, -1); o[6] = False   # optimistic: release on the request
                ok[e] = True
        else: check(e, t, c, s, sd, q, px, ev, oid, L, pos, rb, rs, rn, O, msgs, recent, kill, ok, rsn, msk, val, lim, HID, U, res)
        PP[e] = pos[5]
        if snaps is not None and (e == n - 1 or E['t'][e + 1]//(60*NS) > t//(60*NS)):   # the books at each minute's end, in $
            snaps.append(((pos + rb) - rs)*MID[:, t//NS])
    return dict(ok=ok, rsn=rsn, msk=msk, val=val, lim=lim, U=U, H=HID, PP=PP), dict(pos=pos, rb=rb, rs=rs, rn=rn, O=O, K=K, kill=kill)

def expo(c, s, sd, dq, dn, k, pos, rb, rs, rn):
    """The exposures an order would leave: worst-case $ long and short in the name, gross, net, credit, factor sigma."""
    mids = MID[:, k]; mid = mids[s]
    lb = ((pos[c, s] + rb[c, s]) + (dq if sd == 1 else 0.))*mid
    sh = -((pos[c, s] - rs[c, s]) - (dq if sd == -1 else 0.))*mid
    x = ((pos[c] + rb[c]) - rs[c])*mids; x[s] += sd*dn
    dl = max((pos[c, s] + rb[c, s]) + (dq if sd == 1 else 0.), -((pos[c, s] - rs[c, s]) - (dq if sd == -1 else 0.)))/(.1*ADV[s])
    return lb, sh, (np.abs(pos[c]) @ mids + rn[c]) + dn, abs(((pos[c] + rb[c]) - rs[c]) @ mids + sd*dn), rn[c] + dn, frisk(x), dl

def check(e, t, c, s, sd, q, px, ev, oid, L, pos, rb, rs, rn, O, msgs, recent, kill, ok, rsn, msk, val, lim, HID, U, res):
    o = None
    if ev == 'amd':
        o = O.get(oid)
        if o is None or not o[5] or (o[0], o[1], o[2]) != (c, s, sd): rsn[e] = 14; return   # an amend must match its order
        dq = q - o[3]; dn = (q*px) - (o[3]*o[4])
    else: dq = q; dn = q*px
    k = t//NS; f = []
    if kill[c]: f.append((1, 1., 0.))
    if len(msgs[c]) > L['rate'][c]: f.append((2, len(msgs[c]), L['rate'][c]))
    if q > L['maxq'][c]: f.append((3, q, L['maxq'][c]))
    if q*px > L['maxn'][c]: f.append((4, q*px, L['maxn'][c]))
    dv = abs(-1 + px/MID[s, k])
    if not np.isfinite(dv) or dv > L['coll'][s]: f.append((5, dv, L['coll'][s]))   # no valid reference price: fail closed
    if ev == 'new' and any(r[0] > t - L['dupw'] and r[1] == s and r[2] == sd and r[3] == q and r[4] == px for r in recent[c]):
        f.append((6, 1., 0.))
    HID[e] = sum(w[3]*w[4] for w in O.values() if w[0] == c and not w[6])   # working at the venue, not reserved
    for k_, w in O.items():
        if k_ != oid and w[0] == c and w[1] == s and w[5] and w[2] == -sd and (px >= w[4] if sd == 1 else px <= w[4]):
            f.append((7, w[4], px)); break
    lb, sh, gr, nt, cr, fr, dl = expo(c, s, sd, dq, dn, k, pos, rb, rs, rn)
    if lb > L['posl'][c]: f.append((8, lb, L['posl'][c]))
    elif sh > L['poss'][c]: f.append((8, sh, L['poss'][c]))
    for j, (x, l) in enumerate(((gr, L['gross'][c]), (nt, L['net'][c]), (cr, L['cred'][c]), (fr, L['fact'][c]), (dl, L['liq'][c]))):
        if x > l: f.append((9 + j, x, l))
    if fr < frisk(((pos[c] + rb[c]) - rs[c])*MID[:, k]): f = [x for x in f if x[0] != 12]   # trading down: lowering sigma passes the factor limit
    U[e] = max(lb/L['posl'][c], sh/L['poss'][c]), gr/L['gross'][c], nt/L['net'][c], cr/L['cred'][c], fr/L['fact'][c], dl/L['liq'][c]
    if ev == 'amd' and q <= o[3] and px == o[4]: f = [x for x in f if x[0] in (1, 2)]   # risk-reducing: only kill and throttle stop it
    if f:
        rsn[e], val[e], lim[e] = f[0]
        for x in f: msk[e] |= 1 << x[0]
        return
    ok[e] = True
    if ev == 'new':
        o = [c, s, sd, q, px, True, True]; res(o, 1); O[oid] = o
        recent[c] = [r for r in recent[c] if r[0] > t - L['dupw']] + [(t, s, sd, q, px)]
    else:
        res(o, -1); o[3] = q; o[4] = px; res(o, 1)

# ======================= results: every number in the paper =======================
def reasons(R):
    return {RS[k]: [int(((R['rsn'] == k) & ISN & (E['cl'] == c)).sum()) for c in range(NCL)] for k in range(15)}
def hourvol(st=60):
    r = np.diff(np.log(MID[:, ::st]), axis=1); return r.std(1)*math.sqrt(3600/st)
def collar_sweep():
    """The collar alone, stateless, on every new order of the five flow clients: bad prices caught, good ones refused."""
    m = ISN & (E['cl'] < 5); t = E['t'][m]; s = E['sym'][m]; px = E['px'][m]; oid = E['oid'][m]
    dv = np.abs(-1 + px/MID[s, t//NS]); bad = np.isin(oid % N, INJ['bad']) & (oid < 3*N)
    hv = hourvol(); hv1 = hourvol(1)
    flat = [dict(c=c, tp=int((bad & (dv > c)).sum()), fp=int((~bad & (dv > c)).sum())) for c in (.005, .01, .015, .02, .025, .03, .05)]
    vs = [dict(k=k, tp=int((bad & (dv > k*hv[s])).sum()), fp=int((~bad & (dv > k*hv[s])).sum())) for k in (1, 1.5, 2, 2.5, 3, 4, 6)]
    v1 = [dict(k=k, tp=int((bad & (dv > k*hv1[s])).sum()), fp=int((~bad & (dv > k*hv1[s])).sum())) for k in (1, 1.5, 2, 2.5, 3, 4, 6)]
    return dict(flat=flat, vs=vs, vs1=v1, hv=hv.tolist(), hv1=hv1.tolist(), nbad=int(bad.sum()), n=int(m.sum()),
                dv=[round(x, 6) for x in dv], bad=bad.astype(int).tolist(), sym=s.tolist())
def rate_series():
    m = (E['cl'] == 0) & np.isin(EVN, ['new', 'amd', 'cxl']); tt = E['t'][m]
    g = 1799*NS + np.arange(0, 3000)*1_000_000
    return [int(((tt > x - NS) & (tt <= x)).sum()) for x in g]
def util(R):
    out = {}
    for c in range(NCL):
        m = (E['cl'] == c) & R['ok'] & ~np.isnan(R['U'][:, 0]); mi = E['t'][m]//(60*NS); Uc = R['U'][m]
        out[CL[c]] = [[round(float(np.max(Uc[mi == k, j])), 4) if (mi == k).any() else None for k in range(60)] for j in range(6)]
    return out
def evidence(R):
    i = np.where(~R['ok'] & np.isin(EVN, ['new', 'amd']))[0]
    return [dict(eid=int(e), t=int(E['t'][e]), cl=CL[E['cl'][e]], sym=SYM[E['sym'][e]], ev=EVN[e], side=int(E['side'][e]),
                 qty=float(E['qty'][e]), px=float(E['px'][e]), reason=RS[R['rsn'][e]], val=float(R['val'][e]),
                 lim=float(R['lim'][e]), all=[RS[k] for k in range(1, 14) if R['msk'][e] >> k & 1]) for e in i]
def race():
    A, _ = run(cons=True); B, _ = run(cons=False)
    return dict(diff=int((A['ok'] != B['ok']).sum()), hidmax=[float(B['H'][E['cl'] == c].max()) for c in range(NCL)],
                hidn=[int((B['H'][E['cl'] == c] > 0).sum()) for c in range(NCL)], hidcons=float(A['H'].max()))
def latefills():
    seen = set(); n = 0
    for e in range(NE):
        if EVN[e] == 'cxl': seen.add(E['oid'][e])
        if EVN[e] == 'fil' and E['oid'][e] in seen: n += 1
    return n
def eod(S):
    o = []
    for c in range(NCL):
        x = ((S['pos'][c] + S['rb'][c]) - S['rs'][c])*MID[:, -1]; d = euler(x)
        o.append(dict(x=x.tolist(), gross=float(np.abs(x).sum()), net=float(x.sum()), sigma=d['total'], factor=d['factor'],
                      specific=d['specific'], contrib=d['contrib'].tolist(), fexp=(BETA.T @ x).tolist()))
    return o
def port(R):
    """PORT: the optimiser's book as it drifted, and the book the gate would have let it hold, in weights."""
    m = (E['cl'] == 5); ip = np.where(m & ISN)[0]
    snap = np.searchsorted(E['t'], OT, side='right') - 1                     # the gated book at each snapshot
    W = R['PP'][snap]*MID[:, OT//NS].T/NAV
    return dict(t=((OT - T0)/NS).tolist(), h0=OH0.round(5).tolist(), h=OH.round(5).tolist(), gated=W.round(5).tolist(),
                n=len(ip), rej=np.bincount(R['rsn'][ip], minlength=15).tolist(),
                rejsym=[int(((R['rsn'][ip] > 0) & (E['sym'][ip] == s)).sum()) for s in range(NSY)])

if __name__ == '__main__':
    R, S = run()
    out = dict(NE=NE, NN=int(ISN.sum()), counts={v: int((EVN == v).sum()) for v in EV}, reasons=reasons(R),
               amdrej={RS[k]: int(((R['rsn'] == k) & (EVN == 'amd')).sum()) for k in range(15)},
               ok_new=int((R['ok'] & ISN).sum()), inj={k: len(v) for k, v in INJ.items()},
               injcaught={k: np.bincount(R['rsn'][np.isin(E['oid'], v) & ISN], minlength=15).tolist() for k, v in INJ.items()},
               dupcopies=np.bincount(R['rsn'][np.isin(E['oid'], N + INJ['dup'])], minlength=15).tolist(),
               washcopies=np.bincount(R['rsn'][np.isin(E['oid'], 2*N + INJ['cross'])], minlength=15).tolist(),
               burst=np.bincount(R['rsn'][(E['oid'] >= 3*N) & (E['oid'] < 4*N) & ISN], minlength=15).tolist(),
               pos=S['pos'].tolist(), nopen=len(S['O']), collar=collar_sweep(), rate=rate_series(), util=util(R),
               evidence=evidence(R), model=dict(F=FH.tolist(), D=DH.tolist(), Ftrue=(np.diag(FV*FV)*23400).tolist(),
               Dtrue=(SV*SV*23400).tolist(), B=BETA.tolist(), vol=np.sqrt(np.diag(SIG)).tolist()),
               eod=eod(S), race=race(), late=latefills(), port=port(R), mid=MID[:, ::60].tolist(),
               rsn=R['rsn'].tolist(), t=E['t'].tolist(), cl=E['cl'].tolist(), ev=E['ev'].tolist())
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'res.json'), 'w'))
    print('events', NE, 'new', out['NN'], 'accepted', out['ok_new'])
    for k, v in out['reasons'].items(): print(f'{k:<9}', v)
    print('amd', out['amdrej']); print('burst', out['burst']); print('inj', out['injcaught'])
    print('race', out['race'], 'late fills', out['late'])
    print('port', out['port']['n'], out['port']['rej'], out['port']['rejsym'])
    print('collar flat', out['collar']['flat']); print('collar vs', out['collar']['vs']); print('vs1', out['collar']['vs1'])
