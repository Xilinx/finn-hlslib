/****************************************************************************
 * Copyright (C) 2024 Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef INPUT_GEN_HPP
#define INPUT_GEN_HPP

#include <ap_int.h>
#include <hls_stream.h>
#include "utils.hpp"

#include <algorithm>
#include <tuple>
#include <type_traits>
#ifndef __SYNTHESIS__
#include <cassert>
#endif

// Implementation details of finn::InputGen
namespace finn {
namespace detail {
namespace input_gen {

/**
 * Computes the updates of the read and free pointers for a buffer read out by
 * the specified loop nest.
 *
 * @param  R	true if this loop updates the free pointer (see below for determination)
 * @param  V	loop nest specifiction, odd length, see specializations
 *
 * A given perfect loop nest:
 *
 *	for(unsigned  i0 = 0; i0 < N0; i0++) {
 *		for(unsigned  i1 = 0; i1 < N1; i1++) {
 *			...
 *			for(unsigned  in = 0; in < Nn; in++) {
 *				emit(ifm[C0*i0 + C1*i1 + ... + Cn*in]);
 *			}
 *			...
 *		}
 *	}
 *
 * encodes as:
 *
 *	Nest<true, IFM_SIZE, N0, C0, N1, C1, ..., Nn, Cn>
 *
 * As this class computes relative updates by each invocation of `tick()`,
 * an absolute offset must be reflected in the original pointer initialization.
 * The contract for a directly enclosed loop is:
 *	- For the total of an entire period of increments, the cumulative read pointer
 *	  updates amount to the number immediately preceding its execution count.
 *	- The free pointer is incremented in lockstep if R is true and if this loops
 *	  own increments are positive and would fit entirely into a period of the
 *	  enclosing loop.
 * Currently, all coefficients Ci must be positive. The implication is that
 * every completed loop induces a net non-negative read-pointer increment.
 * Negative read pointer updates only happen upon loop termination - still leaving
 * a net positive update for the enclosing loop but possibly retracting the read
 * pointer back to the expected enclosing increment after overshooting
 * internally (if Ci < Ni * C(i+1)).
 * As each completed loop guarantees a net positive increment, negative pointer
 * retractions never add up. Thus, the biggest retraction can be used to
 * dimension provided buffer storage.
 */

/**
 * Max-subarray bookkeeping for the free-pointer increments between buffer
 * "units" (see Nest<>::G_*). A block is summarized by the total, the best
 * prefix and suffix (may be empty) and the best non-empty subarray.
 */
namespace sizing {
	constexpr long long  NEG = -(1LL << 60);
	constexpr long long  max(long long  a, long long  b) { return  a < b? b : a; }
	// Composition of N copies of a block separated by joiners of value J.
	constexpr long long  tot (long long  t, long long  N, long long  J) { return  N*t + (N-1)*J; }
	constexpr long long  edge(long long  t, long long  e, long long  N, long long  J) { return  e + max(0, (N-1)*(t+J)); }
	constexpr long long  best(long long  t, long long  p, long long  s, long long  b, long long  N, long long  J) {
		return  N < 2? b : max(b, s + J + p + max(0, (N-2)*(t+J)));
	}
}

template<bool R, unsigned... V>
class Nest {};

/**
 * Terminal innermost loop.
 *
 * @param  R	also responsible for the update of the free pointer
 * @param  W	represented increment of read pointer
 */
template<
	bool      R,
	unsigned  W
>
class Nest<R, W> {
public:
	static constexpr unsigned  rp_rewind = 0;
	static constexpr unsigned  fp_rewind = 0;

	static constexpr int  max_rp_retract = 0;
	static constexpr int  max_rp_advance = W;

	// Buffer sizing (see input_gen()): a terminal R level makes every read a unit.
	static constexpr long long  reads = 1;
	static constexpr long long  delta = 0;
	static constexpr long long  Pq = 1, Uq = 0, gapq = 0;
	static constexpr long long  ptot = 0, ppre = 0, psuf = 0, pbest = sizing::NEG;
	static constexpr long long  ntot = 0, npre = 0, nsuf = 0, nbest = sizing::NEG;

public:
	std::tuple<int, unsigned, ap_int<1>> tick() {
#pragma HLS inline
		return  { W, R? W : 0, -1 };
	}
};

