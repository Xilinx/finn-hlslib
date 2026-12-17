#!/usr/bin/env python3
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
"""Generator of the schedule cache of a compress_dotp configuration.

Run by the ``generate`` step of ``compress_dotp.abc``: it reads the generics of
the selected configuration from ABC_GENERICS and writes the cache their CACHE
generic names (``compressor_dotp.write_dotp_cache``), the index and the one
schedule file of the key the generics describe. The key follows the generics
as ``test_compress_dotp_tb`` of FINN derives them: FAMILY indexes
``compressor_sched.FAMILIES``, ENABLE is set and BIPOLAR selects the XNOR
popcount. Without a CACHE generic (an importer's configuration), it writes
nothing.
"""

import os
import shlex

import compressor_dotp
from compressor_sched import FAMILIES


def main() -> None:
    generics = dict(g.split("=", 1) for g in shlex.split(os.environ.get("ABC_GENERICS", "")))
    if "CACHE" not in generics:
        return

    def num(name: str, default: int = 0) -> int:
        return int(generics.get(name, default))

    key = compressor_dotp.DotpKey(
        list(FAMILIES)[num("FAMILY")],
        num("SIMD"),
        num("WW"),
        num("AW"),
        bool(num("SW")),
        bool(num("SA")),
        num("ACCU_WIDTH"),
        num("COMB_DEPTH"),
        num("ACC_KIND"),
        bool(num("BOOTH")),
        True,
        num("PRELOAD"),
        bool(num("BIPOLAR")),
    )
    files = compressor_dotp.write_dotp_cache(
        generics["CACHE"], [(key, compressor_dotp.schedule_for(key))]
    )
    print("compress_dotp_cache: wrote " + " ".join(str(f) for f in files))


if __name__ == "__main__":
    main()
