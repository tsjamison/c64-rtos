1 rem rtos test 16: timeouts
2 rem usr(20), (22), (23), (30) and (31) with a last ",t". task 0
3 rem runs at priority 1, so it wakes as soon as its time runs out
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 16: timeouts":print
50 gosub 9100:p=usr(12),0,1:poke mb+20,0
100 rem usr(20),mask,t
110 t0=ti:r=usr(20),1,30:d=ti-t0
120 n$="wait 30: 0 after"+str$(d):ok=r=0 and d>=29 and d<=36:gosub 9000
130 t0=ti:r=usr(20),1,0:d=ti-t0
140 n$="wait 0: 0 at once":ok=r=0 and d<=3:gosub 9000
150 q=usr(21),0,1:r=usr(20),1,0:n$="wait 0 sees a signal there"
160 ok=r=1:gosub 9000
170 q=usr(21),0,1:r=usr(20),1,20:t0=ti:r2=usr(20),2,60:d=ti-t0
180 n$="no deadline left over:"+str$(d):ok=r=1 and r2=0 and d>=58:gosub 9000
200 rem 65535 waits for ever, and a signal still wakes it
205 rem the child runs at priority 1 too: while task 0 polls with
206 rem 1-jiffy sleeps, the scheduler would always pick the keeper
207 rem over a second priority-0 task
210 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5000
215 q=usr(12),c,1
220 ws=4:gosub 9500:q=usr(22),90:s=usr(5),c
230 n$="wait 65535: waiting after 90":ok=s=4:gosub 9000
240 q=usr(21),c,1:wa=mb+1:gosub 9400:n$="wait 65535: woken by a signal"
250 ok=peek(mb+1)=1:gosub 9000
300 rem usr(22),65535 sleeps for ever
310 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5100
320 ws=4:gosub 9500:q=usr(22),90:s=usr(5),c:q=usr(3),c
330 n$="sleep 65535: asleep after 90":ok=s=4 and peek(mb+2)=255:gosub 9000
400 rem usr(23)addr,and,eor,t
410 t0=ti:r=usr(23)mb+20,1,0,30:d=ti-t0
420 n$="waitm 30: 0 after"+str$(d):ok=r=0 and d>=29 and d<=36:gosub 9000
430 poke mb+20,6:r=usr(23)mb+20,2,0,0:n$="waitm 0 sees a match: 2"
440 ok=r=2:gosub 9000:poke mb+20,0
450 r=usr(23)mb+20,1,1,30:n$="waitm with eor and t: 1":ok=r=1:gosub 9000
500 rem usr(31),t
510 t0=ti:a$=usr(31),30:d=ti-t0
520 n$="dq 30, empty: empty after"+str$(d)
530 ok=a$="" and d>=29 and d<=36:gosub 9000
540 r=usr(30)"hi",0,10:a$=usr(31),0:n$="nq 10, dq 0: message read"
550 ok=r=2 and a$="hi":gosub 9000
560 t0=ti:a$=usr(31),0:d=ti-t0:n$="dq 0, empty: empty at once"
570 ok=a$="" and d<=3:gosub 9000
580 rem wakes with no message don't restart the time
590 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5200
600 t0=ti:a$=usr(31),60:d=ti-t0:q=usr(3),c
610 n$="dq keeps its deadline:"+str$(d)
620 ok=a$="" and d>=58 and d<=70:gosub 9000
700 rem usr(30)str,task,t
710 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5300
720 r=usr(30)"123456789012345",c:t0=ti:r2=usr(30)"x",c,30:d=ti-t0
730 n$="nq 30, full queue: -1 after"+str$(d)
740 ok=r=15 and r2=-1 and d>=29 and d<=36:gosub 9000
750 t0=ti:r2=usr(30)"x",c,0:d=ti-t0:n$="nq 0, full queue: -1 at once"
760 ok=r2=-1 and d<=3:gosub 9000:q=usr(3),c
900 goto 9300
5000 r=usr(20),1,65535:poke mb+1,r:q=usr(3)
5100 q=usr(22),65535:poke mb+2,1:q=usr(3)
5200 q=usr(21),0,16:q=usr(22),10:goto 5200
5300 q=usr(20),128:goto 5300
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
