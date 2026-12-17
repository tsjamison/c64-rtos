1 rem rtos test 17: join and exit codes
2 rem usr(4),task[,t] and usr(3),task,code. task 0 runs at
3 rem priority 1; its children, at 0, run while it waits
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 17: join and exit codes":print
50 p=usr(12),0,1
100 rem join a task that ends itself with a code
110 gosub 9600:tg=nx:t=usr(2):gosub 9640:if t=255 then 5000
120 t0=ti:r=usr(4),tg:d=ti-t0
130 n$="join waits, gets 42 after"+str$(d):ok=r=42 and d>=18:gosub 9000
140 t0=ti:r=usr(4),tg:d=ti-t0
150 n$="join an ended task: 42 at once":ok=r=42 and d<=2:gosub 9000
160 r=usr(4),mt-1:n$="join a never-used slot: -1":ok=r=-1:gosub 9000
200 rem timeouts, and ending another task with a code
210 gosub 9600:tg=nx:t=usr(2):gosub 9640:if t=255 then 5100
220 t0=ti:r=usr(4),tg,30:d=ti-t0
230 n$="join 30: -2 after"+str$(d):ok=r=-2 and d>=29 and d<=36:gosub 9000
240 t0=ti:r=usr(4),tg,0:d=ti-t0:n$="join 0: -2 at once":ok=r=-2 and d<=3
250 gosub 9000:q=usr(3),tg,7:r=usr(4),tg
260 n$="usr(3),task,7: join gets 7":ok=r=7:gosub 9000
300 rem no code given: 0
310 gosub 9600:tg=nx:t=usr(2):gosub 9640:if t=255 then 5200
320 r=usr(4),tg:n$="usr(3) with no code: 0":ok=r=0:gosub 9000
400 rem two joiners both get the code
410 gosub 9600:tg=nx:t=usr(2):gosub 9640:if t=255 then 5100
420 poke mb+1,255:poke mb+2,255
430 k=1:gosub 9600:j1=nx:t=usr(2):gosub 9640:if t=255 then 5300
440 k=2:gosub 9600:j2=nx:t=usr(2):gosub 9640:if t=255 then 5300
450 ws=4:c=j1:gosub 9500:c=j2:gosub 9500
460 q=usr(3),tg,9:wa=mb+1:gosub 9400:wa=mb+2:gosub 9400
470 n$="two joiners both get 9":ok=peek(mb+1)=9 and peek(mb+2)=9
480 gosub 9000
500 rem the code survives the slot's reuse before the joiner runs
510 gosub 9600:tg=nx:t=usr(2):gosub 9640:if t=255 then 5100
520 k=3:gosub 9600:j1=nx:t=usr(2):gosub 9640:if t=255 then 5300
530 ws=4:c=j1:gosub 9500:q=usr(3),tg,5:gosub 9650
540 n$="the next fork reuses the slot":ok=nx=tg:gosub 9000
550 t=usr(2):gosub 9640:if t=255 then 5100
560 wa=mb+3:gosub 9400:n$="its joiner still gets 5"
570 ok=peek(mb+3)=5:gosub 9000
580 r=usr(4),tg,0:n$="join the reused slot: -2 (running)":ok=r=-2
590 gosub 9000:q=usr(3),tg
900 goto 9300
5000 q=usr(22),20:q=usr(3),usr(1),42
5100 q=usr(20),128:goto 5100
5200 q=usr(3)
5300 r=usr(4),tg:poke mb+k,r:q=usr(3)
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
9900 rem init. mb = mailbox at $9f00, shared by all tasks
9910 mt=usr(6):mb=40704:ps=0:fl=0:kp=0
9920 for i=0 to 63:poke mb+i,255:next:return
