10 rem target: rtos project in basic and assembly
20 if peek(56)<>32 then poke 55,0:poke 56,32:clr
30 if z=0 then z=1:load"rtos",8,1
40 if z=1 then z=2:load"targetml",8,1
50 ml=8192:sys ml:rem irq handler first
60 sys 49152:rem then the rtos
70 if usr(6)<4 then print"needs 4 tasks (256k reu)":end
80 v=53248:poke 2040,129:poke 2041,130
90 poke v+39,1:poke v+40,10:poke v+23,0:poke v+29,0:poke v+28,0
100 print chr$(147);"score 0":print"time"
110 q=usr(12),0,1:rem above the idle task
120 me=usr(1):sys ml+3
130 p=peek(ml+6):i=peek(ml+7)
140 c=usr(2):if c=255 then 500
150 gosub 400:poke v+21,3
200 rem ---- referee: one message at a time
210 m$=usr(31):k$=left$(m$,1)
220 if k$="f" then gosub 300
230 if k$<>"t" then 210
240 t=val(mid$(m$,2)):print chr$(19):print"time";str$(t);" "
250 if t>0 then 210
260 goto 600
300 rem ---- a shot: where was the sight?
310 x=asc(mid$(m$,2,1))+256*asc(mid$(m$,3,1)):y=asc(mid$(m$,4,1))
320 if abs(x-tx)>8 or abs(y-ty)>8 then return
330 s=s+1:print chr$(19);"score";s
400 rem ---- new target
410 tx=30+int(rnd(1)*280):ty=70+int(rnd(1)*150)
420 poke v+3,ty:poke v+2,tx and 255
430 poke v+16,(peek(v+16)and 253)or 2*int(tx/256)
440 return
500 rem ---- clock task: same co-op as the referee
510 for n=30 to 0 step -1
520 q=usr(30)"t"+str$(n),me
530 q=usr(22),60:next
540 q=usr(3)
600 rem ---- time is up
610 q=usr(21),p,4:n=usr(4),p
620 q=usr(3),i:poke v+21,0
630 print:print"you hit";s;"with";n;"shots"
