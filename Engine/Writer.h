// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct NWWriter NWWriter;
typedef struct NWClaim NWClaim;
enum {
    NW_OK, NW_FORMAT, NW_UNSAFE, NW_SPACE, NW_CONFLICT, NW_INVALID, NW_IO
};

// The caller owns fd and keeps the device exclusively claimed until close.
int nw_begin(int fd, uint64_t byteCount, uint64_t entries, NWWriter **out);
int nw_create(NWWriter *writer, uint64_t parent, const char *name, bool directory, uint64_t *id);
int nw_write(NWWriter *writer, const void *data, size_t size);
int nw_finish_file(NWWriter *writer);
int nw_end(NWWriter *writer);

uint64_t nw_identity(const char *bsd);
NWClaim *nw_claim(const char *bsd, uint64_t identity);
int nw_open(NWClaim *claim, bool allowPrompt);
void nw_release(NWClaim *claim);
bool nw_read_only_ntfs(const char *path);

// Finder integration. A zero serial means that this disk cannot be remembered.
uint64_t nw_volume_serial(const char *bsd, uint64_t identity);
bool nw_finder_mounted(const char *path);
bool nw_eject_finder(const char *path);
