1 rem rtos test 10: ml jump table api
2 rem fork, add_task, end_task, get_tid
3 rem the ml part is test10.asm (test10ml)
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
15 if z=1 then z=2:load"test10ml",8,1
20 sys 49152
30 gosub 9900
40 print"test 10: ml jump table api":print
100 sys 40448
110 n$="fork: parent returns":ok=peek(mb+17)=1:gosub 9000
120 c=peek(mb+16):n$="fork: parent gets id"+str$(c):ok=c>0 and c<mt
125 gosub 9000
130 s=usr(5),c:n$="child waits in parent's co-op":ok=s=7:gosub 9000
140 q=usr(13),c,c:wa=mb+18:gosub 9400
145 n$="fork child runs its own code":ok=peek(mb+18)<>255:gosub 9000
150 n$="get tid in the child is its id":ok=peek(mb+25)=c:gosub 9000
160 poke mb+26,c:sys 40640:s=usr(5),c
170 n$="end task ends another task":ok=s=0 and peek(mb+27)=0:gosub 9000
180 poke mb+26,200:sys 40640
190 n$="end task with a bad id: carry set":ok=peek(mb+27)=1:gosub 9000
200 poke mb+21,0:sys 40512
210 n$="add task: parent returns":ok=peek(mb+20)=1:gosub 9000
220 d=peek(mb+19):q=usr(13),d,d:wa=mb+22:gosub 9400
230 n$="add task task starts with y=255":ok=peek(mb+21)=255:gosub 9000
240 q=usr(22),10:s=usr(5),d:n$="task ends at its final rts":ok=s=0:gosub 9000
245 r=usr(4),d:n$="exit code is a at the rts (77)":ok=r=77:gosub 9000
250 sys 40672:n$="get tid in task 0 is 0":ok=peek(mb+28)=0:gosub 9000
260 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5200
270 ws=4:gosub 9500:poke mb+29,c:sys 40680
280 n$="signal irq keeps irqs masked":ok=(peek(mb+30)and 4)=4:gosub 9000
290 wa=mb+31:gosub 9400:n$="signal irq wakes a waiting task"
295 ok=peek(wa)=1:gosub 9000:q=usr(3),c
296 sys 40768:n$="version"+str$(peek(mb+32))+", tasks"+str$(peek(mb+33))
297 ok=peek(mb+32)=100 and peek(mb+33)=mt:gosub 9000:q=mb+34:r=mb+38
298 n$="enqueue to own queue: c clear":ok=peek(q)=0 and peek(q+1)=2:gosub 9000
299 ok=peek(r)=0 and peek(r+1)=2 and peek(q+2)=79 and peek(q+3)=75
300 n$="dequeue reads it back":gosub 9000
301 f=usr(10):g=usr(11):poke mb+23,0:sys 40576
310 n$="fork with no free slot: carry set":ok=peek(mb+24)=1:gosub 9000
320 n$="forked until full:"+str$(peek(mb+23)):ok=peek(mb+23)=mt-1:gosub 9000
330 f2=usr(10):g=usr(11):n$="no forbid leak on failure":ok=f2=f:gosub 9000
340 for i=1 to mt-1:q=usr(3),i:next
900 goto 9300
5200 rem child: wait for signal 1, then report
5210 q=usr(20),1:poke mb+31,q
5220 goto 5220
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
