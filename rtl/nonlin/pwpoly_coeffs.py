#!/usr/bin/env python3
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
# @author	Oliver Cassidy <oliver.cassidy@amd.com>
# @author	Shane Fleming <shane.fleming@amd.com>
"""Coefficients of the piecewise polynomials of ``pwpolyf`` and ``softmaxf``.

The one source of the coefficient tables of the library's piecewise-polynomial
kernels, for its own tests and for the FINN compiler, which imports this module
from the library (standard library only).

Segmentation
------------
A scheme splits the domain by the FP32 bit fields the kernels decode: segment
0 is a near-zero interval, followed by octave blocks, each octave
``[2^e, 2^(e+1))`` of ``|x|`` split into ``2^K`` equal subsegments by the
top K mantissa bits. A block of the positive octaves precedes one of the
negative octaves where both exist; within a block, segments are octave-major,
subsegment-minor, negative segments mirroring the positive ones:

========  ==================  ==============  ===============  =========
Scheme    Functions           Segment 0       Octaves          Signs
========  ==================  ==============  ===============  =========
pwpolyf   gelu silu sigmoid   [-0.25, 0.25]   5, from 2^-2     +, then -
          tanh
softmaxf  exp                 [-1, 0]         4, from 2^0      -
========  ==================  ==============  ===============  =========

So pwpolyf has ``1 + 2*5*2^K`` segments (``|x| >= 8`` is clamped, see
``CLAMP_CFG``), softmaxf ``1 + 4*2^K`` (``x <= -16`` yields 0). softmaxf uses
K = 2 and degree 2 (``SOFTMAXF_K``, ``SOFTMAXF_DEGREE``).

Fit
---
Each segment's polynomial is the least-squares fit of the reference function
over the samples of ``numpy.linspace(lo, hi, num_samples)`` (reproduced
operation by operation in float64), as FINN's ``numpy...polyfit`` computes it.
It is solved exactly here: the samples are binary floats, so the normal
equations are integer sums over a common power-of-two denominator, solved in
rationals. The solution is rounded to float64 and then to float32 (the
double rounding of FINN's ``polyfit(...).astype(np.float32)``). numpy's
floating-point solution differs in a few coefficients near zero by rounding
noise (K=3, degree 2: 11 of 972, below 1e-12). The default sample counts are
1000 (pwpolyf, FINN's default) and 2048 (softmaxf: the count that reproduces
its original table).

API
---
``coefficients(func, k, degree=2, num_samples=None)``
    The table of ``func``: per segment, the coefficients ``c[0..degree]`` of
    ``c[0] + c[1]*x + ... + c[degree]*x^degree`` as float32-exact floats, a
    tuple of tuples (cached).
``segment_boundaries(k, scheme="pwpolyf")``
    ``(lo, hi)`` of every segment of a scheme, in table order.
``fit(func, lo, hi, degree, num_samples)``
    The exact least-squares fit of one segment, as float64.
``reference(func, x)``
    The reference function, in float64.
``float32(x)``, ``float32_hex(x)``
    ``x`` rounded to float32 (to nearest even), as float and as the 8
    upper-case hex digits of its bits.
``sv_table(func, k, degree=2, num_samples=None)``
    The table as an SV assignment pattern ``'{ '{ 32'h..., ... }, ... }``
    for ``pwpolyf``'s generic ``logic [31:0] COEFFS[NUM_SEGS][DEGREE+1]``.
``sv_package(name, specs)``
    An SV package with a ``localparam logic [31:0] <FUNC>_K<k>_D<degree>``
    table per ``(func, k, degree)`` of ``specs`` (testbenches).
``softmaxf_pkg()``
    The text of ``softmaxf_pkg.sv``, which is checked in.

Constants: ``SUPPORTED_FUNCS`` (pwpolyf's functions), ``FUNCTIONS``,
``CLAMP_CFG`` (pwpolyf's results for ``|x| >= 8``: ``neg_clamp``,
``pos_clamp`` and ``pos_passthrough``, which returns x), ``NUM_OCTAVES``,
``EXP_BIAS``, ``EXP_BASE`` (biased exponent of the first octave) and
``EXP_CLAMP`` (biased exponent from which pwpolyf clamps).

Command line
------------
::

    pwpoly_coeffs.py table FUNC [-K K] [--degree D] [--samples N]
    pwpoly_coeffs.py package NAME FUNC:K:D ... [-o FILE]
    pwpoly_coeffs.py softmaxf-pkg [-o FILE | --check FILE]

``table`` prints a table's assignment pattern, ``package`` writes a package
as ``sv_package()``, and ``softmaxf-pkg`` writes ``softmaxf_pkg.sv`` or, with
``--check``, fails unless the given file is identical to it.
"""

