#!/usr/bin/env bats
# test_build_system.bats — ビルドシステム（build_instructions.sh）ユニットテスト
# Phase 2+3 品質テスト基盤
#
# テスト構成:
#   - ビルド実行テスト: スクリプト正常終了、ディレクトリ生成
#   - ファイル生成テスト: claude/codex/copilot各ロールの生成確認
#   - 内容検証テスト: 空でないこと、ロール名・CLI固有セクション含有
#   - AGENTS.md / copilot-instructions.md 生成テスト
#   - 冪等性テスト: 2回ビルドで差分なし
#
# Phase 2+3未実装テストについて:
#   copilot生成、AGENTS.md、copilot-instructions.md のテストは
#   build_instructions.shが拡張されるまでFAILする（受入基準）。
#   SKIP は使用しない（SKIP=0ルール遵守）。

# --- セットアップ ---

setup_file() {
    export PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
    export BUILD_SCRIPT="$PROJECT_ROOT/scripts/build_instructions.sh"
    export OUTPUT_DIR="$PROJECT_ROOT/instructions/generated"

    # パーツディレクトリの存在確認（前提条件）
    [ -d "$PROJECT_ROOT/instructions/roles" ] || return 1
    [ -d "$PROJECT_ROOT/instructions/common" ] || return 1
    [ -d "$PROJECT_ROOT/instructions/cli_specific" ] || return 1

    # ビルド実行（全テストの前に1回のみ）
    bash "$BUILD_SCRIPT" > /dev/null 2>&1 || true
}

setup() {
    PROJECT_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
    BUILD_SCRIPT="$PROJECT_ROOT/scripts/build_instructions.sh"
    OUTPUT_DIR="$PROJECT_ROOT/instructions/generated"
}

# =============================================================================
# ビルド実行テスト
# =============================================================================

@test "build: build_instructions.sh exits with status 0" {
    run bash "$BUILD_SCRIPT"
    [ "$status" -eq 0 ]
}

@test "build: generated/ directory exists after build" {
    [ -d "$OUTPUT_DIR" ]
}

@test "build: generated/ contains at least 6 files" {
    local count
    count=$(find "$OUTPUT_DIR" -name "*.md" -type f | wc -l)
    [ "$count" -ge 6 ]
}

# =============================================================================
# ファイル生成テスト — Claude
# =============================================================================

@test "claude: legend-leader.md generated" {
    [ -f "$OUTPUT_DIR/legend-leader.md" ]
}

@test "claude: legend-sub-leader.md generated" {
    [ -f "$OUTPUT_DIR/legend-sub-leader.md" ]
}

@test "claude: member.md generated" {
    [ -f "$OUTPUT_DIR/member.md" ]
}

# =============================================================================
# ファイル生成テスト — Codex
# =============================================================================

@test "codex: codex-legend-leader.md generated" {
    [ -f "$OUTPUT_DIR/codex-legend-leader.md" ]
}

@test "codex: codex-legend-sub-leader.md generated" {
    [ -f "$OUTPUT_DIR/codex-legend-sub-leader.md" ]
}

@test "codex: codex-member.md generated" {
    [ -f "$OUTPUT_DIR/codex-member.md" ]
}

# =============================================================================
# ファイル生成テスト — Copilot (Phase 2+3 受入基準)
# =============================================================================

@test "copilot: copilot-legend-leader.md generated [Phase 2+3]" {
    [ -f "$OUTPUT_DIR/copilot-legend-leader.md" ]
}

@test "copilot: copilot-legend-sub-leader.md generated [Phase 2+3]" {
    [ -f "$OUTPUT_DIR/copilot-legend-sub-leader.md" ]
}

@test "copilot: copilot-member.md generated [Phase 2+3]" {
    [ -f "$OUTPUT_DIR/copilot-member.md" ]
}

# =============================================================================
# 内容検証テスト — 空でないこと
# =============================================================================

@test "content: legend-leader.md is not empty" {
    [ -s "$OUTPUT_DIR/legend-leader.md" ]
}

@test "content: legend-sub-leader.md is not empty" {
    [ -s "$OUTPUT_DIR/legend-sub-leader.md" ]
}

@test "content: member.md is not empty" {
    [ -s "$OUTPUT_DIR/member.md" ]
}

@test "content: codex-legend-leader.md is not empty" {
    [ -s "$OUTPUT_DIR/codex-legend-leader.md" ]
}

@test "content: codex-legend-sub-leader.md is not empty" {
    [ -s "$OUTPUT_DIR/codex-legend-sub-leader.md" ]
}

@test "content: codex-member.md is not empty" {
    [ -s "$OUTPUT_DIR/codex-member.md" ]
}

# =============================================================================
# 内容検証テスト — ロール名含有
# =============================================================================

@test "content: legend-leader.md contains legend-leader role reference" {
    grep -qi "legend-leader\|レジェンドリーダー" "$OUTPUT_DIR/legend-leader.md"
}

@test "content: legend-sub-leader.md contains legend-sub-leader role reference" {
    grep -qi "legend-sub-leader\|サブリーダー" "$OUTPUT_DIR/legend-sub-leader.md"
}

@test "content: member.md contains member role reference" {
    grep -qi "member\|メンバー" "$OUTPUT_DIR/member.md"
}

@test "content: codex-legend-leader.md contains legend-leader role reference" {
    grep -qi "legend-leader\|レジェンドリーダー" "$OUTPUT_DIR/codex-legend-leader.md"
}

@test "content: codex-legend-sub-leader.md contains legend-sub-leader role reference" {
    grep -qi "legend-sub-leader\|サブリーダー" "$OUTPUT_DIR/codex-legend-sub-leader.md"
}

