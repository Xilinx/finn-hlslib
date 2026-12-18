# Kernel Library Coding Rules

Coding rules for the library's SystemVerilog, C++ and HLS sources. The library
maintains them; FINN links them for its own sources of these languages (its
generated wrappers and `finn_xsi`).

| File | Scope | Content |
|---|---|---|
| [`style_sv.md`](style_sv.md) | `*.sv`, `*.svh` | SystemVerilog naming, ports, resets, formatting, literals, code organization; free-running pipeline and pipelined reduction tree |
| [`style_cpp.md`](style_cpp.md) | `*.cpp`, `*.hpp`, `*.h` | C++ naming, documentation, formatting, declarations, const, casts, includes, scoping |
| [`style_hls.md`](style_hls.md) | `*.cpp`, `*.hpp`, `*.h` | HLS kernel architecture: free-running streams, kernel state, kernel classes and reset, `tensor<>` parallelism, framing, tree reduction |

The rules common to all sources (file headers and licences, comments, deviations,
domain abbreviations) and those for Python, which the library's generators and
`abc_reader.py` follow, are FINN's: see FINN's
[`rules/`](https://github.com/Xilinx/finn/tree/dev/rules) (`style_common.md`,
`style_python.md`). The library's sources are MIT (`SPDX-License-Identifier: MIT`).

Each file declares its scope in a `paths:` frontmatter block. Tools that apply
rules by path, such as Claude Code, can use this directory directly, e.g. by
linking it as `.claude/rules`.

Python formatting is enforced by the pre-commit hooks (`.pre-commit-config.yaml`);
everything else is checked in code review.
