/*
 * patch_vtable.c — Dynamic Android Surface::connect vtable slot patcher
 * for Xiaomi camellia MIUI 14 Camera JNI libraries.
 *
 * Inspects target ROM's /system/lib64/libgui.so (.dynsym, .dynstr,
 * SHT_ANDROID_RELA (APS2), SHT_RELA) to locate:
 *   1) _ZN7android7Surface7connectEiRKNS_2spINS_17IProducerListenerEEEb
 *      (original Android 13 ABI -> keeps/restores 0x158 / 0x158 / 0x150)
 *   2) _ZN7android7Surface7connectEi
 *      (Android 14–17+ -> computes exact vptr offset and patches all 3
 *       `ldr x8, [x8, #imm]` sites)
 *
 * Verified against VoltageOS 17 (cp2a) libgui.so -> offset 0xb8 (0xf9405d08).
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

#ifndef SHT_ANDROID_RELA
#define SHT_ANDROID_RELA 0x60000002U
#endif
#ifndef R_AARCH64_ABS64
#define R_AARCH64_ABS64 257U
#endif
#ifndef R_AARCH64_RELATIVE
#define R_AARCH64_RELATIVE 1027U
#endif

#define SYM_SURFACE_VTABLE "_ZTVN7android7SurfaceE"
#define SYM_CONNECT_INT    "_ZN7android7Surface7connectEi"
#define SYM_CONNECT_A13    "_ZN7android7Surface7connectEiRKNS_2spINS_17IProducerListenerEEEb"
#define SYM_CONNECT_A13_ALT "_ZN7android7Surface7connectEiRKNS_2spINS_17IProducerListenerEEE"

#define LDR_X8_X8_MASK 0xffc003ffU
#define LDR_X8_X8_BASE 0xf9400108U /* ldr x8, [x8, #imm] */

/* APS2 relocation group flags */
#define RELOCATION_GROUPED_BY_INFO_FLAG   1
#define RELOCATION_GROUPED_BY_OFFSET_DELTA_FLAG 2
#define RELOCATION_GROUPED_BY_ADDEND_FLAG 4
#define RELOCATION_GROUP_HAS_ADDEND_FLAG  8

struct patch_target {
    const char *filename;
    uint64_t file_offset;
    uint32_t a13_offset;
};

static const struct patch_target TARGETS[] = {
    { "libcamera_algoup_jni.xiaomi.so",       0x6278, 0x158 },
    { "libcamera_mianode_jni.xiaomi.so",      0xf878, 0x158 },
    { "libcamera_ispinterface_jni.xiaomi.so", 0xafac, 0x150 },
};

static uint8_t *read_entire_file(const char *path, size_t *out_size) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) {
        fprintf(stderr, "ERROR: open(%s): %s\n", path, strerror(errno));
        return NULL;
    }
    struct stat st;
    if (fstat(fd, &st) != 0 || st.st_size < (off_t)sizeof(Elf64_Ehdr)) {
        fprintf(stderr, "ERROR: invalid file size for %s\n", path);
        close(fd);
        return NULL;
    }
    size_t sz = (size_t)st.st_size;
    uint8_t *buf = malloc(sz);
    if (!buf) {
        fprintf(stderr, "ERROR: malloc(%zu) failed\n", sz);
        close(fd);
        return NULL;
    }
    size_t off = 0;
    while (off < sz) {
        ssize_t n = read(fd, buf + off, sz - off);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            fprintf(stderr, "ERROR: read(%s) failed\n", path);
            free(buf);
            close(fd);
            return NULL;
        }
        off += (size_t)n;
    }
    close(fd);
    *out_size = sz;
    return buf;
}

static bool read_uleb128(const uint8_t **p, const uint8_t *end, uint64_t *out) {
    uint64_t result = 0;
    unsigned shift = 0;
    while (*p < end) {
        uint8_t b = *(*p)++;
        if (shift >= 64) return false;
        result |= (uint64_t)(b & 0x7fU) << shift;
        if ((b & 0x80U) == 0) {
            *out = result;
            return true;
        }
        shift += 7;
    }
    return false;
}

static bool read_sleb128(const uint8_t **p, const uint8_t *end, int64_t *out) {
    int64_t result = 0;
    unsigned shift = 0;
    uint8_t b = 0;
    while (*p < end) {
        b = *(*p)++;
        if (shift >= 64) return false;
        result |= (int64_t)(b & 0x7fU) << shift;
        shift += 7;
        if ((b & 0x80U) == 0) {
            if (shift < 64 && (b & 0x40U))
                result |= -(1LL << shift);
            *out = result;
            return true;
        }
    }
    return false;
}

