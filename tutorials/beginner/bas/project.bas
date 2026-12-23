10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 d=usr(1)
50 t=usr(2):if t=255 then 200
60 t=usr(2):if t=255 then 300
100 rem display: only this task prints
110 m$=usr(31)
120 k$=left$(m$,1):m$=mid$(m$,2)
130 if k$="c" then print chr$(19);"seconds:";m$
140 if k$="k" then print chr$(19):print"last key: ";m$
150 goto 110
200 rem clock: one message a second
210 n=n+1
220 q=usr(30)"c"+str$(n),d
230 q=usr(22),60
240 goto 210
300 rem keyboard: one message a key
310 get a$
320 if a$<>"" then q=usr(30)"k"+a$,d
330 q=usr(22),2
340 goto 310
