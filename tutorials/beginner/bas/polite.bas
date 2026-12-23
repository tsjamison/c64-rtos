10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 t=usr(2)
50 if t=255 then 200
60 q=usr(12),t,1:q=usr(13),t,1
100 rem parent: always busy
110 n=n+1
120 print chr$(19);"parent";n
130 goto 110
200 rem child: works, then sleeps
210 n=n+1
220 print chr$(19):print"child";n
230 q=usr(22),30
240 goto 210
