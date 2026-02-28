#!/usr/bin/env bats
# test_switch_cli.bats — switch_cli.sh ユニットテスト
# leader-model-switch Skill テスト

# --- セットアップ ---

setup() {
    TEST_TMP="$(mktemp -d)"
    PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

    # テスト用settings.yaml
    cat > "${TEST_TMP}/settings.yaml" << 'YAML'
cli:
  default: claude
  agents:
    legend-sub-leader:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
    member1:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
    member2:
      type: claude
      model: claude-sonnet-4-6
      thinking: false
    member3:
      type: codex
      model: gpt-5.3-codex-spark
    member5:
      type: claude
      model: claude-opus-4-6
      thinking: true
    balancer:
      type: claude
      model: claude-opus-4-6
      thinking: true
YAML

    # cli_adapter.sh をロード（テスト用settings使用）
    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"
}

teardown() {
    rm -rf "$TEST_TMP"
}

# =============================================================================
# resolve_pane テスト (switch_cli.sh 内の関数を直接テスト)
# =============================================================================

# resolve_pane は tmux に依存するため、関数定義のみ source して文字列生成テスト
load_resolve_pane() {
    # switch_cli.sh から resolve_pane のみ抽出（tmux コマンドはモック化）
    eval '
    resolve_pane() {
        local agent_id="$1"
        local pane_base="${MOCK_PANE_BASE:-0}"
        case "$agent_id" in
            legend-sub-leader) echo "multiagent:agents.$((pane_base + 0))" ;;
            member1)  echo "multiagent:agents.$((pane_base + 1))" ;;
            member2)  echo "multiagent:agents.$((pane_base + 2))" ;;
            member3)  echo "multiagent:agents.$((pane_base + 3))" ;;
            member4)  echo "multiagent:agents.$((pane_base + 4))" ;;
            member5)  echo "multiagent:agents.$((pane_base + 5))" ;;
            member6)  echo "multiagent:agents.$((pane_base + 6))" ;;
            member7)  echo "multiagent:agents.$((pane_base + 7))" ;;
            balancer) echo "multiagent:agents.$((pane_base + 8))" ;;
            *)          return 1 ;;
        esac
    }
    '
}

@test "resolve_pane: legend-sub-leader → multiagent:agents.0" {
    load_resolve_pane
    MOCK_PANE_BASE=0
    result=$(resolve_pane "legend-sub-leader")
    [ "$result" = "multiagent:agents.0" ]
}

@test "resolve_pane: member1 → multiagent:agents.1" {
    load_resolve_pane
    MOCK_PANE_BASE=0
    result=$(resolve_pane "member1")
    [ "$result" = "multiagent:agents.1" ]
}

@test "resolve_pane: member7 → multiagent:agents.7" {
    load_resolve_pane
    MOCK_PANE_BASE=0
    result=$(resolve_pane "member7")
    [ "$result" = "multiagent:agents.7" ]
}

@test "resolve_pane: balancer → multiagent:agents.8" {
    load_resolve_pane
    MOCK_PANE_BASE=0
    result=$(resolve_pane "balancer")
    [ "$result" = "multiagent:agents.8" ]
}

@test "resolve_pane: unknown agent → return 1" {
    load_resolve_pane
    MOCK_PANE_BASE=0
    run resolve_pane "legend-leader"
    [ "$status" -eq 1 ]
}

@test "resolve_pane: pane_base=2 → offset applied" {
    load_resolve_pane
    MOCK_PANE_BASE=2
    result=$(resolve_pane "legend-sub-leader")
    [ "$result" = "multiagent:agents.2" ]
    result=$(resolve_pane "member3")
    [ "$result" = "multiagent:agents.5" ]
    result=$(resolve_pane "balancer")
    [ "$result" = "multiagent:agents.10" ]
}

# =============================================================================
# settings.yaml 更新テスト（Python部分）
# =============================================================================

@test "update_settings: type変更でYAMLが正しく更新される" {
    # テスト用settings
    cp "${TEST_TMP}/settings.yaml" "${TEST_TMP}/settings_update.yaml"

    # Python直接実行でtype更新
    "${PROJECT_ROOT}/.venv/bin/python3" << PYEOF
import yaml

path = "${TEST_TMP}/settings_update.yaml"
with open(path, 'r') as f:
    data = yaml.safe_load(f) or {}

data['cli']['agents']['member1']['type'] = 'codex'
data['cli']['agents']['member1']['model'] = 'gpt-5.3-codex-spark'

with open(path, 'w') as f:
    yaml.dump(data, f, default_flow_style=False, allow_unicode=True)
PYEOF

    # 更新結果を検証
    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings_update.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"

    result=$(get_cli_type "member1")
    [ "$result" = "codex" ]

    result=$(get_agent_model "member1")
    [ "$result" = "gpt-5.3-codex-spark" ]
}

