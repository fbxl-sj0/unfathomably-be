# High Availability and Load Sharing

This guide prepares one Unfathomably instance to run on two independent
application nodes. It is a deployment contract, not an instruction to turn two
uncoordinated copies of the current server into a cluster.

The safe target is:

- two primary Caddy or equivalent reverse-proxy nodes, with an optional
  lower-priority third proxy on a separate host
- two active Unfathomably BE nodes serving HTTP and WebSockets
- the same built Unfathomably FE on both nodes
- one writable PostgreSQL primary and one promotable standby
- one durable Oban job authority in that PostgreSQL cluster
- cross-node Phoenix PubSub over authenticated Erlang distribution
- object storage, shared storage, or externally replicated local media
- independent power, storage, and host failure domains

PostgreSQL must have exactly one write authority. Redundancy does not replace
offline, tested backups.

## What the application now provides

`GET /healthz` is a liveness probe. It returns HTTP 200 when the web process can
answer. It deliberately does not query PostgreSQL or media storage.

`GET /readyz` is the load-balancer probe. It returns HTTP 200 only when:

- the host-local drain marker is absent
- PostgreSQL answers and reports that it is the writable primary
- the configured media path is usable
- HA mode is not paired with undeclared local-only media
- a multi-node configuration has Erlang distribution enabled

A disconnected peer produces a `degraded` HTTP 200 response. This keeps the
surviving node in service. Starting HA mode without Erlang distribution,
connecting to a read-only PostgreSQL standby, draining the node, or declaring
unsafe media produces HTTP 503.

Phoenix PubSub carries timeline events, viewer-specific status changes, and
OAuth stream revocations between connected BEAM nodes. WebSockets remain
registered only on the node that owns the connection. The same event is then
rendered locally for that node's viewers.

Oban already coordinates job claims through PostgreSQL. All application nodes
must use the same database and compatible Oban configuration.

## Boundaries the application cannot safely own

Unfathomably does not promote PostgreSQL, fence a failed primary, copy local
uploads, move a database virtual address, or decide that an isolated former
primary may rejoin. Those actions require an external authority that can still
act when an application process or an entire host is unavailable.

Do not automate PostgreSQL promotion until fencing has been tested. A watchdog,
hypervisor power fence, storage fence, or a mature consensus-based PostgreSQL
manager must prove that the old primary cannot accept writes before the standby
is promoted. DNS alone is not fencing.

## 1. Prepare independent failure domains

Place the two nodes on separate physical hosts and storage. Avoid sharing the
same UPS, hypervisor boot disk, or network path where practical. Keep BEAM
distribution, PostgreSQL replication, media replication, and database service
addresses on trusted private interfaces protected by a firewall.

Use stable names in this guide:

```text
social-a.internal
social-b.internal
postgres-writer.internal
```

`postgres-writer.internal` must always identify the fenced writable primary.
Both application nodes use this one name. Postgrex will reconnect after the
writer endpoint moves.

Never move `social-a.internal` or `social-b.internal` during promotion. Those
names identify physical application nodes for Erlang distribution and TLS.
Move only `postgres-writer.internal`. Repointing a node name at the promoted
writer can make both BEAM names resolve to one host and prevent the recovered
peer from rejoining.

## 2. Keep configuration and secrets consistent

The nodes must use the same:

- Endpoint `secret_key_base` and signing salts
- VAPID keys
- JWT and OAuth-related secrets
- instance domain and public URL
- database credentials
- moderation and federation configuration
- FE build

They must use different node IDs, drain files, Erlang node names, and host
paths where those paths are not shared.

Do not put node IDs, peer lists, or drain paths in ConfigDB. ConfigDB is shared
through PostgreSQL and would erase the node-local distinction. Put them in each
host's `config/prod.secret.exs`:

```elixir
config :pleroma, Pleroma.HighAvailability,
  enabled: true,
  node_id: "social-a",
  drain_file: "/var/lib/pleroma/node.draining",
  expected_nodes: 2,
  readiness_timeout: 2_000,
  media_storage: :object_storage

config :pleroma, Pleroma.ClusterConnector,
  nodes: [:"unfathomably@social-b.internal"],
  reconnect_interval: 10_000
```

Node B uses `node_id: "social-b"` and lists node A as its peer.

