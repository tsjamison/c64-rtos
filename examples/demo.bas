   10 if z=0 then z=1:print "loading rtos":load"rtos",8,1
   20 print"{clr}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down}"
   30 sys 49152
   40 poke 53281,0
   50 gosub 1000
   70 for i=1 to usr(6)-1:c=usr(2):if c=255 then i=99:rem new task: stop forking
   80 next
   90 t=usr(1)
  100 if t=0 then gosub 2000:rem forks start in task 0's co-op: set them now
  110 on t+1 goto 3000,4000,5000,5000,5000,5000,5000,5000
  120 on t-7 goto 5000,5000,5000,5000,5000,5000,5000,5000

 1000 hx$="0123456789abcdef"
 1010 cl$="{blk}{wht}{red}{cyn}{pur}{grn}{blu}{yel}{orng}{brn}{lred}{gry1}{gry2}{lgrn}{lblu}{gry3}"
 1020 dim p%(15),g%(15),q%(15)
 1030 p%( 0)=15:g%( 0)= 0:q%( 0)= 4
 1031 p%( 1)=14:g%( 1)= 1:q%( 1)= 4
 1032 p%( 2)= 0:g%( 2)= 2:q%( 2)= 4
 1033 p%( 3)= 0:g%( 3)= 3:q%( 3)= 4
 1034 p%( 4)= 0:g%( 4)= 4:q%( 4)= 4
 1035 p%( 5)= 0:g%( 5)= 5:q%( 5)= 4
 1036 p%( 6)= 0:g%( 6)= 6:q%( 6)= 4
 1037 p%( 7)= 0:g%( 7)= 7:q%( 7)= 4
 1038 p%( 8)= 0:g%( 8)= 8:q%( 8)= 4
 1039 p%( 9)= 0:g%( 9)= 9:q%( 9)= 4
 1040 p%(10)= 0:g%(10)=10:q%(10)= 4
 1041 p%(11)= 0:g%(11)=11:q%(11)= 4
 1042 p%(12)= 0:g%(12)=12:q%(12)= 4
 1043 p%(13)= 0:g%(13)=13:q%(13)= 4
 1044 p%(14)= 0:g%(14)=14:q%(14)= 4
 1045 p%(15)= 0:g%(15)=15:q%(15)= 4
 1050 m%(0)=   15:h$(0)="pr (0-15)"
 1051 m%(1)=   15:h$(1)="gp (0-15)"
 1052 m%(2)=  255:h$(2)="qtm (0-255)"
 1053 m%(3)=  255:h$(3)="bsy (0-255)"
 1054 m%(4)=32767:h$(4)="sleep (0-32767)"
 1060 t%(0)=12
 1061 t%(1)=15
 1062 t%(2)=18
 1063 t%(3)=22
 1064 t%(4)=26
 1070 x=0:y=0
 1080 bl%=16384
 1090 sl%=16400
 1100 pokebl%+0,0:pokesl%+0*2,60:pokesl%+0*2+1,0
 1101 pokebl%+1,0:pokesl%+1*2,44:pokesl%+1*2+1,1
 1110 for i=2 to 15
 1120 pokebl%+i,48+i
 1130 pokesl%+i*2,60
 1140 pokesl%+i*2+1,0
 1150 next
 1160 return

 2000 for i=0 to usr(6)-1
 2010 z=usr(12),i,p%(i)
 2020 z=usr(13),i,g%(i)
 2030 z=usr(14),i,q%(i)
 2040 next
 2050 return






 3000 print"{home}"
 3010 for i=0 to usr(6)-1
 3020 printmid$(cl$,i+1,1);
 3030 printmid$(hx$,i+1,1);
 3040 next
 3050 print:print"task status pr cp qtm bsy sleep"
 3060 for i=0 to usr(6)-1
 3070 print mid$(cl$,i+1,1)+right$("   "+str$(i),4)+" "+st$(usr(5),i);
 3080 print "{yel}"+right$("         "+str$(p%(i)),9);
 3090 print right$("  "+str$(g%(i)),3);
 3100 print right$("   "+str$(q%(i)),4);
 3110 print right$("   "+str$(peek(bl%+i)),4);
 3120 print right$("     "+str$(peek(sl%+i*2)+peek(sl%+i*2+1)*256),6)
 3130 next
 3140 dy%=0:dx%=0:gosub 3400