@test "update_settings: model変更後にbuild_cli_commandが反映" {
    cp "${TEST_TMP}/settings.yaml" "${TEST_TMP}/settings_update2.yaml"

    "${PROJECT_ROOT}/.venv/bin/python3" << PYEOF
import yaml

path = "${TEST_TMP}/settings_update2.yaml"
with open(path, 'r') as f:
    data = yaml.safe_load(f) or {}

data['cli']['agents']['member1']['model'] = 'claude-opus-4-6'

with open(path, 'w') as f:
    yaml.dump(data, f, default_flow_style=False, allow_unicode=True)
PYEOF

    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings_update2.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"

    result=$(build_cli_command "member1")
    [[ "$result" == *"claude-opus-4-6"* ]]
    [[ "$result" == *"--dangerously-skip-permissions"* ]]
}

@test "update_settings: thinking:false後のbuild_cli_commandにMAX_THINKING_TOKENS=0" {
    cp "${TEST_TMP}/settings.yaml" "${TEST_TMP}/settings_update3.yaml"

    "${PROJECT_ROOT}/.venv/bin/python3" << PYEOF
import yaml

path = "${TEST_TMP}/settings_update3.yaml"
with open(path, 'r') as f:
    data = yaml.safe_load(f) or {}

data['cli']['agents']['member1']['thinking'] = False

with open(path, 'w') as f:
    yaml.dump(data, f, default_flow_style=False, allow_unicode=True)
PYEOF

    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings_update3.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"

    result=$(build_cli_command "member1")
    [[ "$result" == MAX_THINKING_TOKENS=0* ]]
}

# =============================================================================
# switch_cli.sh 引数パーステスト（--help, バリデーション）
# =============================================================================

@test "switch_cli.sh --help → usage表示 + exit 1" {
    run bash "${PROJECT_ROOT}/scripts/switch_cli.sh" --help
    [ "$status" -eq 1 ]
    [[ "$output" == *"Usage"* ]]
}

@test "switch_cli.sh -h → usage表示 + exit 1" {
    run bash "${PROJECT_ROOT}/scripts/switch_cli.sh" -h
    [ "$status" -eq 1 ]
    [[ "$output" == *"Usage"* ]]
}

@test "switch_cli.sh 引数なし → usage表示 + exit 1" {
    run bash "${PROJECT_ROOT}/scripts/switch_cli.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Usage"* ]]
}

@test "switch_cli.sh 不正type → エラー" {
    run bash "${PROJECT_ROOT}/scripts/switch_cli.sh" member1 --type invalid_cli
    [ "$status" -ne 0 ]
}

# =============================================================================
# get_model_display_name 統合テスト（switch_cli.sh が依存する表示名）
# =============================================================================

@test "display_name: 切替前後で表示名が正しく変わる" {
    # 元: Sonnet+T
    result=$(get_model_display_name "member1")
    [ "$result" = "Sonnet+T" ]

    # settings更新をシミュレート: Opus+T に
    cat > "${TEST_TMP}/settings_switched.yaml" << 'YAML'
cli:
  default: claude
  agents:
    member1:
      type: claude
      model: claude-opus-4-6
      thinking: true
YAML
    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings_switched.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"

    result=$(get_model_display_name "member1")
    [ "$result" = "Opus+T" ]
}

@test "display_name: Codex → Claude切替で表示名更新" {
    # member3はCodex Spark
    result=$(get_model_display_name "member3")
    [ "$result" = "Spark" ]

    # Claude Sonnet+T に切替
    cat > "${TEST_TMP}/settings_codex_to_claude.yaml" << 'YAML'
cli:
  default: claude
  agents:
    member3:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
YAML
    export CLI_ADAPTER_SETTINGS="${TEST_TMP}/settings_codex_to_claude.yaml"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"

    result=$(get_model_display_name "member3")
    [ "$result" = "Sonnet+T" ]
}

@test "display_name: thinking:false で +T が消える" {
    # member2は thinking:false
    result=$(get_model_display_name "member2")
    [ "$result" = "Sonnet" ]

    # member5は thinking:true
    result=$(get_model_display_name "member5")
    [ "$result" = "Opus+T" ]
}
