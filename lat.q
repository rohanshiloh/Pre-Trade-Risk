/ lat.q - how long a check takes. Run: q lat.q   (writes lat.json, which the paper reads)
/ q is not the hot path (see the paper); these numbers say what the q engine costs, so replay and calibration can be planned.
system"l ptr.q";
tm:{[f;x] a:.z.n; f x; "j"$.z.n-a};                                            / one call, in nanoseconds
.ptr.reset[.ptr.LIM;1b]; {.ptr.on x} each 2000#.ptr.E;                         / warm up
.ptr.reset[.ptr.LIM;1b];
L:([] ev:.ptr.E`ev; ns:tm[.ptr.on] each .ptr.E);                              / every event, timed through the whole handler
pq:.5 .9 .99 .999;
byev:{[L;p] exec .ptr.pct[p;ns] by ev from L}[L;pq];
chk:select from L where ev in`new`amd;
/ the stateless checks, per order against columnar on the whole batch: fat finger and collar
N:select from .ptr.EQ where ev=`new; ci:.ptr.CL?N`cl; si:.ptr.SYM?N`sym; k:N[`t] div .ptr.NS;
one:{[i] (N[`qty] i)>.ptr.LIM[`maxq] ci i; ((N[`qty] i)*N[`px] i)>.ptr.LIM[`maxn] ci i;
  (abs -1+(N[`px] i)%.ptr.MID[si i;k i])>.ptr.LIM[`coll] si i};
a:.z.n; one each til count N; per:("j"$.z.n-a)%count N;
a:.z.n; (N[`qty]>.ptr.LIM[`maxq] ci; (N[`qty]*N`px)>.ptr.LIM[`maxn] ci; (abs -1+N[`px]%.ptr.MID ./: si,'k)>.ptr.LIM[`coll] si);
bat:("j"$.z.n-a)%count N;
/ factor sigma: the full x'Sx against the O(k) update
x:(((.ptr.pos 5)+.ptr.rb 5)-.ptr.rs 5)*.ptr.MID[;3599];
a:.z.n; do[100000; .ptr.frisk x]; full:("j"$.z.n-a)%100000;
a:.z.n; do[100000; .ptr.dvar[x;1;1e6]]; inc:("j"$.z.n-a)%100000;
R:`checked`all`byev`stateless`factor`n`version!(
  `p50`p90`p99`p999`max`jitter!(.ptr.pct[pq;chk`ns],(max chk`ns),(.ptr.pct[.999;chk`ns])-.ptr.pct[.5;chk`ns]);
  `p50`p90`p99`p999`max!(.ptr.pct[pq;L`ns],max L`ns);
  (string key byev)!value byev;
  `perorder`batch!(per;bat);
  `full`incremental!(full;inc);
  count L; .z.K);
`:lat.json 0: enlist .j.j R;
-1 "per checked order, ns: ",-3!R`checked;
-1 "stateless, per order vs batch, ns: ",-3!R`stateless;
-1 "factor sigma, full vs O(k), ns: ",-3!R`factor;
exit 0
