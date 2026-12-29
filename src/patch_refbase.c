/*
 * patch_refbase.c — Surgical RefBase::~RefBase() CallStack::logStack() bypass
 * for userdebug ROMs (e.g. LineageOS 24.0) where ANDROID_UTILS_CALLSTACK_ENABLED=1
 * causes 4.5-7.5s mode-switch stalls when Xiaomi libmialgoengine.so destroys
 * MiaNode pools.
 *
 * Exit codes:
 *   0  = Patched copy written to <out_libutils.so>
 *   10 = libutils.so has CallStack disabled (not needed, nothing written)
 *   1  = Pattern not found or I/O error (safe skip, nothing written)
 */

#include <elf.h>
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define SYM_REFBASE_D2   "_ZN7android7RefBaseD2Ev"
#define SYM_CALLSTACK_LOG "_ZN7android9CallStack16logStackInternalEPKcPKS0_19android_LogPriority"

static uint8_t *read_file(const char *path, size_t *out_sz) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return NULL;
    struct stat st;
    if (fstat(fd, &st) != 0 || st.st_size < (off_t)sizeof(Elf64_Ehdr)) {
        close(fd);
        return NULL;
    }
    size_t sz = (size_t)st.st_size;
    uint8_t *buf = malloc(sz);
    if (!buf) { close(fd); return NULL; }
    size_t off = 0;
    while (off < sz) {
        ssize_t n = read(fd, buf + off, sz - off);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            free(buf);
            close(fd);
            return NULL;
        }
        off += (size_t)n;
    }
    close(fd);
    *out_sz = sz;
    return buf;
}

static bool write_file(const char *path, const uint8_t *buf, size_t sz) {
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) {
        fprintf(stderr, "ERROR: open(%s): %s\n", path, strerror(errno));
        return false;
    }
    size_t off = 0;
    while (off < sz) {
        ssize_t n = write(fd, buf + off, sz - off);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            fprintf(stderr, "ERROR: write(%s): %s\n", path, strerror(errno));
            close(fd);
            unlink(path);
            return false;
        }
        off += (size_t)n;
    }
    close(fd);
    return true;
}

static uint32_t rd32(const uint8_t *buf, size_t off) {
    uint32_t v;
    memcpy(&v, buf + off, 4);
    return v;
}

