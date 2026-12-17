/ feed.q - plays the session into the tickerplant: each second's NBBO first, then the order events up to that moment.
/ usage: q feed.q :5020 [-speed 30]      speed 30 plays the hour in two minutes
.ptr.live:1b; system"l ptr.q";
o:.Q.opt .z.x; .f.sp:$[`speed in key o;"J"$first o`speed;30];
.f.h:hopen`$":",first .z.x; .f.i:0; .f.k:-1; .f.t0:.z.p; .f.n:count .ptr.E;
.f.q:{[k] neg[.f.h](".u.upd";`quote;(.ptr.SYM;.ptr.NSY#k;.ptr.BID[;k];.ptr.ASK[;k]))};
.f.o:{[r] neg[.f.h](".u.upd";`ord;(r`sym;r`eid;r`cl;r`side;r`qty;r`px;r`ev;r`oid;r`t))};
.z.ts:{now:.f.sp*"j"$.z.p-.f.t0; k:(.ptr.SECS-1)&now div .ptr.NS;               / session time, ns, and its second
  if[k>.f.k; .f.q each (.f.k+1)+til k-.f.k; .f.k:k];                            / quotes before the orders they price
  j:.ptr.E[`t] bin now; if[j>=.f.i; .f.o .ptr.E .f.i+til 1+j-.f.i; .f.i:j+1];
  if[.f.i>=.f.n; system"t 0"; .f.h"::"; -1 "feed: session done, ",string[.f.n]," events"; exit 0]}   / a sync call flushes the async queue before exit
-1 "feed: ",string[.f.n]," events at ",string[.f.sp],"x";
\t 10
