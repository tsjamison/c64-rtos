1 rem rtos test 5: wait memory
2 rem part 2 needs 10+ tasks (512kb reu)
5 if peek(56)>158 then poke 55,0:poke 56,158:clr
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 gosub 9900
40 print"test 5: usr(23) wait memory":print
50 for k=20 to 22:poke mb+k,0:next
100 gosub 9100
110 gosub 9600:c=nx:t=usr(2):gosub 9640:if t=255 then 5000
120 ws=4:gosub 9500
130 n$="usr(23) waits while value is 0":ok=s=4:gosub 9000
140 poke mb+20,5:wa=mb+1:gosub 9400
150 n$="wakes on 5, returns 5":ok=peek(mb+1)=5:gosub 9000
160 ws=4:gosub 9500:q=usr(22),10:s=usr(5),c
170 n$="and 8 ignores other bits":ok=s=4 and peek(mb+2)=255:gosub 9000
180 poke mb+20,9:wa=mb+2:gosub 9400
190 n$="and 8 wakes on 9, returns 8":ok=peek(mb+2)=8:gosub 9000
200 ws=4:gosub 9500:q=usr(22),10:s=usr(5),c
210 n$="eor 1 waits while bit 0 set":ok=s=4 and peek(mb+3)=255:gosub 9000
220 poke mb+20,8:wa=mb+3:gosub 9400
230 n$="eor 1 wakes when bit 0 clears":ok=peek(mb+3)=1:gosub 9000
240 ws=0:gosub 9500
300 if mt<10 then print"skip part 2: needs 10 tasks":goto 900
310 gosub 9600:lo=nx:t=usr(2):gosub 9640:if t=255 then 5100
320 for k=0 to 5:gosub 9600:t=usr(2):gosub 9640:if t=255 then 5300
330 poke mb+30+k,nx:next
340 gosub 9600:hi=nx:t=usr(2):gosub 9640:if t=255 then 5200
350 c=hi:ws=4:gosub 9500:c=lo:ws=4:gosub 9500
360 q=usr(22),10:s=usr(5),lo:ok=s=4 and peek(mb+4)=255
370 n$="task"+str$(hi)+" leaves task"+str$(lo)+" masks":gosub 9000
380 poke mb+21,2:wa=mb+4:gosub 9400
390 n$="task"+str$(lo)+" wakes, returns 2":ok=peek(mb+4)=2:gosub 9000
400 poke mb+22,4:wa=mb+5:gosub 9400
410 n$="task"+str$(hi)+" wakes, returns 4":ok=peek(mb+5)=4:gosub 9000
420 for k=0 to 5:q=usr(3),peek(mb+30+k):next
900 goto 9300
5000 r=usr(23)mb+20,255:poke mb+1,r
5010 r=usr(23)mb+20,8:poke mb+2,r
5020 r=usr(23)mb+20,1,1:poke mb+3,r
5030 q=usr(3)
5100 r=usr(23)mb+21,2:poke mb+4,r:q=usr(3)
5200 r=usr(23)mb+22,4:poke mb+5,r:q=usr(3)
5300 r=usr(20),128:goto 5300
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
