/ risk.q - the gate, live: subscribes to quotes and order events, runs every check, publishes each decision as `risk.
/ On start it replays the tickerplant log first, without publishing, so a restart rebuilds the state where it stopped.
/ usage: q risk.q :5020 -p 5022
.ptr.live:1b; system"l ptr.q";
.ptr.reset[.ptr.LIM;1b]; .ptr.MID:(.ptr.NSY;.ptr.SECS)#0n;                      / the NBBO comes off the wire
.live.h:hopen`$":",first .z.x; .live.pub:1b; .live.n:0;
.live.dec:{[r] d:.ptr.on `t`cl`sym`side`qty`px`ev`oid!r`et`cl`sym`side`qty`px`ev`oid; .live.n+:1;
  if[.live.pub; neg[.live.h](".u.upd";`risk;(r`sym;r`eid;r`cl;r`ev;r`oid;d`ok;.ptr.RS d`rsn;d`val;d`lim;d`msk),d`u)];}
.live.tab:{[t;x] c:.live.cols t; $[98=type x;x;0>type first x;enlist c!x;flip c!x]}  / live: a table; from the log: lists
upd:{[t;x] if[not t in`quote`ord; :()]; x:.live.tab[t;x];
  $[t=`quote;{.[`.ptr.MID;(.ptr.SYM?x`sym;x`k);:;(x[`bid]+x`ask)%2]} each x;.live.dec each x];}
.live.start:{[] s:.live.h"(.u.sub[`quote;`];.u.sub[`ord;`];.u.i;.u.L)";
  .live.cols:`quote`ord!cols each (last s 0;last s 1);
  .live.pub:0b; if[not null s 3; -11!(s 2;s 3)]; .live.pub:1b;
  -1 "risk: replayed ",string[.live.n]," events from the log; live from here";}
.live.start[];
