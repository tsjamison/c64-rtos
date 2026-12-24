0 n=16: rem set number of tasks to run
10 if z=0 then z=1:print "loading rtos":load"rtos",8,1
20 print "{clr}{18 down}"
30 sys 49152:rem initialize rtos
40 rem create 7 tasks
50 for i=1 to n-1
110 f=usr(2):rem fork a task
120 if f=255 then i=99:rem new tasks exit the loop
130 next
140 t=usr(1):rem get task id

150 rem task 0 sets co-ops for other tasks
160 rem each task gets runs in its own co-op
170 rem see how it runs when coops are set in order from 0 to n
180 if t=0 then for i=1 to n-1:z=usr(13),i,i:next
190 rem see how it runs when coops are set in order from n to 0
200 rem if t=0 then for i=n-1 to 1 step -1:z=usr(13),i,i:next

210 rem *******************************
220 rem * each task moves down to its *
230 rem * line and prints the time    *
240 rem *******************************
250 print "{home}"
260 for i=0 to t:print"{down}";:next
270 print t "task" ti "{sret}{up}";:goto270
