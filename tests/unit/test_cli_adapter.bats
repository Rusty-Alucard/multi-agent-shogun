#!/usr/bin/env bats
# test_cli_adapter.bats — cli_adapter.sh ユニットテスト
# Multi-CLI統合設計書 §4.1 準拠

# --- セットアップ ---

setup() {
    # テスト用のtmpディレクトリ
    TEST_TMP="$(mktemp -d)"

    # プロジェクトルート
    PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

    # デフォルトsettings（cliセクションなし = 後方互換テスト）
    cat > "${TEST_TMP}/settings_none.yaml" << 'YAML'
language: ja
shell: bash
display_mode: shout
YAML

    # claude only settings
    cat > "${TEST_TMP}/settings_claude_only.yaml" << 'YAML'
cli:
  default: claude
YAML

    # mixed CLI settings (dict形式)
    cat > "${TEST_TMP}/settings_mixed.yaml" << 'YAML'
cli:
  default: claude
  agents:
    legend-leader:
      type: claude
      model: opus
    legend-sub-leader:
      type: claude
      model: opus
    member1:
      type: claude
      model: sonnet
    member2:
      type: claude
      model: sonnet
    member3:
      type: claude
      model: sonnet
    member4:
      type: claude
      model: sonnet
    member5:
      type: codex
    member6:
      type: codex
    member7:
      type: copilot
    member8:
      type: copilot
YAML

    # 文字列形式のagent設定
    cat > "${TEST_TMP}/settings_string_agents.yaml" << 'YAML'
cli:
  default: claude
  agents:
    member5: codex
    member7: copilot
YAML

    # 不正CLI名
    cat > "${TEST_TMP}/settings_invalid_cli.yaml" << 'YAML'
cli:
  default: claudee
  agents:
    member1: invalid_cli
YAML

    # codexデフォルト
    cat > "${TEST_TMP}/settings_codex_default.yaml" << 'YAML'
cli:
  default: codex
YAML

    # 空ファイル
    cat > "${TEST_TMP}/settings_empty.yaml" << 'YAML'
YAML

    # YAML構文エラー
    cat > "${TEST_TMP}/settings_broken.yaml" << 'YAML'
cli:
  default: [broken yaml
  agents: {{invalid
YAML

    # モデル指定付き
    cat > "${TEST_TMP}/settings_with_models.yaml" << 'YAML'
cli:
  default: claude
  agents:
    member1:
      type: claude
      model: haiku
    member5:
      type: codex
      model: gpt-5
models:
  legend-sub-leader: sonnet
YAML

    # kimi CLI settings
    cat > "${TEST_TMP}/settings_kimi.yaml" << 'YAML'
cli:
  default: claude
  agents:
    member3:
      type: kimi
      model: k2.5
    member4:
      type: kimi
YAML

    # kimi default settings
    cat > "${TEST_TMP}/settings_kimi_default.yaml" << 'YAML'
cli:
  default: kimi
YAML
}

teardown() {
    rm -rf "$TEST_TMP"
}

# ヘルパー: 特定のsettings.yamlでcli_adapterをロード
load_adapter_with() {
    local settings_file="$1"
    export CLI_ADAPTER_SETTINGS="$settings_file"
    source "${PROJECT_ROOT}/lib/cli_adapter.sh"
}

# =============================================================================
# get_cli_type テスト
# =============================================================================

# --- 正常系 ---

@test "get_cli_type: no section → claude (backward compat)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_cli_type "legend-leader")
    [ "$result" = "claude" ]
}

@test "get_cli_type: claude only config → claude" {
    load_adapter_with "${TEST_TMP}/settings_claude_only.yaml"
    result=$(get_cli_type "member1")
    [ "$result" = "claude" ]
}

@test "get_cli_type: mixed config legend-leader → claude" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_cli_type "legend-leader")
    [ "$result" = "claude" ]
}

@test "get_cli_type: mixed config member5 → codex" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_cli_type "member5")
    [ "$result" = "codex" ]
}

@test "get_cli_type: mixed config member7 → copilot" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_cli_type "member7")
    [ "$result" = "copilot" ]
}

@test "get_cli_type: mixed config member1 → claude (per-agent config)" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_cli_type "member1")
    [ "$result" = "claude" ]
}

@test "get_cli_type: string format member5 → codex" {
    load_adapter_with "${TEST_TMP}/settings_string_agents.yaml"
    result=$(get_cli_type "member5")
    [ "$result" = "codex" ]
}