Container deployments can use:

```text
UNFATHOMABLY_HA_ENABLED=true
UNFATHOMABLY_NODE_ID=social-a
UNFATHOMABLY_EXPECTED_NODES=2
UNFATHOMABLY_CLUSTER_NODES=unfathomably@social-b.internal
UNFATHOMABLY_MEDIA_STORAGE=object_storage
UNFATHOMABLY_DRAIN_FILE=/var/lib/pleroma/node.draining
```

## 3. Enable authenticated Erlang distribution

Give both BEAM nodes the same long random cookie and distinct node names. For a
source systemd deployment, add protected environment files instead of placing
the cookie directly in a world-readable unit:

```text
ERL_FLAGS=-name unfathomably@social-a.internal -setcookie REPLACE_WITH_LONG_RANDOM_COOKIE
```

Node B uses `unfathomably@social-b.internal`. Restrict the Erlang Port Mapper
Daemon and distribution port range to the two application addresses. Do not
expose EPMD or distribution ports to the Internet. If the private network is
not trusted, configure TLS distribution rather than relying only on the cookie.

Confirm from each node:

```sh
MIX_ENV=prod mix run --no-start -e 'IO.inspect({Node.alive?(), Node.self(), Node.list()})'
```

The peer connector retries a lost peer. `/readyz` reports a lost peer as
degraded but keeps the surviving node ready.

## 4. Choose a redundant media topology

The safest active-active choice is S3-compatible object storage with its own
redundancy. Configure `Pleroma.Uploaders.S3` and use
`media_storage: :object_storage`.

A shared filesystem may use `media_storage: :shared` only when its availability
and locking behavior have been tested from both nodes.

Independent local replicas may use `media_storage: :replicated`, but the
operator must supply bidirectional, durable replication. Upload paths are
content-addressed and normally immutable, but deletion, delayed replication,
and simultaneous host failure still require explicit handling. Before routing
traffic, prove that an upload made through either node can immediately be read
through both proxy nodes and remains available with either application node
stopped.

### Local NVMe replicas with an isolated NAS archive

A practical replicated topology uses three private synchronization members:

- social-a stores and serves `/var/lib/pleroma/uploads` from its local NVMe
- social-b stores and serves the same path from its local NVMe
- a small archive guest is the only system that mounts the NAS media directory

Run Syncthing as the Pleroma media owner on all three members. Give each member
a persistent device certificate, use fixed private addresses, and disable
global discovery, LAN discovery, public relays, NAT traversal, browser launch,
and usage reporting. The two BE nodes must list each other directly rather than
routing replication through the archive. A one-second filesystem watcher delay
keeps the normal propagation window short, while a periodic full scan repairs
missed filesystem events.

The archive member should use a send-receive folder with staggered versioning.
This makes the NAS the durable recovery authority without placing NFS in either
web node's startup or request path. A NAS or archive outage then pauses only the
off-site copy: social-a and social-b continue serving and synchronizing with
each other, and the archive catches up when it returns. If either BE fails, the
survivor continues to hold a complete active copy.

Do not run two Syncthing identities against the same NAS directory and do not
mount the NAS over either BE upload path. Separate Syncthing databases cannot
safely coordinate one shared directory. Do not use an unattended bidirectional
`rsync --delete` job as a substitute; it has no distributed conflict history
and can either erase the last good copy or resurrect deliberately deleted
media. Restore an archived version deliberately, then let normal replication
publish that chosen version.

Supervise each synchronization process with systemd and a crash-only restart
policy. Start it before Pleroma, but do not make ordinary media reads depend on
the archive being reachable. Keep the Syncthing GUI on loopback, restrict its
transfer listener to the trusted private interface, and firewall that port to
the three members. Set `media_storage: :replicated` on both BE nodes.

Qualify the topology with a non-user canary before admitting traffic:

1. Stop the archive member.
2. Create a canary on social-a and prove social-b receives the same bytes.
3. Start the archive and prove it catches up.
4. Delete the canary and prove the deletion reaches both replicas.
5. Prove the archive versioning directory retained a recoverable copy.
6. Fetch a real existing media object through each BE and the public proxy and
   compare its checksum with the archive copy.

`media_storage: :single_node` is rejected by `/readyz` when HA mode is enabled.

