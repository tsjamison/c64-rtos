10 if z=0 then z=1:print "loading rtos":load"rtos",8,1
20 sys 49152:rem initialize rtos
30 t=usr(2):rem fork: new task's id to the parent, 255 to the new task
40 if t=255 then 200:rem code splits

100 rem ---==* task 0 *==---
110 g=usr(13),t,t:rem set task 1 co-op to its own co-op
120 print "hello, world" ti
130 goto 120

200 rem ---==* task 1 *==---
210 fori=0to15
220 poke53281,i
230 next
240 goto210
