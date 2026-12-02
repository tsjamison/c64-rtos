1 rem rtos test 13: garbage collection while tasks switch
2 rem two tasks churn strings in a small string space, so
3 rem garbage collection runs often, and check them.
4 rem mb+11/12 = errors, mb+13/14 = check rounds
5 if peek(52991)<>42 then poke 52991,42:poke 56,peek(50)+12:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 13: garbage collection":print
100 q=usr(14),0,4:p=usr(12),0,1:rem main above the children
110 gosub 9600:a=nx:r=1:t=usr(2):gosub 9640:if t=255 then 5000
120 gosub 9600:b=nx:r=2:t=usr(2):gosub 9640:if t=255 then 5000
130 q=usr(22),1200:poke mb+20,1:q=usr(22),30
140 n$="task a: strings intact after"+str$(peek(mb+13))+" checks"
150 ok=peek(mb+11)=0 and peek(mb+13)>=1:gosub 9000
160 n$="task b: strings intact after"+str$(peek(mb+14))+" checks"
170 ok=peek(mb+12)=0 and peek(mb+14)>=1:gosub 9000
180 q=usr(3),a:q=usr(3),b:q=usr(14),0,4:p=usr(12),0,0
900 goto 9300
5000 dim s$(19):k$="abcdefghijklmnopqrstuvwxyzabcdefghijklmn":e=0:n=0
5005 poke mb+10+r,0:poke mb+12+r,0
5010 for i=0 to 19:s$(i)=mid$(k$,1+(i and 7),20):next
5020 i=int(rnd(1)*20):s$(i)=mid$(k$,1+(i and 7),20):n=n+1
5030 if (n and 63)<>0 then 5020
5040 for j=0 to 19:if s$(j)<>mid$(k$,1+(j and 7),20) then e=e+1
5050 next:poke mb+10+r,e and 255:poke mb+12+r,(peek(mb+12+r)+1)and 255
5060 if peek(mb+20)=255 then 5020
5070 q=usr(22),600:goto 5070
8999 rem ---- shared test harness ----
9000 if ok then ps=ps+1:print"pass ";n$:return
9010 fl=fl+1:print"{rvon}fail{rvof} ";n$:return
9100 rem fork a busy keeper task so a sleeping task always has
9101 rem another task to switch to while it sleeps
9110 gosub 9600:kp=nx:t=usr(2):gosub 9640:if t=255 then 9150
9120 return
9150 poke mb+62,(peek(mb+62)+1)and 255:goto 9150
9300 rem end: remove keeper, print summary
9310 if kp then q=usr(3),kp
9320 print:print ps;"passed,";fl;"failed":end
9400 rem wait until peek(wa)<>255, about 5s max
9410 w=0
9420 if peek(wa)<>255 then return
9430 w=w+1:if w>300 then print"timeout at";wa-mb:return
9440 q=usr(22),1:goto 9420
9500 rem wait until task c is in state ws, about 5s max
9510 w=0
9520 s=usr(5),c:if s=ws then return
9530 w=w+1:if w>300 then return
9540 q=usr(22),1:goto 9520
9600 rem nx = slot the next fork will use. cn = the co-op 9640
9601 rem gives it: its own by default, so new tasks are pre-emptive
9610 gosub 9650:if nx=0 then print"no free task slot":end
9630 cn=nx:return
9640 rem after t=usr(2) the child has the parent's co-op and pri.
9641 rem the parent moves it to co-op cn, priority 0. the child can't
9642 rem run before that: it is in the parent's co-op
9645 if t<>255 then q=usr(13),t,cn:q=usr(12),t,0
9646 return
9650 rem nx = slot the next fork will use, settings untouched
9660 nx=0:for i=1 to mt-1:s=usr(5),i:if s=0 and nx=0 then nx=i
9670 next:return
9700 rem tt = tod clock in tenths of a second
9710 h=peek(56331):m=peek(56330):s1=peek(56329):t1=peek(56328)
9720 tt=(int(m/16)*10+(m and 15))*600+(int(s1/16)*10+(s1 and 15))*10
9730 tt=tt+(t1 and 15):return
9900 rem init. mb = mailbox at $cf00, shared by all tasks
9910 mt=usr(6):mb=52992:ps=0:fl=0:kp=0
9920 for i=0 to 63:poke mb+i,255:next:return
