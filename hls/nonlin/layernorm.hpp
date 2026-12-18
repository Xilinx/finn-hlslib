/****************************************************************************
 * Copyright (C) 2025, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Leah Sieder <leah-louisa.sieder@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef LAYERNORM_HPP
#define LAYERNORM_HPP

#include "tensor.hpp"
#include <hls_math.h>


namespace finn {
namespace detail {
namespace layernorm {

	/** State of a statistics stage, which the reset clears. */
	template<unsigned  NN, typename  TS>
	struct sum_state {
		ModCounter<NN>  count;
		TS  accu = TS(0);
	};

	/** State of a normalization stage, which the reset clears. */
	template<unsigned  NN>
	struct norm_state {
		ModCounter<NN>  count;
		bool  valid = false;
	};

	/**
	 * Statistics stage: forwards the vectors of N/SIMD beats and writes the
	 * sum of fpre over each.
	 */
	template<
		unsigned  NN,    // beats per feature vector
		typename  TI,    // [inferred] feature data type
		typename  TS,    // [inferred] sum data type
		unsigned  SIMD,  // [inferred] feature parallelism
		typename  F_PRE  // [inferred] functor for feature refinement prior to accumulation: (TI) -> TS
	>
	void sum_statistics(
		sum_state<NN, TS> &st,
		hls::stream<tensor<TI, SIMD>> &src,
		hls::stream<tensor<TI, SIMD>> &dst,
		hls::stream<TS>               &sum,
		F_PRE && fpre
	){
#pragma HLS inline
		if(!src.empty()){
			tensor<TI, SIMD> const  x = src.read();
			tensor<TS, SIMD>  t;

			// Bypass
			dst.write(x);

			// Statistics Accumulation
			for(size_t  i = 0; i < SIMD; i++) {
#pragma HLS unroll
				t[i] = fpre(x[i]);
			}
			st.accu += t.reduce([](TS const &a, TS const &b) -> TS { return  a+b; });
			if(st.count.tick()) {
				sum.write(st.accu);
				st.accu = TS(0);
			}
		}
	}

	/**
	 * Normalization stage: applies fnorm with the norm of each vector, read
	 * before its first beat into nrm (no reset: valid by st.valid).
	 */
	template<
		unsigned  NN,    // beats per feature vector
		typename  TI,    // [inferred] input feature data type
		typename  TN,    // [inferred] norm data type
		typename  TO,    // [inferred] normalized output feature data type
		unsigned  SIMD,  // [inferred] feature parallelism
		typename  F_NORM // [inferred] functor for feature normalization: (TI, TN) -> TO
	>
	void normalize(
		norm_state<NN> &st,
		TN &nrm,
		hls::stream<tensor<TI, SIMD>> &src,
		hls::stream<TN>               &norm,
		hls::stream<tensor<TO, SIMD>> &dst,
		F_NORM &&fnorm
	) {
#pragma HLS inline
		if(!st.valid)  st.valid = norm.read_nb(nrm);
		if(st.valid && !src.empty()){
			tensor<TI, SIMD> const  x = src.read();
			tensor<TO, SIMD>  y;
			for(unsigned i=0; i<SIMD; i++) {
#pragma HLS unroll
				y[i] = fnorm(x[i], nrm);
			}
			dst.write(y);
			if(st.count.tick())  st.valid = false;
		}
	}

} // namespace layernorm
} // namespace detail
} // namespace finn

namespace finn {

/**
 * Layer normalization as a kernel object: a dataflow pipeline of two
 * diamonds, mean normalization and variance normalization, each of a
 * statistics stage, a bypass and a normalization stage. The bypasses and
 * the norm registers are members without a reset; the counters,
 * accumulators and valid flags of the stages are the state the reset
 * clears (rst), each stage resetting its part (Vitis HLS 2025.2 and later).
 * The top resets rst by FINN_RESET (utils.hpp) before 2025.2.
 *
 * Each output is (x[i] - mean) / sqrt(var + eps), var the population
 * variance of the N inputs, up to the rounding of TO, as long as the scaled
 * statistics the stages compute are within the range of TO: N*(x[i] - mean),
 * N^3*var and N^2*(var + eps). For a float TO, eps must stay below about
 * 3.4e38/N^2 and var below about 3.4e38/N^3: for N = 32, about 3.3e35 and
 * 1e34. Beyond, the argument of the reciprocal square root overflows and
 * the coefficient is 0: with N = 32, inputs of +-1e16 and eps = 1e36, all
 * 32 outputs are 0 instead of +-0.01.
 */
template<
	unsigned  N,
	typename  TI,
	typename  TO,
	unsigned  SIMD
>
class LayerNorm {
	static_assert(N%SIMD == 0, "SIMD parallelism must divide vector length.");

	//-----------------------------------------------------------------------
	// Derive Types for Intermediates:
	//  - integer inputs: widened safely,
	//  - otherwise: TO is used.
	using  TI_LIMITS = typename std::numeric_limits<TI>;
	// Sum over N inputs
	using  TS = typename std::conditional<
		TI_LIMITS::is_integer,
		typename std::conditional<
			TI_LIMITS::is_signed,
			ap_int<clog2(N) + TI_LIMITS::digits + 1>,
			ap_uint<clog2(N) + TI_LIMITS::digits>
		>::type,
		TO
	>::type;
	// Scaled, mean-normalized data: N*x[i] - sum
	using  TN = typename std::conditional<
		TI_LIMITS::is_integer,
		ap_int<1 + clog2(N) + TI_LIMITS::digits + TI_LIMITS::is_signed>,
		TO
	>::type;
	// Sum of Squares of mean-normalized data
	using  TQS = typename std::conditional<
		TI_LIMITS::is_integer,
		ap_uint<clog2(N) + 2*(clog2(N) + TI_LIMITS::digits + TI_LIMITS::is_signed)>,
		TO
	>::type;

