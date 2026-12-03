#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: unfathomably-block-sync-fault-smoke.py
# Purpose: Exercise lost Block/Undo repair against an unchanged stock Pixelfed.
# Responsibilities: Private-fixture guards, native operations, exact pair state,
# bounded workers, retained receipts and reversible inbox faults.
# This file does not provision peers, modify peer code or operate production.

import argparse
import contextlib
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import time
from urllib.parse import urlsplit


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def origin(value):
    parsed = urlsplit(value)
    require(parsed.scheme == "https" and parsed.hostname, "HTTPS origin required")
    require(parsed.hostname.endswith(".test"), "Only reserved .test peers are allowed")
    require(not parsed.username and not parsed.password, "Origin cannot contain credentials")
    require(parsed.path in ("", "/") and not parsed.query and not parsed.fragment,
            "Peer must be a root origin")
    require(parsed.port in (None, 443), "Fixture origins must use HTTPS port 443")
    return "https://" + parsed.hostname


class Fixture:
    def __init__(self, config, output):
        self.config = config
        self.output = output
        self.be = origin(config["backend_origin"])
        self.stock = origin(config["stock_origin"])
        require(self.be != self.stock, "Fixture peers must be distinct")
        self.username = config["username"]
        require(re.fullmatch(r"[a-z0-9_]{1,40}", self.username), "Invalid fixture username")
        for key in ("network", "backend_container", "stock_container", "proxy_container"):
            require(re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,100}", config[key]),
                    "Invalid Docker identity")
        self.proxy = Path(config["proxy_config"]).resolve(strict=True)
        self.secret = json.loads(Path(config["stock_api_file"]).read_text())
        require(isinstance(self.secret.get("Token"), str) and self.secret["Token"],
                "Private stock API token is missing")
        self.sequence = 0

    def run(self, name, args, body=None, timeout=55):
        self.sequence += 1
        result = subprocess.run(args, input=body, text=True, capture_output=True,
                                timeout=timeout)
        # PHP sometimes reports framework exceptions with exit zero. Callers also
        # require one explicit structured marker rather than trusting exit alone.
        log = self.output / ("%02d-%s.log" % (self.sequence, name))
        data = (result.stdout + result.stderr).replace(self.secret["Token"], "[REDACTED]")
        with log.open("x") as stream:
            os.chmod(log, 0o600)
            stream.write(data)
        require(result.returncode == 0, name + " failed; inspect private receipt")
        return result.stdout

    @staticmethod
    def marker(raw, name):
        rows = [row[len(name) + 1:] for row in raw.splitlines()
                if row.startswith(name + "=")]
        require(len(rows) == 1, "Missing or ambiguous structured receipt: " + name)
        return json.loads(rows[0])

    def preflight(self):
        network = json.loads(self.run("network", ["docker", "network", "inspect",
                                                  self.config["network"]]))[0]
        require(network["Internal"] is True, "Fixture network must have no external route")
        for key in ("backend_container", "stock_container", "proxy_container"):
            item = json.loads(self.run(key, ["docker", "inspect", self.config[key]]))[0]
            require(item["State"]["Running"], "Fixture container is not running")
            require(set(item["NetworkSettings"]["Networks"]) == {self.config["network"]},
                    "Fixture container has another network")
        self.be_state()
        self.stock_state()

    def backend(self, name, expression):
        # Observer VMs must not consume jobs and then exit while a worker owns
        # them. Only the long-lived backend's real queues perform delivery/repair.
        prelude = '''Logger.configure(level: :warning)
Application.put_env(:tzdata, :autoupdate, :disabled)
options = Application.fetch_env!(:pleroma, Oban)
Application.put_env(:pleroma, Oban, Keyword.merge(options, queues: [], plugins: []))
{:ok, _} = Application.ensure_all_started(:pleroma)
[] = Oban.config().queues
import Ecto.Query
alias Pleroma.{Activity, Notification, Object, Repo, User, UserRelationship}
alias Pleroma.Web.ActivityPub.BlockSynchronization.State
'''
        prelude += "true = Pleroma.Web.Endpoint.url() == " + json.dumps(self.be) + "\n"
        prelude += "local = Repo.get_by!(User, nickname: " + json.dumps(self.username) + ")\n"
        prelude += "remote = Repo.get_by!(User, ap_id: " + json.dumps(
            self.stock + "/users/" + self.username) + ")\n"
        prelude += '''true = local.local
false = remote.local
relationship = from r in UserRelationship, where: r.source_id == ^remote.id and r.target_id == ^local.id and r.relationship_type == :block
'''
        command = "mix run --no-start --no-compile --no-deps-check -e "
        raw = self.run(name, ["docker", "exec", "-e", "BE_SERVER=0",
                             self.config["backend_container"], "bash", "-lc",
                             command + shlex.quote(prelude + expression)])
        return self.marker(raw, "RESULT")

    def php(self, name, expression):
        prelude = "<?php\nrequire getcwd().'/vendor/autoload.php';"
        prelude += "$app=require getcwd().'/bootstrap/app.php';"
        prelude += "$app->make(Illuminate\\Contracts\\Console\\Kernel::class)->bootstrap();"
        prelude += "if(rtrim(config('app.url'),'/')!==" + json.dumps(self.stock) + "){exit(2);}"
        prelude += "$local=App\\Models\\User::where('username'," + json.dumps(
            self.username) + ")->firstOrFail()->profile;"
        prelude += "$remote=App\\Models\\Profile::where('remote_url'," + json.dumps(
            self.be + "/users/" + self.username) + ")->firstOrFail();"
        raw = self.run(name, ["docker", "exec", "-i", self.config["stock_container"],
                             "php"], prelude + expression)
        return self.marker(raw, "RESULT")

    def be_state(self):
        return self.backend("backend-state", '''
job_query = from j in Oban.Job, where: j.worker == "Pleroma.Workers.BlockSynchronizationWorker" and j.state in ["scheduled", "available", "retryable", "executing"] and fragment("?->>'peer' = ?", j.args, ^ORIGIN)
jobs = Repo.all(job_query)
IO.puts("RESULT=" <> Jason.encode!(%{
  blocked: Repo.exists?(relationship),
  local_blocked: User.blocks?(local, remote),
  blocks: Repo.aggregate(from(a in Activity, where: a.actor == ^remote.ap_id and fragment("?->>'type' = 'Block'", a.data)), :count),
  undos: Repo.aggregate(from(a in Activity, where: a.actor == ^remote.ap_id and fragment("?->>'type' = 'Undo'", a.data)), :count),
  notifications: Repo.aggregate(from(n in Notification, where: n.user_id == ^local.id), :count),
  learned_jobs: Enum.map(jobs, &%{id: &1.id, state: &1.state, args: &1.args})
}))
'''.replace("^ORIGIN", json.dumps(self.stock)))

    def stock_state(self):
        return self.php("stock-state", r'''
echo 'RESULT='.json_encode([
 'received'=>App\Services\BlockSyncService::receivedBlocks(ORIGIN)->count(),
 'notifications'=>Illuminate\Support\Facades\DB::table('notifications')->count(),
 'statuses'=>App\Models\Status::count(),
 'learned_urls'=>Illuminate\Support\Facades\DB::table('instances')->whereNotNull('block_sync_url')->where('banned',false)->pluck('block_sync_url')->all()
]);
'''.replace("ORIGIN", json.dumps(self.be)))

    def stock_mutate(self, blocked):
        path = "/block" if blocked else "/unblock"
        result = self.php("stock-native-mutation", r'''
$client=new GuzzleHttp\Client(['timeout'=>15,'http_errors'=>false,'allow_redirects'=>false]);
$response=$client->post(URL,['headers'=>['Authorization'=>'Bearer '.TOKEN,'Accept'=>'application/json']]);
$data=json_decode((string)$response->getBody(),true);
echo 'RESULT='.json_encode(['status'=>$response->getStatusCode(),'blocking'=>$data['blocking']??null]);
'''.replace("URL", json.dumps(self.stock + "/api/v1/accounts/" +
                             self.secret["RemoteProfileId"] + path)).replace(
                                 "TOKEN", json.dumps(self.secret["Token"])))
        require(result == {"status": 200, "blocking": blocked}, "Stock mutation failed")

    def backend_mutate(self, blocked):
        method = "block" if blocked else "unblock"
        return self.backend("backend-native-mutation", '''
{:ok, activity} = Pleroma.Web.CommonAPI.METHOD(local, remote)
IO.puts("RESULT=" <> Jason.encode!(%{id: activity.data["id"], type: activity.data["type"]}))
'''.replace("METHOD", method))

    def stock_worker(self):
        self.run("stock-real-worker", ["docker", "exec", self.config["stock_container"],
                 "php", "artisan", "queue:work",
                 "--queue=follow,high,default,low,inbox,deliver,shared", "--sleep=1",
                 "--tries=1", "--timeout=40", "--max-time=15", "--no-interaction"])

    @contextlib.contextmanager
    def drop_inbox(self, destination):
        original = self.proxy.read_bytes()
        text = original.decode()
        host = urlsplit(destination).hostname
        anchor = " server_name " + host + ";"
        require(text.count(anchor) == 1 and "uf_fault_drop" not in text,
                "Proxy does not have an unambiguous clean fixture server")
        rules = ['"POST:%s:%s" 1;' % (host, path) for path in
                 ("/inbox", "/f/inbox", "/users/" + self.username + "/inbox")]
        mapping = 'map "$request_method:$host:$uri" $uf_fault_drop { default 0; '
        changed = (mapping + " ".join(rules) + " }\n" + text.replace(
            anchor, anchor + "\n if ($uf_fault_drop) { return 202; }")).encode()
        started = int(time.time())
        try:
            self.proxy.write_bytes(changed)
            self.reload_proxy()
            time.sleep(1)
            yield
            raw = self.run("dropped-wire", ["docker", "logs", "--since", str(started),
                                           self.config["proxy_container"]])
            require(any('"POST ' in line and " 202 " in line and "/inbox " in line
                        for line in raw.splitlines()), "No real inbox delivery was dropped")
        finally:
            require(self.proxy.read_bytes() == changed,
                    "Proxy changed concurrently; refusing to overwrite it")
            self.proxy.write_bytes(original)
            self.reload_proxy()

    def reload_proxy(self):
        for flags in (["-t"], ["-s", "reload"]):
            self.run("proxy", ["docker", "exec", self.config["proxy_container"],
                               "nginx", *flags])

    def repair_backend(self, blocked):
        return self.backend("native-learned-peer-repair", '''
jobs = Repo.all(from j in Oban.Job, where: j.worker == "Pleroma.Workers.BlockSynchronizationWorker" and j.state == "scheduled" and fragment("?->>'peer' = ?", j.args, ORIGIN))
[job] = jobs
true = is_binary(job.args["url"])
aged = NaiveDateTime.utc_now() |> NaiveDateTime.add(-720, :second) |> NaiveDateTime.truncate(:second)
{1, _} = Repo.update_all(from(r in State, where: r.source_id == ^remote.id and r.target_id == ^local.id), set: [changed_at: aged])
if not WANTED do
  {1, _} = Repo.update_all(relationship, set: [inserted_at: aged])
end
:ok = Oban.retry_job(job.id)
Enum.reduce_while(1..30, nil, fn _, _ ->
  current = Repo.get!(Oban.Job, job.id)
  if Repo.exists?(relationship) == WANTED and current.state == "scheduled" and DateTime.compare(current.attempted_at, job.attempted_at) == :gt do
    {:halt, :repaired}
  else
    Process.sleep(500)
    {:cont, nil}
  end
end)
current = Repo.get!(Oban.Job, job.id)
IO.puts("RESULT=" <> Jason.encode!(%{blocked: Repo.exists?(relationship), job_id: job.id, attempted: DateTime.compare(current.attempted_at, job.attempted_at) == :gt, state: current.state}))
'''.replace("ORIGIN", json.dumps(self.stock)).replace("WANTED", str(blocked).lower()))

    def repair_stock(self, blocked):
        before = self.stock_state()
        require(len(before["learned_urls"]) == 1 and
                origin(before["learned_urls"][0].split("/federation/")[0]) == self.be,
                "Stock must have exactly one naturally learned fixture peer")
        if not blocked:
            self.php("age-owned-stock-filter", r'''
$row=App\Models\UserFilter::where('user_id',$remote->id)->where('filterable_id',$local->id)->where('filterable_type',App\Models\Profile::class)->where('filter_type','block')->firstOrFail();
$changed=Illuminate\Support\Facades\DB::table('user_filters')->where('id',$row->id)->where('user_id',$remote->id)->where('filterable_id',$local->id)->update(['created_at'=>now()->subMinutes(12),'updated_at'=>now()->subMinutes(12)]);
echo 'RESULT='.json_encode(['changed'=>$changed]);
''')
        raw = self.run("stock-native-periodic", ["docker", "exec",
                       self.config["stock_container"], "php", "artisan",
                       "federation:block-sync-reconcile", "--limit=10", "--spread=0",
                       "--no-interaction"])
        require("Queued 1 block synchronizations." in raw, "Native periodic peer selection failed")
        self.stock_worker()
        after = self.stock_state()
        require(after["received"] == int(blocked), "Stock repair did not converge")
        require((after["notifications"], after["statuses"]) ==
                (before["notifications"], before["statuses"]), "Stock repair created content")
        return after

    def scenario(self, case, fresh_undo=False):
        stock_sends = case.startswith("pixelfed-")
        wanted = case.endswith("block") and not case.endswith("unblock")
        require(not fresh_undo or (stock_sends and wanted),
                "Fresh Undo acceptance requires the pixelfed-block case")
        before_be, before_stock = self.be_state(), self.stock_state()
        require(bool(before_be["blocked"] if stock_sends else before_be["local_blocked"])
                != wanted, "Set the sender's native block state opposite to the chosen operation first")
        require((before_be["blocked"] if stock_sends else bool(before_stock["received"]))
                != wanted, "Receiver must initially agree with the sender")
        destination = self.be if stock_sends else self.stock
        with self.drop_inbox(destination):
            if stock_sends:
                self.stock_mutate(wanted)
                self.stock_worker()
            else:
                self.backend_mutate(wanted)
                time.sleep(4)
            missing_be, missing_stock = self.be_state(), self.stock_state()
            require((missing_be["blocked"] if stock_sends else bool(missing_stock["received"]))
                    != wanted, "Fault did not preserve the missing delivery")
            if stock_sends:
                repair = self.repair_backend(wanted)
                require(repair["blocked"] == wanted and repair["attempted"] and
                        repair["state"] == "scheduled", "Native backend repair did not converge")
            else:
                self.repair_stock(wanted)
            after_be, after_stock = self.be_state(), self.stock_state()
            require((after_be["blocks"], after_be["undos"], after_be["notifications"]) ==
                    (missing_be["blocks"], missing_be["undos"], missing_be["notifications"]),
                    "Repair manufactured an activity or notification")
            require((after_stock["notifications"], after_stock["statuses"]) ==
                    (missing_stock["notifications"], missing_stock["statuses"]),
                    "Repair manufactured stock content")
        result = {"case": case, "passed": True, "proxy_restored": True,
                  "production_touched": False, "manual_repair_jobs_inserted": 0}
        if fresh_undo:
            self.stock_mutate(False)
            self.stock_worker()
            fresh = self.backend("fresh-native-undo", '''
false = User.blocks?(remote, local)
undo_query = from a in Activity, where: a.actor == ^remote.ap_id and fragment("?->>'type' = 'Undo'", a.data)
undo = Repo.one!(from a in undo_query, order_by: [desc: a.id], limit: 1)
original = undo.data["object"]
nil = Activity.get_by_ap_id(original)
nil = Object.get_by_ap_id(original)
marker = State.current(remote, local)
age = NaiveDateTime.diff(NaiveDateTime.utc_now(), marker.changed_at)
true = age >= 0 and age < 120
IO.puts("RESULT=" <> Jason.encode!(%{undo_id: undo.data["id"], marker_age_seconds: age}))
''')
            current = self.be_state()
            require(current["undos"] == after_be["undos"] + 1 and
                    current["blocks"] == after_be["blocks"] and
                    current["notifications"] == after_be["notifications"],
                    "Fresh Undo did not preserve the native activity/notification contract")
            result["fresh_undo"] = fresh
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--case", required=True, choices=(
        "pixelfed-block", "pixelfed-unblock", "unfathomably-block", "unfathomably-unblock"))
    parser.add_argument("--fresh-undo", action="store_true",
                        help="Follow pixelfed-block repair with a real immediate native Undo")
    args = parser.parse_args()
    # Exclusive creation preserves prior evidence and serializes proxy fault work.
    args.output.mkdir(mode=0o700)
    config = json.loads(args.config.read_text())
    lock_path = Path(config["proxy_config"]).resolve(strict=True).with_suffix(".fault.lock")
    with lock_path.open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fixture = Fixture(config, args.output)
        fixture.preflight()
        result = fixture.scenario(args.case, args.fresh_undo)
    (args.output / "result.json").write_text(json.dumps(result))
    print(json.dumps(result))


if __name__ == "__main__":
    main()

# end of unfathomably-block-sync-fault-smoke.py
