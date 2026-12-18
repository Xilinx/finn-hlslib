/******************************************************************************
 * Copyright (c) 2019, Xilinx, Inc.
 * Copyright (c) 2025, AMD, Inc.
 *  SPDX-License-Identifier: MIT
 *
 ****************************************************************************
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *****************************************************************************/

#include "pool_top.hpp"
#include <iostream>
#include <limits>
#include <string>


static std::ostream& operator<<(std::ostream &o, vec_t const &v) {
	o << '{';
	for(unsigned  i = 0; i < PE; i++)  o << v[i] << ',';
	return  o << '}';
}

// Input image of frame f, the elements numbered from f
struct image {
	val_t  ifm[H][W][C];
	image(unsigned const  f) {
		val_t  v = f;
		for(unsigned  h = 0; h < H; h++)
			for(unsigned  w = 0; w < W; w++)
				for(unsigned  c = 0; c < C; c++)
					ifm[h][w][c] = v++;
	}

	// Stream the first n beats of the raw image: pixels in row-major order,
	// channels folded into CF vectors
	void feed(hls::stream<vec_t> &src, unsigned  n = H*W*CF) const {
		for(unsigned  h = 0; h < H; h++) {
			for(unsigned  w = 0; w < W; w++) {
				for(unsigned  cf = 0; cf < CF; cf++) {
					if(n == 0)  return;
					n--;
					vec_t  v;
					for(unsigned  pe = 0; pe < PE; pe++)  v[pe] = ifm[h][w][cf*PE + pe];
					src.write(v);
				}
			}
		}
	}

	// Reference: element-wise max pool per channel fold
	void expect(hls::stream<vec_t> &ref) const {
		for(unsigned  ho = 0; ho < HO; ho++) {
			for(unsigned  wo = 0; wo < WO; wo++) {
				for(unsigned  cf = 0; cf < CF; cf++) {
					vec_t  mx;
					for(unsigned  pe = 0; pe < PE; pe++)
						mx[pe] = std::numeric_limits<val_t>::min();
					for(unsigned  kh = 0; kh < K; kh++) {
						for(unsigned  kw = 0; kw < K; kw++) {
							for(unsigned  pe = 0; pe < PE; pe++) {
								val_t const  x = ifm[ho*S + kh][wo*S + kw][cf*PE + pe];
								mx[pe] = std::max(val_t(mx[pe]), x);
							}
						}
					}
					ref.write(mx);
				}
			}
		}
	}
};

// Runs the top over a frame in src and validates its output against ref
static unsigned run(hls::stream<vec_t> &src, hls::stream<vec_t> &ref, char const *const  phase) {
	// DUT — call function-pipelined kernel repeatedly
	hls::stream<vec_t>  dst;
	// one call per cycle: consume the image and emit all windows with ample slack
	for(unsigned  i = 0; i < H*W*CF + HO*WO*K*K*CF + 1000; i++)  pool_top(src, dst);

	// Output Validation
	unsigned  errors = 0;
	while(true) {
		bool const  ref_empty = ref.empty();
		bool const  dst_empty = dst.empty();
		if(!ref_empty && !dst_empty) {
			auto const  exp = ref.read();
			auto const  act = dst.read();
			if(act != exp) {
				std::cerr
					<< phase << ": output mismatch:\n\t"
					<< act << "\n\t"
					<< exp << std::endl;
				errors++;
			}
			continue;
		}
		if(!ref_empty) {
			std::cerr << phase << ": missing output." << std::endl;
			errors++;
		}
		else if(!dst_empty) {
			std::cerr << phase << ": extra output." << std::endl;
			errors++;
		}
		break;
	}
	if(!src.empty()) {
		std::cerr << phase << ": input not consumed." << std::endl;
		errors++;
	}
	return  errors;
}

int main() {
	hls::stream<vec_t>  src;
	hls::stream<vec_t>  ref;
	unsigned  errors = 0;
	{
		image const  img(0);
		img.feed(src);
		img.expect(ref);
		errors += run(src, ref, "Frame");
	}

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a frame (after 1, about half and all but one
	// input beat), reset, then a full frame
	constexpr unsigned  IN = H*W*CF;
	unsigned  f = 1;
	for(unsigned const  cut : { 1u, IN/2 + 1, IN - 1 }) {
		hls::stream<vec_t>  dst;
		image(f++).feed(src, cut);
		for(unsigned  i = 0; i < IN + HO*WO*K*K*CF + 1000; i++)  pool_top(src, dst);
		while(!dst.empty())  dst.read();
		pool_top_reset();

		image const  img(f++);
		img.feed(src);
		img.expect(ref);
		std::string const  phase = "Frame after a reset " + std::to_string(cut) + " beats into a frame";
		errors += run(src, ref, phase.c_str());
	}
#endif
	if(errors == 0)  std::cout << "Test passed: a frame, then mid-stream resets." << std::endl;
	return  errors;
}
