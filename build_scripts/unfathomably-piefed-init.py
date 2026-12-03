#!/usr/bin/env python3
# Project: Unfathomably disposable peer qualification
# File: unfathomably-piefed-init.py
# Purpose: Give stock PieFed's password prompt a real terminal during setup.
# Responsibilities: Bounded prompts, private credentials, child cleanup,
# and preservation of an already initialized, owned disposable database.
# This file does not modify PieFed source or create production accounts.

import errno
import os
import pty
import select
import signal
import sys
import termios
import time


def validate_inputs(username, email, password, timeout):
    answers = [username, email, password]
    if any(not value or len(value) > 1024 or any(c in value for c in "\x00\r\n")
           for value in answers):
        raise ValueError("Invalid PieFed initialization input")
    if len(password) < 8 or not 1 <= timeout <= 300:
        raise ValueError("Invalid PieFed password length or setup timeout")
    return answers


def fixture_is_initialized(username, email, password):
    # Stock `flask init-db` drops every application table. A web-container
    # restart must never rotate peer keys or erase the retained wire evidence.
    # Inspect through the same native application/model entry point as Flask;
    # a filesystem marker cannot establish which database we are connected to.
    # The helper is mounted in /tmp, while Flask loads its application from
    # the working directory. Match that lookup rather than importing from /tmp.
    application_root = os.getcwd()
    if application_root not in sys.path:
        sys.path.insert(0, application_root)
    from pyfedi import app
    from app.models import Site, User

    with app.app_context():
        site = Site.query.first()
        if site is None:
            if User.query.first() is not None:
                raise RuntimeError("Refusing to initialize a database with existing accounts")
            return False

        from werkzeug.security import check_password_hash

        admin = User.query.filter_by(user_name=username).first()
        if not (
            admin is not None
            and admin.ap_id in (None, "")
            and (admin.email or "").casefold() == email.casefold()
            and admin.verified
            and not admin.banned
            and not admin.deleted
            and any(role.name == "Admin" for role in admin.roles)
            and site.public_key
            and admin.public_key
            and admin.private_key
            and check_password_hash(admin.password_hash, password)
        ):
            raise RuntimeError("Existing PieFed database does not match the owned fixture")
        return True


def initialize(username, email, password, timeout=120):
    answers = validate_inputs(username, email, password, timeout)
    prompts = [b"Admin user name", b"Admin email address:", b"Admin password:"]
    pid, terminal = pty.fork()
    if pid == 0:
        os.execvp("flask", ["flask", "init-db"])
    completed = 0
    password_index = 0
    captured = b""
    deadline = time.monotonic() + timeout
    status = None
    try:
        while time.monotonic() < deadline:
            waited, value = os.waitpid(pid, os.WNOHANG)
            if waited:
                status = value
                break
            if select.select([terminal], [], [], 0.1)[0]:
                try:
                    block = os.read(terminal, 8192)
                except OSError as error:
                    if error.errno != errno.EIO:
                        raise
                    block = b""
                captured = (captured + block)[-65536:]
                if completed < 2 and prompts[completed] in captured:
                    os.write(terminal, (answers[completed] + "\n").encode())
                    completed += 1
            if completed == 2 and prompts[2] in captured:
                # pwinput restores and re-enters raw mode for every character.
                # Bulk input can be flushed, and Enter must be CR, not LF.
                # Wait for both raw mode and the previous mask acknowledgement.
                raw = not termios.tcgetattr(terminal)[3] & (termios.ICANON | termios.ECHO)
                masks = captured.split(prompts[2], 1)[1].count(b"*")
                if raw and masks >= password_index:
                    if password_index < len(password):
                        os.write(terminal, password[password_index].encode())
                        password_index += 1
                    else:
                        os.write(terminal, b"\r")
                        completed = 3
        if status is None:
            raise TimeoutError("PieFed initialization exceeded its time budget")
        if os.waitstatus_to_exitcode(status) != 0 or completed != len(prompts):
            safe_output = captured.decode(errors="replace").replace(password, "[redacted]")
            raise RuntimeError("Stock PieFed initialization failed:\n" + safe_output[-4096:])
    finally:
        os.close(terminal)
        if status is None:
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)


def main():
    if len(sys.argv) != 3:
        raise ValueError("Expected the disposable admin username and email")
    username, email = sys.argv[1:]
    password = os.environ["PIEFED_SMOKE_INIT_PASSWORD"]
    timeout = float(os.environ.get("PIEFED_SMOKE_INIT_TIMEOUT", "120"))
    validate_inputs(username, email, password, timeout)
    if fixture_is_initialized(username, email, password):
        print("Stock PieFed initialization already completed; preserving database")
        return
    initialize(username, email, password, timeout)
    print("Stock PieFed initialization completed")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, TimeoutError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)

# end of unfathomably-piefed-init.py
