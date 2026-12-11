#include "patchs/oplus/forceenablefastboot.h"
#include "arm64_inst/utils.h"
int32_t find_fastbootcheck_offset(char* buffer, int32_t size) {
    int32_t found = -1;
    if (size < 12) return found;
    for (int32_t i = 0; i <= size - 12; i += 4) {
        int64_t off0 = calc_adrl_file_offset(buffer, i+4, 0);
        if (off0 < 0) continue;
        if (!str_at(buffer, size, off0, "fastboot_unlock_verify error and reboot.")) continue;
        if (found != -1) return -2;
        found = i;
    }
    return found;
}

bool patch_fastbootcheck(char* buffer, int32_t size, int32_t global_var_offset) {
    int32_t offset = find_fastbootcheck_offset(buffer, size);
    if (offset < 0) return false;
    DecodedInst d = decode_at(buffer, offset);
    if (d.type != INST_CBZ_W && d.type != INST_CBZ_X) return false;
    write_instr(buffer, offset, change_to_b(d.raw));
    printf("Patched fastboot warning jump at 0x%X to always jump, fastboot always enabled\n", offset);
    return true;
}

bool patch_fastboot(char* buffer, int32_t size, int32_t global_var_offset) {
    if (!patch_fastbootcheck(buffer, size, global_var_offset)) {
        printf("OPlus Warning: patch_fastbootcheck failed\n");
        return false;
    }
    return true;
}
