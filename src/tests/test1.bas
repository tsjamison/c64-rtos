1 rem rtos test 1: single-task basics
2 rem only calls that never wait, so
3 rem no other task is needed
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 1: single-task basics":print
95 v=usr(0):n$="usr(0) api version is 100":ok=v=100:gosub 9000
100 t=usr(1):n$="usr(1) first task is 0":ok=t=0:gosub 9000
110 n$="usr(6) max tasks is"+str$(mt):ok=mt>=2 and mt<=16:gosub 9000
120 s=usr(5),0:n$="usr(5) task 0 is running (2)":ok=s=2:gosub 9000
130 s=usr(5),1:n$="usr(5) unused slot is 0":ok=s=0:gosub 9000
200 a=usr(10):b=usr(10):c=usr(11):d=usr(11):e=usr(11)
210 n$="usr(10)/usr(11) nest 1,2,1,0":ok=a=1 and b=2 and c=1 and d=0
220 gosub 9000
230 n$="extra usr(11) stays at 0":ok=e=0:gosub 9000
300 a=usr(12),0,3:b=usr(12),0,0
310 n$="usr(12) returns old priority":ok=a=0 and b=3:gosub 9000
320 a=usr(13),0,7:b=usr(13),0,0
330 n$="usr(13) returns old co-op":ok=a=0 and b=7:gosub 9000
340 a=usr(12),0,4:b=usr(12),0:c=usr(12),0,0
345 n$="usr(12),task gets pri, leaves it":ok=a=0 and b=4 and c=4:gosub 9000
350 a=usr(13),0,5:b=usr(13),0:c=usr(13),0,0
355 n$="usr(13),task gets co-op, leaves it":ok=a=0 and b=5 and c=5:gosub 9000
360 b=usr(12),0:print"";:c=usr(13),0+0:n$="get form followed by more code"
365 ok=b=0 and c=0:gosub 9000
400 a=usr(21),0,1:b=usr(21),0,2
410 n$="usr(21) returns signal set":ok=a=1 and b=3:gosub 9000
500 a=usr(30)"abc",0:n$="usr(30) abc returns 3":ok=a=3:gosub 9000
510 s=usr(21),0,0:n$="usr(30) posts signal 16":ok=(s and 16)=16:gosub 9000
520 b$=usr(31):n$="usr(31) returns the message abc":ok=b$="abc":gosub 9000
550 a=usr(30)"",0:b$=usr(31):n$="empty message: 0 sent, empty read"
555 ok=a=0 and b$="":gosub 9000
600 b$="abcdefghijklmno":a=usr(30)b$,0:c=usr(30)"",0
620 n$="15 bytes fill own queue, then -1":ok=a=15 and c=-1:gosub 9000
630 c$=usr(31):n$="usr(31) gets the 15 bytes":ok=c$=b$:gosub 9000
640 a=usr(30)"0123456",0:c=usr(30)"789",0:c$=usr(31):d$=usr(31)
660 n$="messages keep their boundaries"
662 ok=a=7 and c=3 and c$="0123456" and d$="789":gosub 9000
670 a=usr(30)"abcdefg",0:c=usr(30)"hijklmn",0:e=usr(30)"",0
675 c$=usr(31):d$=usr(31):n$="two 7s fill it, wrap, keep order"
680 ok=a=7 and c=7 and e=-1 and c$="abcdefg" and d$="hijklmn":gosub 9000
900 goto 9300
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