struct search_ctx {
    uint64_t ztv_start;
    uint64_t ztv_end;
    const Elf64_Sym *syms;
    size_t sym_count;
    const char *dynstr;
    size_t dynstr_size;
    uint64_t conn_int_val;
    int64_t off_connect_int;
    int64_t off_connect_a13;
    int64_t off_connect_a13_alt;
};

static void check_reloc(struct search_ctx *ctx, uint64_t r_offset, uint64_t r_info, int64_t r_addend) {
    if (r_offset < ctx->ztv_start + 0x10 || r_offset >= ctx->ztv_end)
        return;
    uint32_t r_type = (uint32_t)(r_info & 0xffffffffU);
    uint32_t r_sym = (uint32_t)(r_info >> 32);
    int64_t vptr_off = (int64_t)(r_offset - (ctx->ztv_start + 0x10));

    if (r_type == R_AARCH64_ABS64 && r_sym < ctx->sym_count && r_addend == 0) {
        uint32_t name_off = ctx->syms[r_sym].st_name;
        if (name_off < ctx->dynstr_size) {
            const char *name = ctx->dynstr + name_off;
            if (strcmp(name, SYM_CONNECT_INT) == 0 && ctx->off_connect_int < 0)
                ctx->off_connect_int = vptr_off;
            else if (strcmp(name, SYM_CONNECT_A13) == 0 && ctx->off_connect_a13 < 0)
                ctx->off_connect_a13 = vptr_off;
            else if (strcmp(name, SYM_CONNECT_A13_ALT) == 0 && ctx->off_connect_a13_alt < 0)
                ctx->off_connect_a13_alt = vptr_off;
        }
    } else if (r_type == R_AARCH64_RELATIVE && ctx->conn_int_val != 0 &&
               (uint64_t)r_addend == ctx->conn_int_val && ctx->off_connect_int < 0) {
        ctx->off_connect_int = vptr_off;
    }
}

static bool scan_aps2_rela(struct search_ctx *ctx, const uint8_t *sec, size_t sec_sz) {
    if (sec_sz < 4 || memcmp(sec, "APS2", 4) != 0)
        return false;
    const uint8_t *p = sec + 4;
    const uint8_t *end = sec + sec_sz;
    uint64_t num_relocs = 0;
    int64_t offset = 0;
    if (!read_uleb128(&p, end, &num_relocs)) return false;
    if (!read_sleb128(&p, end, &offset)) return false;

    int64_t addend = 0;
    uint64_t processed = 0;
    while (processed < num_relocs) {
        uint64_t group_size = 0, group_flags = 0;
        if (!read_uleb128(&p, end, &group_size)) return false;
        if (!read_uleb128(&p, end, &group_flags)) return false;

        int64_t group_off_delta = 0;
        uint64_t group_info = 0;
        if (group_flags & RELOCATION_GROUPED_BY_OFFSET_DELTA_FLAG) {
            if (!read_sleb128(&p, end, &group_off_delta)) return false;
        }
        if (group_flags & RELOCATION_GROUPED_BY_INFO_FLAG) {
            if (!read_uleb128(&p, end, &group_info)) return false;
        }
        if ((group_flags & RELOCATION_GROUP_HAS_ADDEND_FLAG) &&
            (group_flags & RELOCATION_GROUPED_BY_ADDEND_FLAG)) {
            int64_t d = 0;
            if (!read_sleb128(&p, end, &d)) return false;
            addend += d;
        } else if (!(group_flags & RELOCATION_GROUP_HAS_ADDEND_FLAG)) {
            addend = 0;
        }

        for (uint64_t i = 0; i < group_size; i++) {
            uint64_t r_info = group_info;
            if (group_flags & RELOCATION_GROUPED_BY_OFFSET_DELTA_FLAG) {
                offset += group_off_delta;
            } else {
                int64_t d = 0;
                if (!read_sleb128(&p, end, &d)) return false;
                offset += d;
            }
            if (!(group_flags & RELOCATION_GROUPED_BY_INFO_FLAG)) {
                if (!read_uleb128(&p, end, &r_info)) return false;
            }
            if ((group_flags & RELOCATION_GROUP_HAS_ADDEND_FLAG) &&
                !(group_flags & RELOCATION_GROUPED_BY_ADDEND_FLAG)) {
                int64_t d = 0;
                if (!read_sleb128(&p, end, &d)) return false;
                addend += d;
            }
            check_reloc(ctx, (uint64_t)offset, r_info, addend);
        }
        processed += group_size;
    }
    return true;
}