/**
 * Non-terminal loop.
 *
 * @param  R	also responsible for the update of the free pointer
 * @param  W	increment of read pointer after full loop period (N iterations)
 * @param  N	iteration count of directly enclosed loop
 * @param  C	iterational increment of read pointer by directly enclosed loop
 * @param  V	further nested loops
 *
 *	- Each non-terminal loop will slice off two values, W & N, from the
 *	  specification vector V.
 *	- The directly enclosed loop will inherit responsibility for the
 *	  free pointer update only if it represents a strictly monotonic increase
 *	  contained entirely within the pointer update of this loop.
 */
template<
	bool      R,
	unsigned  W,
	unsigned  N,
	unsigned  C,
	unsigned... V
>
class Nest<R, W, N, C, V...> {

	// The inner loop may advance the free pointer in lockstep if doing so never
	// carries it beyond this period W. Its furthest advance is (N-1)*C plus the
	// inner loop's own (hypothetical) free-pointer rewind. N*C <= W was stricter
	// than necessary: it failed whenever the last stride period extends past the
	// end of W although no read does (kernel < stride, floor remainder), leaving
	// the free pointer stuck and the buffer to overflow.
	static constexpr bool  R_INNER = R && (0 < C) && ((N-1)*C + Nest<true, C, V...>::fp_rewind <= W);
	using  Inner = Nest<R_INNER, C, V...>;

public:
	static constexpr unsigned  rp_rewind = (N-1)*C + Inner::rp_rewind;
	static constexpr unsigned  fp_rewind = R_INNER? (N-1)*C + Inner::fp_rewind : 0;

private:
	static constexpr int  terminal_rp_inc = W - rp_rewind;
public:
	static constexpr int  max_rp_retract = std::max(-terminal_rp_inc, Inner::max_rp_retract);
	static constexpr int  max_rp_advance = std::max( terminal_rp_inc, Inner::max_rp_advance);

	/**
	 * Buffer sizing quantities.
	 *
	 * The deepest level q still responsible for the free pointer (R && !R_INNER)
	 * defines a "unit": one of its iterations of Pq reads, during which the
	 * free pointer stands still while the read pointer runs ahead by up to
	 * gapq = its rp_rewind. Between units, fp jumps by C - Inner::fp_rewind
	 * at a carry into a level above q. A unit-to-unit step thus nets a
	 * joiner value J = (fp jump) - Pq relative to the 1 read/cycle pace.
	 *	- reads: reads per period of this level
	 *	- delta: max over a unit of (rp - fp) - (reads elapsed), separable per level
	 *	- Uq:    delta + Pq - 1 at level q
	 *	- p.., n..: total/prefix/suffix/best-subarray of the joiners +J / -J
	 *	         within one period of this level
	 */
	static constexpr long long  reads = (long long)N * Inner::reads;
	static constexpr long long  delta = (long long)(N-1) * sizing::max(0, (long long)C - Inner::reads) + Inner::delta;
private:
	static constexpr bool  IS_Q = R && !R_INNER;
	static constexpr long long  J = (long long)C - (long long)Inner::fp_rewind - Inner::Pq;
public:
	static constexpr long long  Pq   = IS_Q? reads : Inner::Pq;
	static constexpr long long  Uq   = IS_Q? delta + reads - 1 : Inner::Uq;
	static constexpr long long  gapq = IS_Q? (long long)rp_rewind : Inner::gapq;
	static constexpr long long  ptot  = IS_Q? 0 : sizing::tot (Inner::ptot, N, J);
	static constexpr long long  ppre  = IS_Q? 0 : sizing::edge(Inner::ptot, Inner::ppre, N, J);
	static constexpr long long  psuf  = IS_Q? 0 : sizing::edge(Inner::ptot, Inner::psuf, N, J);
	static constexpr long long  pbest = IS_Q? sizing::NEG : sizing::best(Inner::ptot, Inner::ppre, Inner::psuf, Inner::pbest, N, J);
	static constexpr long long  ntot  = IS_Q? 0 : sizing::tot (Inner::ntot, N, -J);
	static constexpr long long  npre  = IS_Q? 0 : sizing::edge(Inner::ntot, Inner::npre, N, -J);
	static constexpr long long  nsuf  = IS_Q? 0 : sizing::edge(Inner::ntot, Inner::nsuf, N, -J);
	static constexpr long long  nbest = IS_Q? sizing::NEG : sizing::best(Inner::ntot, Inner::npre, Inner::nsuf, Inner::nbest, N, -J);

private:
	static_assert(N > 0, "Must have positive iteration count.");
	ap_int<1+clog2(std::max(1u, N-1))>  cnt = N-2;	// N-2, N-1, ..., 1, 0, -1
	Inner  inner;

public:
	std::tuple<int, unsigned, ap_int<2+sizeof...(V)/2>> tick() {
#pragma HLS inline
		auto const  t = inner.tick();
		int       rp_inc = std::get<0>(t);
		unsigned  fp_inc = std::get<1>(t);
		ap_int<2+sizeof...(V)/2>  term = std::get<2>(t);

		if(term < 0) {
			if(cnt < 0) {
				rp_inc = terminal_rp_inc;
				if(R)  fp_inc = W - fp_rewind;
				cnt = N-2;
			}
			else {
				term[decltype(term)::width-1] = 0;
				cnt--;
			}
		}
		return { rp_inc, fp_inc, term };
	}
};