@test "get_cli_type: string format member7 → copilot" {
    load_adapter_with "${TEST_TMP}/settings_string_agents.yaml"
    result=$(get_cli_type "member7")
    [ "$result" = "copilot" ]
}

@test "get_cli_type: kimi config member3 → kimi" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(get_cli_type "member3")
    [ "$result" = "kimi" ]
}

@test "get_cli_type: kimi config member4 → kimi (no model specified)" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(get_cli_type "member4")
    [ "$result" = "kimi" ]
}

@test "get_cli_type: kimi default config → kimi" {
    load_adapter_with "${TEST_TMP}/settings_kimi_default.yaml"
    result=$(get_cli_type "member1")
    [ "$result" = "kimi" ]
}

@test "get_cli_type: undefined agent → inherited default" {
    load_adapter_with "${TEST_TMP}/settings_codex_default.yaml"
    result=$(get_cli_type "member3")
    [ "$result" = "codex" ]
}

@test "get_cli_type: empty agent_id → claude" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_cli_type "")
    [ "$result" = "claude" ]
}

# --- 全member パターン ---

@test "get_cli_type: mixed config member1-8 all patterns" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    [ "$(get_cli_type member1)" = "claude" ]
    [ "$(get_cli_type member2)" = "claude" ]
    [ "$(get_cli_type member3)" = "claude" ]
    [ "$(get_cli_type member4)" = "claude" ]
    [ "$(get_cli_type member5)" = "codex" ]
    [ "$(get_cli_type member6)" = "codex" ]
    [ "$(get_cli_type member7)" = "copilot" ]
    [ "$(get_cli_type member8)" = "copilot" ]
}

# --- エラー系 ---

@test "get_cli_type: invalid CLI name → claude fallback" {
    load_adapter_with "${TEST_TMP}/settings_invalid_cli.yaml"
    result=$(get_cli_type "member1")
    [ "$result" = "claude" ]
}

@test "get_cli_type: invalid default → claude fallback" {
    load_adapter_with "${TEST_TMP}/settings_invalid_cli.yaml"
    result=$(get_cli_type "legend-sub-leader")
    [ "$result" = "claude" ]
}

@test "get_cli_type: empty YAML file → claude" {
    load_adapter_with "${TEST_TMP}/settings_empty.yaml"
    result=$(get_cli_type "legend-leader")
    [ "$result" = "claude" ]
}

@test "get_cli_type: YAML syntax error → claude" {
    load_adapter_with "${TEST_TMP}/settings_broken.yaml"
    result=$(get_cli_type "member1")
    [ "$result" = "claude" ]
}

@test "get_cli_type: nonexistent file → claude" {
    load_adapter_with "/nonexistent/path/settings.yaml"
    result=$(get_cli_type "legend-leader")
    [ "$result" = "claude" ]
}

# =============================================================================
# build_cli_command テスト
# =============================================================================

@test "build_cli_command: claude + model → claude --model opus --dangerously-skip-permissions" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(build_cli_command "legend-leader")
    [ "$result" = "claude --model opus --dangerously-skip-permissions" ]
}

@test "build_cli_command: codex + default model → codex --model sonnet ..." {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(build_cli_command "member5")
    [ "$result" = "codex --model sonnet --search --dangerously-bypass-approvals-and-sandbox --no-alt-screen" ]
}

@test "build_cli_command: copilot → copilot --yolo" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(build_cli_command "member7")
    [ "$result" = "copilot --yolo" ]
}

@test "build_cli_command: kimi + model → kimi --yolo --model k2.5" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(build_cli_command "member3")
    [ "$result" = "kimi --yolo --model k2.5" ]
}

@test "build_cli_command: kimi (no model specified) → kimi --yolo --model k2.5" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(build_cli_command "member4")
    [ "$result" = "kimi --yolo --model k2.5" ]
}

@test "build_cli_command: no section → claude fallback" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(build_cli_command "member1")
    [[ "$result" == claude*--dangerously-skip-permissions ]]
}

@test "build_cli_command: settings read failure → claude fallback" {
    load_adapter_with "/nonexistent/settings.yaml"
    result=$(build_cli_command "member1")
    [[ "$result" == claude*--dangerously-skip-permissions ]]
}

# =============================================================================
# get_instruction_file テスト
# =============================================================================

@test "get_instruction_file: legend-leader + claude → instructions/legend-leader.md" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_instruction_file "legend-leader")
    [ "$result" = "instructions/legend-leader.md" ]
}

