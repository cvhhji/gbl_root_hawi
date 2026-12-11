#ifndef OPLUS_FASTBOOT_H
#define OPLUS_FASTBOOT_H
#include <stdint.h>
#include <stdbool.h>
int32_t find_fastbootcheck_offset(char* buffer, int32_t size);
bool patch_fastboot(char* buffer, int32_t size, int32_t global_var_offset);
#endif
