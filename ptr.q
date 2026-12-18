/ ptr.q - pre-trade risk: every order, every check, in q.
/ VaR was a quantile of yesterday's P&L, xVA an expectation over every future date. Pre-trade risk is a yes or a no,
/ per order, before it leaves the building, against state that every fill changes.
/ Needs var.q (the generator, from var-agg) and live_single.csv (the optimiser's run, from port-opt-stack) beside it.
system"l var.q";

/ ======================= the market: the optimiser's eight names, NBBO once a second =======================
.ptr.SYM:`AAPL`MSFT`NVDA`AMZN`TSLA`META`GOOGL`JPM; .ptr.NSY:8;
.ptr.P0:182.4 418.1 121.7 178.9 244.3 503.6 166.2 201.8;                      / opt.q's last prices
.ptr.VOL:.25 .22 .45 .3 .55 .32 .28 .22;                                       / annual
.ptr.SECS:3600; .ptr.NS:1000000000; .ptr.T:.ptr.SECS*.ptr.NS;                 / one hour of session, in nanoseconds
.ptr.SG:.ptr.VOL%sqrt 252*23400; .ptr.HW:.0002;                               / per-second vol; half spread, 2bp
.ptr.ADV:5.5e7 2.2e7 2.5e8 4.5e7 9e7 1.4e7 2.8e7 9e6;                          / average daily volume, shares
/ two factors drive the names: market, and a style factor (growth long, value short), plus specific moves
.ptr.B:(1.1 .5;1 .5;1.6 1;1.2 .7;1.8 1;1.25 .8;1.05 .6;.9 -1f);               / B: names x factors
.ptr.FV:.15 .08%sqrt 252*23400;                                                / true factor vols, per second
.ptr.SV:sqrt (.ptr.SG*.ptr.SG)-(.ptr.B*.ptr.B) mmu .ptr.FV*.ptr.FV;           / specific vols: total vol is VOL
.ptr.tick:{.01*floor .5+100*x};                                                / round to the cent
/ mkt: one normal per factor and per name each second (Park-Miller, seed 5); a name's return is B f + specific;
/ mids compound from P0, and bid and ask sit a half-spread either side, rounded outwards to the cent
.ptr.mkt:{[] Z:.ptr.SECS cut .var.z[5;(2+.ptr.NSY)*.ptr.SECS];
  r:(.ptr.B mmu .ptr.FV*Z 0 1)+.ptr.SV*Z 2+til .ptr.NSY; m:.ptr.P0*exp sums each r;
  b:.01*floor (100*m)*1-.ptr.HW; a:.01*ceiling (100*m)*1+.ptr.HW; (b;a;(b+a)%2)}
.ptr.BA:.ptr.mkt[]; .ptr.BID:.ptr.BA 0; .ptr.ASK:.ptr.BA 1; .ptr.MID:.ptr.BA 2;
/ the NBBO as the tickerplant carries it: one row per name per second
.ptr.Q:`time xasc raze {[i] ([] time:.ptr.NS*til .ptr.SECS; sym:.ptr.SECS#.ptr.SYM i; bid:.ptr.BID i; ask:.ptr.ASK i)} each til .ptr.NSY;

/ ======================= the risk model: estimated as a vendor would, B known =======================
/ cross-sectional OLS on st-second returns gives factor returns; F is their covariance, D the residual variances; hz ahead
.ptr.riskmodel:{[st;hz] r:1_'deltas each log .ptr.MID[;st*til .ptr.SECS div st]; tB:flip .ptr.B;
  f:(inv tB mmu .ptr.B) mmu tB mmu r; e:r-.ptr.B mmu f; fc:f-avg each f;
  (((fc mmu flip fc)%count first f)*hz%st;(var each e)*hz%st)}
.ptr.FD:.ptr.riskmodel[60;23400]; .ptr.F:.ptr.FD 0; .ptr.D:.ptr.FD 1;          / one day ahead
.ptr.SIG:(.ptr.B mmu .ptr.F mmu flip .ptr.B)+.ptr.D*"f"$(til .ptr.NSY)=/:til .ptr.NSY;   / B F B' + D
.ptr.frisk:{[x] sqrt x mmu .ptr.SIG mmu x}                                      / one-day sigma, $: not a VaR
/ the variance after adding d dollars of name s, in O(k): g = F B'x is cached once per client
.ptr.dvar:{[x;s;d] g:.ptr.F mmu (flip .ptr.B) mmu x; bs:.ptr.B s;
  (x mmu .ptr.SIG mmu x)+(2*d*(bs mmu g)+.ptr.D[s]*x s)+d*d*(bs mmu .ptr.F mmu bs)+.ptr.D s}
/ Euler: contributions x_i (Sx)_i / sigma add to sigma exactly, because sigma is smooth and homogeneous of degree one
.ptr.euler:{[x] v:.ptr.SIG mmu x; s:sqrt x mmu v;
  `total`factor`specific`contrib!(s;sqrt x mmu .ptr.B mmu .ptr.F mmu (flip .ptr.B) mmu x;sqrt sum .ptr.D*x*x;x*v%s)}

/ ======================= the order stream =======================
.ptr.CL:`ALGO`HFND`PENS`RETL`PROP`PORT; .ptr.NCL:6; .ptr.CW:.3 .5 .65 .8; .ptr.N:6000;
.ptr.NAV:5e8; .ptr.T0:600*.ptr.NS;                                              / PORT: the optimiser's book, from ten minutes in
.ptr.EV:`new`amd`cxl`cxd`fil`kil`unk;
/ blk: a block of events as a table; an atom argument is stretched to the longest list
.ptr.blk:{[tt;c;s;d;q;p;e;o] n:max count each (tt;c;s;d;q;p;o);
  ([] t:n#tt; cl:n#.ptr.CL c; sym:n#.ptr.SYM s; side:n#d; qty:n#"f"$q; px:n#"f"$p; ev:n#e; oid:n#o)}
/ the optimiser's live run: h0 (held) and h (target), eight rows a snapshot, names in .ptr.SYM order
.ptr.OB:("NSFFFFFF";enlist",")0:`:live_single.csv;
.ptr.OT:{.ptr.T0+x-first x} "j"$.ptr.OB[`time] where 0=(til count .ptr.OB) mod .ptr.NSY;
.ptr.OH0:.ptr.NSY cut .ptr.OB`h0; .ptr.OH:.ptr.NSY cut .ptr.OB`h;
/ each move in the optimiser's h0 is a fill; the order behind it left 1ms after the snapshot before
.ptr.portflow:{[] d:1_deltas .ptr.OH0; ks:raze {[k;r] k,/:where 1e-6<abs r}'[til count d;d];
  k:ks[;0]; s:ks[;1]; dv:d ./: ks; t:1000000+.ptr.OT k; m:.ptr.MID ./: s,'t div .ptr.NS;
  sd:?[dv>0;1;-1]; q:floor .5+(abs[dv]*.ptr.NAV)%m; px:.ptr.tick m*1+sd*.001; i:where q>0;
  o:(4*.ptr.N)+til count i;
  (.ptr.blk[t i;5;s i;sd i;q i;px i;`new;o]; .ptr.blk[(.ptr.OT 1+k i)-1000000;5;s i;sd i;q i;px i;`fil;o])}
.ptr.POS0:@[(.ptr.NCL;.ptr.NSY)#0f;5;:;"f"$floor .5+((first .ptr.OH0)*.ptr.NAV)%.ptr.MID[;.ptr.T0 div .ptr.NS]];   / PORT opens on the first h0
/ draws: twelve uniforms per order (seed 17). U0 time, U1 client, U2 name, U3 side, U4 size, U5 passive offset,
/ U6 its fate (fill, two partials, cancel, amend), U7 delay, U8 late fill and amended size, U9 amended price,
/ U10 the injected faults (fat finger, bad price, duplicate, self-cross), U11 a sweep and the bad price's distance
.ptr.draws:{[] U:.ptr.N cut .var.u[17;12*.ptr.N];                              / twelve uniforms per order
  D:`t`cl`sy`sd!(floor U[0]*.ptr.T;"j"$sum U[1]>/:.ptr.CW;floor U[2]*.ptr.NSY;?[U[3]<.5;1;-1]);
  D[`fat]:U[10]<.004; D[`bad]:(U[10]>=.004)&U[10]<.01; D[`sw]:(not D`bad)&U[11]<.03;
  D[`du]:(U[10]>=.01)&U[10]<.018; D[`wa]:(U[10]>=.018)&U[10]<.024;
  m:.ptr.MID ./: D[`sy],'D[`t] div .ptr.NS;                                     / the mid when the order is sent
  off:?[D`bad;.03+.12*U 11;?[D`sw;((2.5*.ptr.SG D`sy)*60)*U 5;neg .002*U 5]];  / a bad price, a sweep, or passive
  D[`px]:.ptr.tick m*1+D[`sd]*off; q:200f*1+floor U[4]*10; D[`q]:?[D`fat;100*q;q];
  D[`d]:1000000000+floor U[7]*29e9;                                             / 1 to 30 seconds to the next event
  D[`f1]:U[6]<.25; D[`f2]:(U[6]>=.25)&U[6]<.4; D[`cx]:((U[6]>=.4)&U[6]<.7)|U[6]>=.85; D[`am]:(U[6]>=.7)&U[6]<.85;
  D[`late]:D[`cx]&U[8]<.1; D[`aq]:200f*1+floor U[8]*10; D[`apx]:.ptr.tick D[`px]*1+(D[`sd]*U[9]-.5)*.002;
  D[`af]:D[`am]&U[9]<.5; D}
/ gen: the stream. Each order's fate adds its follow-ups (fills, cancels and confirms, amends), then the injected
/ duplicates and crosses, ALGO's burst, PORT's orders from the optimiser, and PROP's kill and unkill; sorted by time
.ptr.gen:{[] D:.ptr.draws[]; N:.ptr.N; NS:.ptr.NS; d:D`d;
  X:([] t:D`t; cl:.ptr.CL D`cl; sym:.ptr.SYM D`sy; side:D`sd; qty:D`q; px:D`px; ev:N#`new; oid:til N);   / the originals
  A:update qty:D`aq,px:D`apx from X;                                            / the same orders, as amended
  b:{[x;i;dt;e] update t:t+dt,ev:e from x i};
  B:enlist X;
  i:where D`f1; B,:enlist b[X;i;d i;`fil];
  i:where D`f2; B,:enlist b[update qty:qty%2 from X;i;(d i) div 2;`fil]; B,:enlist b[update qty:qty%2 from X;i;d i;`fil];
  i:where D`cx; B,:enlist b[X;i;d i;`cxl];
  i:where D`late; B,:enlist b[X;i;1000000+d i;`fil];
  i:where D[`cx]&not D`late; B,:enlist b[X;i;2000000+d i;`cxd];
  i:where D`am; B,:enlist b[A;i;(d i) div 2;`amd];
  i:where D`af; B,:enlist b[A;i;d i;`fil];
  i:where D[`am]&not D`af; B,:enlist b[A;i;d i;`cxl]; B,:enlist b[A;i;2000000+d i;`cxd];
  i:where D`du; B,:enlist update oid:N+oid from b[X;i;50000000;`new];          / a duplicate, 50ms on
  i:where D`wa; B,:enlist update side:neg side,oid:(2*N)+oid from b[X;i;100000000;`new];   / the other side, 100ms on
  j:til 400; bt:(1800*NS)+j*500000; bs:j mod .ptr.NSY; bd:?[0=j mod 2;1;-1];   / ALGO's burst: 400 orders in 200ms
  bpx:.ptr.tick (.ptr.MID ./: bs,'bt div NS)*1-bd*.001; bq:100f+j div .ptr.NSY;
  B,:(.ptr.blk[bt;0;bs;bd;bq;bpx;`new;(3*N)+j]; .ptr.blk[bt+5*NS;0;bs;bd;bq;bpx;`cxl;(3*N)+j];
      .ptr.blk[bt+2000000+5*NS;0;bs;bd;bq;bpx;`cxd;(3*N)+j]);
  B,:.ptr.portflow[];
  B,:(update sym:` from .ptr.blk[enlist 2400*NS;4;0;0;0;0;`kil;-1]; update sym:` from .ptr.blk[enlist 2700*NS;4;0;0;0;0;`unk;-1]);
  E:raze B; E:E iasc E`t; E:update t:(.ptr.T-1)&t from E;                     / stable sort; follow-ups past the close stamped at it
  (update eid:i from E;`fat`bad`sweep`dup`cross!where each D`fat`bad`sw`du`wa)}
.ptr.G:.ptr.gen[]; .ptr.E:.ptr.G 0; .ptr.INJ:.ptr.G 1;
/ each order with the NBBO that prevailed when it arrived: an asof join against the quote stream
.ptr.EQ:aj[`sym`t;.ptr.E;select sym,t:time,bid,ask from .ptr.Q];

/ ======================= limits: per client, per name =======================
.ptr.RS:`ok`kill`rate`qty`notional`collar`dup`cross`pos`gross`net`credit`factor`liquidity`unknown;
.ptr.LIM:`maxq`maxn`coll`posl`poss`gross`net`cred`fact`liq`rate`dupw`ratew!(
  25000 25000 25000 25000 25000 1e5;                                           / shares per order
  2e6 2e6 3e6 7e5 2e6 1e7;                                                     / notional per order
  .ptr.NSY#.025;                                                               / price collar, fraction of NBBO mid, per name
  6e6 6.5e6 2.7e6 3.2e6 4e6 1.5e8;                                             / long $ per name, worst case: PORT's is 30% of NAV
  6e6 6.5e6 2.7e6 3.2e6 4e6 1;                                                 / short $ per name: PORT is long-only
  2.3e7 2.45e7 1.3e7 1.5e7 1.8e7 5.5e8;                                        / gross: positions plus open orders, $
  1.15e7 4.2e6 4.5e6 1.2e7 7e6 5.5e8;                                          / net, $
  3.8e6 3.3e6 2.4e6 2e6 2.8e6 3e7;                                             / credit: open-order notional, $
  2.38e5 1.5e5 1.14e5 1.8e5 1.3e5 9e6;                                         / factor: one-day sigma of B F B' + D, $
  .01 .01 .01 .01 .01 .4;                                                      / liquidity: days to liquidate at 10% of ADV
  100 50 50 50 50 50;                                                          / messages per trailing second
  1000000000;1000000000)                                                       / duplicate and throttle windows, ns

/ ======================= state: positions, reservations, open orders =======================
/ an open order, keyed on oid: client, name, side, shares remaining, price; live until a cancel is requested,
/ rsv while its exposure is reserved (under the optimistic policy a cancel request releases it)
.ptr.OS:([oid:`long$()] c:`long$(); s:`long$(); sd:`long$(); rem:`float$(); px:`float$(); live:`boolean$(); rsv:`boolean$());
/ reset: a clean state for a run. pos positions in shares; rb and rs reserved buy and sell shares; rn reserved $;
/ O open orders; K orders parked by the kill switch; M message times per client (the throttle); RC recent orders (dups)
.ptr.reset:{[L;cons] `.ptr.L set L; `.ptr.cons set cons; z:(.ptr.NCL;.ptr.NSY)#0f;
  `.ptr.pos set .ptr.POS0; `.ptr.rb set z; `.ptr.rs set z; `.ptr.rn set .ptr.NCL#0f;
  `.ptr.O set .ptr.OS; `.ptr.K set .ptr.OS; `.ptr.kill set .ptr.NCL#0b;
  `.ptr.M set .ptr.NCL#enlist`long$(); `.ptr.RC set ([] c:`long$(); t:`long$(); s:`long$(); sd:`long$(); qt:`float$(); px:`float$());}
.ptr.row:{[tb;k] (enlist[`oid]!enlist k),tb k}                                 / a keyed row as a dict, key included
.ptr.res:{[o;sg] $[1=o`sd;.[`.ptr.rb;(o`c;o`s);+;sg*o`rem];.[`.ptr.rs;(o`c;o`s);+;sg*o`rem]];
  @[`.ptr.rn;o`c;+;sg*(o`rem)*o`px];}                                          / sg 1 reserves, -1 releases

/ ======================= the engine: one handler per event =======================
/ every handler answers with one row: accepted, the first reason, a bit mask of every failure, the first failure's
/ value and limit, $ working but not reserved, and the utilisation of each book limit
.ptr.out:{[ok;r;m;v;l;h;u] `ok`rsn`msk`val`lim`hid`u!(ok;r;m;"f"$v;"f"$l;"f"$h;u)}
.ptr.pass:.ptr.out[1b;0;0;0;0;0;6#0n]; .ptr.unk:.ptr.out[0b;14;0;0;0;0;6#0n];
/ on: one event in, one decision out. new and amd go through the checks; fills, cancels and the kill switch move state
.ptr.on:{[e] tt:e`t; ci:.ptr.CL?e`cl; ev:e`ev; kk:e`oid;
  if[ev in`new`amd`cxl; @[`.ptr.M;ci;{[x;y;t] (x where x>y),t}[;tt-.ptr.L`ratew;tt]]];
  $[ev=`kil;.ptr.onkil ci;
    ev=`unk;[@[`.ptr.kill;ci;:;0b]; .ptr.pass];
    ev=`fil;.ptr.onfil[kk;e`qty];
    ev=`cxd;.ptr.oncxd kk;
    ev=`cxl;.ptr.oncxl kk;
    .ptr.check e]}
.ptr.onkil:{[ci] @[`.ptr.kill;ci;:;1b];                                        / the mass cancel: park the orders, still reserved,
  `.ptr.K set .ptr.K,update live:0b from select from .ptr.O where c=ci;          / since they can fill until the venue confirms
  `.ptr.O set delete from .ptr.O where c=ci; .ptr.pass}
.ptr.onfil:{[kk;qq] o:.ptr.row[.ptr.K;kk];
  if[not null o`c; f:qq&o`rem; .[`.ptr.pos;(o`c;o`s);+;f*o`sd];               / the venue filled it before the mass cancel landed
    if[o`rsv; .ptr.res[o;-1]]; o[`rem]-:f; if[o`rsv; .ptr.res[o;1]];
    $[0>=o`rem;[if[o`rsv; .ptr.res[o;-1]]; `.ptr.K set delete from .ptr.K where oid=kk];`.ptr.K upsert o]; :.ptr.pass];   / done: release, forget
  o:.ptr.row[.ptr.O;kk]; if[null o`c; :.ptr.unk];                              / never reached the venue
  f:qq&o`rem; .[`.ptr.pos;(o`c;o`s);+;f*o`sd];
  if[o`rsv; .ptr.res[o;-1]]; o[`rem]-:f; if[o`rsv; .ptr.res[o;1]];
  $[0>=o`rem;[if[o`rsv; .ptr.res[o;-1]]; `.ptr.O set delete from .ptr.O where oid=kk];`.ptr.O upsert o];
  .ptr.pass}
.ptr.oncxd:{[kk] o:.ptr.row[.ptr.K;kk];                                        / the mass cancel confirmed: release, forget
  if[not null o`c; if[o`rsv; .ptr.res[o;-1]]; `.ptr.K set delete from .ptr.K where oid=kk; :.ptr.pass];
  o:.ptr.row[.ptr.O;kk]; if[null o`c; :.ptr.unk];
  if[o`rsv; .ptr.res[o;-1]]; `.ptr.O set delete from .ptr.O where oid=kk; .ptr.pass}
.ptr.oncxl:{[kk] o:.ptr.row[.ptr.O;kk]; if[(null o`c)|not o`live; :.ptr.unk];
  o[`live]:0b; if[not .ptr.cons; .ptr.res[o;-1]; o[`rsv]:0b];                  / optimistic: release on the request
  `.ptr.O upsert o; .ptr.pass}

/ the exposures an order would leave: worst-case $ long and short in the name, gross, net, credit, factor sigma, liquidity
.ptr.expo:{[ci;si;dd;dq;dn;k] mids:.ptr.MID[;k]; mid:mids si;
  lq:(.ptr.pos[ci;si]+.ptr.rb[ci;si])+$[dd=1;dq;0f]; sq:neg (.ptr.pos[ci;si]-.ptr.rs[ci;si])-$[dd=-1;dq;0f];   / worst-case shares
  x:(((.ptr.pos ci)+.ptr.rb ci)-.ptr.rs ci)*mids; x[si]+:dd*dn;                  / dollars per name, the order filled
  (lq*mid;sq*mid;((abs[.ptr.pos ci] mmu mids)+.ptr.rn ci)+dn;abs ((((.ptr.pos ci)+.ptr.rb ci)-.ptr.rs ci) mmu mids)+dd*dn;.ptr.rn[ci]+dn;
   .ptr.frisk x;(lq|sq)%.1*.ptr.ADV si)}                                        / the last: days to liquidate at 10% of ADV
/ the checks, in order; the first failure is the reason, every failure goes in the mask
.ptr.check:{[e] tt:e`t; ci:.ptr.CL?e`cl; si:.ptr.SYM?e`sym; dd:e`side; qq:e`qty; pp:e`px; ev:e`ev; kk:e`oid; L:.ptr.L; o:();
  if[ev=`amd; o:.ptr.row[.ptr.O;kk]; if[(null o`c)|(not o`live)|not (o`c`s`sd)~(ci;si;dd); :.ptr.unk]];   / an amend must match its order
  dq:$[ev=`amd;qq-o`rem;qq]; dn:$[ev=`amd;(qq*pp)-(o`rem)*o`px;qq*pp]; f:();
  if[.ptr.kill ci; f,:enlist(1;1f;0f)];   / 1 kill: the client is switched off
  if[(n:count .ptr.M ci)>L[`rate] ci; f,:enlist(2;n;L[`rate] ci)];   / 2 rate: messages in the trailing second
  if[qq>L[`maxq] ci; f,:enlist(3;qq;L[`maxq] ci)];   / 3 qty: shares in one order
  if[(qq*pp)>L[`maxn] ci; f,:enlist(4;qq*pp;L[`maxn] ci)];   / 4 notional: dollars in one order
  if[(null dv)|(dv:abs -1+pp%.ptr.MID[si;tt div .ptr.NS])>L[`coll] si; f,:enlist(5;dv;L[`coll] si)];   / no valid reference price: fail closed
  if[ev=`new; if[count select from .ptr.RC where c=ci,t>tt-L`dupw,s=si,sd=dd,qt=qq,px=pp; f,:enlist(6;1f;0f)]];
  h:exec sum rem*px from .ptr.O where c=ci,not rsv;                            / working at the venue, not reserved
  w:select from (0!.ptr.O) where oid<>kk,c=ci,s=si,live,sd=neg dd,0<=dd*pp-px;   / crosses: buy at or above, sell at or below
  if[count w; f,:enlist(7;first w`px;pp)];   / 7 cross: it would trade against the client's own order
  x:.ptr.expo[ci;si;dd;dq;dn;tt div .ptr.NS]; lm:L[`gross`net`cred`fact`liq][;ci];   / the book as if the order filled
  $[x[0]>L[`posl] ci;f,:enlist(8;x 0;L[`posl] ci);x[1]>L[`poss] ci;f,:enlist(8;x 1;L[`poss] ci);::];   / 8 pos: long or short $ in the name
  f,:raze {[x;lm;j] $[x[j]>lm j;enlist(9+j;x j;lm j);()]}[2_x;lm] each til 5;   / 9 to 13: gross, net, credit, factor, liquidity
  u:((x[0]%L[`posl] ci)|x[1]%L[`poss] ci),(2_x)%lm;   / utilisation of each limit, for the dashboard
  s0:.ptr.frisk (((.ptr.pos ci)+.ptr.rb ci)-.ptr.rs ci)*.ptr.MID[;tt div .ptr.NS];   / the book's sigma without the order
  f:f where not (f[;0]=12)&x[5]<s0;                                            / trading down: an order that lowers sigma passes the factor limit
  if[$[ev=`amd;(qq<=o`rem)&pp=o`px;0b]; f:f where f[;0] in 1 2];              / risk-reducing amend: only the kill switch and the throttle stop it
  if[count f; r:first f; :.ptr.out[0b;r 0;sum `long$2 xexp f[;0];r 1;r 2;h;u]];   / refused: nothing is reserved
  $[ev=`new;[o:`oid`c`s`sd`rem`px`live`rsv!(kk;ci;si;dd;qq;pp;1b;1b); .ptr.res[o;1]; `.ptr.O upsert o;   / accepted: a new order reserves and opens
      `.ptr.RC set (select from .ptr.RC where t>tt-L`dupw),([] c:enlist ci; t:enlist tt; s:enlist si; sd:enlist dd; qt:enlist qq; px:enlist pp)];
    [.ptr.res[o;-1]; o[`rem]:qq; o[`px]:pp; .ptr.res[o;1]; `.ptr.O upsert o]];   / an amend swaps the old reservation for the new
  .ptr.out[1b;0;0;0;0;h;u]}

/ ======================= runs =======================
.ptr.run:{[L;cons] .ptr.reset[L;cons]; .ptr.E,'.ptr.on each .ptr.E}           / every event with its decision
if[not @[value;`.ptr.live;0b]; .ptr.R:.ptr.run[.ptr.LIM;1b]];                     / the batch run; live processes skip it
/ results: refusals by reason and client; the evidence rows; nearest-rank percentiles; peak utilisation; the close
.ptr.reasons:{[R] .ptr.RS[til 15]!{[R;k] {[R;k;c] count select from R where ev=`new,rsn=k,cl=c}[R;k] each .ptr.CL}[R] each til 15}
.ptr.evidence:{[R] select eid,t,cl,sym,ev,side,qty,px,reason:.ptr.RS rsn,val,lim,fails:{.ptr.RS where 15#reverse 0b vs x}'[msk] from R where ev in`new`amd,not ok}
.ptr.pct:{[p;x] asc[x] -1+ceiling p*count x}                                   / nearest rank: numpy's inverted_cdf
.ptr.util:{[R] select pos:max u[;0],gross:max u[;1],net:max u[;2],credit:max u[;3],factor:max u[;4],liquidity:max u[;5] by cl from R where not null u[;0]}
.ptr.eod:{[] {[c] .ptr.euler (((.ptr.pos c)+.ptr.rb c)-.ptr.rs c)*.ptr.MID[;.ptr.SECS-1]} each til .ptr.NCL}

/ ======================= calibration: the collar alone, on every new order of the flow clients =======================
.ptr.hv:{[st] r:1_'deltas each log .ptr.MID[;st*til .ptr.SECS div st]; (dev each r)*sqrt 3600%st}   / hourly vol from st-second mids
.ptr.collar:{[] n:select from .ptr.E where ev=`new,cl<>`PORT; s:.ptr.SYM?n`sym;
  dv:abs -1+n[`px]%.ptr.MID ./: s,'n[`t] div .ptr.NS; bad:(n[`oid]<3*.ptr.N)&(n[`oid] mod .ptr.N) in .ptr.INJ`bad; (dv;bad;s)}
/ sweep: bad prices caught (tp) and good orders refused (fp) at each flat collar cs; sweepv the same at k hourly sigmas
.ptr.sweep:{[cs] x:.ptr.collar[]; ([] c:cs; tp:{[x;c] sum x[1]&x[0]>c}[x] each cs; fp:{[x;c] sum (not x 1)&x[0]>c}[x] each cs)}
.ptr.sweepv:{[st;ks] x:.ptr.collar[]; h:(.ptr.hv st) x 2;
  ([] k:ks; tp:{[x;h;k] sum x[1]&x[0]>k*h}[x;h] each ks; fp:{[x;h;k] sum (not x 1)&x[0]>k*h}[x;h] each ks)}

/ ======================= operations: a tickerplant log, replayed with -11! =======================
upd:{[tb;x] if[tb=`ord; .ptr.on each x];}   / the tickerplant's handler: -11! calls it once per logged message
.ptr.wlog:{[f] f set (); h:hopen f; {[h;r] h enlist(`upd;`ord;enlist r)}[h] each .ptr.E; hclose h; f}   / write the day's events as a tickerplant log
.ptr.state:{[] (.ptr.pos;.ptr.rb;.ptr.rs;.ptr.rn;.ptr.O;.ptr.K;.ptr.kill)}   / everything a replay must rebuild
