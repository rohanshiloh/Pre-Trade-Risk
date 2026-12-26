/ dump.q - the tests. Run: q dump.q   (var.q and live_single.csv beside it)
system"l ptr.q";
.t.F:0;
.t.run:{[name;f;tol] r:@[{(1b;x[])};f;{(0b;x)}]; e:$[r 0;"f"$r 1;0w]; p:(e<=tol)&not null e;
  .t.F+:not p; -1 (56$name),$[p;"PASS  ";"FAIL  "],$[r 0;string e;"'",r 1];}
.t.v:{[a;b] max abs ("f"$a)-"f"$b};                                            / largest gap between two vectors
R:.ptr.R; RN:R where R[`ev]=`new; RS:.ptr.reasons R;

/ ---- the market and the stream
.t.run["NBBO: bid below ask, every name, every second";{$[all raze .ptr.BID<.ptr.ASK;0f;1f]};0];
.t.run["NBBO: first AAPL mid, as the mirror";{abs .ptr.MID[0;0]-182.41000000000003};1e-9];
.t.run["NBBO: last JPM mid, as the mirror";{abs .ptr.MID[7;3599]-198.675};1e-9];
.t.run["stream: 24,710 events, 9,752 of them new";{abs[24710-count .ptr.E]+abs 9752-count RN};0];
.t.run["stream: in time order, eids unique";{$[(all 0<=1_deltas .ptr.E`t)&(count distinct .ptr.E`eid)=count .ptr.E;0f;1f]};0];
.t.run["stream: event counts by type";{.t.v[(count each group .ptr.E`ev)`new`amd`cxl`cxd`fil`kil`unk;9752 883 3532 3290 7251 1 1]};0];
.t.run["aj: the asof NBBO is the second's quote";{n:select from .ptr.EQ where not null sym; .t.v[n`bid;.ptr.BID ./: (.ptr.SYM?n`sym),'n[`t] div .ptr.NS]};0];
.t.run["injected: 24 fat, 34 bad, 174 sweeps, 58 dups, 35 cross";{.t.v[count each .ptr.INJ;24 34 174 58 35]};0];
.t.run["PORT: 3,259 orders from the optimiser's h0";{abs 3259-count select from RN where cl=`PORT};0];
.t.run["PORT: opens on the first h0, AAPL shares";{abs .ptr.POS0[5;0]-349732};0];

/ ---- the risk model
.t.run["model: F market variance, as the mirror";{abs[.ptr.F[0;0]-0.00013825825880304994]%0.00013825825880304994};1e-9];
.t.run["model: F style variance, as the mirror";{abs[.ptr.F[1;1]-7.922417843788742e-05]%7.922417843788742e-05};1e-9];
.t.run["model: D, AAPL and NVDA, as the mirror";{.t.v[.ptr.D 0 2;0.00013445870116113572 0.0003901104149923297]%1e-4};1e-9];
.t.run["model: S symmetric, positive on the diagonal";{$[all 0<.ptr.SIG@'til 8;.t.v[raze .ptr.SIG;raze flip .ptr.SIG]%max raze .ptr.SIG;1f]};1e-12];
.t.run["dvar: O(k) update = full x'Sx";{x:(((.ptr.pos 5)+.ptr.rb 5)-.ptr.rs 5)*.ptr.MID[;3599];
  a:.ptr.dvar[x;1;-1e6]; b:{x mmu .ptr.SIG mmu x} @[x;1;-;1e6]; abs[a-b]%b};1e-12];
.t.run["Euler: contributions add to sigma";{e:.ptr.eod[] 5; abs[(sum e`contrib)-e`total]%e`total};1e-12];
.t.run["Euler: factor^2 + specific^2 = sigma^2";{e:.ptr.eod[] 5; abs[((e[`factor] xexp 2)+e[`specific] xexp 2)-e[`total] xexp 2]%e[`total] xexp 2};1e-9];

/ ---- the decisions, reason by reason, client by client
.t.run["accepted: 8,646 new orders";{abs 8646-sum RN`ok};0];
{[k;v] .t.run["reasons: ",(string k),", per client";{[k;v;x] .t.v[RS k;v]}[k;v];0]}'[`ok`kill`rate`qty`notional`collar`dup`cross`pos`gross`net`credit`factor`liquidity;
  (1756 1114 811 808 1037 3120;0 0 0 0 93 0;303 0 0 0 0 0;9 6 1 2 3 0;2 0 0 60 1 0;13 8 3 5 5 0;12 14 10 4 10 0;
   61 28 15 19 26 0;24 3 18 0 11 115;0 0 0 0 0 0;0 13 12 0 0 0;39 21 17 20 19 0;0 0 0 3 0 9;10 8 2 10 24 15)];
.t.run["amends: 784 pass, 71 to orders already gone";{.t.v[(count select from R where ev=`amd,ok;count select from R where ev=`amd,rsn=14);784 71]};0];
.t.run["burst: 93 pass, 300 throttled, 5 pos, 2 credit";{b:select from RN where oid within 18000 18399; .t.v[(count each group b`rsn)0 2 8 11;93 300 5 2]};0];
.t.run["PORT: MSFT oversold 98 times, META over 30% 17";{p:select from RN where cl=`PORT,rsn=8; .t.v[(count each group p`sym)`MSFT`META;98 17]};0];
.t.run["PORT: JPM held under 0.4 days of 10% ADV, 15 refused";{p:select from RN where cl=`PORT,rsn=13; $[all p[`sym]=`JPM;abs 15-count p;1f]};0];
.t.run["kill: no PROP order passes in its window";{count select from RN where cl=`PROP,t within 2400 2700*.ptr.NS,ok};0];
.t.run["evidence: the first refusal is RETL's META, notional";{e:first .ptr.evidence R; $[(e[`eid]=11)&(e[`reason]=`notional)&e[`cl]=`RETL;abs e[`val]-905670;1f]};1e-6];
.t.run["utilisation: no accepted order above 100%";{0f|max -1+raze exec u from R where ok,not null u[;0]};0];
.t.run["state: final positions, as the mirror";{.t.v[raze .ptr.pos;raze (-3400 -1600 -27000 1800 12800 9400 7400 -8600f;
  -5000 8200 -13800 -10200 10000 -9000 6200 7000f;4200 5200 -3000 13200 5000 -4000 2600 -3600f;
  -16200 -800 1200 3200 -8000 -4400 -5800 -2200f;6600 2000 11800 8400 -3200 -6600 -9600 -6600f;
  101358 405 511859 465360 217321 297454 394597 218662f)]};0];
