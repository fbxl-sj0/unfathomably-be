# Read-only media metadata confinement

Image dimensions/blurhash, video/audio ffprobe extraction, EXIF description reads and fetched previews use
`Pleroma.Helpers.MediaCommand.run_readonly/3`. GNU `timeout`/`gtimeout` still
bounds execution and captured output. Python 3 starts rootless bubblewrap with
read-only file grants, private mount/user/PID/network namespaces, no decoder
capabilities, a minimal environment and an inherited seccomp policy.

The tool can read its explicitly granted regular input files and trusted
system runtimes, libraries, locales and tool resources. It cannot modify host
files, open network sockets, inspect another process's memory or signal other
processes. Decoders cannot fork, vfork or create process-style clones. Ordinary
threads remain supported through a clone flag allowlist; clone3 falls back to
that inspected interface. Decoder environment values
are replaced rather than inheriting server/database credentials.

Upper limits are 1 GiB address space, 10 CPU seconds, 64 MiB file size, 128 descriptors
and no core dumps, in addition to the shorter caller wall-clock/output limits.
Stricter inherited service limits are retained rather than increased.
Preview commands may request private tmpfs scratch space for pixel caches.
The default metadata policy grants no scratch space. Images and previews use 64 MiB;
the helper rejects budgets above 256 MiB. The quota covers all scratch files,
not just one file's size. Input files under `/tmp` remain separate read-only
bind mounts. Scratch disappears with the namespace, with no host cache files
to reclaim. `TMPDIR` and `MAGICK_TEMPORARY_PATH` select this private storage.

The only permitted ioctl is `FIOCLEX`, which sets close-on-exec on a file
descriptor. CPython needs it to open script files. Terminal-injection and
other device-control requests remain denied and have negative tests.

This shares the host kernel; it is not a virtual machine.
Trusted runtime directories remain readable. Keep system libraries and codecs
updated. The implementation contains x86-64 and AArch64 Linux syscall tables;
runtime qualification must be recorded separately for each architecture.

Check the host capability as the service user before enabling the updated
metadata paths:

```sh
python3 -I priv/media_sandbox.py --probe
```

Install the distribution's maintained `bubblewrap` and Python 3 packages. The
helper requires `--ro-bind-fd` and `--seccomp` support and usable rootless user
namespaces. Do not install a setuid helper or weaken host namespace settings.
The policy blocks nested namespaces with seccomp instead of writing sysctls;
`clone3` returns ENOSYS so ordinary libc threads can use filtered `clone`.

Only the exact installed `media_image.py` and `media_transform.py` drivers may
launch tools inside the namespace. Before executing each tool, the driver
invokes `media_sandbox.py --decoder` to install the child-denial filter. This
internal leaf mode inherits the existing namespace, grants and environment; it
is not a substitute for the outer sandbox. Matching a driver's filename alone
does not grant this exception. Codecs requiring external delegates fail closed
rather than running those delegates outside the policy. The BE VM is unaffected.

Missing Python, bubblewrap, namespaces, seccomp or supported architecture fails closed. Optional
metadata is skipped; there is no fallback to an unconfined decoder. Standard
tool installations are expected; custom tool libraries outside the trusted
runtime paths are not implicitly granted access. Debian's read-only
`/etc/alternatives` runtime symlinks are included for shared-library loading;
their target trees are not implicitly granted. ffprobe also permits only
`file,pipe` protocols.

## Modifying uploads

Mogrify, its example Mogrifun caller, and EXIF GPS removal use a private working
copy in 256 MiB tmpfs. The original remains a read-only grant. Tools have the
same network, capability and resource restrictions as metadata readers.
Input and result are each limited to 64 MiB. Codec diagnostics are bounded and
separate from binary results, including when a successful tool emits warnings.

The backend accepts only a successful, regular, non-empty result. It checks the
original's identity and SHA-256, writes a private sibling candidate, flushes it,
preserves ordinary ownership/mode, checks the original again, and atomically
renames the candidate over the same tempfile path. This requires the upload
worker to own the tempfile exclusively. It is not a lock against hostile local
processes with the same uid, and it does not manage durable media replication.

Errors leave the original in place and remove staging files. GPS-removal errors
abort the upload rather than publishing location data. Optional optimization
callers can request `only_smaller`; privacy stripping and configured image
effects must not use that rule. Format conversion keeps the tracked tempfile
path, and the existing upload pipeline rechecks actual MIME and size afterward.
Ambiguous multi-file conversion results are rejected rather than selecting an
arbitrary frame. Existing Mogrify command paths and prefix arguments are kept.
Executable symlinks are resolved for a regular-file grant while
retaining the original `argv[0]` required by multi-call executables. Uploaded
input symlinks remain rejected.

Preview conversion prefers an available `magick` entry point, with `convert`
as the fallback for older ImageMagick installations. This avoids placing a
deprecated-alias warning in binary preview output on ImageMagick 7.

`MediaHelper.missing_dependencies/0` reports missing sandbox prerequisites.
This checks dependency presence, not functional kernel policy: use `--probe`
as the service user too. There is no raw-command fallback on unsupported hosts.

Image metadata uses a direct identify command and the native blurhash encoder,
not the shell-based eblurhash wrappers. Thumbnail GIFs stay inside private tmpfs.
The first animated frame is used for derivatives; valid dimensions survive
optional conversion/encoding failure. Hash alphabet, component flag and encoded
length are checked before accepting a result. No arbitrary tool output becomes
a blurhash. These changes still require focused runtime qualification.
Fetch-origin policy and upload authorization are independent protections.

## Interrupted commits

Before creating an atomic sibling, the backend writes and flushes a private
lease in 'unfathomably-media-stage-<uid>' under its temporary directory.
The registry is mode 0700 and each lease is 0600. Normal commits and failures
remove their leases. A killed BEAM worker or application can leave a candidate;
the hourly Oban janitor reclaims it only after a one-hour grace period and proof
that the owner is dead. Host boot identity and OS process start time prevent PID
reuse from misidentifying another process. Within the current BE, the serialized
local BEAM PID identifies an interrupted worker without signaling any process.

The cluster-wide cron asks each connected backend to clean its own local
registry, with a five-second peer-call budget. Offline nodes are retried after
reconnection. At most 4096 leases are inspected and 512 retired per run;
registration stops at the registry capacity rather than growing without bound.
Concurrent reservations may exceed that soft capacity by the in-flight count.

Only exact registered regular files owned by the service uid are removed.
Symlinked files/directories, hard-linked candidates, malformed leases, unknown
process state and active owners are retained; failures are reported. No recursive
media, upload, NAS or temporary-directory scan is performed. Unregistered legacy
candidates are deliberately not guessed from filenames. The lease mechanism is
not protection against hostile code already running as the same service uid.

<!-- end of media-sandbox.md -->
