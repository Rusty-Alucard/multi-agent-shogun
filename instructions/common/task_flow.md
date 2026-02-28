# Task Flow

## Workflow: Legend-leader → Legend-sub-leader → Member

```
Producer: command → Legend-leader: write YAML → inbox_write → Legend-sub-leader: decompose → inbox_write → Member: execute → report YAML → inbox_write → Legend-sub-leader: update dashboard → Legend-leader: read dashboard
```

## Status Reference (Single Source)

Status is defined per YAML file type. **Keep it minimal. Simple is best.**

Fixed status set (do not add casually):
- `queue/leader_to_sub.yaml`: `pending`, `in_progress`, `done`, `cancelled`
- `queue/tasks/memberN.yaml`: `assigned`, `blocked`, `done`, `failed`
- `queue/tasks/pending.yaml`: `pending_blocked`
- `queue/ntfy_inbox.yaml`: `pending`, `processed`

Do NOT invent new status values without updating this section.

### Command Queue: `queue/leader_to_sub.yaml`

Meanings and allowed/forbidden actions (short):

- `pending`: not acknowledged yet
  - Allowed: Legend-sub-leader reads and immediately ACKs (`pending → in_progress`)
  - Forbidden: dispatching subtasks while still `pending`

- `in_progress`: acknowledged and being worked
  - Allowed: decompose/dispatch/collect/consolidate
  - Forbidden: moving goalposts (editing acceptance_criteria), or marking `done` without meeting all criteria

- `done`: complete and validated
  - Allowed: read-only (history)
  - Forbidden: editing old cmd to "reopen" (use a new cmd instead)

- `cancelled`: intentionally stopped
  - Allowed: read-only (history)
  - Forbidden: continuing work under this cmd (use a new cmd instead)

### Archive Rule

The active queue file (`queue/leader_to_sub.yaml`) must only contain
`pending` and `in_progress` entries. All other statuses are archived.

When a cmd reaches a terminal status (`done`, `cancelled`, `paused`),
Legend-sub-leader must move the entire YAML entry to `queue/leader_to_sub_archive.yaml`.

| Status | In active file? | Action |
|--------|----------------|--------|
| pending | YES | Keep |
| in_progress | YES | Keep |
| done | NO | Move to archive |
| cancelled | NO | Move to archive |
| paused | NO | Move to archive (restore to active when resumed) |

**Canonical statuses (exhaustive list — do NOT invent others)**:
- `pending` — not started
- `in_progress` — acknowledged, being worked
- `done` — complete (covers former "completed", "superseded", "active")
- `cancelled` — intentionally stopped, will not resume
- `paused` — stopped by Producer's decision, may resume later

Any other status value (e.g., `completed`, `active`, `superseded`) is
forbidden. If found during archive, normalize to the canonical set above.

**Legend-sub-leader rule (ack fast)**:
- The moment Legend-sub-leader starts processing a cmd (after reading it), update that cmd status:
  - `pending` → `in_progress`
  - This prevents "nobody is working" confusion and stabilizes escalation logic.

### Member Task File: `queue/tasks/memberN.yaml`

Meanings and allowed/forbidden actions (short):

- `assigned`: start now
  - Allowed: assignee member executes and updates to `done/failed` + report + inbox_write
  - Forbidden: other agents editing that member YAML

- `blocked`: do NOT start yet (prereqs missing)
  - Allowed: Legend-sub-leader unblocks by changing to `assigned` when ready, then inbox_write
  - Forbidden: nudging or starting work while `blocked`

- `done`: completed
  - Allowed: read-only; used for consolidation
  - Forbidden: reusing task_id for redo (use redo protocol)

- `failed`: failed with reason
  - Allowed: report must include reason + unblock suggestion
  - Forbidden: silent failure

Note:
- Normally, "idle" is a UI state (no active task), not a YAML status value.
- Exception (placeholder only): `status: idle` is allowed **only** when `task_id: null` (clean start template written by `rehearsal_start.sh --clean`).
  - In that state, the file is a placeholder and should be treated as "no task assigned yet".

### Pending Tasks (Legend-sub-leader-managed): `queue/tasks/pending.yaml`

