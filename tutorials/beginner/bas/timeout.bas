10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147);"press a or b"
40 t=usr(2)
50 if t=255 then 200
100 rem parent: watch the keyboard
110 get k$
120 if k$="a" then q=usr(21),t,1
130 if k$="b" then q=usr(21),t,2
140 q=usr(22),2
150 goto 110
200 rem child: wait for a signal
210 print
220 s=usr(20),3,300
225 if s=0 then print"nothing for 5 seconds"
230 if s and 1 then print"signal 1: a"
240 if s and 2 then print"signal 2: b"
250 goto 220
