#!/usr/bin/env python3
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
"""Unit checks of ``pwpoly_coeffs``: run ``python3 pwpoly_coeffs_test.py``.

- The checked-in ``softmaxf_pkg.sv`` is the generator's output, and its table
  is the original one (pinned here by a digest of its 51 coefficients).
- The integer-moment fit equals a plain rational least-squares solution.
- With numpy available, the tables match numpy's ``polyfit`` within 1e-11.
"""

import hashlib
import re
import sys
import unittest
from fractions import Fraction
from pathlib import Path

SRC = Path(__file__).resolve().parent
sys.path.insert(0, str(SRC))

import pwpoly_coeffs as pc  # noqa: E402

try:
    import numpy as np
except ImportError:
    np = None

# SHA-256 of the 51 hex words of the original softmaxf exp table, row by row
_SOFTMAXF_TABLE_SHA256 = "35a97335a9ea9dd2e1a7543c1aa057ce14fa6f6237a054fd811d1dc5e5db0b1b"


def _plain_fit(func: str, lo: float, hi: float, degree: int, num: int) -> list[float]:
    """Least squares in rationals, sample by sample (the former implementation)."""
    xs = [Fraction(x) for x in pc._linspace(lo, hi, num)]
    ys = [Fraction(pc.reference(func, float(x))) for x in xs]
    n = degree + 1
    a = [
        [sum(x ** (i + j) for x in xs) for j in range(n)] + [sum(x**i * y for x, y in zip(xs, ys))]
        for i in range(n)
    ]
    for col in range(n):
        for r in range(n):
            if r != col:
                f = a[r][col] / a[col][col]
                a[r] = [u - f * v for u, v in zip(a[r], a[col])]
    return [float(a[i][n] / a[i][i]) for i in range(n)]


class TestPwpolyCoeffs(unittest.TestCase):
    def test_softmaxf_pkg_checked_in(self) -> None:
        self.assertEqual((SRC / "softmaxf_pkg.sv").read_text(), pc.softmaxf_pkg())

    def test_softmaxf_table_original(self) -> None:
        text = (SRC / "softmaxf_pkg.sv").read_text()
        body = text[text.index("EXP_COEFFS") :]
        words = re.findall(r"32'h([0-9A-F]{8})", body)
        self.assertEqual(len(words), 51)
        digest = hashlib.sha256(" ".join(words).encode()).hexdigest()
        self.assertEqual(digest, _SOFTMAXF_TABLE_SHA256)
        table = pc.coefficients("exp", pc.SOFTMAXF_K, pc.SOFTMAXF_DEGREE)
        self.assertEqual([pc.float32_hex(c) for row in table for c in row], words)

    def test_exact_fit(self) -> None:
        for func in pc.FUNCTIONS:
            scheme = "softmaxf" if func == "exp" else "pwpolyf"
            for lo, hi in pc.segment_boundaries(1, scheme)[::3]:
                for degree in (1, 2, 3):
                    self.assertEqual(
                        pc.fit(func, lo, hi, degree, 101), _plain_fit(func, lo, hi, degree, 101)
                    )

    def test_shapes(self) -> None:
        for k in (1, 3, 4):
            self.assertEqual(len(pc.coefficients("gelu", k, 1)), 1 + 2 * pc.NUM_OCTAVES * 2**k)
            self.assertEqual(len(pc.segment_boundaries(k, "softmaxf")), 1 + 4 * 2**k)
        self.assertEqual({len(row) for row in pc.coefficients("tanh", 2, 3)}, {4})

    @unittest.skipIf(np is None, "numpy not available")
    def test_numpy_polyfit(self) -> None:
        for func in pc.SUPPORTED_FUNCS:
            ref = np.vectorize(lambda x, f=func: pc.reference(f, x))
            for k, degree in ((3, 2), (2, 3)):
                ours = np.array(pc.coefficients(func, k, degree))
                theirs = np.array(
                    [
                        np.polynomial.polynomial.polyfit(
                            xs := np.linspace(lo, hi, 1000, dtype=np.float64), ref(xs), degree
                        )
                        for lo, hi in pc.segment_boundaries(k)
                    ]
                ).astype(np.float32)
                self.assertLess(float(np.max(np.abs(ours - theirs))), 1e-11, (func, k, degree))


if __name__ == "__main__":
    unittest.main()
