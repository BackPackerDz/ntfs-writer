// SPDX-License-Identifier: GPL-2.0-or-later
#include "Writer.h"
#include "config.h"
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <ntfs-3g/attrib.h>
#include <ntfs-3g/device.h>
#include <ntfs-3g/dir.h>
#include <ntfs-3g/inode.h>
#include <ntfs-3g/unistr.h>
#include <ntfs-3g/volume.h>

struct NWWriter {
    int fd;
    struct ntfs_device_operations ops;
    ntfs_volume *volume;
    ntfs_inode *file;
    ntfs_attr *stream;
    s64 position;
};

// Keep one authorized descriptor across both passes. The pinned Unix backend
// uses a pointer to an int for d_private. We own its lifecycle, including sync.
static int adopt(struct ntfs_device *dev, int flags) {
    struct stat st;
    if (fstat(*(int *)dev->d_private, &st)) return -1;
    if (S_ISBLK(st.st_mode)) NDevSetBlock(dev);
    if ((flags & O_ACCMODE) == O_RDONLY) NDevSetReadOnly(dev);
    NDevSetOpen(dev);
    return 0;
}

static int flush(struct ntfs_device *dev) {
    int result = NDevDirty(dev) ? dev->d_ops->sync(dev) : 0;
    NDevClearOpen(dev);
    return result;
}

static ntfs_volume *load(NWWriter *w, ntfs_mount_flags flags) {
    struct ntfs_device *dev = ntfs_device_alloc("NTFS Writer", 0, &w->ops, &w->fd);
    if (!dev) return NULL;
    ntfs_volume *volume = ntfs_device_mount(dev, flags);
    if (!volume) ntfs_device_free(dev);
    return volume;
}

int nw_begin(int fd, uint64_t byteCount, uint64_t entries, NWWriter **out) {
    *out = NULL;
    NWWriter *w = calloc(1, sizeof(*w));
    if (!w) return NW_IO;
    ntfs_set_char_encoding("UTF-8");
    w->fd = fd;
    w->ops = ntfs_device_default_io_ops;
    w->ops.open = adopt;
    w->ops.close = flush;
    int result = NW_FORMAT;
    ntfs_volume *v = load(w, NTFS_MNT_RDONLY);
    if (!v) goto fail;
    // No force, automatic repairs, Fast Startup bypass, or journal replay.
    const le16 pending = VOLUME_IS_DIRTY | VOLUME_RESIZE_LOG_FILE | VOLUME_UPGRADE_ON_MOUNT |
        VOLUME_DELETE_USN_UNDERWAY | VOLUME_REPAIR_OBJECT_ID | VOLUME_CHKDSK_UNDERWAY;
    if ((v->flags & pending) || ntfs_set_ignore_case(v) || ntfs_volume_check_hiberfile(v, 0) != 0)
        result = NW_UNSAFE;
    else if (ntfs_volume_get_free_space(v) || !v->cluster_size)
        result = NW_IO;
    else {
        uint64_t available = (uint64_t)v->free_clusters * v->cluster_size;
        // Leave space for rounding, new MFT records and directory indexes.
        uint64_t reserve = (uint64_t)v->cluster_size + 4096;
        result = byteCount > available || entries > (available - byteCount) / reserve
            ? NW_SPACE : NW_OK;
    }
    if (ntfs_umount(v, FALSE)) result = NW_IO;
    if (result != NW_OK) goto fail;
    result = NW_UNSAFE;
    w->volume = load(w, NTFS_MNT_NONE);
    if (!w->volume) goto fail;
    if (NVolReadOnly(w->volume) || ntfs_set_ignore_case(w->volume)) {
        ntfs_umount(w->volume, FALSE);
        goto fail;
    }
    *out = w;
    return NW_OK;
fail:
    free(w);
    return result;
}

static int failure(void) {
    switch (errno) {
        case ENOSPC: return NW_SPACE;
        case EEXIST: return NW_CONFLICT;
        case EINVAL: return NW_INVALID;
        default: return NW_IO;
    }
}

int nw_create(NWWriter *w, uint64_t parent, const char *name, bool directory, uint64_t *id) {
    if (w->file || !*name || strchr(name, '/') || !strcmp(name,".") || !strcmp(name,".."))
        return NW_INVALID;
    ntfschar *unicode = NULL;
    int len = ntfs_mbstoucs(name, &unicode);
    int result = NW_INVALID;
    if (len < 1 || len > 255 || ntfs_forbidden_names(w->volume, unicode, len, TRUE))
        goto done;
    ntfs_inode *dir = ntfs_inode_open(w->volume, parent ? parent : FILE_root);
    result = NW_IO;
    if (!dir) goto done;
    // Only the root or directories created by this transfer can be parents.
    // Never open existing files for writing, even on a case-only collision.
    errno = 0;
    if (ntfs_inode_lookup_by_name(dir, unicode, len) != (u64)-1) {
        result = NW_CONFLICT;
    } else if (errno == ENOENT) {
        ntfs_inode *child = ntfs_create(dir, 0, unicode, len, directory ? S_IFDIR : S_IFREG);
        if (!child) result = failure();
        else {
            *id = child->mft_no;
            ntfs_inode_update_times(dir, NTFS_UPDATE_MCTIME);
            if (directory) {
                result = ntfs_inode_close(child) ? NW_IO : NW_OK;
            } else {
                w->file = child;
                w->position = 0;
                w->stream = ntfs_attr_open(child, AT_DATA, AT_UNNAMED, 0);
                result = w->stream ? NW_OK : NW_IO;
            }
        }
    }
    if (ntfs_inode_close(dir)) result = NW_IO;
done:
    free(unicode);
    return result;
}

int nw_write(NWWriter *w, const void *data, size_t size) {
    if (!w->stream) return NW_IO;
    const unsigned char *bytes = data;
    while (size) {
        s64 n = ntfs_attr_pwrite(w->stream, w->position, size, bytes);
        if (n <= 0) return n == 0 ? NW_IO : failure();
        w->position += n;
        bytes += n;
        size -= n;
    }
    return NW_OK;
}

int nw_finish_file(NWWriter *w) {
    if (w->stream) ntfs_attr_close(w->stream);
    w->stream = NULL;
    if (!w->file) return NW_OK;
    ntfs_inode_update_times(w->file, NTFS_UPDATE_MCTIME);
    int result = ntfs_inode_close(w->file);
    w->file = NULL;
    return result ? NW_IO : NW_OK;
}

int nw_end(NWWriter *w) {
    int status = nw_finish_file(w);
    if (ntfs_umount(w->volume, FALSE)) status = NW_IO;
    if (fcntl(w->fd, F_FULLFSYNC) && fsync(w->fd)) status = NW_IO;
    free(w);
    return status;
}

// Borrowed by the Finder worker. nw_end remains the sole owner of the volume.
struct _ntfs_volume *nw_borrow_volume(NWWriter *writer) {
    return writer->volume;
}
