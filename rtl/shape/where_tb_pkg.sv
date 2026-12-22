/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Shared helpers for broadcast Where shape addressing.
 * @author	Oliver Cassidy <oliver.cassidy@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 ***************************************************************************/

package where_tb_pkg;

	// Product of the first n elements of a[].
	function automatic int unsigned product(
		input int unsigned  a[],
		input int unsigned  n
	);
		automatic int unsigned  r = 1;
		for(int unsigned  i = 0; i < n; i++)  r *= a[i];
		return  r;
	endfunction : product

	// Broadcast-aware row-major flattening of an ndims-dimensional index.
	// Size-1 dimensions are broadcast: their index contribution is ignored.
	function automatic int unsigned flat_idx(
		input int unsigned  idx[],
		input int unsigned  shape[],
		input int unsigned  ndims
	);
		automatic int unsigned  r = 0;
		for(int unsigned  i = 0; i < ndims; i++) begin
			r *= shape[i];
			if(shape[i] != 1)  r += idx[i];
		end
		return  r;
	endfunction : flat_idx

	// Increment an ndims-dimensional index in row-major order with carry.
	function automatic void advance_idx(
		inout int unsigned  idx[],
		input int unsigned  shape[],
		input int unsigned  ndims
	);
		for(int  d = int'(ndims)-1; d >= 0; d--) begin
			if(idx[d] < shape[d]-1) begin
				idx[d]++;
				return;
			end
			idx[d] = 0;
		end
	endfunction : advance_idx

endpackage : where_tb_pkg