@test "get_instruction_file: legend-sub-leader + claude → instructions/legend-sub-leader.md" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_instruction_file "legend-sub-leader")
    [ "$result" = "instructions/legend-sub-leader.md" ]
}

@test "get_instruction_file: member1 + claude → instructions/member.md" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_instruction_file "member1")
    [ "$result" = "instructions/member.md" ]
}

@test "get_instruction_file: member5 + codex → instructions/codex-member.md" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_instruction_file "member5")
    [ "$result" = "instructions/codex-member.md" ]
}

@test "get_instruction_file: member7 + copilot → .github/copilot-instructions-member.md" {
    load_adapter_with "${TEST_TMP}/settings_mixed.yaml"
    result=$(get_instruction_file "member7")
    [ "$result" = ".github/copilot-instructions-member.md" ]
}

@test "get_instruction_file: member3 + kimi → instructions/generated/kimi-member.md" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(get_instruction_file "member3")
    [ "$result" = "instructions/generated/kimi-member.md" ]
}

@test "get_instruction_file: legend-leader + kimi → instructions/generated/kimi-legend-leader.md" {
    load_adapter_with "${TEST_TMP}/settings_kimi_default.yaml"
    result=$(get_instruction_file "legend-leader")
    [ "$result" = "instructions/generated/kimi-legend-leader.md" ]
}

@test "get_instruction_file: cli_type arg explicit override (codex)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_instruction_file "legend-leader" "codex")
    [ "$result" = "instructions/codex-legend-leader.md" ]
}

@test "get_instruction_file: cli_type arg explicit override (copilot)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_instruction_file "legend-sub-leader" "copilot")
    [ "$result" = ".github/copilot-instructions-legend-sub-leader.md" ]
}

@test "get_instruction_file: all CLI x role combinations" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    # claude
    [ "$(get_instruction_file legend-leader claude)" = "instructions/legend-leader.md" ]
    [ "$(get_instruction_file legend-sub-leader claude)" = "instructions/legend-sub-leader.md" ]
    [ "$(get_instruction_file member1 claude)" = "instructions/member.md" ]
    # codex
    [ "$(get_instruction_file legend-leader codex)" = "instructions/codex-legend-leader.md" ]
    [ "$(get_instruction_file legend-sub-leader codex)" = "instructions/codex-legend-sub-leader.md" ]
    [ "$(get_instruction_file member3 codex)" = "instructions/codex-member.md" ]
    # copilot
    [ "$(get_instruction_file legend-leader copilot)" = ".github/copilot-instructions-legend-leader.md" ]
    [ "$(get_instruction_file legend-sub-leader copilot)" = ".github/copilot-instructions-legend-sub-leader.md" ]
    [ "$(get_instruction_file member5 copilot)" = ".github/copilot-instructions-member.md" ]
    # kimi
    [ "$(get_instruction_file legend-leader kimi)" = "instructions/generated/kimi-legend-leader.md" ]
    [ "$(get_instruction_file legend-sub-leader kimi)" = "instructions/generated/kimi-legend-sub-leader.md" ]
    [ "$(get_instruction_file member7 kimi)" = "instructions/generated/kimi-member.md" ]
}

@test "get_instruction_file: unknown agent_id → empty string + return 1" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    run get_instruction_file "unknown_agent"
    [ "$status" -eq 1 ]
}

# =============================================================================
# validate_cli_availability テスト
# =============================================================================

@test "validate_cli_availability: claude → 0 (installed)" {
    command -v claude >/dev/null 2>&1 || skip "claude not installed (CI environment)"
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    run validate_cli_availability "claude"
    [ "$status" -eq 0 ]
}

@test "validate_cli_availability: invalid CLI name → 1 + error message" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    run validate_cli_availability "invalid_type"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown CLI type"* ]]
}

@test "validate_cli_availability: empty string → 1" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    run validate_cli_availability ""
    [ "$status" -eq 1 ]
}

@test "validate_cli_availability: codex mock (PATH override)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    # モックcodexコマンドを作成
    mkdir -p "${TEST_TMP}/bin"
    echo '#!/bin/bash' > "${TEST_TMP}/bin/codex"
    chmod +x "${TEST_TMP}/bin/codex"
    PATH="${TEST_TMP}/bin:$PATH" run validate_cli_availability "codex"
    [ "$status" -eq 0 ]
}

