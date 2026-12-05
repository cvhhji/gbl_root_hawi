#ifndef HAWI_SHA384_H
#define HAWI_SHA384_H
#include <stddef.h>
#include <stdint.h>
void hawi_sha384(const uint8_t *data, size_t size, uint8_t digest[48]);
#endif
