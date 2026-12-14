// SPDX-License-Identifier: GPL-2.0-or-later
#include "Writer.h"
#include "config.h"
#include <assert.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <ntfs-3g/volume.h>

// Write fixtures only to fresh temporary files. No device arguments.
static int image(FILE *template) {
    FILE *temp = tmpfile();
    assert(temp);
    if (template) {
        rewind(template);
        unsigned char buffer[65536];
        size_t size;
        while ((size = fread(buffer, 1, sizeof(buffer), template)))
            assert(fwrite(buffer, 1, size, temp) == size);
        assert(feof(template) && !fflush(temp));
    } else {
        assert(!ftruncate(fileno(temp), 1 << 20));
    }
    int fd = dup(fileno(temp));
    assert(fd >= 0 && !fclose(temp));
    return fd;
}

static void expect(int fd, uint64_t bytes, int reason) {
    struct stat metadata;
    assert(!fstat(fd, &metadata));
    size_t length = metadata.st_size;
    unsigned char *saved = malloc(length);
    assert(saved && pread(fd, saved, length, 0) == (ssize_t)length);
    NWWriter *writer = NULL;
    int status = nw_begin(fd, bytes, 1, &writer);
    assert(status == reason && !writer);
    assert(!fstat(fd, &metadata) && metadata.st_size == (off_t)length);
    unsigned char part[65536];
    for (size_t at = 0; at < length; at += sizeof(part)) {
        assert(pread(fd, part, sizeof(part), at) == sizeof(part));
        assert(!memcmp(saved + at, part, sizeof(part)));
    }
    free(saved);
    close(fd);
}

int main(void) {
    FILE *template = fopen(".build/template-en.img", "rb");
    assert(template);
    expect(image(NULL), 1, NW_FORMAT);
    expect(image(template), 1ULL << 32, NW_SPACE);
    int fd = image(template);
    NWWriter *writer = NULL;
    assert(nw_begin(fd, 4096, 1, &writer) == NW_OK);
    uint64_t id;
    assert(nw_create(writer, 0, "hiberfil.sys", false, &id) == NW_OK);
    const char header[4096] = "HIBR";
    assert(nw_write(writer, header, sizeof(header)) == NW_OK);
    assert(nw_end(writer) == NW_OK);
    expect(fd, 1, NW_UNSAFE);

    char path[] = ".build/dirty.XXXXXX";
    fd = mkstemp(path);
    assert(fd >= 0);
    rewind(template);
    unsigned char buffer[65536];
    size_t count;
    while ((count = fread(buffer, 1, sizeof(buffer), template)))
        assert(write(fd, buffer, count) == (ssize_t)count);
    assert(feof(template));
    ntfs_volume *volume = ntfs_mount(path, NTFS_MNT_NONE);
    assert(!unlink(path));
    assert(volume);
    assert(!ntfs_volume_write_flags(volume, volume->flags | VOLUME_IS_DIRTY));
    assert(!ntfs_umount(volume, FALSE));
    expect(fd, 1, NW_UNSAFE);
    fclose(template);
    puts("PASS — invalid format, insufficient space, hibernation and dirty volume refused without mutation.");
}
