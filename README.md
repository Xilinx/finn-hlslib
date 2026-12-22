<!--- Copyright (C) Advanced Micro Devices, Inc. SPDX-License-Identifier: MIT --->
# FinnLib

The consolidated kernel library used by the [FINN](https://github.com/Xilinx/finn) compiler,
serving both HLS and RTL implementations from one source.

It brings together what used to live in two places, FINN's `finn-rtllib` (RTL) and
[finn-hlslib](https://github.com/Xilinx/finn-hlslib) (HLS), with one organization and one build
and test infrastructure.

## Goals

- **One operator library for RTL and HLS.** An operator is found in the same group under `rtl/`
  and `hls/`; implementations of the same function sit side by side.
- **A library of its own.** The kernels are tested, versioned and documented independently of the
  compiler. FINN consumes a pinned revision; any other flow can use the kernels directly.
- **Every kernel tested in isolation.** Each RTL module declares its dependencies and its
  testbenches in an `.abc` file, each HLS kernel its test recipe in an `.hbc` file, so a kernel's
  sources and tests are found, built and run the same way everywhere.
- **Kernels that behave like hardware.** HLS kernels are free-running classes (state in members,
  reset through their `rst` member) operating on `tensor<>` beats, so that they model their RTL
  counterparts closely and compose without hidden state.

## Structure

Kernels are organized into themed groups shared across `rtl/` and `hls/`:

| Group | Scope | RTL | HLS |
|-------|-------|-----|-----|
| **linalg/** | Dot products and their compositions | `dotp` (lane-sliced DSP48E1/E2/DSP58 core), `dotp_8sx9_dsp58`, `dotp_axi`, `dotprod` (pad → input generation → dot product), `dotp_weights_tile` | `dotp` (dense and depthwise), `mac` |
| **nonlin/** | Activation, normalization, quantization, pooling, selection | `thresholding`, `requant`, `requantf` (float), `layernorm`, `softmaxf`, `pwpolyf` (piecewise polynomials) | `thresholding`, `requant`, `layernorm`, `softmax`, `pool`, `topk` |
| **arith/** | Arithmetic primitives, type conversion, reduction trees | compressor trees (`compressor`, `add_multi_comp`, `compress_dotp`, with their schedule generators), `binopf`/`binopi`, `eltwise`, `fmaf`, `accuf`, `rsqrtf`, `int_to_fp32` | `eltwise` |
| **infra/** | FIFOs, memories, streaming utilities, AXI, DMA | `fifo` (shift, LUTRAM, BRAM, URAM by depth), `fifo_gauge`, `skid`, `delay_line`, `stream_tap`, `axilite`, `memstream`, weight loading (`dynamic_load`, `fetch_weights`), DMA engines (`cdma_*`), multi-layer offload control, stitching support (`axi_info`, `clk2x_domain`, `sim_ctrl`) | `dma`, `dup`, `checksum`, `last_marker` |
| **shape/** | Spatial manipulation, padding, cropping, access pattern generation | `input_gen` (loop-nest-driven sliding windows with banked taps), `window`, `colbuf_window`, `pad`, `crop`, `vpc`/`dwc_axi` (width conversion), `where` | `input_gen`, `window`, `pad`, `crop`, `concat`, `split`, `dwc`, `upsample`, `lookup` |

Each group is a flat directory with all artifacts of its kernels. The shared HLS headers sit
directly in `hls/`: `tensor<>` and its views, bipolar and bit-image types, and the utilities every
kernel uses (including the `FINN_RESET` macro for releases before Vitis HLS 2025.2).

| Dir | Contents |
|-----|----------|
| `rtl/` | RTL kernels (SystemVerilog, VHDL), `abc.tcl` build system, `abc_reader.py`, `run_tests.sh` |
| `hls/` | HLS kernels (C++), `hbc.tcl` build system, `run_tests.sh` |
| `scripts/` | Shared test runner infrastructure |
| `rules/` | Coding rules for the SystemVerilog, C++ and HLS sources |
| `build/` | Build trees of the test runners (not tracked) |

### RTL file naming

| File | Designation |
|------|-------------|
| &lt;kernel&gt;.sv | Kernel implementation |
| &lt;kernel&gt;_axi.sv | Canonical AXI top (see below) |
| &lt;kernel&gt;_top.sv | Top-level parametrization for synthesis validation |
| &lt;kernel&gt;_tb.sv | Testbench |
| &lt;kernel&gt;.abc | Build configuration: dependencies, testbench, top, test configurations |
| &lt;kernel&gt;.xdc | Physical constraints |

### HLS file naming

| File | Designation |
|------|-------------|
| &lt;kernel&gt;.hpp | Templated kernel implementation |
| &lt;kernel&gt;_top.hpp | Kernel top-level parametrization with the settings used for testing |
| &lt;kernel&gt;_top.cpp | Kernel top-level implementation |
| &lt;kernel&gt;_tb.cpp | Testbench |
| &lt;kernel&gt;.hbc | Test recipe and configurations |

## Canonical AXI tops

Every kernel a tool instantiates on its own (the FINN compiler, through generated Verilog
wrappers) offers a canonical AXI top: a SystemVerilog module the wrapper instantiates with its
generics and connects port by port by name. Its ports are only:

- `ap_clk`, optionally `ap_clk2x`, and `ap_rst_n` (active low); the top converts them to the
  core's `clk`/`rst` where needed;
- AXI-Stream inputs `s_axis_<name>_tdata`, `_tvalid`, `_tready` and outputs
  `m_axis_<name>_tdata`, `_tvalid`, `_tready`, with `_tlast`/`_tkeep` where the kernel uses them.
  `tdata` carries the kernel's logical width; the wrapper pads it to whole bytes;
- AXI-Lite `s_axilite_<SIGNAL>` and AXI4 masters `m_axi_<name>_<SIGNAL>`, with the signal names
  of the AXI specification in upper case (`s_axilite_AWADDR`, `m_axi_weights_ARLEN`);
- side-band signals (FINN's `ap_none`) only where a kernel needs one, named by their meaning and
  listed in the header (`base_address`, `done`, `count`, `maxcount`).

Streams are named by their role: `input`, `output`, `weights`, `in0`/`in1` for symmetric operands,
`cond`/`x`/`y`, `idx`, `tap`, `set`, ... The header comment states the mapping from FINN's
interfaces (`in<i>_V`, `out<i>_V`, ...). All configuration is parameters with types (SV
`parameter type`, arrays and `shortreal` included: the generated core is SystemVerilog), and so is
any simulation variant (`FORCE_BEHAVIORAL`, `GAUGE`) and any former `` `define`` switch
(`EN_MLO`, `HAS_BASE_ADDRESS`). A top whose name `<module>_axi` is taken by a non-canonical
module takes another clear name (`memstream_axi_ap`).

The canonical tops of the modules FINN instantiates:

| Kernel | Canonical top | Streams | Notes |
|--------|---------------|---------|-------|
| `infra/axilite_stream` | `infra/axilite_stream_axi` | `m_axis_req`, `s_axis_rsp` | byte-aligned stream widths (core) |
| `shape/crop` | `shape/crop_axi` | `s_axis_input`, `m_axis_output` | |
| `linalg/dotprod` | `linalg/dotprod` | `s_axis_input`, `s_axis_weights`, `m_axis_output` | `ap_clk2x`; byte-aligned widths |
| `shape/dwc_axi` | `shape/dwc_axi` | `s_axis`, `m_axis` | unnamed; byte-aligned widths |
| `infra/dynamic_load` | `infra/dynamic_load_axi` | `s_axis_input`, `m_axis_output` | with the tile split (`WSIMD`) |
| `arith/eltwise` | `arith/eltwise_axi` | `s_axis_in0`, `s_axis_in1`, `m_axis_output` | |
| `infra/fetch_weights` | `infra/fetch_weights_axi` | `m_axi_weights`, `s_axis_idx`, `m_axis_output` | with vpc; `EN_MLO`, `HAS_BASE_ADDRESS`; side-band `base_address`, `done` |
| `infra/fifo`, `infra/fifo_gauge` | `infra/fifo_axi` | `s_axis_input`, `m_axis_output` | `GAUGE`; side-band `count`, `maxcount` |
| `shape/input_gen` | `shape/input_gen_axi` | `s_axis_input`, `m_axis_output` | |
| `infra/lastmarker_axi` | `infra/lastmarker_axi` | `s_axis`, `m_axis` (+ `tlast`) | unnamed; byte-aligned widths |
| `nonlin/layernorm` | `nonlin/layernorm_axi` | `s_axis_input`, `m_axis_output` | |
| `infra/memstream_axi` | `infra/memstream_axi_ap` | `s_axis_set`, `m_axis_output` | `ap_clk2x`; byte-aligned widths (core) |
| `infra/address_config` | `infra/address_config_axi` | | `s_axilite`; side-band `base_address` |
| `infra/loop_control` | `infra/loop_control_axi` | `m_axi_intermediate_frame`, `m_axis_core_in`, `m_axis_core_in_fw_idx`, `s_axis_core_out`, `s_axis_core_out_fw_idx`, `s_axis_input`, `m_axis_output` | `HAS_BASE_ADDRESS`; side-band `base_address` |
| `shape/pad` | `shape/pad_axi` | `s_axis_input`, `m_axis_output` | |
| `infra/passthru_axi` | `infra/passthru_axi` | `s_axis`, `m_axis` | unnamed; no clock |
| `nonlin/pwpolyf` | `nonlin/pwpolyf_axi` | `s_axis_input`, `m_axis_output` | coefficient table as the generic `COEFFS` |
| `nonlin/requant(f)_axi` | `nonlin/requant(f)_axi` | `s_axis`, `m_axis` | unnamed; byte-aligned widths |
| `nonlin/requant(f)_axi_decoupled` | `nonlin/requant(f)_axi_decoupled` | `s_axis`, `s_params`, `m_axis` | unnamed, `s_params_t*`; byte-aligned widths |
| `nonlin/softmaxf` | `nonlin/softmaxf_axi` | `s_axis_input`, `m_axis_output` | with int_to_fp32 lanes unless `FP32_PASSTHROUGH` |
| `infra/stream_tap` | `infra/stream_tap_axi` | `s_axis_input`, `m_axis_output`, `m_axis_tap` | `TAP_WIDTH` zero-extends the tap; defaults to `DATA_WIDTH` |
| `nonlin/thresholding_axi` | `nonlin/thresholding_axi` | `s_axis_set`, `s_axis`, `m_axis` | unnamed data streams; byte-aligned widths |
| `shape/where` | `shape/where_axi` | `s_axis_cond`, `s_axis_x`, `s_axis_y`, `m_axis_output` | |

The modules that were AXI tops before the convention keep their ports; the notes list where
they deviate from it (unnamed streams `s_axis`/`m_axis`, `s_params` without `axis`, byte-aligned
`tdata`). A new top only renames ports, converts the reset and, where FINN's templates held logic
of their own, composes it (dynamic_load, fetch_weights, fifo, loop_control, softmaxf). Each new
top has a testbench: the thin ones run in lockstep with their core (`<top>_tb`, same random
stimulus, every output compared every cycle), the composed ones against a reference model.

## Using the library from FINN

FINN declares the library as its resource `finnlib`, pinned to a commit: the HLS headers are on its
include path (`-I <finnlib>/hls`), and its RTL backends take a kernel's ordered source list from the
library's `.abc` files through `rtl/abc_reader.py`. FINN generates a thin wrapper per layer that
instantiates a kernel's canonical AXI top with the layer's parameters. To work on a kernel and its
FINN backend together, point FINN at a checkout with `FINN_RESOURCES_FINNLIB=/path/to/finnlib`.

Other tools can do the same: `rtl/abc_reader.py files <group>/<module>` prints a module's sources,
its dependencies' first.

## Build and test

Both flows run their tests in parallel and report a summary; a test is a module or kernel, or one
of its named configurations (`<module>@<config>`). The tests are maintained for Vivado and Vitis
2024.2 and 2026.1. Both flows build in the one `build/` tree, so run one release at a time in a
checkout.

### RTL: the ABC flow

Each module has an `.abc` file declaring its dependencies and capabilities. `rtl/run_tests.sh`
discovers the `.abc` files, creates a Vivado project for each via `abc.tcl` and runs the requested
flow in parallel (up to `MAX_WORKERS=6`). Vivado runs in `build/rtl/` at the repository root; the
projects go to `build/rtl/<group>/<module>[@<config>].vivado/`, kept logs (`KEEP_LOG=1`) beside them.

```bash
./run_tests.sh sim linalg/dotp          # behavioral simulation, every configuration
./run_tests.sh sim linalg/dotp@dsp58    # one configuration
./run_tests.sh postsim linalg/dotp      # netlist simulation after synthesis
./run_tests.sh synth linalg/dotp        # synthesis
./run_tests.sh impl linalg/dotp         # place & route
./run_tests.sh sim linalg               # the test targets of a group
./run_tests.sh sim                      # all test targets, sim mode
```

A test fails on a non-zero Vivado exit code or any line starting with `Error:` or
`Fatal:` (`$error`/`$fatal` in a testbench).

ABC file directives (processed as Tcl by `abc.tcl`):

| Directive | Purpose |
|-----------|---------|
| `import <dep> ...` | Recursively source dependency `.abc` files (deduplicating). `@group/mod` anchors at `rtl/`; bare names resolve relative to the importer. `:` pops the preceding path as a prefix. |
| `read_sv <file> ...` | Add SystemVerilog sources to the project |
| `read_vhdl <file> ...` | Add VHDL sources to the project (read as VHDL-2019) |
| `read_xdc [synth\|impl] [-top] <file>` | Add XDC constraints (defaults: `-unmanaged -ref $ref`). `--` bypasses to Vivado's own semantics. |
| `setup_tb <module> [<deps>]` | Register the testbench for `sim` mode (and `postsim`) |
| `setup_netlist_tb <module> [<deps>]` | Register a testbench of the synthesized netlist, for `postsim` mode only |
| `setup_top <module>` | Register the top module for `synth`/`impl`/`postsim` modes (reads `<module>.sv` unless already read) |
| `config <name> {G=v ...} [-top {G=v ...}] [-part <part>]` | A named test configuration: the testbench's generics, the synthesis top's generics and a part. Each configuration runs as its own test `<module>@<name>`. |
| `part <part>` | The module's default part |
| `generate <command>` | A generator of the top-level module, run before the build in the directory of the generated files. Tokens: `@src@` the module's directory, `@gen@` the generated files' directory, `@python@` the caller's Python. `ABC_GENERICS` holds the configuration's testbench generics. Generated `*.sv` and `*.vhdl` files join the project; data files are passed through `@gen@` in generics. |
| `sim_option xvlog\|xelab\|xsim <opts>` | Extra options of one simulator step (the project flow already elaborates with `-relax`) |
| `require_result` | The testbench must print a line `RESULT PASS` (any `RESULT FAIL` line fails a test regardless) |

Only the top-level module's `setup_*`, `config`, `part`, `sim_option` and `require_result`
take effect. Part precedence: target `:<part>`, then configuration, then `part`, then
`xcvc1902-vsva2197-2MP-e-S`.

`abc_reader.py` reads the same files without Vivado: `abc_reader.py files <group>/<module>`
lists a module's sources, its dependencies' first, as `abc.tcl` adds them. Tools that build
IPs from the library (the FINN compiler) use it for their file lists.

The hierarchy pin regression for `clk2x_gate` runs as a standalone Vivado
block-design test. From the repository root, with Vivado on `PATH`:

```bash
mkdir -p build/clk2x_gate
(cd build/clk2x_gate && vivado -mode batch -source ../../rtl/infra/clk2x_gate_test.tcl)
```

It checks 32-bit streams through one and two hierarchy levels and refuses an
unconnected hierarchy pin. Its last line is `RESULT PASS` or `RESULT FAIL`.
The command can be rerun in the same directory; it replaces the test project.
This standalone regression is not run by `rtl/run_tests.sh` or the Jenkins CI job.

### HLS: the HBC flow

`hls/run_tests.sh` discovers the `.hbc` files and runs their tests in parallel (up to
`MAX_WORKERS=9`). Vitis HLS runs in `build/hls/` at the repository root; the projects go to
`build/hls/<group>/<kernel>[_<config>].hls/`, kept logs (`KEEP_LOG=1`) beside them.

```bash
vitis-run --mode hls --tcl linalg/dotp.hbc   # one module, all its configurations
./run_tests.sh                               # all modules
./run_tests.sh linalg/dotp@c3                # one configuration
KEEP_LOG=1 ./run_tests.sh linalg/dotp        # keep the logs
```

A test fails on a non-zero exit code of `vitis-run` or any line starting with `ERROR:`.

An `.hbc` file sources `hbc.tcl` and calls `run_test <kernel> ?options?` once per
configuration:

| Option | Default | Purpose |
|--------|---------|---------|
| `-config <name>` | | Named configuration with its own project; runs as test `<kernel>@<name>` |
| `-top <fn>` | `<kernel>_top` | Top function |
| `-src <files>` / `-tb <files>` | `<kernel>_top.cpp` / `<kernel>_tb.cpp` | Top and testbench sources |
| `-part <part>` / `-clock <ns>` | `xczu3eg-sbva484-1-i` / `5` | Target |
| `-std <std>` / `-cflags <flags>` | `c++14` / | Compiler flags, e.g. `-DCFG=3` |
| `-stages <list>` | `csim csynth cosim` | Stages to run |
| `-ii <n>` | | Require the synthesized top's interval to be `n` |
| `-cosim_from <release>` | | Skip cosim before this Vitis HLS release (free-running `ap_ctrl_none` tops cannot be co-simulated before 2025.2) |
| `-cosim_args`, `-directives`, `-export` | | `cosim_design` arguments, HLS configuration commands, IP export flow |

Kernels include each other relative to `hls/` (`#include "tensor.hpp"`,
`#include "shape/input_gen.hpp"`); `hbc.tcl` passes `-I hls`.

### Notes on tool releases

- Before 2025.1, Vitis HLS is run as `vitis_hls <x>.hbc` instead of `vitis-run --mode hls --tcl`.
- Vitis HLS cannot co-simulate free-running (`ap_ctrl_none`) dataflow tops before 2025.2;
  their tests declare `-cosim_from 2025.2` (dotp, window, input_gen, compose).
- `nonlin/thresholding_gen.py --n 15 --c 64 --pe 4` regenerates the checked-in thresholding
  test headers.
- `rtl/nonlin/pwpoly_coeffs.py` is the one source of the piecewise-polynomial coefficients
  (`pwpolyf`'s `COEFFS` generic, FINN's reference execution). `pwpoly_coeffs.py softmaxf-pkg`
  regenerates the checked-in `softmaxf_pkg.sv`, which the `softmaxf_axi` test checks;
  `python3 rtl/nonlin/pwpoly_coeffs_test.py` runs its unit checks.

## Developer setup

Install the pre-commit hooks (whitespace, EOF, shellcheck, ruff) once:

```bash
pip install pre-commit && pre-commit install
```

## Contributing

The library follows the FINN project's contribution process: see FINN's
[CONTRIBUTING.md](https://github.com/Xilinx/finn/blob/main/CONTRIBUTING.md). Its coding rules
for SystemVerilog, C++ and HLS are in [`rules/`](rules/README.md); the rules common to all
sources and the Python rules are FINN's.

## Authors

See [AUTHORS.md](AUTHORS.md).

## License

MIT (SPDX-License-Identifier: MIT), see `LICENSE.txt`.
