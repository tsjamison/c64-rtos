1 rem rtos test 14: switching basic tasks between statements
2 rem a basic task is switched only between statements (or
3 rem while it waits in the kernal), so check the delays
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 14: switching between statements":print
100 rem a higher priority still wakes on time beside basic loops
110 gosub 9600:a=nx:t=usr(2):gosub 9640:if t=255 then 5000
120 gosub 9600:b=nx:t=usr(2):gosub 9640:if t=255 then 5000
130 p=usr(12),0,1:mx=0
140 for k=1 to 5:t0=ti:q=usr(22),30:d=ti-t0:if d>mx then mx=d
150 next
160 n$="30-jiffy sleeps took at most"+str$(mx):ok=mx<=32:gosub 9000
170 n$="the basic loops ran":ok=peek(mb+1)<>255 and peek(mb+2)<>255
180 gosub 9000:q=usr(3),a:q=usr(3),b
200 rem a task waiting in input doesn't stop the others. task 0
201 rem keeps priority 1, so the quantum of an equal task
202 rem doesn't add to the delay
210 poke 198,0:gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5100
220 wa=mb+3:gosub 9400:t0=ti:q=usr(22),30:d=ti-t0
230 n$="others run while a task waits in input":ok=d<=32:gosub 9000
240 s=usr(5),c:n$="input task is not stuck waiting":ok=s=2 or s=3 or s=8
250 gosub 9000:q=usr(3),c:p=usr(12),0,0
900 goto 9300
5000 r=usr(1):x=0
5010 x=x+1:poke mb+r-a+1,x and 255:goto 5010
5100 poke mb+3,1:input a$:poke mb+4,1:q=usr(3)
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
