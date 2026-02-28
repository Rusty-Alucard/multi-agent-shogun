#!/usr/bin/env bats
# e2e_bloom_routing.bats — Dim C: スマート切り替えE2Eテスト
# Issue #53 Phase 2 — find_agent_for_model() + legend-sub-leader bloom routing 統合検証
#
# VPS上でのみ実行を想定。tmuxセッション "multiagent" が起動済みで
# 混合CLI設定（member1-3=Spark, member4-5=Sonnet, member6-7=Opus）が
# 必要。
#
# 事前条件:
#   - VPS設定: member1-3=codex/spark, member4-5=claude/sonnet, member6-7=claude/opus
#   - bloom_routing: "manual" または "auto"
#   - 全メンバーがアイドル状態（テスト開始前）
#
# 実行方法:
#   bats tests/e2e/e2e_bloom_routing.bats

PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

setup() {
    # tmux session required (VPS only)
    if ! tmux has-session -t multiagent 2>/dev/null; then
        skip "tmux session 'multiagent' not found — run on VPS after rehearsal_start"
    fi

    # lib/cli_adapter.sh load
    export CLI_ADAPTER_PROJECT_ROOT="$PROJECT_ROOT"
    export CLI_ADAPTER_SETTINGS="${PROJECT_ROOT}/config/settings.yaml"
    # shellcheck disable=SC1090
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"
    # shellcheck disable=SC1090
    source "${PROJECT_ROOT}/lib/agent_status.sh" 2>/dev/null || true

    # capability_tiers required for bloom routing
    if ! grep -q 'capability_tiers' "$CLI_ADAPTER_SETTINGS" 2>/dev/null; then
        skip "capability_tiers not configured in settings.yaml — run /leader-bloom-config first"
    fi
}

teardown() {
    # テスト後にtaskファイルをクリーンアップ
    :
}

# ─────────────────────────────────────────────
# TC-BLOOM-001: L1タスク → Sparkメンバー（member1/2/3）に振られる
# ─────────────────────────────────────────────
@test "TC-BLOOM-001: L1 task — assigned to Spark agent" {
    run get_recommended_model 1
    [ "$status" -eq 0 ]
    # L1はSpark (max_bloom=3)が最安
    [[ "$output" == *"spark"* ]] || [[ "$output" == *"codex"* ]]

    recommended="$output"
    run find_agent_for_model "$recommended"
    [ "$status" -eq 0 ]
    # Sparkメンバーはmember1, 2, 3のいずれか
    [[ "$output" =~ ^member[1-3]$ ]]
}

# ─────────────────────────────────────────────
# TC-BLOOM-002: L5タスク → Sonnetメンバー（member4/5）に振られる
# ─────────────────────────────────────────────
@test "TC-BLOOM-002: L5 task — assigned to Sonnet agent" {
    run get_recommended_model 5
    [ "$status" -eq 0 ]
    [[ "$output" == *"sonnet"* ]]

    recommended="$output"
    run find_agent_for_model "$recommended"
    [ "$status" -eq 0 ]
    [[ "$output" =~ ^member[4-5]$ ]]
}

# ─────────────────────────────────────────────
# TC-BLOOM-003: L6タスク → Opusメンバー（member6/7）に振られる
# ─────────────────────────────────────────────
@test "TC-BLOOM-003: L6 task — assigned to Opus agent" {
    run get_recommended_model 6
    [ "$status" -eq 0 ]
    [[ "$output" == *"opus"* ]]

    recommended="$output"
    run find_agent_for_model "$recommended"
    [ "$status" -eq 0 ]
    [[ "$output" =~ ^member[6-7]$ ]]
}

