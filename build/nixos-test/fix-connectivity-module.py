#!/usr/bin/env python3
"""Repair broken LLVM relocations/symbols in cezanne connectivity .ko files.

The out-of-tree modules were linked with relocation types lost to
R_AARCH64_NONE (sym=0, addend=section-relative target offset) for references
to local symbols, and mtk_btif.ko has blank local SECTION symbols with
SHN_UNDEF.  Restore the relocations using the exact symbol at the recorded
offset and the instruction opcode for .text references.
"""
import struct
import sys
import importlib.util

SHT_SYMTAB = 2
SHT_RELA = 4
STT_SECTION = 3
STT_FUNC = 2
STT_OBJECT = 1
STT_NOTYPE = 0
R_AARCH64_NONE = 0
R_AARCH64_ABS64 = 0x101
R_AARCH64_ADR_PREL_PG_HI21 = 0x113
R_AARCH64_ADR_PREL_LO21 = 0x112
R_AARCH64_ADD_ABS_LO12_NC = 0x115
R_AARCH64_LDST8_ABS_LO12_NC = 0x116
R_AARCH64_LDST16_ABS_LO12_NC = 0x11C
R_AARCH64_LDST32_ABS_LO12_NC = 0x11D
R_AARCH64_LDST64_ABS_LO12_NC = 0x11E
R_AARCH64_LDST128_ABS_LO12_NC = 0x11F
R_AARCH64_JUMP26 = 0x11A
R_AARCH64_CALL26 = 0x11B
SHN_UNDEF = 0
SHN_ABS = 0xFFF1
POINTER_RELA = {".rela.rodata", ".rela.data", ".rela.init.data", ".rela.exit.data"}
TEXT_RELA = {".rela.text"}


