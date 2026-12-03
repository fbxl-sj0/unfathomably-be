# Unfathomably BE: media_readonly_sandbox_test.exs
# Exercise real Linux filesystem/network denial and metadata failure handling.
# Owns only private files/listeners. Does not signal production processes.

defmodule Pleroma.Helpers.MediaReadonlySandboxTest do
  use ExUnit.Case, async: false

  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.Upload
  alias Pleroma.Upload.Filter.Exiftool.ReadDescription

  import Mock

  setup_all do
    assert {:unix, :linux} = :os.type()
    python = System.find_executable("python3")
    assert is_binary(python)
    helper = Application.app_dir(:pleroma, "priv/media_sandbox.py")
    assert {:ok, output} = MediaCommand.run(python, ["-I", helper, "--probe"])

    assert %{"Sandboxed" => true, "Backend" => "bubblewrap", "CapabilitiesCleared" => true} =
             Jason.decode!(output)

    %{python: python}
  end

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    directory = Path.join(System.tmp_dir!(), "unfathomably-readonly-#{Ecto.UUID.generate()}")
    File.mkdir!(directory)
    file = Path.join(directory, "input with spaces; literal")
    secret = Path.join(directory, "unrelated-secret")
    File.write!(file, "metadata")
    File.write!(secret, "private test sentinel")
    on_exit(fn -> File.rm_rf!(directory) end)
    %{input_path: file, secret: secret, directory: directory}
  end

  test "the granted input is readable without interpreting its filename", %{
    python: python,
    input_path: file
  } do
    code = "import pathlib,sys; print(pathlib.Path(sys.argv[1]).read_text())"

    assert {:ok, "metadata\n"} =
             MediaCommand.run_readonly(python, ["-I", "-c", code, file], read_paths: [file])
  end

  test "a sibling secret is denied even though the raw runner can read it", %{
    python: python,
    input_path: file,
    secret: secret
  } do
    assert {:ok, "private test sentinel\n"} =
             MediaCommand.run(python, [
               "-I",
               "-c",
               "import pathlib,sys; print(pathlib.Path(sys.argv[1]).read_text())",
               secret
             ])

    assert {:error, 73} =
             MediaCommand.run_readonly(python, ["-I", "-c", denied_read(), secret],
               read_paths: [file]
             )
  end

  test "socket creation is denied, not merely refused by a remote host", %{python: python} do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    on_exit(fn -> :gen_tcp.close(listener) end)
    {:ok, port} = :inet.port(listener)

    code = """
    import socket,sys
    try:
        socket.create_connection(('127.0.0.1', int(sys.argv[1])), timeout=1).close()
    except PermissionError:
        sys.exit(73)
    print('connected')
    """

    assert {:ok, "connected\n"} = MediaCommand.run(python, ["-I", "-c", code, to_string(port)])
    {:ok, accepted} = :gen_tcp.accept(listener, 1_000)
    :gen_tcp.close(accepted)
    assert {:error, 73} = MediaCommand.run_readonly(python, ["-I", "-c", code, to_string(port)])
    assert {:error, :timeout} = :gen_tcp.accept(listener, 25)
  end

  test "nested namespaces are denied without changing host sysctls", %{python: python} do
    code = """
    import ctypes,errno,platform
    libc = ctypes.CDLL(None, use_errno=True)
    clone = 56 if platform.machine() == 'x86_64' else 220
    assert libc.unshare(0x10000000) == -1
    assert ctypes.get_errno() == errno.EPERM
    assert libc.syscall(clone, 0x10000000, 0, 0, 0, 0) == -1
    assert ctypes.get_errno() == errno.EPERM
    assert libc.syscall(435, 0, 0) == -1
    assert ctypes.get_errno() == errno.ENOSYS
    print('denied')
    """

    assert {:ok, "denied\n"} = MediaCommand.run_readonly(python, ["-I", "-c", code])
  end

  test "ordinary decoder threads remain usable", %{python: python} do
    code =
      "import threading; t=threading.Thread(target=lambda:print('thread')); t.start(); t.join()"

    assert {:ok, "thread\n"} = MediaCommand.run_readonly(python, ["-I", "-c", code])
  end

  test "decoder subprocess creation is denied while the raw runner still works", %{python: python} do
    code = """
    import subprocess,sys
    try:
        subprocess.run([sys.executable,'-I','-c',"print('child')"],check=True)
    except PermissionError:
        sys.exit(73)
    """

    assert {:ok, "child\n"} = MediaCommand.run(python, ["-I", "-c", code])
    assert {:error, 73} = MediaCommand.run_readonly(python, ["-I", "-c", code])
  end

  test "fork and process-style clone cannot bypass subprocess denial", %{python: python} do
    code = """
    import ctypes,errno,os,platform
    libc=ctypes.CDLL(None,use_errno=True)
    try:
        pid=os.fork()
    except PermissionError:
        pass
    else:
        if pid==0:os._exit(9)
        os.waitpid(pid,0)
        raise AssertionError('fork permitted')
    clone=56 if platform.machine()=='x86_64' else 220
    assert libc.syscall(clone,17,0,0,0,0)==-1
    assert ctypes.get_errno()==errno.EPERM
    if platform.machine()=='x86_64':
        assert libc.syscall(58)==-1
        assert ctypes.get_errno()==errno.EPERM
    print('denied')
    """

    assert {:ok, "denied\n"} = MediaCommand.run_readonly(python, ["-I", "-c", code])
  end

  test "an uploaded lookalike driver cannot gain permission to spawn", %{
    python: python,
    directory: directory
  } do
    script = Path.join(directory, "media_image.py")

    File.write!(script, """
    import subprocess,sys
    try:
        subprocess.run([sys.executable,'-I','-c',"print('unexpected')"],check=True)
    except PermissionError:
        sys.exit(73)
    """)

    assert {:error, 73} =
             MediaCommand.run_readonly(python, ["-I", script], read_paths: [script])
  end

  test "the installed image driver can launch a separately confined codec", %{
    python: python,
    input_path: file
  } do
    driver = Application.app_dir(:pleroma, "priv/media_image.py")

    tools = %{
      identify: %{path: python, argv0: python, prefix: ["-I", "-c", "print('640 480')"]}
    }

    assert {:ok, output} =
             MediaCommand.run_readonly(python, ["-I", driver, file, Jason.encode!(tools)],
               read_paths: [driver, file],
               scratch_bytes: 65_536
             )

    assert %{"width" => 640, "height" => 480, "blurhash" => nil} = Jason.decode!(output)
  end

  test "a codec launched by the trusted driver still cannot fork", %{
    python: python,
    input_path: file
  } do
    driver = Application.app_dir(:pleroma, "priv/media_image.py")

    tools = %{
      identify: %{path: python, argv0: python, prefix: ["-I", "-c", "import os; os.fork()"]}
    }

    assert {:ok, output} =
             MediaCommand.run_readonly(python, ["-I", driver, file, Jason.encode!(tools)],
               read_paths: [driver, file],
               scratch_bytes: 65_536
             )

    assert %{"error" => "image_metadata_failed", "detail" => detail} = Jason.decode!(output)
    assert detail =~ "codec_failed"
    assert detail =~ "Operation not permitted"
  end

  test "server environment values are not inherited", %{python: python} do
    key = "UF_PRIVATE_SANDBOX_SENTINEL"
    original = System.get_env(key)
    System.put_env(key, "private-test-value")

    on_exit(fn ->
      if original, do: System.put_env(key, original), else: System.delete_env(key)
    end)

    code = "import os; print(os.getenv('UF_PRIVATE_SANDBOX_SENTINEL','absent'))"
    assert {:ok, "private-test-value\n"} = MediaCommand.run(python, ["-I", "-c", code])
    assert {:ok, "absent\n"} = MediaCommand.run_readonly(python, ["-I", "-c", code])
  end

  test "resource bounds are installed without allocating large buffers", %{python: python} do
    code =
      "import resource,json; print(json.dumps({k:resource.getrlimit(getattr(resource,'RLIMIT_'+k)) for k in ['AS','CPU','FSIZE','NOFILE','CORE']}))"

    assert {:ok, output} = MediaCommand.run_readonly(python, ["-I", "-c", code])

    assert %{
             "AS" => [1_073_741_824, 1_073_741_824],
             "CPU" => [10, 10],
             "FSIZE" => [67_108_864, 67_108_864],
             "NOFILE" => [128, 128],
             "CORE" => [0, 0]
           } = Jason.decode!(output)
  end

  for target <- [:input, :other] do
    test "#{target} writes are denied", %{python: python, input_path: file, directory: directory} do
      destination =
        if unquote(target) == :input, do: file, else: Path.join(directory, "new-output")

      code = """
      import errno,pathlib,sys
      try:
          pathlib.Path(sys.argv[1]).write_text('changed')
      except OSError as error:
          if error.errno in (errno.EPERM, errno.EACCES, errno.EROFS):
              sys.exit(73)
          raise
      sys.exit(9)
      """

      assert {:error, 73} =
               MediaCommand.run_readonly(python, ["-I", "-c", code, destination],
                 read_paths: [file]
               )

      assert File.read!(file) == "metadata"
      if unquote(target) == :other, do: refute(File.exists?(destination))
    end
  end

  test "a stricter inherited descriptor ceiling is retained", %{python: python} do
    helper = Application.app_dir(:pleroma, "priv/media_sandbox.py")

    code =
      "import os,resource,sys; resource.setrlimit(resource.RLIMIT_NOFILE,(64,64)); os.execv(sys.executable,[sys.executable,'-I',sys.argv[1],'--',sys.executable,'-I','-c','import resource; print(resource.getrlimit(resource.RLIMIT_NOFILE))'])"

    assert {:ok, "(64, 64)\n"} = MediaCommand.run(python, ["-I", "-c", code, helper])
  end

  test "a symlink is not an implicit file grant", %{
    python: python,
    secret: secret,
    directory: directory
  } do
    link = Path.join(directory, "link")
    File.ln_s!(secret, link)

    assert {:error, :sandbox_unavailable} =
             MediaCommand.run_readonly(python, ["-I", "-c", "print('unexpected')"],
               read_paths: [link]
             )
  end

  test "the independent timeout still bounds a confined command" do
    assert {:error, :timeout} = MediaCommand.run_readonly("sleep", ["1"], timeout: 150)
  end

  test "captured output is still bounded" do
    assert {:error, :output_too_large} =
             MediaCommand.run_readonly("printf", ["123456789"], max_output_bytes: 8)
  end

  test "a decoder exit remains an ordinary error" do
    assert {:error, 7} = MediaCommand.run_readonly("sh", ["-c", "exit 7"])
  end

  test "missing Python never falls back to the unconfined tool", %{directory: directory} do
    destination = Path.join(directory, "must-not-exist")

    with_mock System, [:passthrough],
      find_executable: fn
        "python3" -> nil
        command -> :meck.passthrough([command])
      end do
      assert {:error, :sandbox_unavailable} = MediaCommand.run_readonly("touch", [destination])
    end

    refute File.exists?(destination)
  end

  test "private scratch is writable without creating host files", %{
    python: python,
    input_path: file
  } do
    destination = Path.join("/tmp", "uf-private-scratch-#{Ecto.UUID.generate()}")

    code =
      "import pathlib,sys; p=pathlib.Path(sys.argv[1]); p.write_text('cache'); print(pathlib.Path(sys.argv[2]).read_text())"

    assert {:ok, "metadata\n"} =
             MediaCommand.run_readonly(python, ["-I", "-c", code, destination, file],
               read_paths: [file],
               scratch_bytes: 65_536
             )

    refute File.exists?(destination)
  end

  test "scratch has an aggregate quota, not just a per-file limit", %{python: python} do
    code = """
    import errno,os,pathlib,sys
    stats = os.statvfs('/tmp')
    assert stats.f_blocks * stats.f_frsize <= 65536
    pathlib.Path('/tmp/first').write_bytes(b'x' * 40000)
    try:
        pathlib.Path('/tmp/second').write_bytes(b'x' * 40000)
    except OSError as error:
        assert error.errno == errno.ENOSPC
        print('bounded')
        sys.exit(0)
    sys.exit(9)
    """

    assert {:ok, "bounded\n"} =
             MediaCommand.run_readonly(python, ["-I", "-c", code], scratch_bytes: 65_536)
  end

  test "Python script opening can set close-on-exec", %{python: python, directory: directory} do
    script = Path.join(directory, "trusted-script.py")
    File.write!(script, "print('script')\n")

    assert {:ok, "script\n"} =
             MediaCommand.run_readonly(python, ["-I", script], read_paths: [script])
  end

  test "the ioctl exception permits only close-on-exec", %{python: python, input_path: file} do
    code = """
    import errno,fcntl,os,sys
    descriptor = os.open(sys.argv[1], os.O_RDONLY)
    fcntl.ioctl(descriptor, 0x5451)
    assert fcntl.fcntl(descriptor, fcntl.F_GETFD) & fcntl.FD_CLOEXEC
    for request in (0x5412, 0x541c, 0xdeadbeef):
        try:
            fcntl.ioctl(descriptor, request, b'x')
        except OSError as error:
            assert error.errno == errno.EPERM
        else:
            raise AssertionError('device control unexpectedly allowed')
    print('narrow')
    """

    assert {:ok, "narrow\n"} =
             MediaCommand.run_readonly(python, ["-I", "-c", code, file], read_paths: [file])
  end

  test "resolving a command does not replace its invocation identity", %{directory: directory} do
    alias_path = Path.join(directory, "mode-alias")
    File.ln_s!(System.find_executable("sh"), alias_path)

    assert {:ok, ^alias_path} =
             MediaCommand.run_readonly(alias_path, ["-c", "printf '%s' \"$0\""])
  end

  test "invalid scratch budgets are rejected before executing a decoder" do
    for budget <- [-1, nil, "65536", 268_435_457] do
      assert {:error, :invalid_command} =
               MediaCommand.run_readonly("printf", ["no"], scratch_bytes: budget)
    end
  end

  test "invalid file-grant shapes are client errors" do
    for paths <- ["/tmp", [nil], [<<0>>], Enum.map(1..33, &to_string/1)] do
      assert {:error, :invalid_command} =
               MediaCommand.run_readonly("printf", ["no"], read_paths: paths)
    end
  end

  test "failed EXIF reads do not raise or bypass the confined runner", %{input_path: file} do
    with_mock MediaCommand, [:passthrough],
      run_readonly: fn command, args, options ->
        assert command == "exiftool"
        assert Enum.take(args, 2) == ["-config", ""]
        assert Keyword.fetch!(options, :read_paths) == [file]
        {:error, 7}
      end do
      assert {:ok, :filtered, %{description: nil}} =
               ReadDescription.filter(%Upload{tempfile: file})

      assert_called(MediaCommand.run_readonly("exiftool", :_, :_))
    end
  end

  test "invalid EXIF text cannot become malformed JSON description bytes", %{input_path: file} do
    with_mock MediaCommand, [:passthrough], run_readonly: fn _, _, _ -> {:ok, <<255>>} end do
      assert {:ok, :filtered, %{description: nil}} =
               ReadDescription.filter(%Upload{tempfile: file})
    end
  end

  test "the declared filter callback handles unrelated input" do
    assert {:ok, :noop} = ReadDescription.filter(:unrelated)
  end

  defp denied_read do
    """
    import pathlib,sys
    try:
        pathlib.Path(sys.argv[1]).read_bytes()
    except (PermissionError, FileNotFoundError):
        sys.exit(73)
    sys.exit(9)
    """
  end
end

# end of media_readonly_sandbox_test.exs
