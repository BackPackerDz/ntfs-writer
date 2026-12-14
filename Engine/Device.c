// SPDX-License-Identifier: GPL-2.0-or-later
#include "Writer.h"
#include <DiskArbitration/DiskArbitration.h>
#include <IOKit/IOKitLib.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

struct NWClaim {
    DASessionRef session;
    DADiskRef disk;
    dispatch_semaphore_t ready;
    bool granted;
    uint64_t identity;
};

bool nw_read_only_ntfs(const char *path) {
    struct statfs fs;
    return statfs(path, &fs) == 0 && !strcmp(fs.f_fstypename, "ntfs") &&
        (fs.f_flags & MNT_RDONLY) && !strcmp(path, fs.f_mntonname);
}

uint64_t nw_identity(const char *bsd) {
    io_service_t media = IOServiceGetMatchingService(kIOMainPortDefault,
        IOBSDNameMatching(kIOMainPortDefault, 0, bsd));
    if (!media) return 0;
    uint64_t value = 0;
    kern_return_t status = IORegistryEntryGetRegistryEntryID(media, &value);
    IOObjectRelease(media);
    return status == KERN_SUCCESS ? value : 0;
}

static void claimed(DADiskRef disk, DADissenterRef error, void *context) {
    (void)disk;
    NWClaim *c = context;
    c->granted = !error;
    dispatch_semaphore_signal(c->ready);
}

static DADissenterRef keep_claim(DADiskRef disk, void *context) {
    (void)disk;
    (void)context;
    return DADissenterCreate(NULL, kDAReturnBusy, CFSTR("NTFS transfer in progress"));
}

void nw_release(NWClaim *c) {
    if (c->granted) DADiskUnclaim(c->disk);
    if (c->disk) CFRelease(c->disk);
    if (c->session) {
        DASessionSetDispatchQueue(c->session, NULL);
        CFRelease(c->session);
    }
    dispatch_release(c->ready);
    free(c);
}

