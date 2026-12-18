/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Alexander Klassen <klassen9@gmx.de>
 ****************************************************************************/
#include <iostream>
#include <iomanip>
#include <string>
#include <vector>

#include "pad_top.hpp"

static std::ostream& operator<<(std::ostream &o, vec_t const &v) {
	o << '{';
	for(unsigned  i = 0; i < PE; i++)  o << v[i] << ',';
	return  o << '}';
}

constexpr unsigned  NF = 2;	// frames back to back, then the one after a reset
constexpr unsigned  LEAD = (PAD_N*WO + PAD_W)*CF;	// leading padding words of a frame
constexpr unsigned  NEXT = EAGER? LEAD : 0;	// emitted ahead of the input of the next frame
constexpr unsigned  IN = H*W*CF;	// input words of a frame

static tensor<val_t, C>  ifm[NF+1][H][W];

// The n-th input element: n itself for integers, a scrambled bit pattern otherwise
static val_t elem(unsigned const  n) {
#if PAD_TYPE == 0
	return  val_t(n);
#else
	return  from_bitimage<val_t>(ap_uint<EW>(n * 2654435761u >> (32-EW)));
#endif
}

// The first n input words of frame f
static void feed(hls::stream<vec_t> &src, unsigned const  f, unsigned  n = IN) {
	for(unsigned  h = 0; h < H; h++)
		for(unsigned  w = 0; w < W; w++)
			for(unsigned  cf = 0; cf < CF; cf++)
				if(n) {
					src.write(ifm[f][h][w].slice<PE>(cf*PE));
					n--;
				}
}

// Reference: padded frames f0, ... in raster order (channel-folded), padding of
// all-zero bit images, and the leading padding of the frame following the
// last, emitted ahead of its input if eager
static std::vector<vec_t> reference(unsigned const  f0, unsigned const  nf) {
	vec_t const  zero(ap_uint<vec_t::width>(0));
	std::vector<vec_t>  ref;
	for(unsigned  f = f0; f < f0+nf; f++) {
		for(signed  ho = -signed(PAD_N); ho < signed(HI + PAD_S); ho++) {
			for(signed  wo = -signed(PAD_W); wo < signed(WI + PAD_E); wo++) {
				bool const  img =
					(ho >= 0) && (ho < signed(HI)) && (ho % SY == 0) &&
					(wo >= 0) && (wo < signed(WI)) && (wo % SX == 0);
				for(unsigned  cf = 0; cf < CF; cf++) {
					ref.push_back(img? ifm[f][ho/SY][wo/SX].slice<PE>(cf*PE) : zero);
				}
			}
		}
	}
	for(unsigned  i = 0; i < NEXT; i++)  ref.push_back(zero);
	return  ref;
}

// Runs the top until the output stays quiet, validating on the fly
static unsigned run(hls::stream<vec_t> &src, std::vector<vec_t> const &ref, char const *const  phase) {
	hls::stream<vec_t>  dst;
	unsigned  idx = 0;
	unsigned  errors = 0;
	unsigned  timeout = 0;
	while(timeout < 100) {
		pad_top(src, dst);
		if(dst.empty())  timeout++;
		else {
			vec_t const  y = dst.read();
			if(idx < ref.size() && y != ref[idx]) {
				std::cerr
					<< phase << ": output mismatch at " << idx << ":\n\t"
					<< "got " << y << "\n\t"
					<< "exp " << ref[idx] << std::endl;
				errors++;
			}
			idx++;
			timeout = 0;
		}
	}
	if(idx != ref.size()) {
		std::cerr << phase << ": " << (idx < ref.size()? "missing" : "extra") << " output: "
			<< idx << " words instead of " << ref.size() << '.' << std::endl;
		errors++;
	}
	return  errors;
}

int main() {

	// Materialize input frames
	{
		unsigned  n = 1;
		for(unsigned  f = 0; f <= NF; f++)
			for(unsigned  h = 0; h < H; h++)
				for(unsigned  w = 0; w < W; w++)
					for(unsigned  c = 0; c < C; c++)
						ifm[f][h][w][c] = elem(n++);
	}

	// All frames back to back
	hls::stream<vec_t>  src;
	for(unsigned  f = 0; f < NF; f++)  feed(src, f);
	unsigned  errors = run(src, reference(0, NF), "Frames");

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a frame (after 1, about half and all but one
	// input word), reset, then a full frame
	for(unsigned const  cut : { 1u, IN/2 + 1, IN - 1 }) {
		hls::stream<vec_t>  dst;
		feed(src, 0, cut);
		for(unsigned  timeout = 0; timeout < 100; ) {	// until the output stays quiet
			pad_top(src, dst);
			timeout = dst.empty()? timeout+1 : 0;
			while(!dst.empty())  dst.read();
		}
		pad_top_reset();
		while(!src.empty())  src.read();	// the upstream is reset as well

		feed(src, NF);
		std::string const  phase = "Frame after a reset " + std::to_string(cut) + " words into a frame";
		errors += run(src, reference(NF, 1), phase.c_str());
	}
#endif

	if(!errors) {
		std::cout
			<< "Test passed: " << NF*IN << " inputs, then mid-stream resets (cfg " << PAD_CFG
			<< (EAGER? ", eager" : ", lazy") << ", type " << PAD_TYPE << ")." << std::endl;
	}
	return  errors;
}
