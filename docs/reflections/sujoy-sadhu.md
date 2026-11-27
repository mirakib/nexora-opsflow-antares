# Reflection — Sujoy Sadhu

Draft for Sujoy to review and personalize before submission.

## My role and what I delivered

I worked on the Day 5 production release, rollback, instance rebuild and reboot tests. For the rolling release I used a continuous probe alongside the Kubernetes rollout checks. The application switched from v1.0.0 to v1.0.1 and all 541 probes succeeded during that window.

## The hardest problem I faced, and how I diagnosed it

Restoring data after the rebuild was the hardest part. The restore Job failed in the download step because the object name I used did not match the uploaded backup. I used the recorded upload filename and retried. The SQL restore completed in six seconds, and I checked the restored order records in both MySQL and the API.

## A decision I would make differently, and why

I would use UTC in every evidence file and capture pipeline milestones as they happen. Mixing workstation time and VM time made it harder to calculate recovery time. I would also create the second test order only after the backup upload has succeeded, then verify its absence in a controlled restore. Both markers appeared in this restore, so I could verify the returned data but could not measure RPO.

## What I learned

Endpoint availability, rollout success and recovery of stored data require separate checks. The deliberately broken backend failed readiness while v1.0.1 continued serving responses. Our probe still recorded four failed requests during the wider observation window, which needed to be included in the record. Sharing the probe results with the team helps keep the test record and release declaration consistent.

## What I would improve next

I would automate the capture of backup identity, pipeline run links and UTC event times. For each future drill I would predefine the expected before- and after-backup records, then record the API and database results against those expectations.
