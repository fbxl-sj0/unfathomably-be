#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: ghost-create-multiple-databases.sh
#
# Purpose:
#
#   Create the separate Ghost publication and ActivityPub databases expected
#   by Ghost's official Docker topology.
#
# Responsibilities:
#
#   * create each database named by MYSQL_MULTIPLE_DATABASES
#   * grant the configured disposable MySQL user access to each database
#
# This file intentionally does NOT contain:
#
#   * production database provisioning
#   * application migrations
#   * persistent credentials
#

if [ -n "${MYSQL_MULTIPLE_DATABASES:-}" ]; then
    #
    # The official MySQL entrypoint sources this file rather than executing it.
    # Do not change shell options or call exit here, since either action would
    # alter or terminate the parent entrypoint after the databases are created.
    #
    for database in $(printf '%s' "$MYSQL_MULTIPLE_DATABASES" | tr ',' ' '); do
        mysql -uroot -p"$MYSQL_ROOT_PASSWORD" <<SQL
CREATE DATABASE IF NOT EXISTS \`$database\`;
GRANT ALL ON \`$database\`.* TO '$MYSQL_USER'@'%';
SQL
    done
fi

# end of docker-resources/ghost-create-multiple-databases.sh
