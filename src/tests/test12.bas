1 rem rtos test 12: quantum, usr(14)
2 rem ml busy tasks a and b (test12.asm) count
3 rem each time they take over from the other
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
15 if z=1 then z=2:load"test12ml",8,1
20 sys 49152
30 gosub 9900
40 print"test 12: quantum":print
100 a=usr(14),0:n$="task 0 starts with quantum 4":ok=a=4:gosub 9000
110 a=usr(14),0,2:b=usr(14),0:n$="usr(14) sets, returns old":ok=a=4 and b=2
115 gosub 9000
120 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5100
130 b=usr(14),c:n$="fork inherits the quantum":ok=b=2:gosub 9000
140 q=usr(3),c:q=usr(14),0,4
200 rem two busy ml tasks, equal priority, own co-ops
210 sys 40448:a=peek(mb+16):q=usr(13),a,a
215 x=usr(14),a:n$="add task inherits the quantum":ok=x=4:gosub 9000
220 sys 40464:b=peek(mb+17):q=usr(13),b,b
230 p=usr(12),0,1:rem main above them, so it wakes on time
300 qt=1:gosub 1000:s1=sw:n$="quantum 1:"+str$(sw)+" switches in 2s"
310 ok=sw>=80:gosub 9000
320 qt=4:gosub 1000:s4=sw:n$="quantum 4:"+str$(sw)+" switches"
330 ok=sw>=15 and sw<=45 and s1>2*sw:gosub 9000
340 qt=0:gosub 1000:n$="quantum 0:"+str$(sw)+" switches":ok=sw<=2
350 gosub 9000
360 n$="higher priority wakes on time":ok=dt<=125:gosub 9000
370 q=usr(3),a:q=usr(3),b:p=usr(12),0,0
900 goto 9300
1000 q=usr(14),a,qt:q=usr(14),b,qt:q=usr(22),5
1010 poke mb+11,0:poke mb+12,0:t0=ti:q=usr(22),120:dt=ti-t0
1020 sw=peek(mb+11)+peek(mb+12):return
5100 q=usr(22),300:goto 5100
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
