10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 p=usr(1)
50 t=usr(2)
60 if t=255 then 200
100 rem parent: ask, then wait
110 for i=1 to 5
120 q=usr(30)str$(i),t
130 a$=usr(31)
140 print i;"squared is";a$
150 next
160 q=usr(30)"stop",t
170 q=usr(4),t
180 print"child has ended"
190 end
200 rem child: answer questions
210 m$=usr(31)
220 if m$="stop" then q=usr(3)
230 v=val(m$)
240 q=usr(30)str$(v*v),p
250 goto 210