.t.run["state: reserved = open orders, client by client";{o:select v:sum rem*px by c from .ptr.O where rsv; .t.v[.ptr.rn;0f^o[([] c:til 6)]`v]};1e-6];
.t.run["sigma at the close, PORT, as the mirror";{abs[((.ptr.eod[] 5)`total)-8208134.846632567]%8208134.846632567};1e-9];
.t.run["trading down: PORT over its limit sells, can't buy";{.ptr.run[.ptr.LIM;1b]; L:.ptr.LIM; L[`fact;5]:.9*(.ptr.eod[] 5)`total; `.ptr.L set L;
  e:last select from .ptr.E where cl=`PORT,ev=`new; k:(last .ptr.E`t) div .ptr.NS; e[`t]:last .ptr.E`t; e[`sym]:`AAPL; e[`qty]:(abs type e`qty)$1001;
  e[`px]:.ptr.MID[0;k]; e[`ev]:`new; e[`oid]:(abs type e`oid)$999999; e[`side]:(abs type e`side)$1; b:.ptr.check e;   / the buy first: refused, it changes nothing
  e[`side]:(abs type e`side)$-1; e[`oid]:e[`oid]+1; s:.ptr.check e; .ptr.R::.ptr.run[.ptr.LIM;1b]; $[(s`ok)&(12=b`rsn)&not b`ok;0f;1f]};0];
.t.run["kill: every parked order resolved by the close";{count .ptr.K};0];
.t.run["kill: parked orders stay reserved, $736,888 at the kill";{i:first exec eid from .ptr.E where ev=`kil; .ptr.reset[.ptr.LIM;1b];
  .ptr.on each (1+i)#.ptr.E; r:.ptr.rn 4; p:exec sum rem*px from .ptr.K where c=4; .ptr.R::.ptr.run[.ptr.LIM;1b]; abs[r-p]+abs r-736888};1e-6];

/ ---- the race: release on the request, or on the confirm
.t.run["conservative: nothing working goes unreserved";{max R`hid};0];
.t.run["optimistic: ALGO's peak hidden notional";{O:.ptr.run[.ptr.LIM;0b]; abs 167310-max exec hid from O where cl=`ALGO};1e-6];
.t.run["optimistic: the same decisions on this day";{O:.ptr.run[.ptr.LIM;0b]; sum O[`ok]<>R`ok};0];

/ ---- calibration
.t.run["collar 2.5% flat: 34 bad caught, 3 good refused";{.t.v[value first select tp,fp from .ptr.sweep enlist .025;34 3]};0];
.t.run["collar 3 sigma (1-minute vol): 34 caught, 0 refused";{.t.v[value first select tp,fp from .ptr.sweepv[60;enlist 3f];34 0]};0];
.t.run["hourly vol from 1-minute mids, NVDA";{abs .ptr.hv[60][2]-0.013094236607697625};1e-12];
.t.run["pct: nearest rank, as numpy inverted_cdf";{.t.v[.ptr.pct[.5 .9 .99;1+til 1000];500 900 990]};0];

/ ---- the limits log: which limit was in force at PORT's liquidity refusals
system"l gov.q";
.t.run["limits log: 13 of 15 refusals were right when made";{.t.v[(count .gov.B;sum .gov.B`over0);15 13]};0];
.t.run["limits log: as it reads now, none of them were";{sum .gov.B`over1};0];
.t.run["limits log: twice the gate used a limit since raised";{abs 2-sum 1e-9<abs (.gov.B`held)-.gov.B`was};0];
.t.run["limits log: one odd change, backdated and self-approved";{r:.lm.odd .gov.L; $[(1=count r)&all (first r)`late`alone;0f;1f]};0];

/ ---- the log: replay rebuilds the state, whole or from a crash
.t.run["replay: -11! rebuilds the end state";{.ptr.run[.ptr.LIM;1b]; S:.ptr.state[]; f:.ptr.wlog`:ptr.log; .ptr.reset[.ptr.LIM;1b]; -11!f; $[S~.ptr.state[];0f;1f]};0];
.t.run["recovery: replay 12,000, then go live";{S:.ptr.state[]; .ptr.reset[.ptr.LIM;1b]; -11!(12000;`:ptr.log);
  .ptr.on each 12000_.ptr.E; $[S~.ptr.state[];0f;1f]};0];
hdel`:ptr.log;
-1 $[.t.F;string[.t.F]," FAILED";"all passed"];
exit .t.F