/** The first of the parameters V (W0 of the outermost loop). */
template<unsigned W0, unsigned... V>
struct first_w { static constexpr unsigned  value = W0; };

} // namespace input_gen
} // namespace detail
} // namespace finn

namespace finn {

/**
 * Input generator as a kernel object:
 *	- over a feature map of pixels of type T
 *	- iterated over by the loop nest specified by V
 *	- optionally identifying the completion of a kernel produced by the M innermost loops.
 *
 * The buffer, its pointers, the loop nest counters and the read-ahead queue
 * are members, so that every object is a kernel instance with its own state.
 * Declared static in a free-running top, each object becomes its own buffer
 * and registers, also where several objects share the template arguments.
 * The state that the reset clears is the public member rst, which execute()
 * resets; the buffer is left without a reset. Vitis HLS before 2025.2 ignores
 * that reset pragma, so that the top resets rst by FINN_RESET (utils.hpp) for
 * these releases (effective there only):
 *
 *	finn::InputGen<T, M, V...>  gen;	// at namespace scope
 *	void top(...) {
 *		...
 *	FINN_RESET(gen)
 *		gen.execute(src, dst);
 *	}
 *
 * execute() is the free-running kernel.
 *
 * @param	T	pixel type
 * @param	M	innermost loop count constituting a kernel
 *		M <  0 - no `last` indicator on destination stream
 *		M >= 0 - `last` indicator on destination stream:
 *			0 - always asserted
 *			1 - upon completion of innermost loop
 *			M - upon completion of M innermost loops
 * @param	V	loop nest descriptor, see above for Nest<>
 */
template<typename  T, int  M, unsigned... V>
class InputGen {
	using  dst_t = typename std::conditional<M < 0, T, flit_t<T>>::type;

	// Write Pointer update delay needed to accommodate memory read-out latency.
	static constexpr unsigned  WP_DELAY = 4;