@test "validate_cli_availability: copilot mock (PATH override)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    mkdir -p "${TEST_TMP}/bin"
    echo '#!/bin/bash' > "${TEST_TMP}/bin/copilot"
    chmod +x "${TEST_TMP}/bin/copilot"
    PATH="${TEST_TMP}/bin:$PATH" run validate_cli_availability "copilot"
    [ "$status" -eq 0 ]
}

@test "validate_cli_availability: kimi-cli mock (PATH override)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    mkdir -p "${TEST_TMP}/bin"
    echo '#!/bin/bash' > "${TEST_TMP}/bin/kimi-cli"
    chmod +x "${TEST_TMP}/bin/kimi-cli"
    PATH="${TEST_TMP}/bin:$PATH" run validate_cli_availability "kimi"
    [ "$status" -eq 0 ]
}

@test "validate_cli_availability: kimi mock (PATH override)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    mkdir -p "${TEST_TMP}/bin"
    echo '#!/bin/bash' > "${TEST_TMP}/bin/kimi"
    chmod +x "${TEST_TMP}/bin/kimi"
    PATH="${TEST_TMP}/bin:$PATH" run validate_cli_availability "kimi"
    [ "$status" -eq 0 ]
}

@test "validate_cli_availability: codex not installed → 1 + error message" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    # PATHからcodexを除外（空PATHは危険なのでminimal PATHを設定）
    PATH="/usr/bin:/bin" run validate_cli_availability "codex"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Codex CLI not found"* ]]
}

@test "validate_cli_availability: kimi not installed → 1 + error message" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    PATH="/usr/bin:/bin" run validate_cli_availability "kimi"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Kimi CLI not found"* ]]
}

# =============================================================================
# get_agent_model テスト
# =============================================================================

@test "get_agent_model: no section legend-leader → opus (default)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_agent_model "legend-leader")
    [ "$result" = "opus" ]
}

@test "get_agent_model: no section legend-sub-leader → sonnet (default)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_agent_model "legend-sub-leader")
    [ "$result" = "sonnet" ]
}

@test "get_agent_model: no section member1 → opus (default)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_agent_model "member1")
    [ "$result" = "opus" ]
}

@test "get_agent_model: no section member5 → sonnet (default)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_agent_model "member5")
    [ "$result" = "sonnet" ]
}

@test "get_agent_model: YAML config member1 → haiku (override)" {
    load_adapter_with "${TEST_TMP}/settings_with_models.yaml"
    result=$(get_agent_model "member1")
    [ "$result" = "haiku" ]
}

@test "get_agent_model: from models section legend-sub-leader → sonnet" {
    load_adapter_with "${TEST_TMP}/settings_with_models.yaml"
    result=$(get_agent_model "legend-sub-leader")
    [ "$result" = "sonnet" ]
}

@test "get_agent_model: codex agent model member5 → gpt-5" {
    load_adapter_with "${TEST_TMP}/settings_with_models.yaml"
    result=$(get_agent_model "member5")
    [ "$result" = "gpt-5" ]
}

@test "get_agent_model: unknown agent → sonnet (default)" {
    load_adapter_with "${TEST_TMP}/settings_none.yaml"
    result=$(get_agent_model "unknown_agent")
    [ "$result" = "sonnet" ]
}

@test "get_agent_model: kimi CLI member3 → k2.5 (YAML config)" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(get_agent_model "member3")
    [ "$result" = "k2.5" ]
}

@test "get_agent_model: kimi CLI member4 → k2.5 (default)" {
    load_adapter_with "${TEST_TMP}/settings_kimi.yaml"
    result=$(get_agent_model "member4")
    [ "$result" = "k2.5" ]
}

@test "get_agent_model: kimi CLI legend-leader → k2.5 (default)" {
    load_adapter_with "${TEST_TMP}/settings_kimi_default.yaml"
    result=$(get_agent_model "legend-leader")
    [ "$result" = "k2.5" ]
}

@test "get_agent_model: kimi CLI legend-sub-leader → k2.5 (default)" {
    load_adapter_with "${TEST_TMP}/settings_kimi_default.yaml"
    result=$(get_agent_model "legend-sub-leader")
    [ "$result" = "k2.5" ]
}

# =============================================================================
# get_model_display_name テスト
# =============================================================================

@test "get_model_display_name: Sonnet + thinking:true → Sonnet+T" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru1:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru1")
    [ "$result" = "Sonnet+T" ]
}

@test "get_model_display_name: Opus + thinking:true → Opus+T" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    gunshi:
      type: claude
      model: claude-opus-4-6
      thinking: true
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "gunshi")
    [ "$result" = "Opus+T" ]
}