@test "content: codex-member.md contains member role reference" {
    grep -qi "member\|メンバー" "$OUTPUT_DIR/codex-member.md"
}

# =============================================================================
# 内容検証テスト — CLI固有セクション
# =============================================================================

@test "content: claude files contain Claude-specific tools" {
    # Claude Code固有ツール: Read, Write, Edit, Bash等
    grep -qi "claude\|Read\|Write\|Edit\|Bash" "$OUTPUT_DIR/legend-leader.md"
}

@test "content: codex files contain Codex-specific content" {
    grep -qi "codex\|AGENTS.md\|Codex" "$OUTPUT_DIR/codex-legend-leader.md"
}

@test "content: copilot files contain Copilot-specific content [Phase 2+3]" {
    grep -qi "copilot\|Copilot" "$OUTPUT_DIR/copilot-legend-leader.md"
}

# =============================================================================
# AGENTS.md 生成テスト (Phase 2+3 受入基準)
# =============================================================================

@test "agents: AGENTS.md generated [Phase 2+3]" {
    [ -f "$PROJECT_ROOT/AGENTS.md" ]
}

@test "agents: AGENTS.md contains Codex-specific content [Phase 2+3]" {
    [ -f "$PROJECT_ROOT/AGENTS.md" ] && grep -qi "codex\|agent" "$PROJECT_ROOT/AGENTS.md"
}

# =============================================================================
# copilot-instructions.md 生成テスト (Phase 2+3 受入基準)
# =============================================================================

@test "copilot-inst: .github/copilot-instructions.md generated [Phase 2+3]" {
    [ -f "$PROJECT_ROOT/.github/copilot-instructions.md" ]
}

@test "copilot-inst: contains Copilot-specific content [Phase 2+3]" {
    [ -f "$PROJECT_ROOT/.github/copilot-instructions.md" ] && \
        grep -qi "copilot" "$PROJECT_ROOT/.github/copilot-instructions.md"
}

# =============================================================================
# 冪等性テスト
# =============================================================================

# =============================================================================
# Codex /clear → /new 変換テスト
# =============================================================================
# Codex CLIは/clearでセッション終了するため、AGENTS.mdおよびcodex-*.mdで
# /clearが命令として残存していないことを検証する。
# 比較表や変換説明の文脈での/clear言及はOK。

@test "codex-clear: AGENTS.md has no /clear Recovery section" {
    # /clear Recoveryは/new Recoveryに変換されるべき
    run grep -c "## /clear Recovery" "$PROJECT_ROOT/AGENTS.md"
    [ "$output" = "0" ]
}

@test "codex-clear: AGENTS.md has /new Recovery section" {
    grep -q "## /new Recovery" "$PROJECT_ROOT/AGENTS.md"
}

@test "codex-clear: AGENTS.md has no 'Forbidden after /clear'" {
    run grep -c "Forbidden after /clear" "$PROJECT_ROOT/AGENTS.md"
    [ "$output" = "0" ]
}

@test "codex-clear: AGENTS.md has no 'sends \`/clear\` + Enter via send-keys' (unconverted)" {
    # 変換済みは「sends /new + Enter」になっているべき
    run grep -c 'sends `/clear` + Enter via send-keys$' "$PROJECT_ROOT/AGENTS.md"
    [ "$output" = "0" ]
}

@test "codex-clear: AGENTS.md has no 'delivers \`/clear\` to the agent' (unconverted)" {
    # 変換済みは「delivers /new to the agent」になっているべき
    run grep -c 'delivers `/clear` to the agent →' "$PROJECT_ROOT/AGENTS.md"
    [ "$output" = "0" ]
}

@test "codex-clear: AGENTS.md has no '/clear wipes old context'" {
    run grep -c '`/clear` wipes old context' "$PROJECT_ROOT/AGENTS.md"
    [ "$output" = "0" ]
}

@test "codex-clear: codex-member.md has no bare '/clear' in escalation table" {
    # 比較表(codex_tools.md由来)以外で/clearが命令として現れないこと
    # エスカレーション行に「/clear sent」があればNG
    run grep -c '`/clear` sent (max once' "$OUTPUT_DIR/codex-member.md"
    [ "$output" = "0" ]
}

@test "codex-clear: codex-member.md protocol uses CLI-neutral context reset" {
    # protocol.mdのclear_command行がCLI中立表現になっていること
    grep -q "context reset command via send-keys" "$OUTPUT_DIR/codex-member.md"
}

@test "codex-clear: codex-legend-sub-leader.md has no bare '/clear' in redo protocol" {
    # Redo Protocolで「delivers /clear to the agent →」がそのまま残っていないこと
    run grep -c 'delivers `/clear` to the agent →' "$OUTPUT_DIR/codex-legend-sub-leader.md"
    [ "$output" = "0" ]
}

@test "codex-clear: codex-balancer.md protocol uses CLI-neutral context reset" {
    grep -q "context reset command via send-keys" "$OUTPUT_DIR/codex-balancer.md"
}

@test "codex-clear: codex-legend-leader.md protocol uses CLI-neutral context reset" {
    grep -q "context reset command via send-keys" "$OUTPUT_DIR/codex-legend-leader.md"
}

# =============================================================================
# 冪等性テスト
# =============================================================================

@test "idempotent: second build produces identical output" {
    # 1st build
    bash "$BUILD_SCRIPT" > /dev/null 2>&1
    local checksums_first
    checksums_first=$(find "$OUTPUT_DIR" -name "*.md" -type f -exec md5sum {} \; | sort)

    # 2nd build
    bash "$BUILD_SCRIPT" > /dev/null 2>&1
    local checksums_second
    checksums_second=$(find "$OUTPUT_DIR" -name "*.md" -type f -exec md5sum {} \; | sort)

    [ "$checksums_first" = "$checksums_second" ]
}
