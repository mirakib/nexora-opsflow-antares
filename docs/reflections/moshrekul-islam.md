# Reflection — Moshrekul Islam

## My role and what I delivered

- I handled MySQL backups, restore testing, and live resilience checks.
- I verified the backup by restoring it into a controlled namespace and checking the row counts.
- I documented the backup, recovery results, and decision log.

## The hardest problem I faced, and how I diagnosed it

- The first restore used a placeholder file name and could not find the backup in S3.
- I checked the job output, corrected the file name, and restored successfully.
- The load test also showed that malformed JSON requests caused errors, so I verified the request format before repeating the test.

## A decision I would make differently, and why

- I would record the backup file name and timestamp clearly before starting a restore.
- I would confirm the API payload and baseline behavior before combining the load test with a pod-kill test.

## What I learned (technical and teamwork)

- A backup is only useful if it can be restored and verified.
- During the MySQL restart, the application recovered in 20 seconds without restarting the backend pods.
- Team communication and respecting PROD time slots kept the work coordinated.

## What I would improve next in OpsFlow

- Add point-in-time recovery or binlog shipping to reduce the 15-minute RPO.
- Add cross-region backup replication.
- Use autoscaling instead of manual replica changes.
