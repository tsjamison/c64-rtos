1 rem rtos test 9: open-issue checks
2 rem forbid, slot reuse, queue edge cases.
3 rem the last check may overwrite strings
4 rem (usr(31),0 once overran strings)
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 9: forbid, slot reuse, queue":print
100 rem forbid across a wait. no keeper here:
101 rem a busy task would hog the cpu
110 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5000
120 f=usr(10):poke mb+1,1:q=usr(22),30:f=usr(11)
130 wa=mb+2:gosub 9400
140 n$="usr(10) count doesn't leak to others":ok=peek(mb+2)=1:gosub 9000
150 ws=0:gosub 9500
160 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5050
170 ws=0:gosub 9500:f=usr(10):g=usr(11)
180 n$="task ending in forbid leaves no count":ok=f=1:gosub 9000
200 rem slot reuse: old timer, signal, priority
210 gosub 9100
220 gosub 9600:x=nx:t=usr(2):gosub 9640:if t=255 then 5100
230 c=x:ws=4:gosub 9500:q=usr(12),x,3:r=usr(21),x,2
240 q=usr(3),x
250 t=usr(2):if t=255 then 5200
255 y=t
260 n$="new task reuses slot"+str$(x):ok=y=x:gosub 9000
270 p=usr(12),y,0:n$="new task doesn't get old priority":ok=p<>3
280 gosub 9000
290 q=usr(22),180:s=usr(5),y
300 n$="no stale timer or signal wakes it":ok=s=4 and peek(mb+3)=255
310 gosub 9000
320 r=usr(21),y,3:c=y:ws=0:gosub 9500
400 rem queue signal with an empty queue
410 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5300
420 ws=4:gosub 9500:r=usr(21),c,16:q=usr(22),10:s=usr(5),c
430 n$="woken on empty queue, waits again":ok=s=4 and peek(mb+4)=255
440 gosub 9000:ok=0
450 if s=4 then a=usr(30)"hi",c:wa=mb+4:gosub 9400:ok=peek(mb+4)=1
460 n$="then gets hi":gosub 9000:ws=0:gosub 9500
500 rem two tasks waiting on their own queues
510 gosub 9600:a=nx:r=5:t=usr(2):gosub 9640:if t=255 then 5400
520 c=a:ws=4:gosub 9500
530 gosub 9600:b=nx:r=6:t=usr(2):gosub 9640:if t=255 then 5400
540 c=b:ws=4:gosub 9500
550 q=usr(30)"abcdefghij",a:wa=mb+5:gosub 9400
560 n$="first waiter gets all 10 bytes":ok=peek(mb+5)=10:gosub 9000
570 q=usr(30)"xy",b:wa=mb+6:gosub 9400
580 n$="second waiter gets its xy":ok=peek(mb+6)=1:gosub 9000
600 rem last: a short read must not overwrite other strings
610 a$="sentinel"+"":q=usr(30)"x",0:b$=usr(31)
620 n$="usr(31) returns the 1-byte message":ok=b$="x":gosub 9000
630 n$="usr(31) leaves other strings alone":ok=a$="sentinel":gosub 9000
900 goto 9300
5000 if peek(mb+1)=255 then q=usr(22),1:goto 5000
5010 a=usr(10):b=usr(11):poke mb+2,a:q=usr(3)
5050 f=usr(10):q=usr(3)
5100 q=usr(22),120:goto 5100
5200 r=usr(20),66:poke mb+3,r:r=usr(20),1:q=usr(3)
5300 a$=usr(31):poke mb+4,-(a$="hi"):q=usr(3)
5400 if r=5 then a$=usr(31):poke mb+5,len(a$):q=usr(3)
5410 a$=usr(31):poke mb+6,-(a$="xy"):q=usr(3)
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