	using  MyNest = detail::input_gen::Nest<true, V...>;
	// Throughput-preserving capacity: the largest lead of the read pointer
	// over a free pointer position, discounted by the cycles elapsed since
	// that position was released (frames repeat with the joiner JF):
	//	- reads >= inputs per frame (cyc <= 0): the reader never waits in steady
	//	  state; worst = max(gapq, Uq + best subarray of joiners +J)
	//	- reads <  inputs per frame (cyc >  0): the writer is the bottleneck and
	//	  must never block; worst occupancy = Uq + best subarray of -J
	// plus WP_DELAY for the write-to-read visibility latency.
	static constexpr long long  JF  = (long long)detail::input_gen::first_w<V...>::value - (long long)MyNest::fp_rewind - MyNest::Pq;
	static constexpr long long  CYC = MyNest::ptot + JF;
	static constexpr long long  G   = CYC <= 0?
		detail::input_gen::sizing::max(MyNest::gapq, MyNest::Uq + detail::input_gen::sizing::max(MyNest::pbest, MyNest::psuf + JF + MyNest::ppre)) :
		MyNest::Uq + detail::input_gen::sizing::max(0, detail::input_gen::sizing::max(MyNest::nbest, MyNest::nsuf - JF + MyNest::npre));
	static constexpr unsigned  ADDR_BITS = clog2(G + WP_DELAY);
	static constexpr unsigned  BUF_SIZE  = 1 << ADDR_BITS;
	// Pointer differences must stay unambiguous not only across the buffer
	// but also across forward jumps of the read and free pointers over input
	// that no window uses (floor remainder, kernel < stride):
	//	- rp only advances while rp < wp, so rp - wp < max_rp_advance;
	//	- fp <= rp, so the same bound applies to fp - wp;
	//	- wp - fp <= BUF_SIZE, and the write check must tell BUF_SIZE (full)
	//	  apart from negative differences.
	static constexpr unsigned  SPAN = std::max(BUF_SIZE, unsigned(MyNest::max_rp_advance));
	using  ptr_t = ap_int<2 + clog2(SPAN)>;

	// Output queue. The buffer memory has a read latency of at least a cycle
	// once it maps to block RAM (or more for a URAM cascade: 5 cycles at 512K,
	// 9 at 1M words with Vitis HLS 2025.1+). Holding the output word in a
	// register refilled straight from the memory would carry that latency
	// into the loop recurrence between the output write and the refill, and
	// Vitis HLS then schedules the kernel at II = 2 (e.g. for any block RAM
	// buffer in a dataflow region). The reads are rather issued ahead into a
	// small queue whose credits bound the reads in flight, leaving only a
	// counter in the recurrence; the output is written from the queue head.
	// A credit returns in the cycle its slot is popped, so that RA_DEPTH
	// covers the memory latency plus the cycle of the slot write.
	static constexpr unsigned  RA_DEPTH = BUF_SIZE > 262144? 16 : 3;
	// Register queue slot: written as one word when the memory data arrives,
	// so that its valid mark can never overtake the data. The mark is the lap
	// parity of the write index: a slot is valid while it equals the lap
	// parity of the read index, so that a pop needs no write to the slot.
	struct RaSlot {
		bool  lap;
		bool  lst;
		T     dat;

	public:
		operator T const&()  const { return  dat; }
		operator flit_t<T>() const { return { lst, dat }; }
	};

public:
	// The buffer memory, public as the handle for a storage binding at the
	// instantiation, e.g. for an object gen in a top:
	//	#pragma HLS bind_storage variable=gen.buf type=ram_s2p impl=uram
	// It needs no reset: only words behind the write pointer are read.
	T  buf[BUF_SIZE];

	// The state the reset clears, the initializers are the reset values: the
	// pointers, the loop nest counters and the read-ahead queue
	struct {
		MyNest  nest;
		ptr_t  wp[WP_DELAY] = { 0, };
		ptr_t  rp = 0;
		ptr_t  fp = 0;

