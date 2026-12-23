10 if z=0 then z=1:load"rtos",8,1
20 sys 49152:rem initialize rtos
30 t=usr(2):rem fork: new task's id to the parent, 255 to the new task
40 if t<>255 then g=usr(13),t,t:rem the new task gets its own co-op
50 if t=255 then 100:rem code splits
60 print "hello, world" ti
70 goto 60
100 fori=0to15:poke53281,i:next:goto100
