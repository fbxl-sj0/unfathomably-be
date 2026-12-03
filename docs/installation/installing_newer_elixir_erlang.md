<!--
Project: Unfathomably source installation
File: installing_newer_elixir_erlang.md
Purpose: Explain how to select and maintain the release's qualified toolchain.
Responsibilities: Version authority, service-user execution and rebuild safety.
Does not claim that every OS or toolchain combination has been qualified.
-->

# Installing the required Erlang and Elixir versions

Use the repository's [`.tool-versions`](../../.tool-versions), not the minimum
versions in an older Pleroma or Rebased guide. The current source build pins
Erlang/OTP 29.0.2 and Elixir 1.20.1 for OTP 29. Keep the Elixir build's OTP target
consistent with the selected Erlang runtime.

If the distribution provides matching packages, use those. If a supported OS
upgrade provides them, prefer that to retaining an obsolete OS. Otherwise,
follow [the maintained source installation guide](../INSTALLATION.MD#4-install-erlang-and-elixir-with-asdf)
to install asdf for the service user and install the pinned versions.

Other tools, such as mise or pkgsrc, can provide a runtime, but this release's
installation procedure qualifies the asdf path. Consult their maintained
documentation rather than copying an untested alternative into a live service.

## Make the service use the same runtime

An interactive shell selecting a new version does not change systemd's `PATH`.
Check `elixir --version` as the service user and ensure the service startup path
uses the same shims. Do not compile as root and leave root-owned build files for
the service user.

The source guide defines a `pleroma-run` wrapper for this purpose. Once that
wrapper is installed, run the following from the backend source directory:

```sh
pleroma-run asdf install
pleroma-run asdf reshim
pleroma-run elixir --version
```

## Updating an existing installation

Retain the lockfile, private configuration and vendored sources. Build and
qualify changes before switching the live service to a new runtime. Rebuild
native dependencies after an Erlang change; an old NIF or generated dependency
module may not work with the new VM even when application compilation passes.

Use the rolling backend deployment procedure for an HA installation, leaving
the peer serving requests. On a single node, stop the service before replacing
its runtime or build. Do not uninstall a runtime still used by a live service
or blindly clean every dependency as the first response to a build failure.

After the switch, check real profile, status and captcha requests as well as
readiness. A version banner or successful compiler exit does not prove those
paths work.

<!-- end of installing_newer_elixir_erlang.md -->
