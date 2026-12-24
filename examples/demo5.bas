10 rem ---==* queue example *==---
11 rem this demonstrates queues
12 rem this loops forever
13 rem note run-stop wont work
14 rem while waiting for input
20 rem ===========================
21 rem load rtos
30 if z=0 then z=1:print "loading rtos":load"rtos",8,1
40 sys 49152
45 print"use joystick port 2"
50 rem ===========================
60 t=usr(2):rem fork
70 if t=255 then 2000:rem new task goto 2000
80 rem original task continues here
90 remp=usr(12),t,1:rem set task 1 to priority 1

1000 rem ===========================
1001 rem ---==* task 0 *==---
1002 rem this task waits for strings
1003 rem in its queue and prints it
1010 q$=usr(31)
1020 printq$
1030 goto 1010

2000 rem =============================
2001 rem ---==* task 1 *==---
2002 rem this task waits for joystick
2003 rem to move and queues the string
2010 dim l$(5)
2020 for i=0 to 5
2030 read l$(i)
2040 next
2050 d=usr(23)56320,31,31-j
2060 j=31-peek(56320) and 31
2070 q$=""
2080 if(j and 15)= 0 then q$=l$(0)
2090 if(j and  1)= 1 then q$=q$+l$(1)
2100 if(j and  2)= 2 then q$=q$+l$(2)
2110 if(j and  4)= 4 then q$=q$+l$(3)
2120 if(j and  8)= 8 then q$=q$+l$(4)
2130 if(j and 16)=16 then q$=q$+l$(5)
2140 q=usr(30)q$,0 
2150 goto2050
2500 data"center","up","down","left","right","+fire"
