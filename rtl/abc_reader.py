#!/usr/bin/env python3
# Copyright Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
"""Reader of .abc build configurations, for tools that need a module's sources
without Vivado (e.g. the FINN compiler assembling an IP's file list).

It follows `abc.tcl`: `import` sources a dependency's .abc once, depth first and in
order, so a module's sources come after those of everything it imports. `@group/mod`
anchors at the rtl/ root, bare names resolve against the importing module, and a
`:` takes the preceding path as the prefix of the names after it. The test
directives (`setup_tb`, `setup_netlist_tb`, `setup_top`, `config`, `part`, `generate`, `sim_option`,
`require_result`) contribute no sources; `configs()` reads the `config` ones.

Usage: abc_reader.py files <group>/<module>   (prints the sources, one per line)
"""

import os
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent

_TEST_DIRECTIVES = {
    "setup_tb",
    "setup_netlist_tb",
    "setup_top",
    "part",
    "generate",
    "sim_option",
    "require_result",
}


@dataclass(frozen=True)
class Source:
    """A source file of a module and how it is read: sv, vhdl2019 or xdc."""

    path: Path
    kind: str


def _words(text: str) -> list[list[str]]:
    """Split an .abc file into commands of words: whitespace-separated, `{...}`
    (nesting) and `"..."` groups, `#` comments at command start, `\\` continuation."""
    commands: list[list[str]] = []
    words: list[str] = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == "\\" and i + 1 < n and text[i + 1] == "\n":
            i += 2
        elif c in " \t":
            i += 1
        elif c in "\n;":
            if words:
                commands.append(words)
                words = []
            i += 1
        elif c == "#" and not words:
            while i < n and text[i] != "\n":
                i += 1
        elif c == "{":
            depth, j = 1, i + 1
            while j < n and depth:
                depth += {"{": 1, "}": -1}.get(text[j], 0)
                j += 1
            if depth:
                raise ValueError("unbalanced braces")
            words.append(text[i + 1 : j - 1])
            i = j
        elif c == '"':
            j = text.index('"', i + 1)
            words.append(text[i + 1 : j])
            i = j + 1
        else:
            j = i
            while j < n and text[j] not in " \t\n;":
                j += 1
            words.append(text[i:j])
            i = j
    if words:
        commands.append(words)
    return commands


def _resolve(base: Path, args: list[str]) -> list[Path]:
    """Dependency paths of an `import`, as abc.tcl's `resolve`."""
    deps: list[Path] = []
    prefix: Path = base
    for dep in args:
        if dep == ":":
            prefix = deps.pop()
        elif dep.startswith("@"):
            deps.append((ROOT / dep[1:]).resolve())
        else:
            deps.append((prefix / dep).resolve())
    return deps


def _abc_file(dep: Path) -> Path:
    path = dep.parent / (os.path.splitext(dep.name)[0] + ".abc")
    if not path.is_file():
        raise FileNotFoundError(f"abc: cannot resolve import: {path} does not exist")
    return path


def _read(abc: Path, seen: set[Path], out: list[Source], configs: dict[str, str] | None) -> None:
    here = abc.parent
    for cmd, *args in _words(abc.read_text()):
        if cmd == "import":
            for dep in _resolve(here, args):
                if dep not in seen:
                    seen.add(dep)
                    _read(_abc_file(dep), seen, out, None)
        elif cmd in ("read_sv", "read_vhdl"):
            kind = "sv" if cmd == "read_sv" else "vhdl2019"
            out.extend(Source((here / f).resolve(), kind) for f in args)
        elif cmd == "read_xdc":
            files = [a for a in args if a not in ("--", "-top", "synth", "impl")]
            out.extend(Source((here / f).resolve(), "xdc") for f in files)
        elif cmd == "config":
            if configs is not None:
                configs[args[0]] = args[1]  # the testbench generics
        elif cmd not in _TEST_DIRECTIVES:
            raise ValueError(f"{abc}: unknown directive {cmd}")


def sources(module: str) -> list[Source]:
    """The sources of `module` (`<group>/<name>`), its dependencies' first."""
    top = (ROOT / module).resolve()
    out: list[Source] = []
    _read(_abc_file(top), {top}, out, None)
    return out


def configs(module: str) -> dict[str, str]:
    """The named test configurations of `module` and their testbench generics."""
    top = (ROOT / module).resolve()
    found: dict[str, str] = {}
    _read(_abc_file(top), {top}, [], found)
    return found


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "files":
        sys.exit(__doc__.split("Usage: ")[1])
    for s in sources(sys.argv[2]):
        print(s.path)
