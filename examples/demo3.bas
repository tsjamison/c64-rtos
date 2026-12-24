   10 rem ==============================
   11 rem pre-emptive multitasking demo
   12 rem commodore 64 extended basic
   13 rem ==============================
   20 rem chatgpt generated code
   21 rem prompt:
   22 rem can you write a demo program for
   23 rem commodore 64 basic that has been
   24 rem extended to support pre-emptive
   25 rem multi-tasking?
   30 if z=0 then z=1:print "loading rtos":load"rtos",8,1
   50 sys 49152
   55 print chr$(147);
   60 print "multi-tasking demo"
   70 print "press q to quit"
   80 poke 32768,1
   90 t=usr(2): rem start animate
   95 if t=255 then 1000
   97 z=usr(13),t,t: rem own co-op
  100 t=usr(2): rem start clock
  105 if t=255 then 2000
  107 z=usr(13),t,t
  110 t=usr(2): rem start keyboard
  115 if t=255 then 3000
  117 z=usr(13),t,t
  120 rem main task does nothing
  130 if peek(32768) = 0 then 160
  140 z=usr(22),1
  150 goto 130
  160 end
 1000 rem
 1010 rem task 1: animation
 1020 rem
 1030 rem white task
 1040 x=1
 1050 dir = 1
 1060 if peek(32768) = 0 then 1140
 1070 poke 1044+x,32 : rem clear old char
 1080 x=x+dir
 1090 if x>18 then dir = -1
 1100 if x<1 then dir = 1
 1110 poke 1044+x,81:rem draw 'q'
 1120 z=usr(22),1
 1130 goto 1060
 1140 z=usr(3)
 2000 rem
 2010 rem task 2: clock
 2020 rem
 2030 rem red task
 2040 t=0
 2050 if peek(32768) = 0 then 2110
 2060 t=t+1
 2080 print"{home}{3 down}seconds:"; t
 2090 z=usr(22),60
 2100 goto 2050
 2110 z=usr(3)
 3000 rem
 3010 rem task 3: keyboard input
 3020 rem
 3030 rem cyan task
 3040 if peek(32768)=0 then 3090
 3050 get a$
 3060 if a$="q" or a$="Q" then poke 32768,0
 3070 z=usr(22),2
 3080 goto 3040
 3090 z=usr(3)

