/******************************************************************************
 *  Copyright (C) Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 *******************************************************************************/

/*******************************************************************************
 *
 *  Authors: Thomas B. Preusser <thomas.preusser@amd.com>
 *
 *  \file bipolar.hpp
 *
 *  Bipolar element type for XNOR-popcount networks.
 *
 *  Stored as a single bit (binary: 0 -> -1, 1 -> +1).
 *  Multiplication of two Bipolar values produces the XNOR result:
 *    (+1)*(+1) = +1  ->  1 XNOR 1 = 1
 *    (+1)*(-1) = -1  ->  1 XNOR 0 = 0
 *    (-1)*(+1) = -1  ->  0 XNOR 1 = 0
 *    (-1)*(-1) = +1  ->  0 XNOR 0 = 1
 *
 *  The product type is unsigned int (popcount-compatible), so accumulating
 *  Bipolar products gives the XNOR popcount directly.
 *
 *******************************************************************************/

#ifndef BIPOLAR_HPP
#define BIPOLAR_HPP

#include <ap_int.h>

class Bipolar {
	ap_uint<1>  v;

public:
	Bipolar() : v(0) {}
	Bipolar(float f) : v(f > 0? 1 : 0) {}
	Bipolar(ap_uint<1> b) : v(b) {}
	Bipolar(int i) : v(i > 0? 1 : 0) {}

	// Raw bit access for tensor<> packing
	operator ap_uint<1>() const { return  v; }

	// WARNING: Returns the raw bit value {0.0f, 1.0f}, NOT the numeric
	// Bipolar value {-1.0f, +1.0f}. This is intentional for compatibility
	// with tensorstream2npy where the downstream Python applies 2*x-1.
	explicit operator float() const { return  v? 1.0f : 0.0f; }

	// XNOR multiply: returns 1 when bits match, 0 otherwise
	friend unsigned operator*(Bipolar const &a, Bipolar const &b);

	// Mixed multiply: Bipolar * T  ->  b.v? +x : -x  =  (2*b.v - 1) * x
	template<int W, bool S>
	friend ap_int<W+1> operator*(Bipolar const &b, ap_int_base<W, S> const &x) {
#pragma HLS inline
		return  b.v? ap_int<W+1>(x) : ap_int<W+1>(-x);
	}
	template<int W, bool S>
	friend ap_int<W+1> operator*(ap_int_base<W, S> const &x, Bipolar const &b) {
#pragma HLS inline
		return  b.v? ap_int<W+1>(x) : ap_int<W+1>(-x);
	}
};

// Defined out of class: Vitis HLS ignores an HLS INLINE pragma inside a
// non-template friend function defined in the class body.
inline unsigned operator*(Bipolar const &a, Bipolar const &b) {
#pragma HLS inline
	return  a.v == b.v;
}

#endif
