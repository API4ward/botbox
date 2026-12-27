#!/usr/bin/python3 -I
"""History lock. Runs as root next to Orca and looks once a second at the conversation records of claude and codex.

Every record (*.jsonl, *.jsonl.record, and the long command outputs in tool-results) becomes append-only: it can grow,
but dev cannot change, cut, delete or move it.
Every folder becomes root's with the sticky bit: dev can work in it, but cannot move the folder itself away.
Only file descriptors opened without following links are touched, so a planted symlink leads nowhere.
"""
import fcntl, os, pwd, struct, time
from contextlib import suppress

DEV = pwd.getpwnam("dev").pw_gid
GETFLAGS, SETFLAGS, APPEND = 0x80086601, 0x40086602, 0x20     # FS_IOC_GETFLAGS, FS_IOC_SETFLAGS, FS_APPEND_FL
done = set()


def lock_folder(fd):
    if os.fstat(fd).st_uid != 0:
        os.fchmod(fd, 0o1770)
        os.fchown(fd, 0, DEV)


def lock_record(name, folder):
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    try:
        flags = struct.unpack("i", fcntl.ioctl(fd, GETFLAGS, bytes(4)))[0]
        fcntl.ioctl(fd, SETFLAGS, struct.pack("i", flags | APPEND))
    finally:
        os.close(fd)


while True:
    for top in "/home/dev/.claude/projects", "/home/dev/.codex/sessions":
        for path, dirs, files, folder in os.fwalk(top):
            with suppress(OSError):
                lock_folder(folder)
            for name in files:
                record = name.endswith((".jsonl", ".jsonl.record")) or "/tool-results" in path
                if record and "/memory" not in path and (path, name) not in done:
                    with suppress(OSError):     # a symlink, or gone already
                        lock_record(name, folder)
                        done.add((path, name))
    time.sleep(1)
