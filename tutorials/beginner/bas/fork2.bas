10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 t=usr(2)
40 if t=255 then 100
50 print"parent: i made task";t
60 s=usr(5),t
70 print"parent: its state is";s
80 q=usr(22),60:goto 80
100 print:print:print
110 print"child: i am task";usr(1)
120 print"child: my t is";t
130 q=usr(3)
