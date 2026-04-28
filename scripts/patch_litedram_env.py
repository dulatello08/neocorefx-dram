#!/usr/bin/env python3
from __future__ import annotations

import site
import sys
import re
from pathlib import Path


def patch_file(path: Path, marker: str, transform):
    text = path.read_text()
    if marker in text:
        return False
    new_text = transform(text)
    if new_text == text:
        raise RuntimeError(f"Failed to patch {path}")
    path.write_text(new_text)
    return True


def patch_tracer(site_packages: Path) -> bool:
    path = site_packages / "migen" / "fhdl" / "tracer.py"
    text = path.read_text()
    if "code_context = inspect.getframeinfo(frame).code_context" in text and "match = re.search(" in text:
        return False

    def transform(text: str) -> str:
        if "import re\n" not in text:
            text = text.replace("import inspect\n", "import inspect\nimport re\n", 1)
        needle = """    vn = get_var_name(frame)\n    if vn is None:\n        vn = default\n    else:\n        vn = remove_underscore(vn)\n"""
        repl = """    vn = get_var_name(frame)\n    if vn is None:\n        # PY311_ASSIGN_FALLBACK: bytecode tracing fallback for Python 3.11+.\n        try:\n            code_context = inspect.getframeinfo(frame).code_context or []\n            if code_context:\n                line = code_context[0]\n                match = re.search(\n                    r\"(?:self\\.)?(?:[A-Za-z_][A-Za-z0-9_]*\\.)*\"\n                    r\"([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*[^=]\",\n                    line,\n                )\n                if match is not None:\n                    vn = match.group(1)\n        except Exception:\n            pass\n    if vn is None:\n        vn = default\n    else:\n        vn = remove_underscore(vn)\n"""
        return text.replace(needle, repl, 1)

    return patch_file(path, "PY311_ASSIGN_FALLBACK", transform)


def patch_structure(site_packages: Path) -> bool:
    path = site_packages / "migen" / "fhdl" / "structure.py"
    text = path.read_text()
    if "_inspect.currentframe().f_back" in text and "ClockDomain\\s*\\(" in text:
        return False

    def transform(text: str) -> str:
        if "import inspect as _inspect\n" not in text:
            text = text.replace(
                "import collections as _collections\n",
                "import collections as _collections\nimport inspect as _inspect\n",
                1,
            )
        needle = """    def __init__(self, name=None, reset_less=False):\n        self.name = _tracer.get_obj_var_name(name)\n        if self.name is None:\n            raise ValueError(\"Cannot extract clock domain name from code, need to specify.\")\n"""
        repl = """    def __init__(self, name=None, reset_less=False):\n        self.name = _tracer.get_obj_var_name(name)\n        # PY311_CD_FALLBACK: assignment-name fallback for Python 3.11+.\n        if self.name is None:\n            try:\n                frame = _inspect.currentframe().f_back\n                code_context = _inspect.getframeinfo(frame).code_context or []\n                if code_context:\n                    line = code_context[0]\n                    match = _re.search(\n                        r\"(?:self\\.)?(?:[A-Za-z_][A-Za-z0-9_]*\\.)*\"\n                        r\"([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*ClockDomain\\s*\\(\",\n                        line,\n                    )\n                    if match is not None:\n                        self.name = match.group(1)\n            except Exception:\n                pass\n        if self.name is None:\n            raise ValueError(\"Cannot extract clock domain name from code, need to specify.\")\n"""
        return text.replace(needle, repl, 1)

    return patch_file(path, "PY311_CD_FALLBACK", transform)


def patch_common(site_packages: Path) -> bool:
    path = site_packages / "litedram" / "common.py"
    text = path.read_text()
    if "f_to_cl_cwl[167e6] = (3, None)" in text:
        return False

    def transform(text: str) -> str:
        anchor = "        f_to_cl_cwl[133e6] = (3, None)\n"
        extra = "        # SDR overclock profile used on ULX3S SDR bring-up.\n        f_to_cl_cwl[167e6] = (3, None)\n"
        if extra in text:
            return text
        return text.replace(anchor, anchor + extra, 1)

    return patch_file(path, "ULX3S SDR bring-up", transform)


