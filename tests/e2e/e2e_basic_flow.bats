#!/usr/bin/env bats
# ═══════════════════════════════════════════════════════════════
# E2E-001: Basic Flow Test
# ═══════════════════════════════════════════════════════════════
# Validates the core orchestration flow:
#   1. cmd YAML placed → legend-sub-leader inbox notified
#   2. legend-sub-leader processes cmd → creates subtask for member1
#   3. member1 receives task_assigned → processes task
#   4. member1 writes completion report
#   5. member1 notifies legend-sub-leader → legend-sub-leader receives report_received
#
# Uses mock_cli.sh (no real AI APIs needed).
# ═══════════════════════════════════════════════════════════════

# bats file_tags=e2e

load "../test_helper/bats-support/load"
load "../test_helper/bats-assert/load"

# Load E2E helpers
E2E_HELPERS_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/helpers" && pwd)"
source "$E2E_HELPERS_DIR/setup.bash"
source "$E2E_HELPERS_DIR/assertions.bash"
source "$E2E_HELPERS_DIR/tmux_helpers.bash"

# ─── Lifecycle ───

setup_file() {
    # Skip in CI if tmux is not available
    command -v tmux &>/dev/null || skip "tmux not available"
    command -v python3 &>/dev/null || skip "python3 not available"
    python3 -c "import yaml" 2>/dev/null || skip "python3-yaml not available"

    setup_e2e_session 3
}

teardown_file() {
    teardown_e2e_session
}

setup() {
    reset_queues
    # Wait briefly for mock CLIs to be ready
    sleep 1
}

# ═══════════════════════════════════════════════════════════════
# E2E-001-A: Direct task assignment to member
# ═══════════════════════════════════════════════════════════════
# Simplified flow: place task YAML + send inbox nudge → member processes

@test "E2E-001-A: member1 processes assigned task via inbox nudge" {
    # 1. Place task YAML for member1
    cp "$PROJECT_ROOT/tests/e2e/fixtures/task_member1_basic.yaml" \
       "$E2E_QUEUE/queue/tasks/member1.yaml"

    # 2. Write task_assigned to member1's inbox
    bash "$E2E_QUEUE/scripts/inbox_write.sh" "member1" \
        "タスクYAMLを読んで作業開始せよ。" "task_assigned" "legend-sub-leader"

    # 3. Send inbox nudge to member1
    local member1_pane
    member1_pane=$(pane_target 1)
    send_to_pane "$member1_pane" "inbox1"

    # 4. Wait for task to complete (status → done)
    run wait_for_yaml_value "$E2E_QUEUE/queue/tasks/member1.yaml" "task.status" "done" 30
    assert_success

    # 5. Verify report was written
    run wait_for_file "$E2E_QUEUE/queue/reports/member1_report.yaml" 10
    assert_success

    # 6. Verify report content
    assert_yaml_field "$E2E_QUEUE/queue/reports/member1_report.yaml" "status" "done"
    assert_yaml_field "$E2E_QUEUE/queue/reports/member1_report.yaml" "worker_id" "member1"
    assert_yaml_field "$E2E_QUEUE/queue/reports/member1_report.yaml" "task_id" "subtask_test_001a"

    # 7. Verify inbox was processed (all read)
    run assert_inbox_unread_count "$E2E_QUEUE/queue/inbox/member1.yaml" 0
    assert_success
}

# ═══════════════════════════════════════════════════════════════
# E2E-001-B: Legend-sub-leader decomposes cmd into subtask for member
# ═══════════════════════════════════════════════════════════════

@test "E2E-001-B: legend-sub-leader receives cmd, decomposes into member subtask" {
    # 1. Place cmd YAML for legend-sub-leader
    cp "$PROJECT_ROOT/tests/e2e/fixtures/cmd_basic.yaml" \
       "$E2E_QUEUE/queue/leader_to_sub.yaml"

    # 2. Write cmd_new to legend-sub-leader's inbox
    bash "$E2E_QUEUE/scripts/inbox_write.sh" "legend-sub-leader" \
        "cmd_test_001を発行した。" "cmd_new" "legend-leader"

    # 3. Send nudge to legend-sub-leader — legend-sub-leader reads inbox, sees cmd_new, decomposes
    local legend_sub_leader_pane
    legend_sub_leader_pane=$(pane_target 0)
    send_to_pane "$legend_sub_leader_pane" "inbox1"

    # 4. Wait for legend-sub-leader to create subtask for member1
    run wait_for_file "$E2E_QUEUE/queue/tasks/member1.yaml" 20
    assert_success

    # 5. Verify subtask was created with correct structure
    assert_yaml_field "$E2E_QUEUE/queue/tasks/member1.yaml" "task.status" "assigned"
    assert_yaml_field "$E2E_QUEUE/queue/tasks/member1.yaml" "task.parent_cmd" "cmd_test_001"

    # 6. Wait and verify member1 received task_assigned inbox
    sleep 1
    run assert_inbox_message_exists "$E2E_QUEUE/queue/inbox/member1.yaml" "legend-sub-leader" "task_assigned"
    assert_success
}

# ═══════════════════════════════════════════════════════════════
# E2E-001-C: Full flow — cmd → decompose → execute → report
# ═══════════════════════════════════════════════════════════════

@test "E2E-001-C: full flow from cmd to completion report" {
    # 1. Place cmd YAML
    cp "$PROJECT_ROOT/tests/e2e/fixtures/cmd_basic.yaml" \
       "$E2E_QUEUE/queue/leader_to_sub.yaml"

    local legend_sub_leader_pane member1_pane
    legend_sub_leader_pane=$(pane_target 0)
    member1_pane=$(pane_target 1)

    # 2. Trigger legend-sub-leader to decompose (inbox1 → process_inbox detects cmd_new → decompose)
    bash "$E2E_QUEUE/scripts/inbox_write.sh" "legend-sub-leader" \
        "cmd_test_001を発行した。" "cmd_new" "legend-leader"
    send_to_pane "$legend_sub_leader_pane" "inbox1"

    # 3. Wait for subtask creation
    run wait_for_file "$E2E_QUEUE/queue/tasks/member1.yaml" 20
    assert_success

    # 4. Trigger member1 to process
    send_to_pane "$member1_pane" "inbox1"

    # 5. Wait for completion
    run wait_for_yaml_value "$E2E_QUEUE/queue/tasks/member1.yaml" "task.status" "done" 30
    assert_success

    # 6. Verify report exists
    run wait_for_file "$E2E_QUEUE/queue/reports/member1_report.yaml" 10
    assert_success

    # 7. Verify report fields
    assert_yaml_field "$E2E_QUEUE/queue/reports/member1_report.yaml" "status" "done"

    # 8. Verify legend-sub-leader received report notification
    sleep 2
    run assert_inbox_message_exists "$E2E_QUEUE/queue/inbox/legend-sub-leader.yaml" "member1" "report_received"
    assert_success
}
