// Pseudo-C to better understand the API implementation
//
// Registers are written as types: "A f(X x)" takes X and returns A.
// C is the carry flag. PHP;SEI; ... PLP; leaves the I flag as it was.
// COOP_OK and COOP_RELEASE are in um-ts.c; the queue routines
// (ENQUEUE, DEQUEUE and their helpers) are in queue.c.

void forbid()
{
	ts_enable++;			// INC: nests, no IRQ masking needed
}

void permit()
{
	PHP;SEI;
	if (ts_enable != 0)
		ts_enable--;		// already 0: nothing to undo
	PLP;				// I flag as on entry
}

void set_pri(A pri, Y task)
{
	pri0[task] = pri;
}

Y get_pri(X task)
{
	return pri0[task];
}

void set_coop(A coop, Y task)
{
	A = coop & (MXCOOPS-1);
	PHP;SEI;
	coop_release(task);		// leave the old co-op
	coop0[task] = A;
	if (task_state0[task] == TS_RUN) {
		X = coop0[task];	// a running task takes its new co-op
		if (coop_owner[X] == COOP_FREE)	// (BPL: held by a task)
			coop_owner[X] = task;
	}				// held by another: INT switches it out
	PLP;
}

void set_quantum(A quantum, Y task)
{
	quantum0[task] = quantum;	// from its next quantum
}

Y get_quantum(X task)
{
	return quantum0[task];
}

Y get_coop(X task)
{
	return coop0[task];
}

Y get_state(X task)
{
	Y = task_state0[task];
	if (Y != TS_READY)
		return Y;		// stored state
	Y = coop0[task];
	if (coop_owner[Y] == COOP_FREE)	// (BMI)
		return TS_READY;
	if (coop_owner[Y] == task)
		return TS_PREEMPT;	// pre-empted while holding its co-op
	return TS_COOPTED;		// another task holds its co-op
}

A wait(A mask)
{
	A = wait_t(mask) & mask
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

A signal(A signals, Y task)
{
	SEI;
	signal0[task] |= signals;
	A = wait0[task] & signal0[task];
	CLI;
	if (A != 0)
		um_ts_proc();		// it was waiting for one: reschedule
					// (task kept on the stack)
	return signal0[task];
}

A signal_irq(A signals, Y task)
{
	PHP;SEI;
	signal0[task] |= signals;	// no reschedule: INT's next run of
	A = signal0[task];		// the scheduler wakes the task
	PLP;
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
	PHA;PHP;SEI;
	X = tid;
	sleep[X] = 0x0000;
	signal0[X] &= ~TIMER_SIGNAL;
	PLP;PLA;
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
		Y = waitm0[tid];
		A = WAITM_SIGNAL;
	}
	return A, X, Y;
}

C, Y add_task(A lo, Y hi)
{
	return new_task(lo, hi, 0);	// X = 0
}

C, Y fork()
{
	return new_task(<FORKED, >FORKED, 1);
}

C, Y new_task(A lo, Y hi, X fork_flag)
{
	forbid();
	SEI;				// INT must not post to the slot
	scratch = hi:lo;		// while it is being cleared
	fork_flag_var = fork_flag;	// FORK_FLAG

	X = tid;			// free slot: search from tid+1,
	do {				// wrapping, back round to tid
		X++;
		if (X == MAX_TASKS)
			X = 0;
		if (X == tid) {
			permit();	// undo the forbid
			CLI;		// and the SEI (permit keeps I)
			return C set;	// no free slot
		}
	} while (task_state0[X] != TS_INVALID);
	ntid = X;
	task_state0[X] = TS_READY;

	// start the slot clean, with the parent's settings
	sleep[X] = 0;
	signal0[X] = 0;
	wait0[X] = 0;
	qhead0[X] = 0;
	qlen0[X] = 0;
	exitok0[X] = 0;			// no exit code kept for the slot
	nq_to0[X] = NO_TASK;
	join0[X] = NO_TASK;
	pri0[X] = pri0[tid];
	coop0[X] = coop0[tid];
	quantum0[X] = quantum0[tid];
	forbid0[X] = 1;			// 0, plus the 1 the scheduler's
					// permit takes off when it first runs it
	sp0[tid] = S;

	if (fork_flag == 0) {		// ADD_TASK: its final RTS goes to
		PUSH(>(END_SELF-1));	// END_SELF, with A as the exit code
		PUSH(<(END_SELF-1));
	}
	// a fake interrupt frame that starts the new task at scratch
	PUSH(>scratch); PUSH(<scratch);
	PUSH(FAKE_P);			// I clear, C clear
	PUSH(0); PUSH(0); PUSH(NO_TASK);	// A, X, Y = 0, 0, $FF

	// copy the caller's memory, this stack included, to the new
	// task's REU bank; XFER_BASIC_XY "returns" to _copied
	xfer_ret = _copied;
	xfer_basic_xy(XFER_SAVE, ntid);
_copied:
	sp0[ntid] = S;			// the new task's stack, frame on top
	S = sp0[tid];			// the caller's stack again
	Y = ntid;			// read it before the CLI: the
	permit();			// scheduler uses ntid
	CLI;				// (permit keeps the I flag)
	return C clear, Y;
FORKED:					// FORK's new task starts here, from
	return C clear, Y;		// the frame: Y = $FF, C clear
}

Y get_tid()
{
	return tid;
}

void end_self(A exit_code)
{
	end_task(exit_code, tid)
}

C end_task(A exit_code, Y task)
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
	join0[task] = NO_TASK;
	coop_release();
	task_state0[task] = TS_INVALID;
	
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
	um_ts_proc();			// never returns if task == tid
	return C clear;
}

C, A, X join(task_id)
{
	if ( (task_id >= MAX_TASKS)
	  || (task_id == tid) ) {
		timeout_end();
		A=0xFF;
		return C set, A;
	}
	
	SEI;
	signal0[tid] &= ~JOIN_SIGNAL;
	if (task_state0[task_id] == 0) {
		CLI;
		timeout_end();
		if (exitok0[task_id] != 0) {
			A = exit0[task_id];
			X = 0;
			return C clear, A, X;
		} else {
			A = 0xFF;
			X = 0xFF;
			return C clear, A, X;
		}
	}
	
	join0[tid] = task_id;
	CLI;
	
	flag = 0;			// on the task's own stack, so it
	while(join0[tid] != NO_TASK) {	// survives the switches
		if (flag == 0) {
			A = wait_t(JOIN_SIGNAL) & TIMER_SIGNAL
			if ( A != 0)
				flag = A;
		} else {
			SEI;
			if (join0[tid] != NO_TASK) {
				join0[tid] = NO_TASK;
				CLI;
				timeout_end();
				A = 0xFE;
				return C set, A;
			}
			CLI;
			break;
		}
	}

	timeout_end();
	A = jcode0[tid];
	X = 0;
	return C clear, A, X;
}
