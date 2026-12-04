/****************************************************************************
 * Copyright (C) 2024 Advanced Micro Devices, Inc. All rights reserved.
 * All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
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
namespace input_gen_sizing {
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
	static constexpr long long  ptot = 0, ppre = 0, psuf = 0, pbest = input_gen_sizing::NEG;
	static constexpr long long  ntot = 0, npre = 0, nsuf = 0, nbest = input_gen_sizing::NEG;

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
	static constexpr long long  delta = (long long)(N-1) * input_gen_sizing::max(0, (long long)C - Inner::reads) + Inner::delta;
private:
	static constexpr bool  IS_Q = R && !R_INNER;
	static constexpr long long  J = (long long)C - (long long)Inner::fp_rewind - Inner::Pq;
public:
	static constexpr long long  Pq   = IS_Q? reads : Inner::Pq;
	static constexpr long long  Uq   = IS_Q? delta + reads - 1 : Inner::Uq;
	static constexpr long long  gapq = IS_Q? (long long)rp_rewind : Inner::gapq;
	static constexpr long long  ptot  = IS_Q? 0 : input_gen_sizing::tot (Inner::ptot, N, J);
	static constexpr long long  ppre  = IS_Q? 0 : input_gen_sizing::edge(Inner::ptot, Inner::ppre, N, J);
	static constexpr long long  psuf  = IS_Q? 0 : input_gen_sizing::edge(Inner::ptot, Inner::psuf, N, J);
	static constexpr long long  pbest = IS_Q? input_gen_sizing::NEG : input_gen_sizing::best(Inner::ptot, Inner::ppre, Inner::psuf, Inner::pbest, N, J);
	static constexpr long long  ntot  = IS_Q? 0 : input_gen_sizing::tot (Inner::ntot, N, -J);
	static constexpr long long  npre  = IS_Q? 0 : input_gen_sizing::edge(Inner::ntot, Inner::npre, N, -J);
	static constexpr long long  nsuf  = IS_Q? 0 : input_gen_sizing::edge(Inner::ntot, Inner::nsuf, N, -J);
	static constexpr long long  nbest = IS_Q? input_gen_sizing::NEG : input_gen_sizing::best(Inner::ntot, Inner::npre, Inner::nsuf, Inner::nbest, N, -J);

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

/**
 * Input generator:
 *	- over a feature map of pixels of type T
 *	- iterated over by the loop nest specified by V
 *	- optionally identifying the completion of a kernel produced by the M innermost loops.
 *
 * @param	M	innermost loop count constituting a kernel
 *		M <  0 - no `last` indicator on destination stream
 *		M >= 0 - `last` indicator on destination stream:
 *			0 - always asserted
 *			1 - upon completion of innermost loop
 *			M - upon completion of M innermost loops
 * @param	V	loop nest descriptor, see above for Nest<>
 * @param	T	(inferred) pixel type
 */
template<unsigned W0, unsigned... V>
struct input_gen_sizing_W0 { static constexpr unsigned  value = W0; };