@test "get_model_display_name: Haiku + thinking:false → Haiku" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru2:
      type: claude
      model: claude-haiku-4-5-20251001
      thinking: false
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru2")
    [ "$result" = "Haiku" ]
}

@test "get_model_display_name: Sonnet + thinking未設定 → Sonnet+T (default ON)" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru3:
      type: claude
      model: claude-sonnet-4-6
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru3")
    [ "$result" = "Sonnet+T" ]
}

@test "get_model_display_name: Codex Spark → Spark (thinking not applicable)" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru4:
      type: codex
      model: gpt-5.3-codex-spark
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru4")
    [ "$result" = "Spark" ]
}

@test "get_model_display_name: Codex 5.3 → Codex5.3" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru5:
      type: codex
      model: gpt-5.3-codex
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru5")
    [ "$result" = "Codex5.3" ]
}

@test "get_model_display_name: Kimi → Kimi" {
    cat > "${TEST_TMP}/settings_display.yaml" << 'YAML'
cli:
  default: kimi
  agents:
    ashigaru6:
      type: kimi
      model: k2.5
YAML
    load_adapter_with "${TEST_TMP}/settings_display.yaml"
    result=$(get_model_display_name "ashigaru6")
    [ "$result" = "Kimi" ]
}

@test "get_model_display_name: all model x thinking combinations" {
    cat > "${TEST_TMP}/settings_display_all.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru1:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
    ashigaru2:
      type: claude
      model: claude-opus-4-6
      thinking: false
    ashigaru3:
      type: claude
      model: claude-haiku-4-5-20251001
      thinking: true
    ashigaru4:
      type: codex
      model: gpt-5.3-codex-spark
    ashigaru5:
      type: codex
      model: gpt-5.3-codex
YAML
    load_adapter_with "${TEST_TMP}/settings_display_all.yaml"
    [ "$(get_model_display_name ashigaru1)" = "Sonnet+T" ]
    [ "$(get_model_display_name ashigaru2)" = "Opus" ]
    [ "$(get_model_display_name ashigaru3)" = "Haiku+T" ]
    [ "$(get_model_display_name ashigaru4)" = "Spark" ]
    [ "$(get_model_display_name ashigaru5)" = "Codex5.3" ]
}

# =============================================================================
# build_cli_command Thinking制御テスト
# =============================================================================

@test "build_cli_command: thinking:true → MAX_THINKING_TOKENS=0 none" {
    cat > "${TEST_TMP}/settings_thinking.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru1:
      type: claude
      model: claude-sonnet-4-6
      thinking: true
YAML
    load_adapter_with "${TEST_TMP}/settings_thinking.yaml"
    result=$(build_cli_command "ashigaru1")
    [ "$result" = "claude --model claude-sonnet-4-6 --dangerously-skip-permissions" ]
}

@test "build_cli_command: thinking:false → MAX_THINKING_TOKENS=0 prefix" {
    cat > "${TEST_TMP}/settings_thinking.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru1:
      type: claude
      model: claude-sonnet-4-6
      thinking: false
YAML
    load_adapter_with "${TEST_TMP}/settings_thinking.yaml"
    result=$(build_cli_command "ashigaru1")
    [ "$result" = "MAX_THINKING_TOKENS=0 claude --model claude-sonnet-4-6 --dangerously-skip-permissions" ]
}

@test "build_cli_command: thinking not set → MAX_THINKING_TOKENS=0 none (default Thinking ON)" {
    cat > "${TEST_TMP}/settings_thinking.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru1:
      type: claude
      model: claude-sonnet-4-6
YAML
    load_adapter_with "${TEST_TMP}/settings_thinking.yaml"
    result=$(build_cli_command "ashigaru1")
    [ "$result" = "claude --model claude-sonnet-4-6 --dangerously-skip-permissions" ]
}

@test "build_cli_command: codex + thinking:false → MAX_THINKING_TOKENS=0 none (not applicable to Codex)" {
    cat > "${TEST_TMP}/settings_thinking.yaml" << 'YAML'
cli:
  default: claude
  agents:
    ashigaru5:
      type: codex
      model: gpt-5.3-codex
      thinking: false
YAML
    load_adapter_with "${TEST_TMP}/settings_thinking.yaml"
    result=$(build_cli_command "ashigaru5")
    [[ "$result" != MAX_THINKING_TOKENS* ]]
    [[ "$result" == codex* ]]
}
