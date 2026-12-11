#ifndef OPLUS_WARNING_H
#define OPLUS_WARNING_H
#include <stdint.h>
#include <stdbool.h>
int32_t find_warning_offset(char* buffer, int32_t size, uint64_t load_base);
bool patch_warning(char* buffer, int32_t size, int32_t global_var_offset);
#endif