template<int  M, unsigned... V, typename  T>
void input_gen(
	hls::stream<T> &src,
	hls::stream<typename std::conditional<M < 0, T, flit_t<T>>::type> &dst
) {
#pragma HLS pipeline II=1 style=flp

	// Write Pointer update delay needed to accommodate memory read-out latency.
	constexpr unsigned  WP_DELAY = 4;

	using  MyNest = Nest<true, V...>;
	// Throughput-preserving capacity: the largest lead of the read pointer
	// over a free pointer position, discounted by the cycles elapsed since
	// that position was released (frames repeat with the joiner JF):
	//	- reads >= inputs per frame (cyc <= 0): the reader never waits in steady
	//	  state; worst = max(gapq, Uq + best subarray of joiners +J)
	//	- reads <  inputs per frame (cyc >  0): the writer is the bottleneck and
	//	  must never block; worst occupancy = Uq + best subarray of -J
	// plus WP_DELAY for the write-to-read visibility latency.
	constexpr long long  JF  = (long long)input_gen_sizing_W0<V...>::value - (long long)MyNest::fp_rewind - MyNest::Pq;
	constexpr long long  CYC = MyNest::ptot + JF;
	constexpr long long  G   = CYC <= 0?
		input_gen_sizing::max(MyNest::gapq, MyNest::Uq + input_gen_sizing::max(MyNest::pbest, MyNest::psuf + JF + MyNest::ppre)) :
		MyNest::Uq + input_gen_sizing::max(0, input_gen_sizing::max(MyNest::nbest, MyNest::nsuf - JF + MyNest::npre));
	constexpr unsigned  ADDR_BITS = clog2(G + WP_DELAY);
	constexpr unsigned  BUF_SIZE  = 1 << ADDR_BITS;
	// Pointer differences must stay unambiguous not only across the buffer
	// but also across forward jumps of the read and free pointers over input
	// that no window uses (floor remainder, kernel < stride):
	//	- rp only advances while rp < wp, so rp - wp < max_rp_advance;
	//	- fp <= rp, so the same bound applies to fp - wp;
	//	- wp - fp <= BUF_SIZE, and the write check must tell BUF_SIZE (full)
	//	  apart from negative differences.
	constexpr unsigned  SPAN = std::max(BUF_SIZE, unsigned(MyNest::max_rp_advance));
	using  ptr_t = ap_int<2 + clog2(SPAN)>;

	static MyNest  nest;
	static T  buf[BUF_SIZE];
	static ptr_t  wp[WP_DELAY] = { 0, };
	static ptr_t  rp = 0;
	static ptr_t  fp = 0;
#pragma HLS reset variable=nest
#pragma HLS reset variable=buf off
#pragma HLS reset variable=wp
#pragma HLS reset variable=rp
#pragma HLS reset variable=fp
#pragma HLS dependence variable=buf inter false
#pragma HLS dependence variable=buf intra false
#pragma HLS array_partition variable=wp complete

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
	constexpr unsigned  RA_DEPTH = BUF_SIZE > 262144? 16 : 3;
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
	static RaSlot  ra[RA_DEPTH];
	static ap_uint<clog2(RA_DEPTH)>  ra_wr = 0;
	static ap_uint<clog2(RA_DEPTH)>  ra_rd = 0;
	static bool  ra_wr_lap = true;	// the zero-initialized slots are invalid
	static bool  ra_rd_lap = true;
	static ap_uint<clog2(RA_DEPTH+1)>  ra_credits = RA_DEPTH;
#pragma HLS aggregate variable=ra
#pragma HLS array_partition variable=ra complete
#pragma HLS reset variable=ra
#pragma HLS reset variable=ra_wr
#pragma HLS reset variable=ra_rd
#pragma HLS reset variable=ra_wr_lap
#pragma HLS reset variable=ra_rd_lap
#pragma HLS reset variable=ra_credits
	// A slot is only rewritten after its credit came back from the pop.
#pragma HLS dependence variable=ra inter false
#pragma HLS dependence variable=ra intra false

#ifndef __SYNTHESIS__
	// Unbounded shadow pointers checking the dimensioning of ptr_t in C simulation
	static struct { long long  wp, rp, fp; } shadow = { 0, 0, 0 };
#endif

	// Update delay pipeline for wp
	for(unsigned  i = WP_DELAY-1; i > 0; i--)  wp[i] = wp[i-1];

	// Read into buffer memory if capacity is available. Input behind the free
	// pointer (wp < fp) belongs to a skipped region: it must still be consumed
	// and may be written as no live data is buffered at that time.
	if(/* wp < fp + BUF_SIZE */ ptr_t(wp[0]-fp) < ptr_t(BUF_SIZE)) {
		T  x;
		if(src.read_nb(x)) {
			buf[ap_uint<ADDR_BITS>(wp[0]++)] = x;
#ifndef __SYNTHESIS__
			shadow.wp++;
#endif
		}
	}

	// Advance the read and free pointers past the buffer word just read
	auto const  advance = [&]() -> decltype(nest.tick()) {
		auto const  t = nest.tick();
		rp += std::get<0>(t);
		fp += std::get<1>(t);
#ifndef __SYNTHESIS__
		shadow.rp += std::get<0>(t);
		shadow.fp += std::get<1>(t);
		// Validate the pointer bounds that dimension ptr_t (see SPAN).
		assert(shadow.rp - shadow.wp <= MyNest::max_rp_advance);
		assert(shadow.fp <= shadow.rp);
		assert(shadow.wp - shadow.fp <= (long long)BUF_SIZE);
		assert(ptr_t(rp-wp[0]) == shadow.rp - shadow.wp);
		assert(ptr_t(wp[0]-fp) == shadow.wp - shadow.fp);
#endif
		return  t;
	};

	// Write the queue head
	bool  popped = false;
	{
		RaSlot const  h = ra[ra_rd];
		if((h.lap == ra_rd_lap) && dst.write_nb(h)) {
			if(ra_rd == RA_DEPTH-1) {
				ra_rd = 0;
				ra_rd_lap = !ra_rd_lap;
			}
			else  ra_rd++;
			popped = true;
		}
	}

	// Issue the next buffer read while the queue has room for its result.
	// All loop-carried state (credits, pointers) is updated before the
	// memory access so that its latency stays out of the recurrence.
	bool const  issue = (popped || (ra_credits != 0)) && (/* rp < wp */ ptr_t(rp-wp[WP_DELAY-1]) < 0);
	ra_credits += ap_int<2>(popped) - ap_int<2>(issue);
	if(issue) {
		ap_uint<ADDR_BITS> const  addr = rp;
		auto const  t = advance();
		RaSlot  e;
		e.lap = ra_wr_lap;
		e.lst = (M >= 0)? bool(std::get<2>(t)[M < 0? 0 : M]) : false;
		e.dat = buf[addr];
		ra[ra_wr] = e;	// never overruns: guarded by the credits
		if(ra_wr == RA_DEPTH-1) {
			ra_wr = 0;
			ra_wr_lap = !ra_wr_lap;
		}
		else  ra_wr++;
	}

} // input_gen()

#endif
