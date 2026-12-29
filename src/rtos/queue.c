// This is a pseudo-c file to help better understand
// the assembly code flow of the queue routines in api.asm
// (ENQUEUE, DEQUEUE and their helpers) and basicapi.asm
// (USR(30), USR(31)). The spec is claude/queue-spec.md in
// the project.
//
// Each task has its own 16-byte ring buffer of messages: a length
// byte (0-15), then that many bytes. Any task can write to any
// task's queue; only the owner reads it. A message is written whole
// or not at all, with FORBID held, so a queue with any bytes in it
// holds at least one whole message and messages never interleave.
//
// Every queue wait is for RTOS_QUEUE_SIGNAL, which only means "something
// changed": each wait is a loop that checks the queue again.
//
// Timeouts: TIMEOUT(t), called just before, sets the task's sleep
// counter (t = 0: run out already; t = 0xFFFF: none). The waits use
// WAIT_T, which also wakes for RTOS_TIMER_SIGNAL and leaves the counter
// running, so a wait that loops keeps its deadline. When the time
// runs out, the loop checks the queue once more, then gives up.
// TIMEOUT_END() stops the counter on every way out.
//
// u8 is an unsigned byte. MAX_TASKS <= RTOS_MXTASKS = 16.

#define RTOS_QSIZE		16
#define RTOS_QMSGMAX		15	// RTOS_QSIZE - 1: room for the length byte
#define RTOS_NO_TASK		0xFF
#define RTOS_QUEUE_SIGNAL	0x10

// Per-queue state, indexed by the owner's task ID.
u8 qdata[RTOS_MXTASKS * RTOS_QSIZE];	// QDATA0: task t's buffer is at t*16
u8 qhead[RTOS_MXTASKS];		// QHEAD0: offset of the next byte to read
u8 qlen[RTOS_MXTASKS];		// QLEN0:  bytes in the queue, 0-16

// Per-writer state, indexed by the task calling ENQUEUE.
u8  nq_to[RTOS_MXTASKS];		// NQ_TO0:  queue it waits to write to, RTOS_NO_TASK = none
u8  nq_len[RTOS_MXTASKS];		// NQ_LEN0: message length
u8 *nq_adr[RTOS_MXTASKS];		// NQ_ADRL0/H0: the message

// Index into qdata of byte 'off' (taken mod 16) of task t's buffer.
// The assembly keeps its scratch byte on the stack, so it is
// re-entrant. Only DQ_WAIT uses it now.
u8 QINDEX(u8 off, u8 t) {
	return t * RTOS_QSIZE + (off & (RTOS_QSIZE-1));
}

// Step x to the next byte, wrapping inside the 16-byte buffer that
// starts at 'base' (NQ_WRITE and DQ_COPY do this inline:
// INX, TXA, AND #RTOS_QSIZE-1, ORA SCRATCH, TAX).
u8 next(u8 x, u8 base) {
	return base | ((x + 1) & (RTOS_QSIZE-1));
}

// ENQUEUE: send a message of len bytes from src to task 'to'.
// Returns true (carry clear) if sent, false (carry set) if not.
bool ENQUEUE(u8 *src, u8 len, u8 to) {
	bool expired = false;		// on the stack in the assembly

	if (len > RTOS_QMSGMAX) {
		TIMEOUT_END();
		return false;
	}
	nq_len[tid] = len;
	nq_adr[tid] = src;
	nq_to[tid] = to;		// from now on, 'to' signals us when it reads

	for (;;) {
		FORBID();		// no other writer can get in
		if (qlen[to] + len + 1 <= RTOS_QSIZE)
			break;		// fits: write it, still forbidden
		PERMIT();

		if (to == tid || task_state[to] == RTOS_TS_INVALID || expired) {
			nq_to[tid] = RTOS_NO_TASK;	// own queue (nobody would empty
			TIMEOUT_END();		// it), the owner has ended, or
			return false;		// out of time
		}
		if (WAIT_T(RTOS_QUEUE_SIGNAL) & RTOS_TIMER_SIGNAL)	// a signal posted
			expired = true;	// already returns at once. Out of
	}				// time: check once more

	TIMEOUT_END();
	NQ_WRITE();
	PERMIT();
	nq_to[tid] = RTOS_NO_TASK;
	SIGNAL(to, RTOS_QUEUE_SIGNAL);	// reschedules if 'to' was waiting
	return true;
}

