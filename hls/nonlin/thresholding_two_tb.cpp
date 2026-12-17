/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Aliasing test: two runtime-writable kernel objects of identical
 *		initial contents must own distinct memories. Both threshold with
 *		the initial contents, then the thresholds of object a are
 *		rewritten, after which a must apply the new and b still the
 *		initial thresholds, as a full readback of b confirms.
 ****************************************************************************/
#include "thresholding_two_top.hpp"
#include "thresholding_two_ref.h"

#include <array>
#include <iostream>
#include <random>
#include <vector>

namespace {

	hls::stream<tensor<TI, PE>>  src[2];
	hls::stream<tensor<TO, PE>>  dst[2];
	hls::stream<cfg_t>  cfg[2];
	hls::stream<TT>     rsp[2];

	std::mt19937  gen(7);
	unsigned  errors = 0;

	void top() {
		thresholding_two_top(src[0], dst[0], cfg[0], rsp[0], src[1], dst[1], cfg[1], rsp[1]);
	}

	/** Address of threshold n of channel ch, see thresholding.hpp. */
	unsigned addr_of(unsigned const  ch, unsigned const  n) {
		return  ((((ch/PE) << PB) + ch%PE) << NB) | n;
	}

	/** Threshold NIN inputs on each object, object o against the thresholds of phase ph[o]. */
	void process(unsigned const  ph0, unsigned const  ph1) {
		unsigned const  ph[2] = { ph0, ph1 };
		std::vector<std::array<TO, PE>>  expected[2];
		for(unsigned  o = 0; o < 2; o++) {
			expected[o].resize(NIN);
			for(unsigned  i = 0; i < NIN; i++) {
				unsigned const  cf = i % CF;
				tensor<TI, PE>  x;
				for(unsigned  pe = 0; pe < PE; pe++) {
					unsigned const  ch = cf*PE + pe;
					// Thresholds of any phase and their neighbors discriminate the phases
					TI const  v = (gen() % 4 == 0)? rand_input(gen) :
						perturb(THRESHS[gen() % PHASES][0][ch][gen() % N], int(gen() % 3) - 1);
					x[pe] = v;
					int  cnt = BIAS;
					for(unsigned  t = 0; t < N; t++)  cnt += THRESHS[ph[o]][0][ch][t]*THRESH_SCALE <= to_double(v);
					expected[o][i][pe] = TO(cnt);
				}
				src[o].write(x);
			}
		}
		for(unsigned  i = 0; i < NIN; i++)  top();
		for(unsigned  o = 0; o < 2; o++) {
			for(unsigned  i = 0; i < NIN; i++) {
				auto const  y = dst[o].read();
				for(unsigned  pe = 0; pe < PE; pe++) {
					TO const  got = y[pe];
					if((got != expected[o][i][pe]) && (errors++ < 10)) {
						std::cout << "ERROR object " << o << " phase " << ph[o] << " input " << i << " pe " << pe
							<< " expected " << expected[o][i][pe] << " got " << got << std::endl;
					}
				}
			}
			if(!dst[o].empty())  std::cout << "ERROR: surplus output of object " << o << std::endl;
		}
	}

} // anonymous namespace

int main() {
	// Identical initial contents
	process(0, 0);

	// Rewrite all thresholds of object a
	for(unsigned  ch = 0; ch < C; ch++) {
		for(unsigned  n = 0; n < N; n++)  cfg[0].write(cfg_t{ THRESHS_TT[1][0][ch][n], addr_of(ch, n), true });
	}
	for(unsigned  i = 0; i < C*N; i++)  top();
	process(1, 0);

	// Object b keeps its initial thresholds
	for(unsigned  ch = 0; ch < C; ch++) {
		for(unsigned  n = 0; n < N; n++)  cfg[1].write(cfg_t{ TT(0), addr_of(ch, n), false });
	}
	for(unsigned  i = 0; i < C*N; i++)  top();
	for(unsigned  ch = 0; ch < C; ch++) {
		for(unsigned  n = 0; n < N; n++) {
			TT const  got = rsp[1].read();
			if((got != THRESHS_TT[0][0][ch][n]) && (errors++ < 10)) {
				std::cout << "ERROR readback of object 1 channel " << ch << " threshold " << n
					<< " expected " << THRESHS_TT[0][0][ch][n] << " got " << got << std::endl;
			}
		}
	}
	if(!rsp[0].empty() || !rsp[1].empty())  std::cout << "ERROR: surplus response" << std::endl;

	if(errors) {
		std::cout << errors << " errors detected." << std::endl;
		return  1;
	}
	std::cout << "Test passed. Two objects of " << NIN << " inputs per phase verified (N=" << N << ", C=" << C << ", PE=" << PE << ")." << std::endl;
	return  0;
}