def patch_gen(site_packages: Path) -> bool:
    path = site_packages / "litedram" / "gen.py"
    text = path.read_text()
    if "GENSDRPHY_WRITE_LATENCY_CONFIG" in text:
        return False

    def transform(text: str) -> str:
        if "GENSDRPHY_READ_LATENCY_CONFIG" in text:
            text = text.replace(
                "            # GENSDRPHY_READ_LATENCY_CONFIG: allow board-specific capture offset.\n",
                "            # GENSDRPHY_READ_LATENCY_CONFIG: allow board-specific capture offset.\n"
                "            # GENSDRPHY_WRITE_LATENCY_CONFIG: allow board-specific write-data offset.\n",
                1,
            )
            text = text.replace(
                "                read_latency = core_config.get(\"sdram_phy_read_latency\", None))\n",
                "                read_latency  = core_config.get(\"sdram_phy_read_latency\", None),\n"
                "                write_latency = core_config.get(\"sdram_phy_write_latency\", None))\n",
                1,
            )
            return text
        elif "GENSDRPHY_CL_CONFIG" in text:
            needle = """        elif core_config["sdram_phy"] in [litedram_phys.GENSDRPHY]:
            assert core_config["memtype"] in ["SDR"]
            # GENSDRPHY_CL_CONFIG: allow SDR CAS latency selection from YAML.
            self.sdrphy = sdram_phy = core_config["sdram_phy"](
                pads         = platform.request("sdram"),
                sys_clk_freq = sys_clk_freq,
                cl           = core_config.get("sdram_phy_cl", None))
"""
        else:
            needle = """        elif core_config["sdram_phy"] in [litedram_phys.GENSDRPHY]:
            assert core_config["memtype"] in ["SDR"]
            self.sdrphy = sdram_phy = core_config["sdram_phy"](
                pads         = platform.request("sdram"),
                sys_clk_freq = sys_clk_freq)
"""
        repl = """        elif core_config["sdram_phy"] in [litedram_phys.GENSDRPHY]:
            assert core_config["memtype"] in ["SDR"]
            # GENSDRPHY_CL_CONFIG: allow SDR CAS latency selection from YAML.
            # GENSDRPHY_READ_LATENCY_CONFIG: allow board-specific capture offset.
            # GENSDRPHY_WRITE_LATENCY_CONFIG: allow board-specific write-data offset.
            self.sdrphy = sdram_phy = core_config["sdram_phy"](
                pads         = platform.request("sdram"),
                sys_clk_freq = sys_clk_freq,
                cl           = core_config.get("sdram_phy_cl", None),
                read_latency  = core_config.get("sdram_phy_read_latency", None),
                write_latency = core_config.get("sdram_phy_write_latency", None))
"""
        return text.replace(needle, repl, 1)

    return patch_file(path, "GENSDRPHY_WRITE_LATENCY_CONFIG", transform)


def patch_gensdrphy(site_packages: Path) -> bool:
    path = site_packages / "litedram" / "phy" / "gensdrphy.py"
    text = path.read_text()
    if "GENSDRPHY_WRITE_LATENCY_PARAM" in text:
        return False

    def transform(text: str) -> str:
        if "read_latency=None" in text:
            text = text.replace(
                "    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None):\n",
                "    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None, write_latency=None):\n",
                1,
            )
        else:
            text = text.replace(
                "    def __init__(self, pads, sys_clk_freq=100e6, cl=None):\n",
                "    def __init__(self, pads, sys_clk_freq=100e6, cl=None, read_latency=None, write_latency=None):\n",
                1,
            )
        if "GENSDRPHY_READ_LATENCY_PARAM" not in text:
            text = text.replace(
                "        cl = get_default_cl(memtype=\"SDR\", tck=1/sys_clk_freq) if cl is None else cl\n",
                "        cl = get_default_cl(memtype=\"SDR\", tck=1/sys_clk_freq) if cl is None else cl\n"
                "        # GENSDRPHY_READ_LATENCY_PARAM: optional board-specific capture offset.\n"
                "        read_latency = cl + 1 if read_latency is None else read_latency\n",
                1,
            )
        text = text.replace(
            "        read_latency = cl + 1 if read_latency is None else read_latency\n",
            "        read_latency = cl + 1 if read_latency is None else read_latency\n"
            "        # GENSDRPHY_WRITE_LATENCY_PARAM: optional board-specific write-data offset.\n"
            "        write_latency = 0 if write_latency is None else write_latency\n",
            1,
        )
        text = text.replace(
            "            read_latency  = cl + 1,\n",
            "            read_latency  = read_latency,\n",
            1,
        )
        text = text.replace(
            "            write_latency = 0\n",
            "            write_latency = write_latency\n",
            1,
        )
        return text

    return patch_file(path, "GENSDRPHY_WRITE_LATENCY_PARAM", transform)


def patch_modules(site_packages: Path) -> bool:
    path = site_packages / "litedram" / "modules.py"
    text = path.read_text()

    class_pattern = re.compile(
        r"^class W9825G6KH6\(SDRModule\):\n(?:^(?:    .*)\n|^\n)*",
        re.MULTILINE,
    )
    stripped = re.sub(class_pattern, "", text)

    canonical = """class W9825G6KH6(SDRModule):
    # geometry
    nbanks = 4
    nrows  = 8192
    ncols  = 512
    # WINBOND_W9825G6KH6_-6_TIMING: CL3 @ 166 MHz speed grade.
    technology_timings = _TechnologyTimings(tREFI=64e6/8192, tWTR=(2, None), tCCD=(1, None), tRRD=(2, None))
    speedgrade_timings = {"default": _SpeedgradeTimings(tRP=18, tRCD=18, tWR=12, tRFC=(None, 72), tFAW=None, tRAS=42)}
"""
    anchor = "class AS4C32M16(SDRModule):"
    if anchor not in stripped:
        raise RuntimeError(f"Failed to patch {path}: anchor not found")
    new_text = stripped.replace(anchor, canonical + "\n" + anchor, 1)
    if new_text == text:
        return False
    path.write_text(new_text)
    return True

def main() -> int:
    candidates = [Path(p) for p in site.getsitepackages() if p.endswith("site-packages")]
    if not candidates:
        print("error: site-packages not found", file=sys.stderr)
        return 1
    site_packages = candidates[0]

    changed = []
    if patch_tracer(site_packages):
        changed.append("migen/fhdl/tracer.py")
    if patch_structure(site_packages):
        changed.append("migen/fhdl/structure.py")
    if patch_common(site_packages):
        changed.append("litedram/common.py")
    if patch_gen(site_packages):
        changed.append("litedram/gen.py")
    if patch_gensdrphy(site_packages):
        changed.append("litedram/phy/gensdrphy.py")
    if patch_modules(site_packages):
        changed.append("litedram/modules.py")

    if changed:
        print("patched:")
        for item in changed:
            print(f"  - {item}")
    else:
        print("patches already applied")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
