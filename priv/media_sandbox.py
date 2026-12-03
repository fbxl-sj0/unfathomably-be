#!/usr/bin/env python3
"""Unfathomably BE: media_sandbox.py.

Confine media subprocesses using bubblewrap, seccomp and resource limits.
Owns decoder file grants and environment, not fetching or writable transforms.
Decoder processes cannot create children; ordinary threads remain supported.
Trusted drivers launch separately filtered codecs. The backend stays outside.
"""

import argparse
import ctypes
import errno
import json
import os
import pathlib
import platform
import resource
import shutil
import stat
import sys

UNAVAILABLE = 78
MEMORY_BYTES = 1024 * 1024 * 1024
FILE_BYTES = 64 * 1024 * 1024
CPU_SECONDS = 10
LIBC = ctypes.CDLL(None, use_errno=True)


class Filter(ctypes.Structure):
    """Linux sock_filter layout consumed by bubblewrap's --seccomp FD."""

    _fields_ = [("code", ctypes.c_ushort), ("jt", ctypes.c_ubyte),
                ("jf", ctypes.c_ubyte), ("k", ctypes.c_uint32)]


def limit_resource(kind, maximum):
    # Preserve stricter inherited ceilings, including limits imposed by systemd.
    soft, hard = resource.getrlimit(kind)
    bound = maximum if hard == resource.RLIM_INFINITY else min(maximum, hard)
    soft = bound if soft == resource.RLIM_INFINITY else min(soft, bound)
    resource.setrlimit(kind, (soft, bound))


def syscall_policy(machine, deny_children=True, inheritable=True):
    # Native Linux syscall numbers, not libc function identifiers. Reject other
    # ABIs before interpreting syscall numbers and argument layouts.
    if machine == "x86_64":
        architecture, clone_call, limits_call, ioctl_call = 0xC000003E, 56, 302, 16
        denied = list(range(41, 56)) + [288, 299, 307, 101, 310, 311, 312,
                                       272, 308, 248, 249, 250, 62, 234,
                                       129, 297, 200, 165, 166, 155, 161,
                                       303, 304, 300]
    elif machine == "aarch64":
        architecture, clone_call, limits_call, ioctl_call = 0xC00000B7, 220, 261, 29
        denied = list(range(198, 213)) + [242, 243, 269, 117, 270, 271, 272,
                                         97, 268, 217, 218, 219, 129, 131,
                                         138, 240, 130, 40, 39, 41, 51,
                                         264, 265, 262]
    else:
        raise RuntimeError("unsupported seccomp architecture")

    if deny_children and machine == "x86_64":
        denied += [57, 58]  # Native fork and vfork; AArch64 uses clone.

    # io_uring, pidfds and new mount APIs cannot bypass older interfaces.
    # Terminal/device control remains denied; see the narrow FD flag exception.
    # Do not create a new session: GNU timeout owns the complete process group.
    denied += [424, 425, 426, 427, 428, 429, 430, 431, 432, 433, 434,
               438, 440, 442]
    reject, allow = 0x00050000 | errno.EPERM, 0x7FFF0000
    instructions = [(0x20, 0, 0, 4), (0x15, 1, 0, architecture),
                    (0x06, 0, 0, 0x80000000), (0x20, 0, 0, 0)]
    if machine == "x86_64":
        instructions += [(0x35, 0, 1, 0x40000000), (0x06, 0, 0, reject)]
    for number in sorted(set(denied)):
        instructions += [(0x15, 0, 1, number), (0x06, 0, 0, reject)]

    # CPython's fopen path uses FIOCLEX (Linux generic request 0x5451).
    # Setting close-on-exec changes only a descriptor flag, not file/device
    # contents. All other ioctl requests, including TIOCSTI/TIOCLINUX, fail.
    # arg1 is at byte 24 in Linux struct seccomp_data.
    instructions += [(0x15, 0, 4, ioctl_call), (0x20, 0, 0, 24),
                     (0x15, 1, 0, 0x5451), (0x06, 0, 0, reject),
                     (0x06, 0, 0, allow)]

    # clone3 uses a pointer classic BPF cannot inspect. ENOSYS lets libc use
    # clone for ordinary threads. A decoder must share VM, signal handlers and
    # a thread group; allowing clone merely because it lacks namespace flags
    # would still permit fork-like children and external codec delegates.
    # This needs no writes to LXC's intentionally read-only namespace sysctls.
    instructions += [(0x15, 0, 1, 435), (0x06, 0, 0, 0x00050000 | errno.ENOSYS)]
    forbidden_clone_flags = 0x7E024000 if deny_children else 0x7E020000
    clone_rules = [(0x20, 0, 0, 16), (0x45, 0, 1, forbidden_clone_flags),
                   (0x06, 0, 0, reject)]
    if deny_children:
        # struct seccomp_data stores each argument as 64 bits. Check its high
        # word too, rather than accepting flags the policy never examined.
        thread_flags = 0x00010900  # CLONE_VM | CLONE_SIGHAND | CLONE_THREAD.
        clone_rules += [(0x20, 0, 0, 20), (0x15, 1, 0, 0),
                        (0x06, 0, 0, reject), (0x20, 0, 0, 16),
                        (0x54, 0, 0, thread_flags), (0x15, 1, 0, thread_flags),
                        (0x06, 0, 0, reject)]
    clone_rules += [(0x06, 0, 0, allow)]
    instructions += [(0x15, 0, len(clone_rules), clone_call), *clone_rules]
    # prlimit64 permits only pid 0 (the caller). A baked-in PID would become
    # unsafe when this filter is inherited by children or a PID is reused.
    instructions += [(0x15, 0, 4, limits_call), (0x20, 0, 0, 16),
                     (0x15, 1, 0, 0), (0x06, 0, 0, reject),
                     (0x06, 0, 0, allow), (0x06, 0, 0, allow)]
    filters = (Filter * len(instructions))(*(Filter(*row) for row in instructions))
    descriptor = os.memfd_create("media-seccomp", 0)
    with os.fdopen(os.dup(descriptor), "wb") as stream:
        stream.write(bytes(filters))
    os.lseek(descriptor, 0, os.SEEK_SET)
    # Only bubblewrap needs this descriptor across exec. The leaf installer
    # consumes it locally, so do not request FIONCLEX inside the outer policy.
    if inheritable:
        os.set_inheritable(descriptor, True)
    return descriptor