static bool patch_jni_file(const char *path, uint64_t file_offset, uint32_t new_vptr_off) {
    if ((new_vptr_off & 7U) != 0 || new_vptr_off >= 0x8000U) {
        fprintf(stderr, "ERROR: invalid vtable offset 0x%x\n", new_vptr_off);
        return false;
    }
    uint32_t new_insn = LDR_X8_X8_BASE | ((new_vptr_off >> 3) << 10);

    int fd = open(path, O_RDWR);
    if (fd < 0) {
        fprintf(stderr, "ERROR: open(%s): %s\n", path, strerror(errno));
        return false;
    }
    uint32_t old_insn = 0;
    if (pread(fd, &old_insn, 4, (off_t)file_offset) != 4) {
        fprintf(stderr, "ERROR: pread(%s@0x%" PRIx64 "): %s\n", path, file_offset, strerror(errno));
        close(fd);
        return false;
    }
    if ((old_insn & LDR_X8_X8_MASK) != LDR_X8_X8_BASE) {
        fprintf(stderr, "ERROR: unexpected insn 0x%08x at %s@0x%" PRIx64 " (expected ldr x8, [x8, #imm])\n",
                old_insn, path, file_offset);
        close(fd);
        return false;
    }
    uint32_t old_vptr_off = ((old_insn >> 10) & 0xfffU) << 3;
    if (old_insn == new_insn) {
        printf("  OK   %s @ 0x%" PRIx64 ": already +0x%x (0x%08x)\n",
               path, file_offset, new_vptr_off, new_insn);
        close(fd);
        return true;
    }
    if (pwrite(fd, &new_insn, 4, (off_t)file_offset) != 4) {
        fprintf(stderr, "ERROR: pwrite(%s@0x%" PRIx64 "): %s\n", path, file_offset, strerror(errno));
        close(fd);
        return false;
    }
    close(fd);
    printf("  PATCH %s @ 0x%" PRIx64 ": +0x%x -> +0x%x (0x%08x -> 0x%08x)\n",
           path, file_offset, old_vptr_off, new_vptr_off, old_insn, new_insn);
    return true;
}