// NQ_WRITE: append the length byte and the message. FORBID is held
// and the message fits. The start index is worked out once; qlen is
// raised once, at the end (the reader can't run while FORBID is held).
void NQ_WRITE(void) {
	to = nq_to[tid];
	len = nq_len[tid];
	base = to * RTOS_QSIZE;			// SCRATCH
	x = base | ((qhead[to] + qlen[to]) & (RTOS_QSIZE-1));

	qdata[x] = len;				// the length byte first
	for (y = 0; y != len; y++) {
		x = next(x, base);
		qdata[x] = nq_adr[tid][y];
	}
	qlen[to] += len + 1;			// SEC; ADC: +1 for the length byte
}

// DQ_WAIT: wait until our own queue holds a message, and return its
// length (carry clear); or -1 (carry set) if the time ran out with the
// queue still empty. Only we read our queue, so that message stays put.
int DQ_WAIT(void) {
	bool expired = false;		// on the stack in the assembly

	while (qlen[tid] == 0) {
		if (expired) {
			TIMEOUT_END();
			return -1;	// carry set
		}
		if (WAIT_T(RTOS_QUEUE_SIGNAL) & RTOS_TIMER_SIGNAL)	// a stale signal
			expired = true;			// just loops
	}
	TIMEOUT_END();
	return qdata[QINDEX(qhead[tid], tid)];
}

// DQ_COPY: read the next message (there must be one) to dst.
u8 DQ_COPY(u8 *dst) {
	FORBID();				// DEQUEUE_L and SCRATCH are shared
	base = tid * RTOS_QSIZE;			// SCRATCH
	x = base | qhead[tid];			// the length byte
	len = qdata[x];
	for (y = 0; y != len; y++) {
		x = next(x, base);
		dst[y] = qdata[x];
	}
	qhead[tid] = (qhead[tid] + len + 1) & (RTOS_QSIZE-1);
	qlen[tid] -= len + 1;

	SEI;
	woke = POST_WRITERS(tid);	// tell writers there is room
	CLI;
	PERMIT();
	if (woke)
		UM_TS_PROC();		// let a waiting writer run now
	return len;			// carry clear
}

// DEQUEUE: the machine-language call. dst (INDEX1, $22/$23) needs
// room for 15 bytes. It survives the wait without being saved,
// because zero page is part of each task's own saved memory.
// Carry set (-1 here) means the time ran out and nothing was read.
int DEQUEUE(u8 *dst) {
	if (DQ_WAIT() < 0)
		return -1;
	return DQ_COPY(dst);
}

// POST_WRITERS: send RTOS_QUEUE_SIGNAL to every task waiting to write to
// 'owner's queue. IRQs are masked. Returns true if one of them was
// waiting for it. Used when the owner reads, and when it ends
// (USR(3), END_TASK), so the writers see it has ended and give up.
bool POST_WRITERS(u8 owner) {
	woke = false;
	for (y = MAX_TASKS-1; y >= 0; y--) {
		if (nq_to[y] == owner) {
			signal[y] |= RTOS_QUEUE_SIGNAL;
			if (wait[y] & RTOS_QUEUE_SIGNAL)
				woke = true;
		}
	}
	return woke;
}

// USR(30)STR,TASK[,T]: returns LEN(STR), or -1 if not sent.
float USR_NQ(void) {
	s = FRMEVL();			// STR
	len = LEN1(s);
	if (len > RTOS_QMSGMAX)
		FCERR();		// ?ILLEGAL QUANTITY ERROR
	task = GETTASK();		// ?ILLEGAL QUANTITY if TASK >= MAX_TASKS
					// (len and address kept on the stack)
	GET_TIMEOUT();			// ",T", or none: TIMEOUT(0xFFFF)
	if (!ENQUEUE(s.address, len, task))
		return -1;
	return len;
}

// USR(31)[,T]: returns the next message as a string, or "" if T ran out.
string USR_DQ(void) {
	GET_TIMEOUT();
	len = DQ_WAIT();
	if (len < 0)
		return STRSPA(0);	// timed out: ""
	str = STRSPA(len);		// exactly the message's length (may
					// garbage collect; the queue can't change)
	DQ_COPY(str.address);
	return str;			// PUTNEW
}

// Elsewhere:
// - INITIALIZE: qhead = qlen = 0 and nq_to = RTOS_NO_TASK for every task.
// - USR(2) FORK and NEW_TASK: the child gets qhead = qlen = 0 and
//   nq_to = RTOS_NO_TASK, so it starts with an empty queue.
// - USR(3) and END_TASK: after setting the task to RTOS_TS_INVALID, call
//   POST_WRITERS(task) with IRQs masked. Writers waiting for room wake,
//   see the owner has ended, and return false.
