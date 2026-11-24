#!/bin/bash
# D2-03.2 - Creates the least-privilege OpsFlow application user (README step 2).
# Runs once, only when MySQL initialises an EMPTY data directory, after 01_schema.sql and
# 02_seed.sql (the image runs /docker-entrypoint-initdb.d files in alphabetical order).
# DB_USER / DB_PASSWORD / MYSQL_ROOT_PASSWORD come from Kubernetes Secrets; nothing is printed.
# Host '%' instead of the README's 127.0.0.1: the backend connects from pod IPs that change.
MYSQL_PWD="${MYSQL_ROOT_PASSWORD}" mysql --protocol=socket -uroot <<SQL
CREATE USER IF NOT EXISTS '${DB_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT SELECT, INSERT, UPDATE, DELETE ON opsflow.* TO '${DB_USER}'@'%';
SQL
echo "03_app_user.sh: application user ready (SELECT, INSERT, UPDATE, DELETE on opsflow.*)"
