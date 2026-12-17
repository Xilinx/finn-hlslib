#!/usr/bin/env python3
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
"""Generator of the schedule cache of the dotp_add_multi_tb compressor trees.

Run by the ``generate`` step of ``dotp_add_multi.abc``: it reads the generics of
the selected configuration from ABC_GENERICS and, for a configuration with a
CACHE generic and COMPRESSOR set, writes the cache CACHE names
(``compressor_sched.write_cache``) with the schedules of all adders of
``dotp_add_multi_tb`` for the configuration's FAMILY. The adders (N, ARG_WIDTH,
signed as ARG_LO < 0) are read from the testbench's own localparam arrays, so
that the cache follows the testbench. Without CACHE or COMPRESSOR, it writes
nothing.
"""

import os
import re
import shlex
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parent
sys.path.insert(0, str(SRC.parent / "arith"))

import compressor_sched  # noqa: E402


def tb_adders(tb: Path) -> list[tuple[int, int, bool]]:
    """The (N, ARG_WIDTH, signed) of the adders of the testbench ``tb``."""
    text = tb.read_text()

    def array(name: str) -> list[int]:
        m = re.search(r"\b%s\s*\[TEST_COUNT\]\s*=\s*'\{([^}]*)\}" % name, text)
        if m is None:
            raise ValueError(f"{tb}: no localparam array {name}")
        return [int(v) for v in m.group(1).split(",")]

    n, w, lo = array("N"), array("ARG_WIDTH"), array("ARG_LO")
    if not len(n) == len(w) == len(lo):
        raise ValueError(f"{tb}: localparam arrays of unequal length")
    return [(a, b, c < 0) for a, b, c in zip(n, w, lo)]


def main() -> None:
    generics = dict(g.split("=", 1) for g in shlex.split(os.environ.get("ABC_GENERICS", "")))
    if "CACHE" not in generics or not int(generics.get("COMPRESSOR", 0)):
        return
    family = list(compressor_sched.FAMILIES)[int(generics.get("FAMILY", 1))]
    schedules = [
        compressor_sched.schedule_add(family, n, w, signed)
        for n, w, signed in tb_adders(SRC / "dotp_add_multi_tb.sv")
    ]
    files = compressor_sched.write_cache(generics["CACHE"], schedules)
    print("dotp_add_multi_cache: wrote " + " ".join(str(f) for f in files))


if __name__ == "__main__":
    main()