		RaSlot  ra[RA_DEPTH] = {};
		ap_uint<clog2(RA_DEPTH)>  ra_wr = 0;
		ap_uint<clog2(RA_DEPTH)>  ra_rd = 0;
		bool  ra_wr_lap = true;	// the zero-initialized slots are invalid
		bool  ra_rd_lap = true;
		ap_uint<clog2(RA_DEPTH+1)>  ra_credits = RA_DEPTH;
#ifndef __SYNTHESIS__
		// Unbounded shadow pointers checking the dimensioning of ptr_t in C
		// simulation, reset with the pointers
		struct { long long  wp, rp, fp; }  shadow = { 0, 0, 0 };
#endif
	}  rst;

private:

public:
	void execute(hls::stream<T> &src, hls::stream<dst_t> &dst) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
#pragma HLS dependence variable=buf inter false
#pragma HLS dependence variable=buf intra false
#pragma HLS array_partition variable=rst.wp complete
#pragma HLS aggregate variable=rst.ra
#pragma HLS array_partition variable=rst.ra complete
// A slot is only rewritten after its credit came back from the pop.
#pragma HLS dependence variable=rst.ra inter false
#pragma HLS dependence variable=rst.ra intra false

		// Update delay pipeline for wp
		for(unsigned  i = WP_DELAY-1; i > 0; i--)  rst.wp[i] = rst.wp[i-1];

		// Read into buffer memory if capacity is available. Input behind the free
		// pointer (wp < fp) belongs to a skipped region: it must still be consumed
		// and may be written as no live data is buffered at that time.
		if(/* wp < fp + BUF_SIZE */ ptr_t(rst.wp[0]-rst.fp) < ptr_t(BUF_SIZE)) {
			T  x;
			if(src.read_nb(x)) {
				buf[ap_uint<ADDR_BITS>(rst.wp[0]++)] = x;
#ifndef __SYNTHESIS__
				rst.shadow.wp++;
#endif
			}
		}

		// Write the queue head
		bool  popped = false;
		{
			RaSlot const  h = rst.ra[rst.ra_rd];
			if((h.lap == rst.ra_rd_lap) && dst.write_nb(h)) {
				if(rst.ra_rd == RA_DEPTH-1) {
					rst.ra_rd = 0;
					rst.ra_rd_lap = !rst.ra_rd_lap;
				}
				else  rst.ra_rd++;
				popped = true;
			}
		}

		// Issue the next buffer read while the queue has room for its result.
		// All loop-carried state (credits, pointers) is updated before the
		// memory access so that its latency stays out of the recurrence.
		bool const  issue = (popped || (rst.ra_credits != 0)) && (/* rp < wp */ ptr_t(rst.rp-rst.wp[WP_DELAY-1]) < 0);
		rst.ra_credits += ap_int<2>(popped) - ap_int<2>(issue);
		if(issue) {
			ap_uint<ADDR_BITS> const  addr = rst.rp;
			auto const  t = advance();
			RaSlot  e;
			e.lap = rst.ra_wr_lap;
			e.lst = (M >= 0)? bool(std::get<2>(t)[M < 0? 0 : M]) : false;
			e.dat = buf[addr];
			rst.ra[rst.ra_wr] = e;	// never overruns: guarded by the credits
			if(rst.ra_wr == RA_DEPTH-1) {
				rst.ra_wr = 0;
				rst.ra_wr_lap = !rst.ra_wr_lap;
			}
			else  rst.ra_wr++;
		}

	} // execute()

private:
	// Advance the read and free pointers past the buffer word just read
	decltype(std::declval<MyNest&>().tick()) advance() {
#pragma HLS inline
		auto const  t = rst.nest.tick();
		rst.rp += std::get<0>(t);
		rst.fp += std::get<1>(t);
#ifndef __SYNTHESIS__
		rst.shadow.rp += std::get<0>(t);
		rst.shadow.fp += std::get<1>(t);
		// Validate the pointer bounds that dimension ptr_t (see SPAN).
		assert(rst.shadow.rp - rst.shadow.wp <= MyNest::max_rp_advance);
		assert(rst.shadow.fp <= rst.shadow.rp);
		assert(rst.shadow.wp - rst.shadow.fp <= (long long)BUF_SIZE);
		assert(ptr_t(rst.rp-rst.wp[0]) == rst.shadow.rp - rst.shadow.wp);
		assert(ptr_t(rst.wp[0]-rst.fp) == rst.shadow.wp - rst.shadow.fp);
#endif
		return  t;
	}

}; // InputGen

} // namespace finn

#endif