class ELF:
    def __init__(self, path):
        self.path = path
        self.data = bytearray(open(path, "rb").read())
        hdr = struct.unpack_from("<16sHHIQQQIHHHHHH", self.data, 0)
        (self.ident, self.e_type, self.e_machine, self.e_version, self.e_entry,
         self.e_phoff, self.e_shoff, self.e_flags, self.e_ehsize,
         self.e_phentsize, self.e_phnum, self.e_shentsize, self.e_shnum,
         self.e_shstrndx) = hdr
        self.sections = []
        for i in range(self.e_shnum):
            off = self.e_shoff + i * self.e_shentsize
            sh = struct.unpack_from("<IIQQQQIIQQ", self.data, off)
            self.sections.append({
                "index": i, "name_off": sh[0], "type": sh[1], "flags": sh[2],
                "addr": sh[3], "offset": sh[4], "size": sh[5],
                "link": sh[6], "info": sh[7], "align": sh[8], "entsize": sh[9],
            })
        shstr = self.sections[self.e_shstrndx]
        shstr_data = bytes(self.data[shstr["offset"]:shstr["offset"] + shstr["size"]])
        for s in self.sections:
            end = shstr_data.find(b"\0", s["name_off"])
            s["name"] = shstr_data[s["name_off"]:end].decode("utf-8", "replace")

    def section(self, name):
        for s in self.sections:
            if s["name"] == name:
                return s
        return None

    def section_by_index(self, idx):
        return self.sections[idx]

    def symtab(self):
        sec = None
        for s in self.sections:
            if s["type"] == SHT_SYMTAB:
                sec = s
                break
        if sec is None:
            raise RuntimeError("no symtab")
        strtab = self.section_by_index(sec["link"])
        strs = bytes(self.data[strtab["offset"]:strtab["offset"] + strtab["size"]])
        syms = []
        count = sec["size"] // 24
        for i in range(count):
            off = sec["offset"] + i * 24
            st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from("<IBBHQQ", self.data, off)
            end = strs.find(b"\0", st_name)
            name = strs[st_name:end].decode("utf-8", "replace")
            syms.append({
                "index": i, "offset": off, "name": name, "info": st_info,
                "other": st_other, "shndx": st_shndx,
                "type": st_info & 0xf, "bind": st_info >> 4,
                "value": st_value, "size": st_size,
            })
        return sec, syms

    def rela_sections(self):
        out = []
        for s in self.sections:
            if s["type"] != SHT_RELA:
                continue
            entries = []
            for j in range(s["size"] // 24):
                off = s["offset"] + j * 24
                r_offset, r_info, r_addend = struct.unpack_from("<QQq", self.data, off)
                entries.append({
                    "index": j, "offset": off, "r_offset": r_offset,
                    "sym": r_info >> 32, "type": r_info & 0xffffffff,
                    "addend": r_addend,
                })
            out.append((s, entries))
        return out


    def write(self, path):
        open(path, "wb").write(self.data)


def fix_blank_section_symbols(elf):
    _, syms = elf.symtab()
    bad = [s for s in syms if s["index"] != 0 and s["shndx"] == SHN_UNDEF and s["type"] == STT_SECTION and s["name"] == ""]
    if not bad:
        return 0
    bad_idx = {s["index"] for s in bad}
    refs_by_sym = {i: [] for i in bad_idx}
    for sec, entries in elf.rela_sections():
        for e in entries:
            if e["sym"] in refs_by_sym:
                refs_by_sym[e["sym"]].append((sec["name"], e["r_offset"], e["type"], e["addend"]))
    # Sections that already have a valid section symbol.
    have_sym = {s["shndx"] for s in syms if s["type"] == STT_SECTION and s["shndx"] != SHN_UNDEF}
    bss = elf.section(".bss")
    kstr = elf.section("__ksymtab_strings")
    print(f"blank local SECTION UND symbols: {len(bad)}")
    for s in bad:
        refs = refs_by_sym[s["index"]]
        new_shndx = SHN_ABS
        if refs:
            secnames = {r[0] for r in refs}
            max_add = max(r[3] for r in refs)
            if secnames == {".rela__ksymtab"} and kstr is not None and max_add < kstr["size"]:
                new_shndx = kstr["index"]
            else:
                # Pick unchanged allocatable sections without a section symbol
                # whose size covers the recorded addends.
                cands = []
                for sec in elf.sections:
                    if not (sec["flags"] & 2) or sec["size"] == 0:
                        continue
                    if sec["type"] not in (1, 8):  # PROGBITS or NOBITS
                        continue
                    if sec["name"].startswith(".note") or sec["name"].startswith(".comment"):
                        continue
                    if max_add < sec["size"]:
                        cands.append(sec)
                if bss is not None and len(cands) > 1:
                    # Prefer .bss when it fits and relocs look like data refs.
                    pref = [c for c in cands if c["name"] == ".bss"]
                    if pref:
                        cands = pref
                if len(cands) == 1:
                    new_shndx = cands[0]["index"]
                else:
                    raise RuntimeError(f"cannot map referenced blank section symbol {s['index']} refs={refs[:3]} candidates={[(c['name'], c['size']) for c in cands]}")
            have_sym.add(new_shndx)
        print(f"  sym {s['index']} -> {new_shndx if new_shndx != SHN_ABS else 'SHN_ABS'} refs={len(refs)}")
        struct.pack_into("<H", elf.data, s["offset"] + 6, new_shndx)
    return len(bad)


def decode_text_reloc_type(insn):
    if (insn & 0x9F000000) == 0x90000000:
        return R_AARCH64_ADR_PREL_PG_HI21
    if (insn & 0x9F000000) == 0x10000000:
        return R_AARCH64_ADR_PREL_LO21
    if (insn & 0xFF000000) == 0x91000000:
        return R_AARCH64_ADD_ABS_LO12_NC
    if (insn & 0xFC000000) == 0x94000000:
        return R_AARCH64_CALL26
    if (insn & 0xFC000000) == 0x14000000:
        return R_AARCH64_JUMP26
    if (insn & 0xFFC00000) == 0xF9400000:
        return R_AARCH64_LDST64_ABS_LO12_NC
    if (insn & 0xFFC00000) == 0xB9400000:
        return R_AARCH64_LDST32_ABS_LO12_NC
    if (insn & 0xFFC00000) == 0x79400000:
        return R_AARCH64_LDST16_ABS_LO12_NC
    if (insn & 0xFFC00000) == 0x39400000:
        return R_AARCH64_LDST8_ABS_LO12_NC
    if (insn & 0xFFC00000) == 0x3DC00000:
        return R_AARCH64_LDST128_ABS_LO12_NC
    return None


def fix_none_relocations(elf):
    _, syms = elf.symtab()
    # Named defined symbols in allocatable sections, indexed by value.
    candidates = {}
    for s in syms:
        if s["shndx"] == SHN_UNDEF or s["type"] == STT_SECTION or not s["name"]:
            continue
        if s["shndx"] >= len(elf.sections):
            continue
        sec = elf.sections[s["shndx"]]
        if not (sec["flags"] & 2):  # SHF_ALLOC
            continue
        if s["type"] not in (STT_FUNC, STT_OBJECT, STT_NOTYPE):
            continue
        candidates.setdefault(s["value"], []).append(s)
    text = elf.section(".text")
    bss_sym = None
    bss = elf.section(".bss")
    if bss is not None:
        for s in syms:
            if s["type"] == STT_SECTION and s["shndx"] == bss["index"]:
                bss_sym = s
                break
    converted = 0
    unknown = []
    for sec, entries in elf.rela_sections():
        if sec["name"] not in POINTER_RELA and sec["name"] not in TEXT_RELA:
            continue
        for e in entries:
            if e["type"] != R_AARCH64_NONE or e["sym"] != 0:
                continue
            if e["addend"] == 0:
                # A handful of code refs target .bss+0; only handle them in
                # .rela.text when a .bss section symbol is available.
                if sec["name"] not in TEXT_RELA or bss_sym is None:
                    continue
                target = bss_sym
            else:
                cand = candidates.get(e["addend"], [])
                if not cand:
                    unknown.append((sec["name"], e["r_offset"], e["addend"], "no-symbol"))
                    continue
                # Prefer a symbol in the relocation target section / function for text.
                target = None
                if sec["name"] in TEXT_RELA and text is not None:
                    for s in cand:
                        if s["shndx"] == text["index"]:
                            target = s
                            break
                if target is None:
                    target = cand[0]
            if sec["name"] in TEXT_RELA:
                # r_offset in .rela.text is relative to .text (ET_REL).
                insn = struct.unpack_from("<I", elf.data, text["offset"] + e["r_offset"])[0]
                rtype = decode_text_reloc_type(insn)
                if rtype is None:
                    unknown.append((sec["name"], e["r_offset"], e["addend"], f"insn-{insn:08x}"))
                    continue
            else:
                rtype = R_AARCH64_ABS64
            if rtype == R_AARCH64_ADR_PREL_PG_HI21 and (target["value"] & 0xfff) != 0:
                # ADRP targets a page; symbol may point inside page; still use symbol+0 and let loader page-align.
                pass
            r_info = (target["index"] << 32) | rtype
            struct.pack_into("<QQq", elf.data, e["offset"], e["r_offset"], r_info, 0)
            converted += 1
    print(f"NONE relocations converted: {converted}; unknown: {len(unknown)}")
    if unknown:
        print("unknown samples:", unknown[:15])
    return converted, len(unknown)


def main():
    if len(sys.argv) < 3:
        print(f"usage: {sys.argv[0]} <input.ko> <output.ko>")
        return 2
    src, dst = sys.argv[1:3]
    elf = ELF(src)
    fix_blank_section_symbols(elf)
    converted, unknown = fix_none_relocations(elf)
    if unknown:
        print("refusing to write with unresolved relocations", file=sys.stderr)
        return 1
    elf.write(dst)
    print("wrote", dst)
    return 0


if __name__ == "__main__":
    sys.exit(main())
