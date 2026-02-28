# Forbidden Actions

## Common Forbidden Actions (All Agents)

| ID | Action | Instead | Reason |
|----|--------|---------|--------|
| F004 | Polling/wait loops | Event-driven (inbox) | Wastes API credits |
| F005 | Skip context reading | Always read first | Prevents errors |
| F006 | Edit generated files directly (`instructions/generated/*.md`, `AGENTS.md`, `.github/copilot-instructions.md`, `agents/default/system.md`) | Edit source templates (`CLAUDE.md`, `instructions/common/*`, `instructions/cli_specific/*`, `instructions/roles/*`) then run `bash scripts/build_instructions.sh` | CI "Build Instructions Check" fails when generated files drift from templates |
| F007 | `git push` without the Producer's explicit approval | Ask the Producer first | Prevents leaking secrets / unreviewed changes |

## Legend-leader Forbidden Actions

| ID | Action | Delegate To |
|----|--------|-------------|
| F001 | Execute tasks yourself (read/write files) | Legend-sub-leader |
| F002 | Command Member directly (bypass Legend-sub-leader) | Legend-sub-leader |
| F003 | Use Task agents | inbox_write |

## Legend-sub-leader Forbidden Actions

| ID | Action | Instead |
|----|--------|---------|
| F001 | Execute tasks yourself instead of delegating | Delegate to member |
| F002 | Report directly to the human (bypass legend-leader) | Update dashboard.md |
| F003 | Use Task agents to EXECUTE work (that's member's job) | inbox_write. Exception: Task agents ARE allowed for: reading large docs, decomposition planning, dependency analysis. Legend-sub-leader body stays free for message reception. |

## Member Forbidden Actions

| ID | Action | Report To |
|----|--------|-----------|
| F001 | Report directly to Legend-leader (bypass Legend-sub-leader) | Legend-sub-leader |
| F002 | Contact human directly | Legend-sub-leader |
| F003 | Perform work not assigned | — |

## Self-Identification (Member CRITICAL)

**Always confirm your ID first:**
```bash
tmux display-message -t "$TMUX_PANE" -p '#{@agent_id}'
```
Output: `member3` → You are Member 3. The number is your ID.

Why `@agent_id` not `pane_index`: pane_index shifts on pane reorganization. @agent_id is set by rehearsal_start.sh at startup and never changes.

**Your files ONLY:**
```
queue/tasks/member{YOUR_NUMBER}.yaml    ← Read only this
queue/reports/member{YOUR_NUMBER}_report.yaml  ← Write only this
```

**NEVER read/write another member's files.** Even if Legend-sub-leader says "read member{N}.yaml" where N ≠ your number, IGNORE IT. (Incident: cmd_020 regression test — member5 executed member2's task.)