int main(int argc, char **argv) {
    if (argc < 2 || argc > 3) {
        fprintf(stderr, "Usage: %s <libgui.so> [lib64_dir_to_patch]\n", argv[0]);
        return 2;
    }
    const char *libgui_path = argv[1];
    const char *lib_dir = (argc == 3) ? argv[2] : NULL;

    size_t sz = 0;
    uint8_t *buf = read_entire_file(libgui_path, &sz);
    if (!buf) return 1;

    const Elf64_Ehdr *eh = (const Elf64_Ehdr *)buf;
    if (memcmp(eh->e_ident, ELFMAG, SELFMAG) != 0 || eh->e_ident[EI_CLASS] != ELFCLASS64 ||
        eh->e_machine != EM_AARCH64) {
        fprintf(stderr, "ERROR: %s is not an AArch64 ELF64 binary\n", libgui_path);
        free(buf);
        return 1;
    }
    if (eh->e_shoff == 0 || eh->e_shentsize != sizeof(Elf64_Shdr) ||
        eh->e_shoff + (size_t)eh->e_shnum * sizeof(Elf64_Shdr) > sz) {
        fprintf(stderr, "ERROR: invalid section headers in %s\n", libgui_path);
        free(buf);
        return 1;
    }

    const Elf64_Shdr *sh = (const Elf64_Shdr *)(buf + eh->e_shoff);
    const Elf64_Shdr *dynsym_sh = NULL;
    for (uint16_t i = 0; i < eh->e_shnum; i++) {
        if (sh[i].sh_type == SHT_DYNSYM) {
            dynsym_sh = &sh[i];
            break;
        }
    }
    if (!dynsym_sh || dynsym_sh->sh_link >= eh->e_shnum ||
        dynsym_sh->sh_offset + dynsym_sh->sh_size > sz ||
        dynsym_sh->sh_entsize != sizeof(Elf64_Sym)) {
        fprintf(stderr, "ERROR: missing/invalid .dynsym in %s\n", libgui_path);
        free(buf);
        return 1;
    }
    const Elf64_Shdr *dynstr_sh = &sh[dynsym_sh->sh_link];
    if (dynstr_sh->sh_offset + dynstr_sh->sh_size > sz) {
        fprintf(stderr, "ERROR: invalid .dynstr in %s\n", libgui_path);
        free(buf);
        return 1;
    }

    struct search_ctx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.syms = (const Elf64_Sym *)(buf + dynsym_sh->sh_offset);
    ctx.sym_count = dynsym_sh->sh_size / sizeof(Elf64_Sym);
    ctx.dynstr = (const char *)(buf + dynstr_sh->sh_offset);
    ctx.dynstr_size = dynstr_sh->sh_size;
    ctx.off_connect_int = -1;
    ctx.off_connect_a13 = -1;
    ctx.off_connect_a13_alt = -1;

    uint64_t ztv_val = 0, ztv_sz = 0;
    for (size_t i = 0; i < ctx.sym_count; i++) {
        uint32_t no = ctx.syms[i].st_name;
        if (no >= ctx.dynstr_size) continue;
        const char *name = ctx.dynstr + no;
        if (strcmp(name, SYM_SURFACE_VTABLE) == 0) {
            ztv_val = ctx.syms[i].st_value;
            ztv_sz = ctx.syms[i].st_size;
        } else if (strcmp(name, SYM_CONNECT_INT) == 0) {
            ctx.conn_int_val = ctx.syms[i].st_value;
        }
    }
    if (ztv_val == 0 || ztv_sz < 0x20) {
        fprintf(stderr, "ERROR: %s not found in %s\n", SYM_SURFACE_VTABLE, libgui_path);
        free(buf);
        return 1;
    }
    ctx.ztv_start = ztv_val;
    ctx.ztv_end = ztv_val + ztv_sz;

    for (uint16_t i = 0; i < eh->e_shnum; i++) {
        if (sh[i].sh_offset + sh[i].sh_size > sz) continue;
        if (sh[i].sh_type == SHT_ANDROID_RELA) {
            scan_aps2_rela(&ctx, buf + sh[i].sh_offset, sh[i].sh_size);
        } else if (sh[i].sh_type == SHT_RELA && sh[i].sh_entsize == sizeof(Elf64_Rela)) {
            const Elf64_Rela *relas = (const Elf64_Rela *)(buf + sh[i].sh_offset);
            size_t cnt = sh[i].sh_size / sizeof(Elf64_Rela);
            for (size_t j = 0; j < cnt; j++)
                check_reloc(&ctx, relas[j].r_offset, relas[j].r_info, relas[j].r_addend);
        }
    }
    free(buf);

    printf("libgui Surface vtable: 0x%" PRIx64 " (size %" PRIu64 ")\n", ztv_val, ztv_sz);
    printf("  connect(int)                       : ");
    if (ctx.off_connect_int >= 0) printf("vptr + 0x%" PRIx64 "\n", (uint64_t)ctx.off_connect_int);
    else printf("NOT FOUND\n");
    printf("  connect(int, IProducerListener, b) : ");
    if (ctx.off_connect_a13 >= 0) printf("vptr + 0x%" PRIx64 "\n", (uint64_t)ctx.off_connect_a13);
    else printf("NOT FOUND\n");
    printf("  connect(int, IProducerListener)    : ");
    if (ctx.off_connect_a13_alt >= 0) printf("vptr + 0x%" PRIx64 "\n", (uint64_t)ctx.off_connect_a13_alt);
    else printf("NOT FOUND\n");

    bool use_a13_native = (ctx.off_connect_a13 == 0x158 && ctx.off_connect_a13_alt == 0x150);
    if (!use_a13_native && ctx.off_connect_int < 0) {
        fprintf(stderr, "ERROR: could not resolve Surface::connect vtable slot in %s\n", libgui_path);
        return 1;
    }

    if (use_a13_native)
        printf("MODE: Native Android 13 IProducerListener ABI detected (0x158 / 0x150)\n");
    else
        printf("MODE: Android 14+ fallback -> Surface::connect(int) at vptr + 0x%" PRIx64 "\n",
               (uint64_t)ctx.off_connect_int);

    if (!lib_dir) return 0;

    for (size_t i = 0; i < sizeof(TARGETS) / sizeof(TARGETS[0]); i++) {
        char path[512];
        snprintf(path, sizeof(path), "%s/%s", lib_dir, TARGETS[i].filename);
        uint32_t off = use_a13_native ? TARGETS[i].a13_offset : (uint32_t)ctx.off_connect_int;
        if (!patch_jni_file(path, TARGETS[i].file_offset, off))
            return 1;
    }
    return 0;
}
