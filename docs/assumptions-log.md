# OpsFlow v1.0 --- Assumptions Log

**Project:** OpsFlow v1.0 --- Release Engineering & Cloud Delivery\
**Client:** Nexora Distribution Ltd.\
**Location in repository:** `docs/assumptions-log.md`\
**Created:** 2026-11-23\
**Maintained by:** DevOps & Cloud Engineering Team\
**Status:** Living document --- update whenever an ambiguity is
identified or an interpretation is agreed.

------------------------------------------------------------------------

## 1. Purpose

Record project details that are not explicitly specified in the Project
Handbook, the open points identified while reviewing the project
documents and repository, and the interpretation the team has chosen so
work can continue without clarification from the Engineering Lead.

This log records **team interpretations and decisions**, not changes to
the handbook. If later evidence contradicts an assumption, update the
entry and assess its impact.

## 2. How to use this log

1.  Add an entry whenever the team finds an unclear, missing, or
    ambiguous requirement.
2.  Describe the open point neutrally. Do not present an unverified
    guess as a fact.
3.  Record the interpretation the team has chosen and why it is
    reasonable.
4.  Identify the affected work, risks, and how the interpretation will
    be validated.
5.  Give each entry a unique ID (`ASM-001`, `ASM-002`, ...).
6.  Update the status when the assumption is validated, changed, or no
    longer relevant.
7.  Link related Redmine tickets, decision records, pull requests, test
    results, or other evidence.

**Suggested statuses:** `Open`, `Accepted`, `Validated`, `Revised`,
`Rejected`, `Closed`.

## 3. Handbook-stated constraints and assumptions

The following are stated in the Project Handbook. They are baseline
project conditions, not new assumptions invented by the team.

### 3.1 Constraints

-   The engagement has five delivery days; the release freeze is Friday,
    27 November 2026.
-   The AWS budget is **\$10 per team**; do not assume free-tier
    eligibility or credits.
-   Use single-node Kubernetes in each environment; Amazon EKS is out of
    scope.
-   Do not use managed databases, NAT gateways, or load balancers.
-   High availability is to be designed and costed, not built.
-   Do not modify the OpsFlow application code.
-   Database and cluster administration ports must never be public.

### 3.2 Assumptions stated by the handbook

-   Nexora's approved OpsFlow v1.0 release is handed over to every team.
-   Each team has a workstation able to run the DEV VM (16 GB RAM
    recommended).
-   AWS access and project tracking are issued by the Engineering Lead.
-   Each team builds and runs its own monitoring platform.
-   Only synthetic sample data is used.
-   Internet access is available for packages and base images.

If the team discovers that any stated condition is not true in practice,
record the discrepancy as an open point below and document the team's
response.

## 4. Team assumptions and open points register

Add one row per distinct open point. Replace the example placeholder row
with actual findings from the document/repository walkthrough; do not
leave invented or unverified entries in this log.

  -------------------------------------------------------------------------------------------------------------------------
  ID        Date         Area /  Open point   Team's chosen    Rationale        Impact if     Validation   Owner   Status
            identified   work    or ambiguity interpretation /                  incorrect     method /             
                         item                 assumption                                      evidence             
  --------- ------------ ------- ------------ ---------------- ---------------- ------------- ------------ ------- --------
  ASM-001   YYYY-MM-DD   Area /  Describe     State the        Explain why this Describe      State the    Name /  Open
                         D1-xx   what the     interpretation   interpretation   affected      test,        role    
                                 handbook or  the team has     is reasonable.   scope,        review, or           
                                 repository   agreed to use.                    security,     evidence             
                                 does not                                       cost,         that will            
                                 make                                           schedule, or  confirm it.          
                                 explicit.                                      operations.                        

  -------------------------------------------------------------------------------------------------------------------------

## 5. Initial Day 1 review checklist

Complete these checks during the Day 1 document and repository
walkthrough. **Only add an assumption-register entry if the team
actually identifies an ambiguity or open point.** The topics below are
prompts, not pre-approved decisions.

-   [ ] Review the supplied OpsFlow documentation and repository.
-   [ ] Record unclear requirements, missing details, and conflicting
    information.
-   [ ] Review the backend test instructions; record any ambiguity about
    prerequisites, command, configuration, or expected result.
-   [ ] Record the team's interpretation for each identified open point.
-   [ ] Review and agree the Kubernetes distribution selected for the
    DEV VM, documenting the comparison and rationale in the appropriate
    architecture/decision record.
-   [ ] Check that interpretations remain within the handbook's scope,
    constraints, security requirements, and AWS budget.
-   [ ] Link relevant Redmine tickets and supporting evidence.
-   [ ] Review the log as a team and keep it updated as work progresses.

## 6. Change history

  -----------------------------------------------------------------------
  Date                    Change                  Updated by
  ----------------------- ----------------------- -----------------------
  2026-11-23              Initial assumptions-log DevOps & Cloud
                          template created for    Engineering Team
                          Day 1.                  

  -----------------------------------------------------------------------

------------------------------------------------------------------------

## 7. Source reference

This log is prepared from the **OpsFlow v1.0 Project Handbook**,
particularly:

-   Section 1.8 --- Constraints & Assumptions.
-   Section 2.2 --- Daily Working Rhythm and the instruction to record
    team decisions/assumptions where the handbook does not specify an
    answer.
-   Section 6.2 --- D1-02, which requires the team to split and study
    the documents and repository, walk one another through the material,
    run backend tests locally, and record open points and the team's
    chosen interpretation in an assumptions log in `docs/`.
-   Section 6.3 --- Day 1 deliverables, which lists the assumptions log
    with the WBS and complete Redmine plan, due at 15:00.

**Important:** The handbook does not prescribe a fixed assumptions-log
schema. The register fields and checklist in this file are a practical
team template; populate them with findings and decisions actually made
by your team.