- `pending_blocked`: holding area; **must not** be assigned yet
  - Allowed: Legend-sub-leader moves it to an `memberN.yaml` as `assigned` after prerequisites complete
  - Forbidden: pre-assigning to member before ready

### NTFY Inbox (Producer phone): `queue/ntfy_inbox.yaml`

- `pending`: needs processing
  - Allowed: Legend-leader processes and sets `processed`
  - Forbidden: leaving it pending without reason

- `processed`: processed; keep record
  - Allowed: read-only
  - Forbidden: flipping back to pending without creating a new entry

## Immediate Delegation Principle (Legend-leader)

**Delegate to Legend-sub-leader immediately and end your turn** so the Producer can input next command.

```
Producer: command → Legend-leader: write YAML → inbox_write → END TURN
                                        ↓
                                  Producer: can input next
                                        ↓
                              Legend-sub-leader/Member: work in background
                                        ↓
                              dashboard.md updated as report
```

## Event-Driven Wait Pattern (Legend-sub-leader)

**After dispatching all subtasks: STOP.** Do not launch background monitors or sleep loops.

```
Step 7: Dispatch cmd_N subtasks → inbox_write to member
Step 8: check_pending → if pending cmd_N+1, process it → then STOP
  → Legend-sub-leader becomes idle (prompt waiting)
Step 9: Member completes → inbox_write legend-sub-leader → watcher nudges legend-sub-leader
  → Legend-sub-leader wakes, scans reports, acts
```

**Why no background monitor**: inbox_watcher.sh detects member's inbox_write to legend-sub-leader and sends a nudge. This is true event-driven. No sleep, no polling, no CPU waste.

**Legend-sub-leader wakes via**: inbox nudge from member report, legend-leader new cmd, or system event. Nothing else.

## "Wake = Full Scan" Pattern

Claude Code cannot "wait". Prompt-wait = stopped.

1. Dispatch member
2. Say "stopping here" and end processing
3. Member wakes you via inbox
4. Scan ALL report files (not just the reporting one)
5. Assess situation, then act

## Report Scanning (Communication Loss Safety)

On every wakeup (regardless of reason), scan ALL `queue/reports/member*_report.yaml`.
Cross-reference with dashboard.md — process any reports not yet reflected.

**Why**: Member inbox messages may be delayed. Report files are already written and scannable as a safety net.

## Foreground Block Prevention (24-min Freeze Lesson)

**Legend-sub-leader blocking = entire army halts.** On 2026-02-06, foreground `sleep` during delivery checks froze legend-sub-leader for 24 minutes.

**Rule: NEVER use `sleep` in foreground.** After dispatching tasks → stop and wait for inbox wakeup.

| Command Type | Execution Method | Reason |
|-------------|-----------------|--------|
| Read / Write / Edit | Foreground | Completes instantly |
| inbox_write.sh | Foreground | Completes instantly |
| `sleep N` | **FORBIDDEN** | Use inbox event-driven instead |
| tmux capture-pane | **FORBIDDEN** | Read report YAML instead |

### Dispatch-then-Stop Pattern

```
✅ Correct (event-driven):
  cmd_008 dispatch → inbox_write member → stop (await inbox wakeup)
  → member completes → inbox_write legend-sub-leader → legend-sub-leader wakes → process report

❌ Wrong (polling):
  cmd_008 dispatch → sleep 30 → capture-pane → check status → sleep 30 ...
```

## Timestamps

**Always use `date` command.** Never guess.
```bash
date "+%Y-%m-%d %H:%M"       # For dashboard.md
date "+%Y-%m-%dT%H:%M:%S"    # For YAML (ISO 8601)
```

## Pre-Commit Gate (CI-Aligned)

Rule:
- Run the same checks as GitHub Actions *before* committing.
- Only commit when checks are OK.
- Ask the Producer before any `git push`.

Minimum local checks:
```bash
# Unit tests (same as CI)
bats tests/*.bats tests/unit/*.bats

# Instruction generation must be in sync (same as CI "Build Instructions Check")
bash scripts/build_instructions.sh
git diff --exit-code instructions/generated/
```