int main(int argc, char **argv) {
    if (argc != 3) {
        fprintf(stderr, "Usage: %s <in_libutils.so> <out_libutils.so>\n", argv[0]);
        return 2;
    }
    const char *in_path = argv[1];
    const char *out_path = argv[2];

    size_t sz = 0;
    uint8_t *buf = read_file(in_path, &sz);
    if (!buf) {
        fprintf(stderr, "ERROR: cannot read %s\n", in_path);
        return 1;
    }

    const Elf64_Ehdr *eh = (const Elf64_Ehdr *)buf;
    if (memcmp(eh->e_ident, ELFMAG, SELFMAG) != 0 || eh->e_ident[EI_CLASS] != ELFCLASS64 ||
        eh->e_machine != EM_AARCH64 || eh->e_shentsize != sizeof(Elf64_Shdr) ||
        eh->e_shoff + (size_t)eh->e_shnum * sizeof(Elf64_Shdr) > sz) {
        fprintf(stderr, "ERROR: invalid ELF64 AArch64 %s\n", in_path);
        free(buf);
        return 1;
    }

    const Elf64_Shdr *sh = (const Elf64_Shdr *)(buf + eh->e_shoff);
    const Elf64_Shdr *dynsym_sh = NULL;
    for (uint16_t i = 0; i < eh->e_shnum; i++) {
        if (sh[i].sh_type == SHT_DYNSYM) { dynsym_sh = &sh[i]; break; }
    }
    if (!dynsym_sh || dynsym_sh->sh_link >= eh->e_shnum ||
        dynsym_sh->sh_offset + dynsym_sh->sh_size > sz ||
        dynsym_sh->sh_entsize != sizeof(Elf64_Sym)) {
        free(buf);
        return 1;
    }
    const Elf64_Shdr *dynstr_sh = &sh[dynsym_sh->sh_link];
    const Elf64_Sym *syms = (const Elf64_Sym *)(buf + dynsym_sh->sh_offset);
    size_t sym_cnt = dynsym_sh->sh_size / sizeof(Elf64_Sym);
    const char *dynstr = (const char *)(buf + dynstr_sh->sh_offset);
    size_t dynstr_sz = dynstr_sh->sh_size;

    bool has_callstack = false;
    uint64_t d2_va = 0, d2_sz = 0;
    uint16_t d2_shndx = 0;
    for (size_t i = 0; i < sym_cnt; i++) {
        if (syms[i].st_name >= dynstr_sz) continue;
        const char *name = dynstr + syms[i].st_name;
        if (strcmp(name, SYM_CALLSTACK_LOG) == 0)
            has_callstack = true;
        else if (strcmp(name, SYM_REFBASE_D2) == 0) {
            d2_va = syms[i].st_value;
            d2_sz = syms[i].st_size;
            d2_shndx = syms[i].st_shndx;
        }
    }

    if (!has_callstack) {
        printf("libutils.so has CallStack disabled — no patch needed\n");
        free(buf);
        return 10;
    }
    if (d2_va == 0 || d2_sz < 0x40 || d2_shndx == 0 || d2_shndx >= eh->e_shnum) {
        fprintf(stderr, "ERROR: %s not found in %s\n", SYM_REFBASE_D2, in_path);
        free(buf);
        return 1;
    }

    const Elf64_Shdr *txt = &sh[d2_shndx];
    size_t d2_off = (size_t)(txt->sh_offset + (d2_va - txt->sh_addr));
    if (d2_off + d2_sz > sz) { free(buf); return 1; }

    /*
     * Search RefBase::~RefBase() for:
     *   mov wR, #0x10000000     (0x52a20000 | R)
     *   str x0, [sp, #imm]      ((w & 0xffc003ff) == 0xf90003e0)
     *   cmp wA, wR              ((w & 0xffe0fc1f) == 0x6b00001f, Rm == R)
     *   b.ne <fatal_label>      ((w & 0xff00001f) == 0x54000001)
     *   <slow ALOGW + CallStack unwind block>
     * followed within RefBaseD2Ev by:
     *   ldr x0, [sp, #imm]      (matching imm: (w == (str_insn | 0x00400000)))
     *   b <epilogue_mRefs_null> ((w & 0xfc000000) == 0x14000000, target < d2_off + d2_sz)
     */
    size_t patch_off = 0, target_off = 0;
    for (size_t p = d2_off; p + 24 <= d2_off + d2_sz; p += 4) {
        uint32_t w0 = rd32(buf, p);
        uint32_t w1 = rd32(buf, p + 4);
        uint32_t w2 = rd32(buf, p + 8);
        uint32_t w3 = rd32(buf, p + 12);
        if ((w0 & 0xffffffe0U) != 0x52a20000U) continue;
        uint32_t reg_r = w0 & 0x1fU;
        if ((w1 & 0xffc003ffU) != 0xf90003e0U) continue;
        if ((w2 & 0xffe0fc1fU) != 0x6b00001fU) continue;
        if (((w2 >> 16) & 0x1fU) != reg_r) continue;
        if ((w3 & 0xff00001fU) != 0x54000001U) continue;

        uint32_t match_ldr = w1 | 0x00400000U;
        for (size_t q = p + 0x40; q + 8 <= d2_off + d2_sz; q += 4) {
            if (rd32(buf, q) == match_ldr) {
                uint32_t wb = rd32(buf, q + 4);
                if ((wb & 0xfc000000U) == 0x14000000U) {
                    int32_t imm26 = (int32_t)(wb << 6) >> 6;
                    int64_t b_tgt = (int64_t)(q + 4) + (int64_t)imm26 * 4;
                    if (b_tgt >= (int64_t)d2_off && b_tgt < (int64_t)(p)) {
                        patch_off = p + 16;
                        target_off = q;
                        break;
                    }
                }
            }
        }
        if (patch_off) break;
    }

    if (!patch_off || !target_off || target_off <= patch_off) {
        fprintf(stderr, "ERROR: RefBase::D2Ev CallStack block pattern not matched in %s\n", in_path);
        free(buf);
        return 1;
    }

    int64_t delta_words = (int64_t)(target_off - patch_off) / 4;
    if (delta_words < -(1 << 25) || delta_words >= (1 << 25)) {
        free(buf);
        return 1;
    }
    uint32_t old_insn = rd32(buf, patch_off);
    uint32_t new_insn = 0x14000000U | ((uint32_t)delta_words & 0x03ffffffU);
    memcpy(buf + patch_off, &new_insn, 4);

    if (!write_file(out_path, buf, sz)) {
        free(buf);
        return 1;
    }
    printf("PATCH %s @ 0x%zx: b 0x%zx (0x%08x -> 0x%08x) [skipped RefBase CallStack]\n",
           out_path, patch_off, target_off, old_insn, new_insn);
    free(buf);
    return 0;
}
