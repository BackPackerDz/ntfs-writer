// SPDX-License-Identifier: GPL-2.0-or-later
// One isolated process per mounted volume. libntfs-3g's high-level FUSE API
// uses global state and requires serial callbacks. OpenMacFUSE provides both
// serialization and the macOS mount over a private Unix domain socket.
#include "NTFSOperations.inc"
#include "Writer.h"
#include "cache.h"
#include <sys/stat.h>
#include <unistd.h>

extern ntfs_volume *nw_borrow_volume(NWWriter *);

static int serve(NWWriter *owner, char *mountpoint, const char *label) {
    if (ntfs_fuse_init()) return 40;
    ctx->vol = nw_borrow_volume(owner);
    ctx->abs_mnt_point = mountpoint;
    ctx->vol->abs_mnt_point = mountpoint;
    ctx->security.vol = ctx->vol;
    ctx->security.uid = ctx->uid;
    ctx->security.gid = ctx->gid;
    ctx->windows_names = TRUE;
    // libntfs-3g's ignore_case lowercases readdir results. OpenMacFUSE
    // resolves case-insensitive lookups while preserving spelling.
    NVolSetCaseSensitive(ctx->vol);
    ctx->recover = FALSE;
    ctx->atime = ATIME_DISABLED;
    ctx->fmask = 0177;
    ctx->dmask = 0077;
    ntfs_create_lru_caches(ctx->vol);
    if (ntfs_set_shown_files(ctx->vol, FALSE, TRUE, FALSE) ||
        ntfs_volume_get_free_space(ctx->vol)) return 40;
    ctx->vol->free_mft_records = ntfs_get_nr_free_mft_records(ctx->vol);
    if (ctx->vol->free_mft_records < 0) return 40;
    // Leave volume teardown to nw_end and use AppleDouble ._ files for
    // metadata. Don't expose device creation or NTFS stream operations.
    ntfs_3g_ops.destroy = NULL;
    ntfs_3g_ops.setxattr = NULL;
    ntfs_3g_ops.getxattr = NULL;
    ntfs_3g_ops.listxattr = NULL;
    ntfs_3g_ops.removexattr = NULL;
    ntfs_3g_ops.symlink = NULL;
    ntfs_3g_ops.link = NULL;
    ntfs_3g_ops.mknod = NULL;
    char options[512];
    int length = snprintf(options, sizeof(options),
        "nosuid,nodev,noexec,openmacfuse_case=insensitive,openmacfuse_nfc=1,"
        "openmacfuse_xattr=appledouble,%svolname=%s",
        getenv("NW_PRIVATE_TEST") ? "nobrowse," : "", label);
    if (length < 0 || length >= (int)sizeof(options)) return 40;
    char *argv[] = {"NTFSFinder", "-f", "-s", "-o", options, mountpoint, NULL};
    return fuse_main(6, argv, &ntfs_3g_ops, NULL);
}

int main(int argc, char **argv) {
    // stdin is a duplicate of the claimed descriptor. No path is opened
    // here. The parent retains the claim through the last device flush.
    if (argc != 4 || !argv[2][0] || strpbrk(argv[2], ",/\\\r\n") ||
        !setlocale(LC_CTYPE, "UTF-8")) return 41;
    struct stat st;
    if (fstat(STDIN_FILENO, &st) || !S_ISBLK(st.st_mode)) return 41;
    struct stat node;
    if (lstat(argv[3], &node) || !S_ISBLK(node.st_mode) || node.st_rdev != st.st_rdev) return 41;
    if (setenv("OPENMACFUSE_TRANSPORT", "unix", 1) ||
        setenv("OPENMACFUSE_WATCH_DEV", argv[3], 1)) return 41;
    // Keep the raw descriptor out of mount_nfs and any other subprocess.
    int fd = fcntl(STDIN_FILENO, F_DUPFD_CLOEXEC, 3);
    if (fd < 0) return 41;
    close(STDIN_FILENO);
    if (open("/dev/null", O_RDONLY) != STDIN_FILENO) return 41;
    NWWriter *owner = NULL;
    int status = nw_begin(fd, 0, 0, &owner);
    if (status != NW_OK) return 30 + status;
    int result = serve(owner, argv[1], argv[2]);
    if (nw_end(owner) != NW_OK) return 42;
    return result;
}
