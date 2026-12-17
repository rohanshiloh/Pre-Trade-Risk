/ mon.q - the desk's console: refusals, evidence, utilisation, a client's book, the kill switch, and live = batch.
/ usage: q mon.q      (TP 5020, RDB 5021, RISK 5022)
rdb:hopen`::5021; tp:hopen`::5020; gate:hopen`::5022;
rej:{rdb"select n:count i by reason,cl from risk where not ok,ev in`new`amd"}                 / refusals by reason and client
ev:{[n] rdb({select [neg x] time,eid,cl,sym,ev,reason,val,lim from risk where not ok,ev in`new`amd};n)}   / the last n
util:{rdb"select pos:max upos,gross:max ugross,net:max unet,credit:max ucred,factor:max ufact,liquidity:max uliq by cl from risk where ok,not null upos"}
book:{[c] gate({[c] i:.ptr.CL?c; k:last where not null .ptr.MID 0; p:.ptr.pos i;               / shares and dollars, at the last mid
  flip`sym`shares`dollars!(.ptr.SYM;p;p*.ptr.MID[;k])};c)}
sigma:{[c] gate({[c] i:.ptr.CL?c; k:last where not null .ptr.MID 0;                                  / one-day sigma, factor and specific
  .ptr.euler (((.ptr.pos i)+.ptr.rb i)-.ptr.rs i)*.ptr.MID[;k]};c)}
kill:{[c] neg[tp](".u.upd";`ord;(`;-1;c;0;0f;0f;`kil;-1;0))}                                 / from the desk, through the tickerplant
unkill:{[c] neg[tp](".u.upd";`ord;(`;-1;c;0;0f;0f;`unk;-1;0))}
same:{[] .ptr.live:0b; system"l ptr.q"; L:rdb"select eid,ok,reason,msk,val,lim from risk where eid>=0";   / every live decision, against the batch run
  B:select eid,ok,reason:.ptr.RS rsn,msk,val,lim from .ptr.R where eid in L`eid;
  if[count[L]<>count B; :"live has ",string[count L]," decisions, batch ",string count B];
  d:sum not (&/)((L`ok)=B`ok;(L`reason)=B`reason;(L`msk)=B`msk;(L[`val]~'B`val)|1e-9>abs (L`val)-B`val;(L[`lim]~'B`lim)|1e-9>abs (L`lim)-B`lim);
  $[0=d;"live = batch: ",string[count L]," decisions, every pass, reason, mask, value and limit";"live and batch differ at ",string[d]," events"]}
-1 "mon: rej[]  ev 10  util[]  book`PORT  sigma`PORT  kill`PROP  unkill`PROP  same[]";