rem 3070 if y=i and x=1 then print"{rvon}";:t$=str$(p%(i))
rem  3090 if y=i and x=1 then print"{rvof}";
rem  3010 if y=i and x=2 then print"{rvon}";:t$=str$(p%(i))
rem  3030 if y=i and x=2 then print"{rvof}";




 3200 poke 1024+usr(1),(peek(1024+usr(1))+1) and 255
 3210 d%=usr(23)56320,31,31-j%
 3220 j%=31-peek(56320) and 31
 3230 if(j% and16)=16 then gosub 3500:gosub 3400
 3240 if(j% and 1)=1 and y%>0 then dy%=-1
 3250 if(j% and 2)=2 and y%<usr(6)-1 then dy%=1
 3260 if(j% and 4)=4 and x%>0 then dx%=-1
 3270 if(j% and 8)=8 and x%<4 then dx%=1
 3280 if dy%<>0 or dx%<>0 then gosub 3400:dy%=0:dx%=0
 3290 goto 3200


 3400 print"{rvof}";:gosub3440
 3410 y%=y%+dy%:x%=x%+dx%
 3420 print"{rvon}";:gosub3440
 3430 return
 3440 print"{home}{down}{down}";
 3450 for i=0 to y%:print"{down}";:next
 3460 print tab(t%(x%));
 3470 on x%+1 goto 3480, 3481, 3482, 3483, 3484
 3480 t$=str$(p%(y%)):print right$(" "+t$,2):return
 3481 t$=str$(g%(y%)):print right$(" "+t$,2):return
 3482 t$=str$(q%(y%)):print right$("  "+t$,3):return
 3483 t$=str$(peek(bl%+y%)):print right$("  "+t$,3):return
 3484 w=sl%+y%*2:t$=str$(peek(w)+peek(w+1)*256):print right$("    "+t$,5):return
 3490 return

 
 3500 p$=h$(x%)+str$(y%)+":"
 3510 gosub 3600
 3520 if val(t$)<=m%(x%) then 3570
 3530 print"{home}{24 down}"+p$+" "+t$+" {red}invalid value{yel}";
 3540 return
 3570 on x%+1 goto 3580,3581,3582,3583,3584
 3580 p%(y%)=val(t$):z%=usr(12),y%,p%(y%):return
 3581 g%(y%)=val(t$):z%=usr(13),y%,g%(y%):return
 3582 q%(y%)=val(t$):z%=usr(14),y%,q%(y%):return
 3583 pokebl%+y%,val(t$):return
 3584 pokesl%+y%*2,val(t$)and255:pokesl%+y%*2+1,int(val(t$)/256):return
 3590 return



 3600 z$=t$:t$="                          ":gosub3690:t$=z$
 3610 gosub3690:print"{rvon} {rvof} ";
 3620 get a$:if a$="" then 3620
 3630 if a$="'" or a$="_" then t$=z$:return
 3640 if ("0"<=a$) and (a$<="9") then t$=left$(t$+a$,6):goto 3610
 3650 a=asc(a$)
 3660 if a=13 then gosub 3690:print" ";:return
 3670 if a=20 then if len(t$)>0 then t$=left$(t$,len(t$)-1)
 3680 goto 3610
 3690 print"{home}{24 down}"+left$(p$+" "+t$,39);:return

 4000 st$(0)="-----"
 4002 st$(2)=" run "
 4003 st$(3)="ready"
 4004 st$(4)="sleep"
 4007 st$(7)="co-op"
 4008 st$(8)="premt"
 4010 poke 1024+usr(1),(peek(1024+usr(1))+1) and 255
 4020 print"{home}{down}{down}"
 4030 for i=0 to usr(6)-1
 4040 print tab(5)+st$(usr(5),i)
 4050 next
 4060 z=usr(22),peek(sl%+t*2)+peek(sl%+t*2+1)*256
 4070 goto 4010

 5000 for i=0 to peek(bl%+t)
 5010 poke 1024+usr(1),i
 5020 next
 5030 s=peek(sl%+t*2)+peek(sl%+t*2+1)*256
 5040 if s > 0 then z=usr(22),s
 5050 goto 5000
 9999 end