## 5. Configure PostgreSQL replication and fencing

Use PostgreSQL streaming replication with WAL retention sized for the expected
outage and write volume. Monitor replay delay and available WAL space. Keep the
standby read-only until promotion.

Install the same PostgreSQL extension packages on every promotable node.
Physical replication copies extension declarations and indexes, but it does
not copy shared libraries from `/usr/lib/postgresql`. A standby can replay RUM
index changes while missing `rum.so`, then fail every affected query only after
promotion. Compare installed extension packages before each drill and after
PostgreSQL upgrades.

Enable either data checksums at cluster creation or `wal_log_hints = on` before
the first failover drill. Without one of them, `pg_rewind` cannot safely turn a
former primary into a standby and a full base backup may be required. A tested
crash-only systemd restart policy is also useful:

```ini
[Service]
Restart=on-failure
RestartSec=2s
```

An intentional `systemctl stop` remains stopped. Promotion tooling must still
fence the old primary; automatic process restart is not database consensus.

Before enabling traffic, test this exact sequence in a maintenance environment:

1. Stop or fence the primary.
2. Prove the old primary cannot accept connections or writes.
3. Promote the standby.
4. Move `postgres-writer.internal` to the promoted server.
5. Confirm `/readyz` becomes HTTP 200 on both application nodes.
6. Rebuild the former primary as a standby from the new authority.

Create a new physical slot for the recovered node, remove temporary rewind
credentials immediately after streaming resumes, and delete inactive slots
left over from temporary role reversal. Otherwise a later promotion can retain
WAL for a node that no longer uses that slot.

If an application node reaches a standby directly, its PostgreSQL readiness
check returns `database_not_writable` and the load balancer removes it. This is
a guardrail, not a substitute for database fencing.

Run migrations once per release before admitting upgraded nodes. Do not let two
operators run incompatible migrations concurrently.

## 6. Configure Caddy load sharing

The frontend is static and can be installed identically on both application
nodes. The public proxy can balance normal HTTP and WebSocket upgrade requests
across both backends:

```caddyfile
social.example.net {
  reverse_proxy social-a.internal:4000 social-b.internal:4000 {
    lb_policy round_robin
    health_uri /readyz
    health_interval 5s
    health_timeout 2s
    lb_try_duration 15s
    lb_try_interval 250ms
    fail_duration 30s
    max_fails 2
  }
}
```

Set the retry window longer than the measured crash-restart time of the local
PostgreSQL service. This lets an idempotent request wait through a short writer
restart instead of returning a transient 503 after every application backend
temporarily fails readiness. Keep the duration bounded and measure it during a
real SIGKILL drill rather than guessing.

Keep the existing forwarded-host, forwarded-protocol, request-size, upload,
streaming, and TLS rules from the normal installation. Caddy preserves
WebSocket upgrades through `reverse_proxy`. Use round-robin for ordinary short
HTTP requests: long-lived sockets can otherwise make `least_conn` send nearly
all short inbox requests to the node with fewer open streams. A separate
streaming route can retain `least_conn`. Session affinity is not required
for new events because clustered PubSub reaches sockets on both nodes, but an
existing WebSocket naturally remains on its original backend until it closes.

Public Caddy nodes require an external way to direct clients to a healthy
proxy, such as a properly operated virtual address or health-aware DNS. DNS
round-robin is load sharing, but it is not immediate failover. For a third
desperation spare, configure Keepalived unicast peers on all three nodes and
give the spare a lower VRRP priority than either primary. Leave preemption
enabled so a recovered primary reclaims the virtual address within the VRRP
detection window. Clone the same Caddy routes, local static assets, credentials,
and certificates, and include the spare in future certificate and route updates.

Give both Caddy and Keepalived crash-only restart policies and test them one at
a time. Keepalived should track Caddy so an unrecovered proxy cannot retain the
virtual address. As with PostgreSQL, deliberate administrative stops must not
be automatically undone.

Install `build_scripts/unfathomably-keepalived-boot-wait.sh` and its systemd
drop-in on every Caddy guest. The bounded wait lets Caddy become healthy before
Keepalived sends its first boot callback. It still starts Keepalived after a
failed wait, so a genuinely broken Caddy remains unable to own the VIP and its
FAULT state remains reportable. This avoids a harmless boot race consuming the
administrator chat alert cooldown.