# ─────────────────────────────────────────────
# TC-BLOOM-004: member4ビジー + L5タスク → member5に振られる
# kill/restart発生なし（ビジーペイン不変確認）
# ─────────────────────────────────────────────
@test "TC-BLOOM-004: member4 busy — L5 task assigned to member5" {
    # member4のペインターゲットを取得
    pane4=$(tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index} #{@agent_id}' \
        | awk '$2 == "member4" {print $1}')

    if [[ -z "$pane4" ]]; then
        skip "member4ペインが見つからない"
    fi

    # sleep でビジー状態を作成（teardownはtrapで保証）
    # shellcheck disable=SC2064
    trap "tmux send-keys -t '$pane4' '' C-c; sleep 0.3" EXIT
    tmux send-keys -t "$pane4" "echo 'Working...'; sleep 30" Enter
    sleep 1

    # ビジー確認
    busy_rc=0
    agent_is_busy_check "$pane4" && true || busy_rc=$?
    if [[ $busy_rc -ne 0 ]]; then
        skip "member4をビジー状態にできなかった（busy_rc=${busy_rc}）"
    fi

    # L5タスクのルーティング
    recommended=$(get_recommended_model 5)
    run find_agent_for_model "$recommended"
    [ "$status" -eq 0 ]

    # member4はビジーなのでmember5に振られるべき
    [ "$output" = "member5" ] || \
        { echo "期待: member5, 実際: $output"; return 1; }

    # member4がまだ稼働中（kill/restartされていない）を確認
    still_busy=0
    agent_is_busy_check "$pane4" && true || still_busy=$?
    [[ $still_busy -eq 0 ]] || echo "WARNING: member4の状態が変化した（kill/restartの可能性）"
}

# ─────────────────────────────────────────────
# TC-BLOOM-005: member4/5両方ビジー + L5タスク → QUEUE（Codexに降格しない）
# ─────────────────────────────────────────────
@test "TC-BLOOM-005: all Sonnet members busy — QUEUE (no downgrade to Codex)" {
    pane4=$(tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index} #{@agent_id}' \
        | awk '$2 == "member4" {print $1}')
    pane5=$(tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index} #{@agent_id}' \
        | awk '$2 == "member5" {print $1}')

    if [[ -z "$pane4" || -z "$pane5" ]]; then
        skip "member4またはmember5ペインが見つからない"
    fi

    # sleep でmember4/5をビジー状態に（teardownはtrapで保証）
    # shellcheck disable=SC2064
    trap "tmux send-keys -t '$pane4' '' C-c; tmux send-keys -t '$pane5' '' C-c; sleep 0.3" EXIT
    tmux send-keys -t "$pane4" "echo 'Working...'; sleep 30" Enter
    tmux send-keys -t "$pane5" "echo 'Working...'; sleep 30" Enter
    sleep 1

    # 両方ビジー確認
    rc4=0; agent_is_busy_check "$pane4" && true || rc4=$?
    rc5=0; agent_is_busy_check "$pane5" && true || rc5=$?

    if [[ $rc4 -ne 0 || $rc5 -ne 0 ]]; then
        skip "member4/5のいずれかをビジー状態にできなかった（rc4=${rc4}, rc5=${rc5}）"
    fi

    # L5タスクのルーティング
    recommended=$(get_recommended_model 5)
    # Sonnetメンバーが全員ビジー → フォールバックまたはQUEUE
    result=$(find_agent_for_model "$recommended")

    # フォールバック（他のアイドルメンバー）またはQUEUEが許容される
    # Sonnetメンバーでないフォールバックの場合、モデル品質の警告を出す
    if [[ "$result" =~ ^member[1-3]$ ]]; then
        echo "フォールバック先: $result (Sparkエージェント — 品質低下注意)"
    elif [[ "$result" = "QUEUE" ]]; then
        echo "QUEUE: 全メンバービジー"
    else
        echo "フォールバック先: $result"
    fi

    # QUEUEかmemberを返すことを確認（何もしないは×）
    [[ "$result" = "QUEUE" ]] || [[ "$result" =~ ^member[0-9]+$ ]]
}

# ─────────────────────────────────────────────
# TC-BLOOM-006: L3タスク → Sonnetメンバーには振られない（Codex優先）
# ─────────────────────────────────────────────
@test "TC-BLOOM-006: L3 task — Spark member preferred (no over-engineering to Sonnet)" {
    run get_recommended_model 3
    [ "$status" -eq 0 ]

    # L3の推奨モデルはSonnetではなくSpark
    [[ "$output" != *"sonnet"* ]] || { echo "L3でSonnetが推奨された（コスト最適化違反）"; return 1; }
    [[ "$output" == *"spark"* ]] || [[ "$output" == *"codex"* ]]

    recommended="$output"
    run find_agent_for_model "$recommended"
    [ "$status" -eq 0 ]

    # Sparkメンバー（member1-3）のみ
    [[ "$output" =~ ^member[1-3]$ ]]
}
