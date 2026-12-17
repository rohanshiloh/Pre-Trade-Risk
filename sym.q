/ pre-trade-risk : the tickerplant's schema. tick.q loads it from tick/sym.q (a link to this file).
/ Every table opens with `time`sym; the tickerplant stamps time on receipt, so publishers send every column except time.
quote:([]                                   / NBBO, once a second per name
  time:`timespan$(); sym:`g#`symbol$(); k:`long$(); bid:`float$(); ask:`float$() )
ord:([]                                     / order events: new, amd, cxl, cxd, fil; kil and unk from the desk
  time:`timespan$(); sym:`g#`symbol$(); eid:`long$(); cl:`symbol$(); side:`long$();
  qty:`float$(); px:`float$(); ev:`symbol$(); oid:`long$(); et:`long$() )      / et: session time, ns
risk:([]                                    / one decision per order event, from the gate
  time:`timespan$(); sym:`g#`symbol$(); eid:`long$(); cl:`symbol$(); ev:`symbol$(); oid:`long$();
  ok:`boolean$(); reason:`symbol$(); val:`float$(); lim:`float$(); msk:`long$();
  upos:`float$(); ugross:`float$(); unet:`float$(); ucred:`float$(); ufact:`float$(); uliq:`float$() )   / utilisation, value over limit