import argparse
import functools
import math
import struct
import sys
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from fractions import Fraction

__all__ = [
    "CLAMP_CFG",
    "EXP_BASE",
    "EXP_BIAS",
    "EXP_CLAMP",
    "FUNCTIONS",
    "NUM_OCTAVES",
    "SCHEMES",
    "SOFTMAXF_DEGREE",
    "SOFTMAXF_K",
    "SUPPORTED_FUNCS",
    "Scheme",
    "coefficients",
    "fit",
    "float32",
    "float32_hex",
    "reference",
    "segment_boundaries",
    "softmaxf_pkg",
    "sv_package",
    "sv_table",
]


@dataclass(frozen=True)
class Scheme:
    """A segmentation: segment 0 ``near_zero``, then ``num_octaves`` octaves
    from ``2^first_octave`` of ``|x|`` for each sign of ``signs`` in turn."""

    near_zero: tuple[float, float]
    first_octave: int
    num_octaves: int
    signs: tuple[int, ...]
    num_samples: int  # default fit samples per segment


SCHEMES = {
    "pwpolyf": Scheme((-0.25, 0.25), -2, 5, (1, -1), 1000),
    "softmaxf": Scheme((-1.0, 0.0), 0, 4, (-1,), 2048),
}

# pwpolyf (pwpolyf.sv, FINN's pwpolyfunction.py)
NUM_OCTAVES = SCHEMES["pwpolyf"].num_octaves
EXP_BIAS = 127
EXP_BASE = EXP_BIAS + SCHEMES["pwpolyf"].first_octave
EXP_CLAMP = EXP_BASE + NUM_OCTAVES
SUPPORTED_FUNCS = ("gelu", "silu", "sigmoid", "tanh")
CLAMP_CFG = {
    "gelu": {"neg_clamp": 0.0, "pos_clamp": 0.0, "pos_passthrough": True},
    "silu": {"neg_clamp": 0.0, "pos_clamp": 0.0, "pos_passthrough": True},
    "sigmoid": {"neg_clamp": 0.0, "pos_clamp": 1.0, "pos_passthrough": False},
    "tanh": {"neg_clamp": -1.0, "pos_clamp": 1.0, "pos_passthrough": False},
}

# softmaxf (softmaxf_pkg.sv)
SOFTMAXF_K = 2
SOFTMAXF_DEGREE = 2

# Reference functions, in float64 as FINN evaluates them, and their schemes
_REFERENCES: dict[str, tuple[Callable[[float], float], str]] = {
    "gelu": (lambda x: x * 0.5 * (1.0 + math.erf(x / math.sqrt(2.0))), "pwpolyf"),
    "silu": (lambda x: x / (1.0 + math.exp(-x)), "pwpolyf"),
    "sigmoid": (lambda x: 1.0 / (1.0 + math.exp(-x)), "pwpolyf"),
    "tanh": (math.tanh, "pwpolyf"),
    "exp": (math.exp, "softmaxf"),
}
FUNCTIONS = tuple(_REFERENCES)


