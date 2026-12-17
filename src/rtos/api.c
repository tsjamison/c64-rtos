A wait(A mask)
{
	A = wait_t(A) & A
	timeout_end();
	return A;
}

A wait_t(A mask)
{
	if (A)
		A |= TIMER_SIGNAL;
	wait0[tid] = A;
	coop_release();
	A = wait0[tid];
	if (A) {
		task_state0[tid] = TS_WAIT;
	} else {
		task_state0[tid] = TS_READY;
	}
	
	um_ts_proc();
	
	Y=tid;
	SEI;
	A=wait0[tid];
	A &= signal0[tid];
	X=A
	A=wait0[tid];
	A ^= 0xFF;
	A &= signal0[tid];
	signal0[tid] = A;
	
	A=0
	wait0[tid] = 0;
	CLI;
	A=X;
	return A;
}

A sleep(A hi, Y lo)
{
	x = lo;
	y = hi;
	A = lo;
	if (hi | lo) {
		X = timeout();
		A = TIMER_SIGNAL;
	}
	A = wait(A);
	return A;
}

X timeout(X lo, Y hi)
{
	PHP;SEI;
	X = tid;
	sleep0[X] = lo;
	sleep1[X] = hi;
	signal0[X] &= ~TIMER_SIGNAL;
	if (sleep[X] == 0x0000) {
		signal0[X] |= TIMER_SIGNAL;
	} else if (sleep[X] == 0xFFFF) {
		sleep[X] = 0;
	}
	PLP;
	return X;
}

void timeout_end()
{
	PHP;SEI;
	X = tid;
	sleep[X] = 0x0000;
	signal0[X] &= ~TIMER_SIGNAL;
	PLP;
}

A, X, Y wait_memory()
{
	andmsk0[tid] = andmsk;
	eormsk0[tid] = eormsk;
	poker0[tid*2]   = poker[0];
	poker0[tid*2+1] = poker[1];
	
	waitm_set();
}

A, X, Y waitm_set()
{
	Y = tid;
	SEI;
	waitm0[Y] = 0;
	signal0[Y] &= ~WAITM_SIGNAL;
	CLI;
	
	wait(WAITM_SIGNAL);
	
	X = tid;
	if (waitm0[tid] == 0) {
		poker[0] = poker0[tid*2];
		poker[1] = poker0[tid*2+1];
		A = (*poker ^ eormsk0[tid]) & andmsk0[tid];
		Y = A;
		if (A)
			A = WAITM_SIGNAL;
	} else {
		A = WAITM_SIGNAL;
	}
	return A, X, Y;
}

void end_self(A exit_code)
{
	end_task(exit_code, tid)
}

void end_task(A exit_code, Y task)
{
	if (task >= MAX_TASKS)
		return C set;
	SEI;
	if (task_state0[task] == 0) {
		CLI;
		return C clear;
	}
	exit0[task] = exit_code;
	exitok0[task] = 1;
	join0[tak] = NO_TASK;
	coop_release();
	task_state0[task] = T_INVALID;
	
	for (X=MAX_TASKS-1; X >= 0; X--) {
		A=task;
		if (join0[X] == A) {
			jcode0[X] = exit0[task];
			join0[X] = NO_TASK;
			signal0[X] |= JOIN_SIGNAL;
		}
	}
	A=task;
	X=task;
	post_writers();
	CLI;
	um_ts_proc();
	return C clear;
}

join(task_id)
{
	if ( (task_id >= MAX_TASKS)
	  || (task_id == tid) ) {
		timeout_end();
		A=0xFF;
		return A, C set;
	}
	
	SEI;
	signal0[tid] &= ~JOIN_SIGNAL;
	if (task_state0[task_id] == 0) {
		CLI;
		timeout_end();
		if (exitok0[task_id] != 0) {
			A = exit0[task_id];
			X = 0;
			return C clear;
		} else {
			A = 0xFF;
			X = 0xFF;
			return c clear;
		}
	}
	
	join0[tid] = task_id;
	CLI;
	
	time = 0;
	while(join0[tid] != NO_TASK) {
		if (time == 0) {
			A = wait_t(JOIN_SIGNALA ) && TIMER_SIGNAL
			if ( A != 0)
				time = A;
		} else {
			SEI;
			if (join0[tid] != NO_TASK) {
				join0[tid] = NO_TASK;
				CLI;
				timeout_end();
				A = 0xFE;
				return C set;
			}
			CLI;
			break;
		}
	}

	timeout_end();
	A = jcode0[tid];
	X = 0;
	return C clear;
}
