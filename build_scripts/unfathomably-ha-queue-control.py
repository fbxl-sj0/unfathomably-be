# File: unfathomably-ha-queue-control.py
# Unfathomably rollout helper for local queues and planned node draining.
# Reads existing node identity privately; does not change persistent configuration.
import os
import shlex
import subprocess
import sys

if len(sys.argv) != 2:
    raise SystemExit('usage: unfathomably-ha-queue-control.py pause|resume|check|drain|undrain|drain-status')
operation = sys.argv[1]
if operation not in ('pause', 'resume', 'check', 'drain', 'undrain', 'drain-status'):
    raise SystemExit('unsupported rollout operation')
with open('/etc/pleroma/cluster.env', encoding='utf-8') as config:
    assignment = next(line.strip() for line in config if line.startswith('ERL_AFLAGS='))
value = shlex.split(assignment.split('=', 1)[1])[0]
flags = shlex.split(value)
node = flags[flags.index('-name') + 1]
cookie = flags[flags.index('-setcookie') + 1]
env = os.environ.copy()
env.pop('ERL_AFLAGS', None)
env.pop('ELIXIR_ERL_OPTIONS', None)
env.update(HOME='/var/lib/pleroma', ERL_FLAGS='+S 1:1 -hidden',
           PATH='/var/lib/pleroma/.asdf/shims:/var/lib/pleroma/.asdf/bin:/usr/local/bin:/usr/bin:/bin',
           AUDIT_TARGET=node, AUDIT_COOKIE=cookie, AUDIT_OPERATION=operation,
           AUDIT_NODE='audit_stream_followup_' + str(os.getpid()) + '@' + node.split('@', 1)[1])
code = r'''
{:ok, _} = Node.start(String.to_atom(System.fetch_env!("AUDIT_NODE")), :longnames)
Node.set_cookie(String.to_atom(System.fetch_env!("AUDIT_COOKIE")))
target = String.to_atom(System.fetch_env!("AUDIT_TARGET"))
true = Node.connect(target)
# A maintenance connection must never join the visible application peer set.
false = Node.self() in :rpc.call(target, :erlang, :nodes, [])
operation = System.fetch_env!("AUDIT_OPERATION")
if operation in ["drain", "undrain", "drain-status"] do
  peers = :rpc.call(target, :erlang, :nodes, [])

  if operation == "drain" and peers == [] do
    raise "Refusing to drain a node without a connected application peer"
  end

  if operation != "drain-status" do
    method = if operation == "drain", do: :drain, else: :undrain
    :ok = :rpc.call(target, Pleroma.HighAvailability, method, [])

    if operation == "drain" do
      # The peer monitor polls every ten seconds. Two intervals also cover a
      # missed asynchronous drain broadcast before the service is stopped.
      Process.sleep(21_000)
      connected = :rpc.call(target, :erlang, :nodes, [])
      true = Enum.all?(peers, &(&1 in connected))
    end
  end

  drained = :rpc.call(target, Pleroma.HighAvailability, :drained?, [])
  if operation != "drain-status", do: true = drained == (operation == "drain")
  IO.inspect(%{node: target, drained: drained, peers: peers})
else
  if operation != "check" do
    method = if operation == "pause", do: :pause_queue, else: :resume_queue
    :ok = :rpc.call(target, Oban, method, [[queue: :background, local_only: true]])
    Process.sleep(500)
  end
  state = :rpc.call(target, Oban, :check_queue, [[queue: :background]])
  if operation != "check", do: true = state.paused == (operation == "pause")
  IO.inspect(%{node: target, paused: state.paused, running: length(state.running)})
end
'''
subprocess.run(['/var/lib/pleroma/.asdf/shims/elixir', '-e', code], env=env,
               cwd='/opt/pleroma', check=True,
               timeout=60 if operation == 'drain' else 30)
# end of unfathomably-ha-queue-control.py