	//-----------------------------------------------------------------------
	// Derive Needed Stream Depths
	static constexpr size_t  NN = N / SIMD;
	static constexpr size_t  STATISTICS_LATENCY_DIAMOND_0 = 30; // worst seen so far after synthesis: 26;
	static constexpr size_t  STATISTICS_LATENCY_DIAMOND_1 = 90; // worst seen so far after synthesis: 82;
	static constexpr size_t  BYPASS_DEPTH_0 = NN + STATISTICS_LATENCY_DIAMOND_0;
	static constexpr size_t  BYPASS_DEPTH_1 = NN + STATISTICS_LATENCY_DIAMOND_1;

	// First Diamond for Means Normalization
	hls::stream<tensor<TI, SIMD>>  bypass0;
	hls::stream<TS>  sum0;
	hls::stream<tensor<TN, SIMD>>  norm0;
	TS  nrm0;	// no reset: valid by rst.norm0.valid
	// Second Diamond for Variance Normalization
	hls::stream<tensor<TN, SIMD>>  bypass1;
	hls::stream<TQS>  sum1;
	hls::stream<TO>  coeff1;
	TO  nrm1;	// no reset: valid by rst.norm1.valid

public:
	// The state the reset clears, per stage; the initializers are the reset values
	struct {
		detail::layernorm::sum_state<NN, TS>  sum0;
		detail::layernorm::norm_state<NN>  norm0;
		detail::layernorm::sum_state<NN, TQS>  sum1;
		detail::layernorm::norm_state<NN>  norm1;
	}  rst;

#ifndef __SYNTHESIS__
	// C simulation of a reset (finn::reset_csim): empty the internal streams
	void clear_streams() {
		drain(bypass0);
		drain(sum0);
		drain(norm0);
		drain(bypass1);
		drain(sum1);
		drain(coeff1);
	}
#endif

	void execute(
		hls::stream<tensor<TI, SIMD>> &src,
		hls::stream<tensor<TO, SIMD>> &dst,
		TO const eps = 1e-5f
	) {
#pragma HLS function_instantiate variable=eps
#pragma HLS dataflow disable_start_propagation
#pragma HLS stream variable=bypass0 depth=BYPASS_DEPTH_0
#pragma HLS stream variable=sum0 depth=2
#pragma HLS stream variable=norm0 depth=2
#pragma HLS stream variable=bypass1 depth=BYPASS_DEPTH_1
#pragma HLS stream variable=sum1 depth=2
#pragma HLS stream variable=coeff1 depth=2
		sum0_stage(src);
		norm0_stage();
		sum1_stage();
		coeff1_stage(eps);
		norm1_stage(dst);
	}

private:
	void sum0_stage(hls::stream<tensor<TI, SIMD>> &src) {
#pragma HLS pipeline II=1 style=frp
#pragma HLS reset variable=rst.sum0
		detail::layernorm::sum_statistics(
			rst.sum0, src, bypass0, sum0,
			[](TI const &x) -> TS { return  TS(x); }
		);
	}
	void norm0_stage() {
#pragma HLS pipeline II=1 style=frp
#pragma HLS reset variable=rst.norm0
		detail::layernorm::normalize(
			rst.norm0, nrm0, bypass0, sum0, norm0,
			[](TI const &x, TS const &m) -> TN { return  TN(N*x) - TN(m); }
		);
	}
	void sum1_stage() {
#pragma HLS pipeline II=1 style=frp
#pragma HLS reset variable=rst.sum1
		detail::layernorm::sum_statistics(
			rst.sum1, norm0, bypass1, sum1,
			[](TN const &x) -> TQS { return  TQS(x*x); }
		);
	}
	void coeff1_stage(TO const  eps) {
#pragma HLS function_instantiate variable=eps
		// One rsqrt per vector: keep this unpipelined. II=NN lets the tool
		// stretch the latency to ~NN cycles (Vitis HLS 2026.1: 38+NN), which
		// overruns the bypass1 slack (STATISTICS_LATENCY_DIAMOND_1) and halves
		// the throughput from N/SIMD = 64 upwards.
#pragma HLS pipeline off
		// sum1 is N^3 times the variance, INVN*sum1 N^2 times it: so is eps scaled
		constexpr TO  INVN = TO(1) / N;
		if(!sum1.empty())  coeff1.write(hls::rsqrt(INVN * TO(sum1.read()) + N*(N*eps)));
	}
	void norm1_stage(hls::stream<tensor<TO, SIMD>> &dst) {
#pragma HLS pipeline II=1 style=frp
#pragma HLS reset variable=rst.norm1
		detail::layernorm::normalize(
			rst.norm1, nrm1, bypass1, coeff1, dst,
			[](TN const &x, TO const &m) -> TO { return  m * TO(x); }
		);
	}

}; // LayerNorm

} // namespace finn

#endif
