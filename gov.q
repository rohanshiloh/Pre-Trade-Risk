/ gov.q - the governance record: a log of limit changes, and the refusals it has to explain. Run after ptr.q; needs limits.q beside it.
/ Made up like the rest of the day. PORT's liquidity limit is 0.4 days from the start. At 11 minutes 42 seconds risk1 records a
/ rise to 0.41, dates it a minute before the first refusal, and approves it alone. Nobody tells the gate, which goes on using 0.4
system"l limits.q";
.gov.L:([] rec:0 702000000000; eff:0 585000000000; id:`PORT`PORT; lim:`liquidity`liquidity; val:.4 .41; who:`risk`risk1; ok:`cro`risk1; why:`policy`raised);
/ PORT's liquidity refusals as questions for the log: when, how many days it would have taken, and the limit the gate used
.gov.Q:select id:cl,lim:`liquidity,t,used:val,held:lim from .ptr.R where ev=`new,cl=`PORT,rsn=13;
.gov.B:.lm.both[.gov.L;.gov.Q];                                                / over the limit then, and as the log reads now