NWClaim *nw_claim(const char *bsd, uint64_t identity) {
    if (!identity || nw_identity(bsd) != identity) return NULL;
    NWClaim *c = calloc(1, sizeof(*c));
    if (!c) return NULL;
    c->identity = identity;
    c->ready = dispatch_semaphore_create(0);
    c->session = DASessionCreate(NULL);
    if (!c->session) goto fail;
    DASessionSetDispatchQueue(c->session, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    c->disk = DADiskCreateFromBSDName(NULL, c->session, bsd);
    if (!c->disk) goto fail;
    DADiskClaim(c->disk, 0, keep_claim, NULL, claimed, c);
    dispatch_semaphore_wait(c->ready, DISPATCH_TIME_FOREVER);
    if (c->granted) return c;
fail:
    nw_release(c);
    return NULL;
}

// Apple handles authorization and passes just the open descriptor back.
// Only O_RDWR, never O_TRUNC or O_CREAT. No shell or privileged NTFS parser.
static int request_descriptor(char *path) {
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return -1;
    posix_spawn_file_actions_t actions;
    int result = -1;
    if (posix_spawn_file_actions_init(&actions)) goto done;
    char *args[] = {"/usr/libexec/authopen", "-stdoutpipe", "-o", "2", path, NULL};
    char *env[] = { "PATH=/usr/bin:/bin", NULL };
    pid_t pid;
    int err = posix_spawn_file_actions_addclose(&actions, pair[0]);
    if (!err) err = posix_spawn_file_actions_adddup2(&actions, pair[1], STDOUT_FILENO);
    if (!err) err = posix_spawn_file_actions_addclose(&actions, pair[1]);
    if (!err) err = posix_spawn(&pid, args[0], &actions, NULL, args, env);
    posix_spawn_file_actions_destroy(&actions);
    if (err) goto done;
    close(pair[1]);
    pair[1] = -1;
    char payload[32];
    struct iovec iov = {payload, sizeof(payload)};
    union { struct cmsghdr alignment; char bytes[CMSG_SPACE(sizeof(int))]; } control = {0};
    struct msghdr message = {.msg_iov = &iov, .msg_iovlen = 1,
        .msg_control = control.bytes, .msg_controllen = sizeof(control.bytes)};
    ssize_t count;
    do { count = recvmsg(pair[0], &message, 0); } while (count < 0 && errno == EINTR);
    struct cmsghdr *header = CMSG_FIRSTHDR(&message);
    if (count >= 0 && header && header->cmsg_level == SOL_SOCKET &&
        header->cmsg_type == SCM_RIGHTS && header->cmsg_len == CMSG_LEN(sizeof(int)))
        memcpy(&result, CMSG_DATA(header), sizeof(result));
    int status;
    pid_t waited;
    do { waited = waitpid(pid, &status, 0); } while (waited < 0 && errno == EINTR);
    if (waited != pid || !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        if (result >= 0) close(result);
        result = -1;
    }
done:
    close(pair[0]);
    if (pair[1] >= 0) close(pair[1]);
    return result;
}

static bool offline(NWClaim *claim, const char *bsd, const char *path) {
    if (nw_identity(bsd) != claim->identity || !DADiskIsClaimed(claim->disk)) return false;
    struct statfs *mounts = NULL;
    int count = getmntinfo_r_np(&mounts, MNT_NOWAIT);
    if (count <= 0) return false;
    bool unmounted = true;
    for (int i = 0; i < count; ++i)
        if (!strcmp(mounts[i].f_mntfromname, path)) unmounted = false;
    free(mounts);
    return unmounted;
}

int nw_open(NWClaim *c, bool allowPrompt) {
    const char *bsd = DADiskGetBSDName(c->disk);
    char path[80];
    if (!bsd || snprintf(path, sizeof(path), "/dev/%s", bsd) >= (int)sizeof(path)
        || !offline(c, bsd, path)) return -1;
    struct stat before, after;
    if (lstat(path, &before) || !S_ISBLK(before.st_mode)) return -1;
    int fd = open(path, O_RDWR | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0 && allowPrompt && (errno == EACCES || errno == EPERM))
        fd = request_descriptor(path);
    if (fd < 0) return -1;
    if (fstat(fd, &after) || !S_ISBLK(after.st_mode) || before.st_rdev != after.st_rdev
        || !offline(c, bsd, path) || fcntl(fd, F_SETFD, FD_CLOEXEC) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

// Never request elevation just to identify a volume. Some removable drives
// expose no UUID through Disk Arbitration, even when they have an NTFS serial.
uint64_t nw_volume_serial(const char *bsd, uint64_t identity) {
    if (!identity || nw_identity(bsd) != identity) return 0;
    char node[80];
    if (snprintf(node, sizeof(node), "/dev/r%s", bsd) >= (int)sizeof(node)) return 0;
    int fd = open(node, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return 0;
    unsigned char boot[4096];
    uint64_t serial = 0;
    struct stat st;
    if (!fstat(fd, &st) && S_ISCHR(st.st_mode) &&
        pread(fd, boot, sizeof(boot), 0) >= 512 &&
        !memcmp(boot + 3, "NTFS    ", 8) && nw_identity(bsd) == identity)
        memcpy(&serial, boot + 72, sizeof(serial));
    close(fd);
    return serial;
}

bool nw_finder_mounted(const char *path) {
    struct statfs *mounts = NULL;
    int count = getmntinfo_r_np(&mounts, MNT_NOWAIT);
    bool found = false;
    for (int i = 0; i < count; ++i) {
        if (!strcmp(mounts[i].f_mntonname, path) &&
            !strcmp(mounts[i].f_fstypename, "nfs") &&
            mounts[i].f_mntfromname[0] == '<' &&
            !(mounts[i].f_flags & MNT_RDONLY)) {
            found = true;
            break;
        }
    }
    free(mounts);
    return found;
}

// Ordinary eject only. A document or a copy in progress can veto this.
bool nw_eject_finder(const char *path) {
    return nw_finder_mounted(path) && unmount(path, 0) == 0;
}