def add_file_grant(arguments, path):
    # O_NOFOLLOW and the descriptor pin the inode across namespace setup.
    # Swapping a path after validation cannot grant a different input file.
    descriptor = os.open(path, os.O_PATH | os.O_NOFOLLOW)
    if not stat.S_ISREG(os.fstat(descriptor).st_mode):
        os.close(descriptor)
        raise ValueError("metadata input must be a regular non-symlink file")
    os.set_inheritable(descriptor, True)
    arguments.extend(["--ro-bind-fd", str(descriptor), str(path)])


def install_decoder_policy(machine):
    """Install an additional inherited filter immediately before codec exec."""
    descriptor = syscall_policy(machine, inheritable=False)
    try:
        data = os.read(descriptor, 65536)
    finally:
        os.close(descriptor)
    if not data or len(data) % ctypes.sizeof(Filter):
        raise RuntimeError("invalid decoder seccomp program")
    filters = (Filter * (len(data) // ctypes.sizeof(Filter))).from_buffer_copy(data)

    class Program(ctypes.Structure):
        # Linux sock_fprog: unsigned short length followed by an aligned pointer.
        _fields_ = [("length", ctypes.c_ushort), ("filters", ctypes.POINTER(Filter))]

    program = Program(len(filters), filters)
    if LIBC.prctl(22, 2, ctypes.byref(program), 0, 0) != 0:  # PR_SET_SECCOMP, FILTER.
        raise OSError(ctypes.get_errno(), "cannot install decoder policy")


def trusted_driver(command, executable):
    # This is an exact operator-owned script identity, never a basename or an
    # uploaded script's claim. Only these single-threaded drivers need to spawn
    # tools; each call goes through --decoder before interpreting media bytes.
    if executable != pathlib.Path(sys.executable).resolve() or len(command) < 3:
        return False
    if command[1] != "-I":
        return False
    driver = pathlib.Path(command[2]).resolve()
    return driver in {pathlib.Path(__file__).with_name(name).resolve()
                      for name in ("media_image.py", "media_transform.py")}


def namespace_command(reads, executable, machine, scratch_bytes, driver=False):
    helper = shutil.which("bwrap")
    if not helper or os.stat(helper).st_mode & 0o6000:
        raise RuntimeError("a non-setuid bubblewrap installation is required")
    arguments = [helper, "--unshare-user", "--unshare-pid", "--unshare-net",
                 "--unshare-ipc", "--unshare-uts", "--die-with-parent",
                 "--cap-drop", "ALL", "--clearenv"]
    # Trusted resources only, never entire /etc, /opt, /home or /tmp.
    roots = ["/usr/bin", "/usr/sbin", "/bin", "/sbin", "/usr/lib", "/usr/lib64",
             "/lib", "/lib64", "/usr/local/bin", "/usr/local/lib",
             "/usr/share/perl", "/usr/share/perl5", "/usr/share/locale",
             "/usr/share/zoneinfo", "/usr/share/fonts", "/usr/share/color",
             "/usr/share/ImageMagick-6", "/usr/share/ImageMagick-7",
             "/etc/ImageMagick-6", "/etc/ImageMagick-7", "/etc/fonts",
             # Debian's libblas and similar loader symlinks cross this path.
             # Their targets still need to reside in an explicitly bound tree.
             "/etc/alternatives",
             "/etc/ld.so.cache"]
    for root in roots:
        path = pathlib.Path(root)
        if path.exists():
            arguments.extend(["--ro-bind", str(path.resolve(strict=True)), root])
    if scratch_bytes:
        # Mount before input files: /tmp inputs remain separate read-only
        # binds. The quota bounds aggregate cache writes without host storage.
        arguments.extend(["--perms", "0700", "--size", str(scratch_bytes),
                          "--tmpfs", "/tmp"])
    for device in ["/dev/null", "/dev/random", "/dev/urandom"]:
        arguments.extend(["--ro-bind", device, device])
    if not any(executable.is_relative_to(pathlib.Path(root)) for root in roots):
        add_file_grant(arguments, executable)
    for path in reads:
        add_file_grant(arguments, path)
    if driver:
        # The trusted driver executes this same immutable helper for each leaf
        # codec. Grant only that file, not the rest of the application's priv.
        helper = pathlib.Path(__file__).absolute()
        if helper not in reads:
            add_file_grant(arguments, helper)
    # Fresh procfs exposes only this PID namespace. The current directory is
    # created empty rather than binding ungranted host directory contents.
    cwd = os.getcwd()
    arguments.extend(["--proc", "/proc", "--remount-ro", "/proc",
                      "--dir", cwd, "--chdir", cwd, "--remount-ro", "/",
                      "--seccomp", str(syscall_policy(machine, deny_children=not driver))])
    return arguments


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--probe", action="store_true")
    parser.add_argument("--decoder", action="store_true")
    parser.add_argument("--decoder-executable")
    parser.add_argument("--read", action="append", default=[])
    parser.add_argument("--scratch-bytes", type=int, default=0)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    options = parser.parse_args()
    machine = platform.machine()
    if sys.platform != "linux" or machine not in ["x86_64", "aarch64"]:
        raise RuntimeError("Linux metadata sandbox unavailable")
    if len(options.read) > 32:
        raise ValueError("too many input grants")
    if not 0 <= options.scratch_bytes <= 256 * 1024 * 1024:
        raise ValueError("scratch budget must be between zero and 256 MiB")
    command = options.command[1:] if options.command[:1] == ["--"] else options.command
    if options.probe:
        # Exercise the same policy and check actual post-exec capabilities.
        code = """import ctypes,json,platform
libc=ctypes.CDLL(None)
header=(ctypes.c_uint32*2)(0x20080522,0)
data=(ctypes.c_uint32*6)()
assert libc.capget(ctypes.byref(header),ctypes.byref(data))==0
assert not any(data)
print(json.dumps({'Sandboxed':True,'Backend':'bubblewrap',
                  'Architecture':platform.machine(),'CapabilitiesCleared':True}))
"""
        command = [sys.executable, "-I", "-c", code]
    if not command:
        raise ValueError("missing executable")
    if options.decoder_executable and not options.decoder:
        raise ValueError("decoder executable requires decoder mode")
    if options.decoder and (options.probe or options.read or options.scratch_bytes):
        raise ValueError("decoder mode inherits its existing namespace")
    executable = pathlib.Path(options.decoder_executable or command[0]).resolve(strict=True)
    if not executable.is_file():
        raise ValueError("missing executable")
    reads = [pathlib.Path(path).absolute() for path in options.read]
    limit_resource(resource.RLIMIT_AS, MEMORY_BYTES)
    limit_resource(resource.RLIMIT_FSIZE, FILE_BYTES)
    limit_resource(resource.RLIMIT_CPU, CPU_SECONDS)
    limit_resource(resource.RLIMIT_NOFILE, 128)
    limit_resource(resource.RLIMIT_CORE, 0)
    if LIBC.prctl(38, 1, 0, 0, 0) != 0:  # Linux PR_SET_NO_NEW_PRIVS.
        raise OSError(ctypes.get_errno(), "cannot set no-new-privileges")
    if options.decoder:
        install_decoder_policy(machine)
        os.execve(str(executable), command, os.environ)
    arguments = namespace_command(reads, executable, machine, options.scratch_bytes,
                                  driver=trusted_driver(command, executable))
    environment = {"PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C", "LC_ALL": "C",
                   "HOME": "/nonexistent", "MALLOC_ARENA_MAX": "2",
                   "OMP_NUM_THREADS": "1", "VIPS_CONCURRENCY": "1"}
    if options.scratch_bytes:
        environment.update({"TMPDIR": "/tmp", "MAGICK_TEMPORARY_PATH": "/tmp"})
    for key, value in environment.items():
        arguments.extend(["--setenv", key, value])
    # Resolve the executable for file grants, not its invocation identity.
    # Multi-call tools select modes such as identify from their original argv0.
    arguments.extend(["--argv0", command[0], "--", str(executable), *command[1:]])
    # Trusted bubblewrap first needs namespace setup capabilities, then drops
    # ALL before executing the decoder. Do not drop root bootstrap caps early.
    os.execve(arguments[0], arguments, environment)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError) as error:
        print("read-only media sandbox unavailable: " + str(error), file=sys.stderr)
        sys.exit(UNAVAILABLE)

# end of media_sandbox.py