def _lookup(func: str) -> tuple[Callable[[float], float], str]:
    try:
        return _REFERENCES[func]
    except KeyError:
        raise ValueError(f"Unknown function {func!r}, not one of {', '.join(FUNCTIONS)}") from None


def reference(func: str, x: float) -> float:
    """The reference function ``func`` at ``x``, in float64."""
    return _lookup(func)[0](x)


def segment_boundaries(k: int, scheme: str = "pwpolyf") -> list[tuple[float, float]]:
    """``(lo, hi)`` of every segment of ``scheme`` with 2^k subsegments per
    octave, in table order."""
    if k < 0:
        raise ValueError(f"K must be non-negative, not {k}")
    s = SCHEMES[scheme]
    num_subs = 1 << k
    pos = []
    for octave in range(s.num_octaves):
        base = 2.0 ** (s.first_octave + octave)
        for sub in range(num_subs):
            pos.append((base * (1.0 + sub / num_subs), base * (1.0 + (sub + 1) / num_subs)))
    bounds = [s.near_zero]
    for sign in s.signs:
        bounds += pos if sign > 0 else [(-hi, -lo) for lo, hi in pos]
    return bounds


def _linspace(lo: float, hi: float, num: int) -> list[float]:
    """numpy.linspace(lo, hi, num) in float64, operation by operation."""
    step = (hi - lo) / (num - 1)
    xs = [i * step + lo for i in range(num)]
    xs[-1] = hi
    return xs


