/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Composability testbench: two kernel instances with identical
 *		template arguments in one top must not interfere.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  COMPOSE_TOP names the top under test (see compose_top.hpp). Channels A
 *  and B carry different data and framing; every invocation of the top
 *  advances both. Each channel is checked against its own reference, and
 *  any output of the wrong channel or framing counts as an error.
 ***************************************************************************/
#include <iostream>
#include <random>
#include <vector>

#include "compose_top.hpp"

#ifndef COMPOSE_TOP
# define COMPOSE_TOP dotp_class_top
#endif
#define COMPOSE_STR_(x) #x
#define COMPOSE_STR(x) COMPOSE_STR_(x)

using namespace compose;

namespace {

constexpr unsigned  CALLS = 400;	// invocations of the top, ample for all outputs

/** A dot-product channel: N dot products of S beats each. */
struct DotpChannel {
	unsigned  n, s;
	std::vector<long long>  ref;	// [dot product][pe]

	void fill(std::minstd_rand &rng, hls::stream<wgt_t> &wgt, hls::stream<act_t> &src) {
		ref.assign(n*PE, 0);
		for(unsigned  i = 0; i < n; i++) {
			for(unsigned  j = 0; j < s; j++) {
				tensor<TI, SIMD>  x;
				wgt_t  w;
				for(unsigned  k = 0; k < SIMD; k++) {
					int const  a = rng() % 16;
					x[k] = TI(a);
					for(unsigned  pe = 0; pe < PE; pe++) {
						int const  b = int(rng() % 16) - 8;
						w[pe][k] = TW(b);
						ref[i*PE + pe] += a*b;
					}
				}
				src.write(act_t(j == s-1, x));
				wgt.write(w);
			}
		}
	}
	unsigned check(char const *name, hls::stream<out_t> &dst) const {
		unsigned  errors = 0;
		unsigned  i = 0;
		while(!dst.empty()) {
			out_t const  y = dst.read();
			for(unsigned  pe = 0; pe < PE; pe++) {
				long long const  got = TA(y[pe]).to_int64();
				if((i >= n) || (got != ref[i*PE + pe])) {
					if(errors++ < 4) {
						std::cerr << name << ": output " << i << " PE " << pe << " is " << got
							<< ", expected " << (i < n? ref[i*PE + pe] : 0) << std::endl;
					}
				}
			}
			i++;
		}
		if(i != n) {
			std::cerr << name << ": " << i << " outputs instead of " << n << std::endl;
			errors++;
		}
		return  errors;
	}
};

/** An input_gen<> channel: F frames of SF pixels, each replayed NF times. */
struct ReplayChannel {
	unsigned  f, base;

	void fill(hls::stream<pix_t> &src) const {
		for(unsigned  i = 0; i < f*SF; i++)  src.write(pix_t(base + i));
	}
	unsigned check(char const *name, hls::stream<rep_t> &dst) const {
		unsigned  errors = 0;
		unsigned  k = 0;
		for(unsigned  i = 0; i < f; i++) {
			for(unsigned  nf = 0; nf < NF; nf++) {
				for(unsigned  sf = 0; sf < SF; sf++) {
					if(dst.empty()) {
						std::cerr << name << ": " << k << " outputs instead of " << f*NF*SF << std::endl;
						return  errors + 1;
					}
					rep_t const  y = dst.read();
					unsigned const  exp = base + i*SF + sf;
					if((unsigned(y.data) != exp) || (y.last != (sf == SF-1))) {
						if(errors++ < 4) {
							std::cerr << name << ": output " << k << " is " << unsigned(y.data) << '/' << y.last
								<< ", expected " << exp << '/' << (sf == SF-1) << std::endl;
						}
					}
					k++;
				}
			}
		}
		while(!dst.empty()) {
			dst.read();
			if(errors++ < 4)  std::cerr << name << ": surplus output" << std::endl;
		}
		return  errors;
	}
};

} // namespace

int main() {
	char const *const  top = COMPOSE_STR(COMPOSE_TOP);
	unsigned  ea, eb;
#ifdef COMPOSE_DOTP
	std::minstd_rand  rng(4711);
	DotpChannel  a{4, 3}, b{5, 2};
	hls::stream<wgt_t>  wa, wb;
	hls::stream<act_t>  sa, sb;
	hls::stream<out_t>  da, db;
	a.fill(rng, wa, sa);
	b.fill(rng, wb, sb);
	for(unsigned  i = 0; i < CALLS; i++)  COMPOSE_TOP(wa, sa, da, wb, sb, db);
#else
	ReplayChannel  a{3, 10}, b{2, 100};
	hls::stream<pix_t>  sa, sb;
	hls::stream<rep_t>  da, db;
	a.fill(sa);
	b.fill(sb);
	for(unsigned  i = 0; i < CALLS; i++)  COMPOSE_TOP(sa, da, sb, db);
#endif
	ea = a.check("A", da);
	eb = b.check("B", db);
	std::cout << top << ": A " << (ea? "FAIL" : "PASS") << ", B " << (eb? "FAIL" : "PASS") << std::endl;
	return  ea || eb? 1 : 0;
}
