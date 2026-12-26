/ limits.q - which limit was in force? A log of limit changes, with two times: when a change was recorded, and when it takes effect.
/ One time is not enough. A change recorded after a breach but dated before it makes the breach vanish, unless you can ask
/ what the log said at the moment. Shared by parts III and V: id is a client or an account, t and the log's times any one type.
/ rows asked about carry id, lim, t and used. log columns: rec eff id lim val who ok why   (who changed it, who approved it, and the reason)
/ at: for rows with id, lim and t, the limit in force at t, using only changes recorded by k. The latest record wins a tie
.lm.at:{[L;k;x] aj[`id`lim`eff;update eff:t from x;`id`lim`eff`rec xasc select from L where rec<=k]}
.lm.now:{[L;x] .lm.at[L;max L`rec;x]}                                          / as the log reads today
.lm.then:{[L;x] raze {[L;r] .lm.at[L;r`t;enlist r]}[L] each x}                 / as it read at each row's own moment
/ both: was the amount used over the limit, by the log as it stood and as it reads now? With no limit on file the answer is yes
.lm.both:{[L;x] a:.lm.then[L;x]; n:.lm.now[L;x]; update over0:used>was,over1:used>is from update was:a`val,is:n`val from x}
.lm.odd:{[L] select from (update late:rec>eff,alone:(null ok)|who=ok from L) where late|alone}   / backdated, or approved by no one else