def _scaled(values: list[float]) -> tuple[list[int], int]:
    """Integers ``v`` and a power of two ``d`` with ``values[i] == v[i] / d``."""
    ratios = [v.as_integer_ratio() for v in values]
    d = max(den for _, den in ratios)
    return [num * (d // den) for num, den in ratios], d


def fit(func: str, lo: float, hi: float, degree: int, num_samples: int) -> list[float]:
    """Least-squares polynomial coefficients ``c[0..degree]`` of ``func`` over
    ``num_samples`` samples of ``[lo, hi]``, exact and rounded to float64."""
    if num_samples <= degree:
        raise ValueError(f"{num_samples} samples do not determine degree {degree}")
    ref = _lookup(func)[0]
    xs = _linspace(lo, hi, num_samples)
    ix, dx = _scaled(xs)
    iy, dy = _scaled([ref(x) for x in xs])

    # Moments of the integer samples: s[m] = sum ix^m, t[i] = sum ix^i iy
    n = degree + 1
    s = [0] * (2 * degree + 1)
    t = [0] * n
    for x, y in zip(ix, iy):
        p = 1
        for m in range(2 * degree + 1):
            s[m] += p
            if m < n:
                t[m] += p * y
            p *= x

    # With x = ix/dx and y = iy/dy, row i of the normal equations scaled by dx^i
    # is sum_j s[i+j] u[j] = t[i] in u[j] = c[j] dy / dx^j: an integer system,
    # solved by Gauss-Jordan elimination in rationals
    a = [[Fraction(s[i + j]) for j in range(n)] + [Fraction(t[i])] for i in range(n)]
    for col in range(n):
        piv = next(r for r in range(col, n) if a[r][col] != 0)
        a[col], a[piv] = a[piv], a[col]
        for r in range(n):
            if r != col and a[r][col] != 0:
                f = a[r][col] / a[col][col]
                a[r] = [u - f * v for u, v in zip(a[r], a[col])]
    return [float(a[j][n] / a[j][j] * dx**j / dy) for j in range(n)]


def float32(x: float) -> float:
    """``x`` rounded to float32 (to nearest even)."""
    return struct.unpack("<f", struct.pack("<f", x))[0]


def float32_hex(x: float) -> str:
    """IEEE float32 bits of ``x`` (rounded to nearest even), as upper-case hex."""
    return "%08X" % struct.unpack("<I", struct.pack("<f", x))[0]


@functools.lru_cache(maxsize=None)
def coefficients(
    func: str, k: int, degree: int = 2, num_samples: int | None = None
) -> tuple[tuple[float, ...], ...]:
    """The coefficient table of ``func``: per segment of its scheme (see
    ``segment_boundaries``), ``c[0..degree]`` as float32-exact floats.

    Args:
        func: One of ``FUNCTIONS``.
        k: Subsegments per octave: 2^k (FINN: K).
        degree: Polynomial degree.
        num_samples: Fit samples per segment, by default those of the scheme.
    """
    scheme = _lookup(func)[1]
    if num_samples is None:
        num_samples = SCHEMES[scheme].num_samples
    return tuple(
        tuple(float32(c) for c in fit(func, lo, hi, degree, num_samples))
        for lo, hi in segment_boundaries(k, scheme)
    )


def _rows(table: tuple[tuple[float, ...], ...], indent: str) -> list[str]:
    """SV rows ``'{ 32'h..., ... },`` of a table, the last without comma."""
    return [
        "%s'{ %s }%s" % (indent, ", ".join("32'h" + float32_hex(c) for c in row), sep)
        for row, sep in zip(table, [","] * (len(table) - 1) + [""])
    ]


def sv_table(func: str, k: int, degree: int = 2, num_samples: int | None = None) -> str:
    """The table of ``func`` as an SV assignment pattern of
    ``logic [31:0] [NUM_SEGS][DEGREE+1]``, one segment per line."""
    rows = _rows(coefficients(func, k, degree, num_samples), "\t")
    return "'{\n" + "\n".join(rows) + "\n}"


def sv_package(name: str, specs: Iterable[tuple[str, int, int]]) -> str:
    """An SV package ``name`` with the table of each ``(func, k, degree)`` of
    ``specs`` as ``localparam logic [31:0] <FUNC>_K<k>_D<degree>``."""
    lines = [
        "// Generated by pwpoly_coeffs.py: coefficient tables of pwpolyf",
        "// (COEFFS[segment][power]) for its testbenches.",
        "",
        f"package {name};",
    ]
    for func, k, degree in specs:
        table = coefficients(func, k, degree)
        lines += [
            "",
            "\tlocalparam logic [31:0]  %s_K%d_D%d[%d][%d] = '{"
            % (func.upper(), k, degree, len(table), degree + 1),
            *_rows(table, "\t\t"),
            "\t};",
        ]
    lines += ["", f"endpackage : {name}", ""]
    return "\n".join(lines)


_SOFTMAXF_PKG_HEAD = """\
/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Coefficients and parameters for the softmaxf exp() polynomial.
 * @author	Shane Fleming <shane.fleming@amd.com>
 *
 * @description
 *	Package consolidating the piecewise polynomial approximation of exp(x)
 *	over the non-positive domain (-clamp_threshold, 0]. Used by the second
 *	pipeline stage of softmaxf, where every input has already had the per-
 *	vector maximum subtracted so that x <= 0.
 *
 *	Generated by `pwpoly_coeffs.py softmaxf-pkg`, do not edit: the softmaxf_axi
 *	test fails if this file differs from the generator's output.
 *	DEGREE=%(degree)d K=%(k)d NUM_OCTAVES=%(octaves)d.  Segments: %(segs)d  Coefficients per
 *	segment: %(coeffs)d.
 *	Polynomial:  y = c[0] + c[1]*x + c[2]*x^2 + ... + c[d]*x^d
 *	Horner form: y = c[0] + x*(c[1] + x*(c[2] + ... x*c[d]))
 *
 *	Segment index encoding:
 *	  0                  = near-zero (|x| < 1.0)
 *	  1 .. NUM_SEGS-1    = negative octaves, octave-major + sub-minor
 *	                       octave o = |x| in [2^o, 2^(o+1)), exp_bits=127+o
 ***************************************************************************/

package softmaxf_pkg;

	localparam int unsigned  EXP_DEGREE      = %(degree)d;
	localparam int unsigned  EXP_K           = %(k)d;
	localparam int unsigned  EXP_NUM_OCTAVES = %(octaves)d;
	localparam int unsigned  EXP_NUM_SEGS    = %(segs)d;

	// |x| >= 2^NUM_OCTAVES => exp_bits >= EXP_CLAMP_EXP => result clamped to 0
	localparam logic [ 7:0]  EXP_CLAMP_EXP = 8'd%(clamp)d;
	localparam logic [31:0]  FP32_NEG_INF  = 32'hFF800000;

	function bit fp32_is_pos_inf(input logic [31:0] x);
		return  (x[31] == 1'b0) && (x[30:23] == 8'hFF) && (x[22:0] == '0);
	endfunction

	// Polynomial coefficients (Horner: c[0] + x*(c[1] + x*c[2] + ...)).
	localparam logic [31:0]  EXP_COEFFS[EXP_NUM_SEGS][EXP_DEGREE+1] = '{
"""


def softmaxf_pkg() -> str:
    """The text of ``softmaxf_pkg.sv``: softmaxf's exp table and constants."""
    k, degree = SOFTMAXF_K, SOFTMAXF_DEGREE
    s = SCHEMES["softmaxf"]
    table = coefficients("exp", k, degree)
    bounds = segment_boundaries(k, "softmaxf")
    labels = ["near_zero"] + [
        f"neg_oct{o}_sub{u}" for o in range(s.num_octaves) for u in range(1 << k)
    ]
    rows = [
        "%s\t// [%2d] %s: [%+.4f, %+.4f]" % (row, i, label, lo, hi)
        for i, (row, label, (lo, hi)) in enumerate(zip(_rows(table, "\t\t"), labels, bounds))
    ]
    head = _SOFTMAXF_PKG_HEAD % {
        "degree": degree,
        "k": k,
        "octaves": s.num_octaves,
        "segs": len(table),
        "coeffs": degree + 1,
        "clamp": EXP_BIAS + s.first_octave + s.num_octaves,
    }
    return head + "\n".join(rows) + "\n\t};\n\nendpackage\n"


def _spec(text: str) -> tuple[str, int, int]:
    func, k, degree = text.split(":")
    return func, int(k), int(degree)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Coefficient tables of pwpolyf and softmaxf.",
        epilog="See the module docstring for the schemes and the fit.",
    )
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("table", help="print a table as an SV assignment pattern")
    p.add_argument("func", choices=FUNCTIONS)
    p.add_argument("-K", type=int, default=3, help="subsegment bits (FINN: K)")
    p.add_argument("--degree", type=int, default=2, help="polynomial degree (FINN: degree)")
    p.add_argument("--samples", type=int, help="fit samples per segment")
    p = sub.add_parser("package", help="write an SV package of tables (testbenches)")
    p.add_argument("name", help="package name")
    p.add_argument("specs", nargs="+", type=_spec, metavar="FUNC:K:DEGREE")
    p.add_argument("-o", "--output", help="output file (default: NAME.sv)")
    p = sub.add_parser("softmaxf-pkg", help="write or check softmaxf_pkg.sv")
    g = p.add_mutually_exclusive_group()
    g.add_argument("-o", "--output", default="softmaxf_pkg.sv", help="output file")
    g.add_argument("--check", metavar="FILE", help="compare FILE against the generator")
    args = parser.parse_args()

    if args.cmd == "table":
        print(sv_table(args.func, args.K, args.degree, args.samples))
    elif args.cmd == "package":
        with open(args.output or args.name + ".sv", "w") as f:
            f.write(sv_package(args.name, args.specs))
    elif args.check:
        with open(args.check) as f:
            if f.read() != softmaxf_pkg():
                sys.exit(f"Error: {args.check} differs from `pwpoly_coeffs.py softmaxf-pkg`.")
        print(f"pwpoly_coeffs: {args.check} is up to date.")
    else:
        with open(args.output, "w") as f:
            f.write(softmaxf_pkg())


if __name__ == "__main__":
    main()