## 7. Protect a stateful AT Protocol PDS

An AT Protocol PDS is another single-writer service. Do not run two writable
containers against copied SQLite and repository state. Keep one systemd-owned
PDS active, publish a checksum-verified coherent snapshot to the standby, and
mount the standby snapshot read-only inside the passive CT.

Quiesce the PDS while taking a full snapshot unless the backup method provides
an atomic filesystem snapshot or performs SQLite online backups for every
database. On promotion:

1. Prove the old PDS endpoint is fenced.
2. Verify the snapshot checksum.
3. Restore into a temporary local directory.
4. Atomically replace `/pds` while preserving rollback data.
5. Enable and start the PDS under systemd on the promoted node.

The PDS unit should use forced stale-container cleanup:

```ini
ExecStartPre=-/usr/bin/docker rm -f unfathomably-atproto-pds
Restart=on-failure
RestartSec=5s
```

Killing an attached `docker run` client can leave the named container alive.
A non-forcing `docker rm` then loops with Docker exit 125 and never repairs the
service. Test the PDS by killing the systemd main process and checking both its
new PID and `/xrpc/_health`.

Refresh the standby snapshot on a timer and monitor its age. The refresh job
must first prove that the expected source PDS is active and the destination PDS
is inactive. If ownership has moved, it must skip rather than starting the old
source or overwriting the new authority's state. Publish the archive and its
portable, basename-only checksum atomically; host-absolute checksum paths will
not resolve inside a read-only standby mount.

## 8. Drain and perform a rolling upgrade

Run the task on the host being upgraded:

```sh
MIX_ENV=prod mix pleroma.node drain
curl -i http://127.0.0.1:4000/readyz
```

Wait for Caddy to remove the node, allow normal requests to finish, and give
WebSocket clients time to reconnect to the peer. Then stop, update, compile,
and restart that node. Check local logs and both health endpoints before
returning it:

```sh
MIX_ENV=prod mix pleroma.node status
MIX_ENV=prod mix pleroma.node undrain
curl -fsS http://127.0.0.1:4000/readyz
```

Upgrade the second node only after the first is serving normally. Keep rolling
versions close together and never mix versions across a migration that changes
the database contract incompatibly.

## 9. Monitor and drill failure modes

Monitor at minimum:

- `/healthz` and `/readyz` response code, status, and node ID
- PostgreSQL role, replication delay, WAL retention, connections, and disk
- Oban queue age, failures, and execution latency
- connected BEAM node count and repeated peer transitions
- local or object media read/write checks
- replicated-media peer connectivity, folder errors, pending bytes, and
  archive version retention when `media_storage: :replicated`
- Caddy backend health and WebSocket reconnect rate
- filesystem, inode, memory, scheduler, and certificate alarms
- backup age and periodic restore results

### Administrator DM alarms

Enable the application and PostgreSQL authority monitors on both BE nodes:

```elixir
config :pleroma, Pleroma.ClusterHealthMonitor, enabled: true
config :pleroma, Pleroma.DatabaseAuthorityMonitor, enabled: true

config :pleroma, Pleroma.AdminAlertNotifier,
  infrastructure_token: "REPLACE_WITH_A_LONG_RANDOM_TOKEN",
  infrastructure_sources: ["192.168.250.57", "192.168.250.58", "192.168.250.59"],
  infrastructure_nodes: ["caddy-a", "caddy-b", "caddy-c"]
```

The cluster monitor waits through short distribution interruptions. A peer that
advertised drain mode is silent during normal rolling maintenance, but a drain
left in place beyond the configured maximum becomes an alarm. PostgreSQL writer
identity is kept in a node-local file, so a writer change that occurs while the
application is stopped is still detected on restart.

For a planned PostgreSQL promotion, create the configured maintenance marker on
both BE nodes before fencing the old primary. Remove it after both nodes have
observed the promoted writer. The monitor records the new baseline without
sending a false emergency message.

Install `build_scripts/unfathomably-keepalived-alert.sh` mode 0755 on both
proxy nodes. Give each proxy a root-readable mode 0600 environment file:

```text
UNFATHOMABLY_ALERT_NODE=caddy-a
UNFATHOMABLY_ALERT_TOKEN=REPLACE_WITH_THE_SAME_LONG_RANDOM_TOKEN
UNFATHOMABLY_ALERT_ENDPOINTS="http://192.168.250.41:4000 http://192.168.250.68:4000"
```

Use `caddy-b` and `caddy-c` on the second and third proxies. Add the following directives inside each
Keepalived `vrrp_instance`:

```text
notify_master "/usr/local/sbin/unfathomably-keepalived-alert MASTER"
notify_backup "/usr/local/sbin/unfathomably-keepalived-alert BACKUP"
notify_fault  "/usr/local/sbin/unfathomably-keepalived-alert FAULT"
```

Install `build_scripts/unfathomably-ha-alert-retry.service` and
`build_scripts/unfathomably-ha-alert-retry.timer` in the systemd unit directory
on each proxy, then enable the timer. A failed delivery remains in a protected
node-local pending file and is retried once per minute after a backend returns.
The backend's persistent alert cooldown prevents repeated administrator DMs.

The first callback establishes a baseline and sends nothing. Because an entire
failed spare cannot call back, install `build_scripts/unfathomably-caddy-spare-watch.sh`
on both primary proxies as `/usr/local/sbin/unfathomably-caddy-spare-watch`,
along with its service and timer units. Only the current VIP holder checks the
spare's `/healthz`; three failed checks cause one authenticated caddy-c FAULT
report through the same administrator chat endpoint. An undelivered fault is
retried, while the backend's persistent cooldown limits duplicate DMs. Before
planned proxy maintenance, create `/run/unfathomably-ha-maintenance` on both
primary proxies and remove it after stable VIP ownership is restored. Requests naturally
moving between active-active application backends are not failovers and do not
alert.

Quarterly drills should cover one application node down, each proxy down,
replication interruption, a drained rolling upgrade, media unavailability, and
a fenced PostgreSQL promotion. Record recovery time and every manual step.

Include process-level SIGKILL tests for each Pleroma node, each PostgreSQL
role, the active PDS, every Caddy process, and every Keepalived process. Test
one service at a time, continuously sample the public endpoint, and require a
new main PID plus an incremented systemd restart counter before proceeding.
Then perform full-CT fencing and promotion separately; service restart proves
supervision, while CT loss proves routing, fencing, promotion, and rejoin.

## 10. Backups remain separate

Replication faithfully copies mistakes, deletion, and corruption. Keep
versioned PostgreSQL backups, media backups, runtime configuration, secrets,
and the exact deployed BE and FE source generations outside both failure
domains. Follow [backup.md](backup.md) and perform restore tests.

## Qualification checklist

Do not enable public active-active traffic until all items pass:

- both nodes independently return HTTP 200 from `/healthz`
- both return HTTP 200 from `/readyz` against the current primary
- draining either node produces HTTP 503 only on that node
- Caddy removes a drained node and continues serving through the peer
- a post ingested on either node reaches WebSockets attached to both nodes
- token revocation closes streams attached to both nodes
- uploads through either node are readable with either node stopped
- local media still converges between BE nodes while the archive is stopped,
  and the archive catches up after it returns
- PostgreSQL standby promotion has proven fencing and rollback steps
- Oban jobs execute once from the shared database under concurrent load
- a backup from outside the two-node failure domain has been restored

Until those checks pass, keep `enabled: false` and run the current server as a
well-observed single-node deployment.

<!-- end of docs/administration/high_availability.md -->

### Trust only the Caddy peers for forwarded client IPs

The backend's `RemoteIp` plug must not trust every private address merely because
Caddy and the backend share a LAN. A direct LAN client can send its own
`X-Forwarded-For` header. Configure only the three Caddy peer addresses as
trusted socket proxies in each backend node's site-specific runtime config:

```elixir
config :pleroma, Pleroma.Web.Plugs.RemoteIp,
  enabled: true,
  headers: ["x-forwarded-for"],
  clients: [],
  proxies: ["192.168.250.57/32", "192.168.250.58/32", "192.168.250.59/32"]
```

The `:reserved` list is only used to skip private intermediary hops after a
trusted proxy has supplied the forwarded chain. Keep the source defaults
site-neutral; do not copy the example IPs into a reusable release.
