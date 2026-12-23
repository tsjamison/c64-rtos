10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 t=usr(2)
50 if t=255 then 200
100 rem parent: once a second
110 n=n+1
120 print chr$(19);"parent";n
130 q=usr(22),60
140 goto 110
200 rem child: four times a second
210 n=n+1
220 print chr$(19):print"child";n
230 q=usr(22),15
240 goto 210
