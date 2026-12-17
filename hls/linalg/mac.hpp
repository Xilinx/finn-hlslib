/******************************************************************************
 *  Copyright (C) Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 *******************************************************************************
 * @brief	Resource-aware multiply-accumulate helpers.
 * @author	Thomas B. Preusser <thomas.preusser@amd.com>
 *******************************************************************************/

#ifndef MAC_HPP
#define MAC_HPP

#include "utils.hpp"

namespace finn {
namespace detail {

	// Default — no pragma, let Vitis HLS decide
	template<typename TAcc, typename TW, typename TI>
	void mac(TAcc &acc, TW w, TI a, ap_resource_dflt const&) {
#pragma HLS inline
		acc += w * a;
	}

	// LUT (fabric) implementation
	template<typename TAcc, typename TW, typename TI>
	void mac(TAcc &acc, TW w, TI a, ap_resource_lut const&) {
#pragma HLS inline
#pragma HLS BIND_OP variable=acc op=mul impl=fabric
		acc += w * a;
	}

	// DSP implementation
	template<typename TAcc, typename TW, typename TI>
	void mac(TAcc &acc, TW w, TI a, ap_resource_dsp const&) {
#pragma HLS inline
#pragma HLS BIND_OP variable=acc op=mul impl=dsp
		acc += w * a;
	}

} // namespace detail
} // namespace finn

#endif
