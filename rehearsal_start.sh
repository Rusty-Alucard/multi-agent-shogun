#!/usr/bin/env bash
# 🎤 multi-agent-legend-leader リハーサルスクリプト（毎日の起動用）
# Daily Deployment Script for Multi-Agent Orchestration System
#
# 使用方法:
#   ./rehearsal_start.sh           # 全エージェント起動（前回の状態を維持）
#   ./rehearsal_start.sh -c        # キューをリセットして起動（クリーンスタート）
#   ./rehearsal_start.sh -s        # セットアップのみ（Claude起動なし）
#   ./rehearsal_start.sh -h        # ヘルプ表示

set -e

# スクリプトのディレクトリを取得
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# 言語設定を読み取り（デフォルト: ja）
LANG_SETTING="ja"
if [ -f "./config/settings.yaml" ]; then
    LANG_SETTING=$(grep "^language:" ./config/settings.yaml 2>/dev/null | awk '{print $2}' || echo "ja")
fi

# シェル設定を読み取り（デフォルト: bash）
SHELL_SETTING="bash"
if [ -f "./config/settings.yaml" ]; then
    SHELL_SETTING=$(grep "^shell:" ./config/settings.yaml 2>/dev/null | awk '{print $2}' || echo "bash")
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Python venv プリフライトチェック
# ───────────────────────────────────────────────────────────────────────────────
# inbox_write.sh, inbox_watcher.sh, cli_adapter.sh が .venv/bin/python3 に依存。
# venv が存在しない場合は自動作成する（git pull 後の初回起動対策）。
# ═══════════════════════════════════════════════════════════════════════════════
VENV_DIR="$SCRIPT_DIR/.venv"
if [ ! -f "$VENV_DIR/bin/python3" ] || ! "$VENV_DIR/bin/python3" -c "import yaml" 2>/dev/null; then
    echo -e "\033[1;33m【報】\033[0m Python venv をセットアップ中..."
    if command -v python3 &>/dev/null; then
        python3 -m venv "$VENV_DIR" 2>/dev/null || {
            echo -e "\033[1;31m【ERROR】\033[0m python3 -m venv に失敗しました。python3-venv パッケージが必要かもしれません。"
            echo "  Ubuntu/Debian: sudo apt-get install python3-venv"
            exit 1
        }
        "$VENV_DIR/bin/pip" install -r "$SCRIPT_DIR/requirements.txt" -q 2>/dev/null || {
            echo -e "\033[1;31m【ERROR】\033[0m pip install に失敗しました。"
            exit 1
        }
        echo -e "\033[1;32m【成】\033[0m Python venv セットアップ完了"
    else
        echo -e "\033[1;31m【ERROR】\033[0m python3 が見つかりません。first_setup.sh を実行してください。"
        exit 1
    fi
fi

# CLI Adapter読み込み（Multi-CLI Support）
if [ -f "$SCRIPT_DIR/lib/cli_adapter.sh" ]; then
    source "$SCRIPT_DIR/lib/cli_adapter.sh"
    CLI_ADAPTER_LOADED=true
else
    CLI_ADAPTER_LOADED=false
fi

# メンバーIDリストと人数を動的に取得（settings.yaml から）
if [ "$CLI_ADAPTER_LOADED" = true ]; then
    _MEMBER_IDS_STR=$(get_member_ids)
else
    _MEMBER_IDS_STR="member1 member2 member3 member4 member5 member6 member7"
fi
_MEMBER_COUNT=$(echo "$_MEMBER_IDS_STR" | wc -w | tr -d ' ')

# 色付きログ関数（アイドル風）
log_info() {
    echo -e "\033[1;33m【報】\033[0m $1"
}

log_success() {
    echo -e "\033[1;32m【成】\033[0m $1"
}

log_stage() {
    echo -e "\033[1;31m【演】\033[0m $1"
}

# ═══════════════════════════════════════════════════════════════════════════════
# プロンプト生成関数（bash/zsh対応）
# ───────────────────────────────────────────────────────────────────────────────
# 使用法: generate_prompt "ラベル" "色" "シェル"
# 色: red, green, blue, magenta, cyan, yellow
# ═══════════════════════════════════════════════════════════════════════════════
generate_prompt() {
    local label="$1"
    local color="$2"
    local shell_type="$3"

    if [ "$shell_type" == "zsh" ]; then
        # zsh用: %F{color}%B...%b%f 形式（orange/pinkは256色コード）
        local zsh_color="$color"
        case "$color" in
            orange) zsh_color="208" ;;
            pink)   zsh_color="205" ;;
        esac
        echo "(%F{${zsh_color}}%B${label}%b%f) %F{green}%B%~%b%f%# "
    else
        # bash用: \[\033[...m\] 形式
        local color_code
        case "$color" in
            red)     color_code="1;31" ;;
            green)   color_code="1;32" ;;
            yellow)  color_code="1;33" ;;
            blue)    color_code="1;34" ;;
            magenta) color_code="1;35" ;;
            cyan)    color_code="1;36" ;;
            orange)  color_code="38;5;208" ;;
            pink)    color_code="38;5;205" ;;
            *)       color_code="1;37" ;;  # white (default)
        esac
        echo "(\[\033[${color_code}m\]${label}\[\033[0m\]) \[\033[1;32m\]\w\[\033[0m\]\$ "
    fi
}

# ═══════════════════════════════════════════════════════════════════════════════
# オプション解析
# ═══════════════════════════════════════════════════════════════════════════════
SETUP_ONLY=false
OPEN_TERMINAL=false
CLEAN_MODE=false
FULLPOWER_MODE=false
LEADER_NO_THINKING=false
SILENT_MODE=false
SHELL_OVERRIDE=""

while [[ $# -gt 0 ]]; do
    case $1 in
        -s|--setup-only)
            SETUP_ONLY=true
            shift
            ;;
        -c|--clean)
            CLEAN_MODE=true
            shift
            ;;
        -k|--fullpower)
            FULLPOWER_MODE=true
            shift
            ;;
        -t|--terminal)
            OPEN_TERMINAL=true
            shift
            ;;
        --legend-leader-no-thinking)
            LEADER_NO_THINKING=true
            shift
            ;;
        -S|--silent)
            SILENT_MODE=true
            shift
            ;;
        -shell|--shell)
            if [[ -n "$2" && "$2" != -* ]]; then
                SHELL_OVERRIDE="$2"
                shift 2
            else
                echo "エラー: -shell オプションには bash または zsh を指定してください"
                exit 1
            fi
            ;;
        -h|--help)
            echo ""
            echo "🎤 multi-agent-legend-leader リハーサルスクリプト"
            echo ""
            echo "使用方法: ./rehearsal_start.sh [オプション]"
            echo ""
            echo "オプション:"
            echo "  -c, --clean         キューとダッシュボードをリセットして起動（クリーンスタート）"
            echo "                      未指定時は前回の状態を維持して起動"
            echo "  -k, --fullpower        フルパワーモード（全メンバーをOpusで起動）"
            echo "                      未指定時はノーマルモード（メンバー1-7=Sonnet, バランサー=Opus）"
            echo "  -s, --setup-only    tmuxセッションのセットアップのみ（Claude起動なし）"
            echo "  -t, --terminal      Windows Terminal で新しいタブを開く"
            echo "  -shell, --shell SH  シェルを指定（bash または zsh）"
            echo "                      未指定時は config/settings.yaml の設定を使用"
            echo "  -S, --silent        サイレントモード（メンバーのアイドルecho表示を無効化・API節約）"
            echo "                      未指定時はshoutモード（タスク完了時にアイドル風echo表示）"
            echo "  -h, --help          このヘルプを表示"
            echo ""
            echo "例:"
            echo "  ./rehearsal_start.sh              # 前回の状態を維持してリハーサル"
            echo "  ./rehearsal_start.sh -c           # クリーンスタート（キューリセット）"
            echo "  ./rehearsal_start.sh -s           # セットアップのみ（手動でClaude起動）"
            echo "  ./rehearsal_start.sh -t           # 全エージェント起動 + ターミナルタブ展開"
            echo "  ./rehearsal_start.sh -shell bash  # bash用プロンプトで起動"
            echo "  ./rehearsal_start.sh -k           # フルパワーモード（全メンバーOpus）"
            echo "  ./rehearsal_start.sh -c -k         # クリーンスタート＋フルパワーモード"
            echo "  ./rehearsal_start.sh -shell zsh   # zsh用プロンプトで起動"
            echo "  ./rehearsal_start.sh --legend-leader-no-thinking  # レジェンドリーダーのthinkingを無効化（中継特化）"
            echo "  ./rehearsal_start.sh -S           # サイレントモード（echo表示なし）"
            echo ""
            echo "モデル構成:"
            echo "  レジェンドリーダー:      Opus（デフォルト。--legend-leader-no-thinkingで無効化）"
            echo "  サブリーダー:      Sonnet（高速タスク管理）"
            echo "  バランサー:      Opus（戦略立案・設計判断）"
            echo "  メンバー1-7:   Sonnet（実働部隊）"
            echo ""
            echo "フォーメーション:"
            echo "  ノーマルモード（デフォルト）: メンバー1-7=Sonnet, バランサー=Opus"
            echo "  フルパワーモード（--fullpower）:   全メンバー=Opus, バランサー=Opus"
            echo ""
            echo "表示モード:"
            echo "  shout（デフォルト）:  タスク完了時にアイドル風echo表示"
            echo "  silent（--silent）:   echo表示なし（API節約）"
            echo ""
            echo "エイリアス:"
            echo "  csst  → cd /mnt/c/tools/multi-agent-legend-leader && ./rehearsal_start.sh"
            echo "  css   → tmux attach-session -t legend-leader"
            echo "  csm   → tmux attach-session -t multiagent"
            echo ""
            exit 0
            ;;
        *)
            echo "不明なオプション: $1"
            echo "./rehearsal_start.sh -h でヘルプを表示"
            exit 1
            ;;
    esac
done

# シェル設定のオーバーライド（コマンドラインオプション優先）
if [ -n "$SHELL_OVERRIDE" ]; then
    if [[ "$SHELL_OVERRIDE" == "bash" || "$SHELL_OVERRIDE" == "zsh" ]]; then
        SHELL_SETTING="$SHELL_OVERRIDE"
    else
        echo "エラー: -shell オプションには bash または zsh を指定してください（指定値: $SHELL_OVERRIDE）"
        exit 1
    fi
fi

# ═══════════════════════════════════════════════════════════════════════════════
# リハーサルバナー表示（CC0ライセンスASCIIアート使用）
# ───────────────────────────────────────────────────────────────────────────────
# オリジナルASCIIアート
# ═══════════════════════════════════════════════════════════════════════════════
show_opening() {
    clear

    # タイトルバナー（色付き）
    echo ""
    echo -e "\033[1;35m╔══════════════════════════════════════════════════════════════════════════════════╗\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m██████╗ ███████╗██╗  ██╗███████╗ █████╗ ██████╗ ███████╗ █████╗ ██╗     \033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m██╔══██╗██╔════╝██║  ██║██╔════╝██╔══██╗██╔══██╗██╔════╝██╔══██╗██║     \033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m██████╔╝█████╗  ███████║█████╗  ███████║██████╔╝███████╗███████║██║     \033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m██╔══██╗██╔══╝  ██╔══██║██╔══╝  ██╔══██║██╔══██╗╚════██║██╔══██║██║     \033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m██║  ██║███████╗██║  ██║███████╗██║  ██║██║  ██║███████║██║  ██║███████╗\033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m║\033[0m \033[1;33m╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚══════╝\033[0m \033[1;35m║\033[0m"
    echo -e "\033[1;35m╠══════════════════════════════════════════════════════════════════════════════════╣\033[0m"
    echo -e "\033[1;35m║\033[0m       \033[1;37mリハーサル開始！！！\033[0m    \033[1;36m🎤\033[0m    \033[1;33m笑顔の連鎖！全力全開！\033[0m                    \033[1;35m║\033[0m"
    echo -e "\033[1;35m╚══════════════════════════════════════════════════════════════════════════════════╝\033[0m"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════════
    # ステージフォーメーション（オリジナル）
    # ═══════════════════════════════════════════════════════════════════════════
    echo -e "\033[1;34m  ╔═════════════════════════════════════════════════════════════════════════════╗\033[0m"
    echo -e "\033[1;34m  ║\033[0m            \033[1;37m【 ステージフォーメーション ・ 7メンバー + バランサー 】\033[0m           \033[1;34m║\033[0m"
    echo -e "\033[1;34m  ╚═════════════════════════════════════════════════════════════════════════════╝\033[0m"

    cat << 'STAGE_EOF'

                            ☆        ☆
                      ☆    [M3]    [M6]    ☆
                  ☆    [M2]              [M5]    ☆
              [M1]                                  [M7]
                              [BL]
        ─────────────────────────────────────────────────
                         S  T  A  G  E

STAGE_EOF

    echo -e "                    \033[1;36m「「「 みんな準備OK？ いくよー！！ 」」」\033[0m"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════════
    # システム情報
    # ═══════════════════════════════════════════════════════════════════════════
    echo -e "\033[1;33m  ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓\033[0m"
    echo -e "\033[1;33m  ┃\033[0m  \033[1;37m🎤 multi-agent-legend-leader\033[0m  〜 \033[1;36mアイドルマルチエージェント統率システム\033[0m 〜           \033[1;33m┃\033[0m"
    echo -e "\033[1;33m  ┃\033[0m                                                                           \033[1;33m┃\033[0m"
    echo -e "\033[1;33m  ┃\033[0m  \033[1;35mレジェンドリーダー\033[0m: 統括  \033[1;31mサブリーダー\033[0m: 管理  \033[1;33mバランサー\033[0m: 戦略(Opus)  \033[1;34mメンバー\033[0m: 実働×7  \033[1;33m┃\033[0m"
    echo -e "\033[1;33m  ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛\033[0m"
    echo ""
}

# バナー表示実行
show_opening

echo -e "  \033[1;33m笑顔の連鎖！ステージ準備を開始するよー！\033[0m (Setting up the stage)"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 1: 既存セッションクリーンアップ
# ═══════════════════════════════════════════════════════════════════════════════
log_info "🧹 既存のセッションを片付け中..."
tmux kill-session -t multiagent 2>/dev/null && log_info "  └─ multiagentセッション終了" || log_info "  └─ multiagentセッションは存在せず"
tmux kill-session -t legend-leader 2>/dev/null && log_info "  └─ legend-leader本セッション終了" || log_info "  └─ legend-leader本セッションは存在せず"

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 1.5: 前回記録のバックアップ（--clean時のみ、内容がある場合）
# ═══════════════════════════════════════════════════════════════════════════════
if [ "$CLEAN_MODE" = true ]; then
    BACKUP_DIR="./logs/backup_$(date '+%Y%m%d_%H%M%S')"
    NEED_BACKUP=false

    if [ -f "./dashboard.md" ]; then
        if grep -q "cmd_" "./dashboard.md" 2>/dev/null; then
            NEED_BACKUP=true
        fi
    fi

    # 既存の dashboard.md 判定の後に追加
    if [ -f "./queue/leader_to_sub.yaml" ]; then
        if grep -q "id: cmd_" "./queue/leader_to_sub.yaml" 2>/dev/null; then
            NEED_BACKUP=true
        fi
    fi

    if [ "$NEED_BACKUP" = true ]; then
        mkdir -p "$BACKUP_DIR" || true
        cp "./dashboard.md" "$BACKUP_DIR/" 2>/dev/null || true
        cp -r "./queue/reports" "$BACKUP_DIR/" 2>/dev/null || true
        cp -r "./queue/tasks" "$BACKUP_DIR/" 2>/dev/null || true
        cp "./queue/leader_to_sub.yaml" "$BACKUP_DIR/" 2>/dev/null || true
        log_info "📦 前回の記録をバックアップ: $BACKUP_DIR"
    fi
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 2: キューディレクトリ確保 + リセット（--clean時のみリセット）
# ═══════════════════════════════════════════════════════════════════════════════

# queue ディレクトリが存在しない場合は作成（初回起動時に必要）
[ -d ./queue/reports ] || mkdir -p ./queue/reports
[ -d ./queue/tasks ] || mkdir -p ./queue/tasks
# inbox はLinux FSにシンボリックリンク（WSL2の/mnt/c/ではinotifywaitが動かないため）
# macOSではfswatch使用のためシンボリックリンク不要
if [ "$(uname -s)" != "Darwin" ]; then
    INBOX_LINUX_DIR="$HOME/.local/share/multi-agent-legend-leader/inbox"
    if [ ! -L ./queue/inbox ]; then
        mkdir -p "$INBOX_LINUX_DIR"
        [ -d ./queue/inbox ] && cp ./queue/inbox/*.yaml "$INBOX_LINUX_DIR/" 2>/dev/null && rm -rf ./queue/inbox
        ln -sf "$INBOX_LINUX_DIR" ./queue/inbox
        log_info "  └─ inbox → Linux FS ($INBOX_LINUX_DIR) にシンボリックリンク作成"
    fi
else
    [ -d ./queue/inbox ] || mkdir -p ./queue/inbox
fi

if [ "$CLEAN_MODE" = true ]; then
    log_info "📜 前回のセッション記録をリセット中..."

    # メンバータスクファイルリセット
    for i in $(seq 1 "$_MEMBER_COUNT"); do
        cat > ./queue/tasks/member${i}.yaml << EOF
# メンバー${i}専用タスクファイル
task:
  task_id: null
  parent_cmd: null
  description: null
  target_path: null
  status: idle
  timestamp: ""
EOF
    done

    # バランサータスクファイルリセット
    cat > ./queue/tasks/balancer.yaml << EOF
# バランサー専用タスクファイル
task:
  task_id: null
  parent_cmd: null
  description: null
  target_path: null
  status: idle
  timestamp: ""
EOF

    # メンバーレポートファイルリセット
    for i in $(seq 1 "$_MEMBER_COUNT"); do
        cat > ./queue/reports/member${i}_report.yaml << EOF
worker_id: member${i}
task_id: null
timestamp: ""
status: idle
result: null
EOF
    done

    # バランサーレポートファイルリセット
    cat > ./queue/reports/balancer_report.yaml << EOF
worker_id: balancer
task_id: null
timestamp: ""
status: idle
result: null
EOF

    # ntfy inbox リセット
    echo "inbox:" > ./queue/ntfy_inbox.yaml

    # agent inbox リセット
    for agent in legend-leader legend-sub-leader $_MEMBER_IDS_STR balancer; do
        echo "messages:" > "./queue/inbox/${agent}.yaml"
    done

    log_success "✅ リセット完了"
else
    log_info "📜 前回のフォーメーションを維持してリハーサル..."
    log_success "✅ キュー・報告ファイルはそのまま継続"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 3: ダッシュボード初期化（--clean時のみ）
# ═══════════════════════════════════════════════════════════════════════════════
if [ "$CLEAN_MODE" = true ]; then
    log_info "📊 ダッシュボードを初期化中..."
    TIMESTAMP=$(date "+%Y-%m-%d %H:%M")

    if [ "$LANG_SETTING" = "ja" ]; then
        # 日本語のみ
        cat > ./dashboard.md << EOF
# 📊 ステータスレポート
最終更新: ${TIMESTAMP}

## 🚨 要対応 - プロデューサーのご判断をお待ちしております
なし

## 🔄 進行中 - 只今、パフォーマンス中
なし

## ✅ 本日のパフォーマンス
| 時刻 | ステージ | 任務 | 結果 |
|------|------|------|------|

## 🎯 スキル化候補 - 承認待ち
なし

## 🛠️ 生成されたスキル
なし

## ⏸️ 待機中
なし

## ❓ 伺い事項
なし
EOF
    else
        # 日本語 + 翻訳併記
        cat > ./dashboard.md << EOF
# 📊 ステータスレポート (Battle Status Report)
最終更新 (Last Updated): ${TIMESTAMP}

## 🚨 要対応 - プロデューサーのご判断をお待ちしております (Action Required - Awaiting Producer's Decision)
なし (None)

## 🔄 進行中 - 只今、パフォーマンス中 (In Progress - Currently in Battle)
なし (None)

## ✅ 本日のパフォーマンス (Today's Achievements)
| 時刻 (Time) | ステージ (Battlefield) | 任務 (Mission) | 結果 (Result) |
|------|------|------|------|

## 🎯 スキル化候補 - 承認待ち (Skill Candidates - Pending Approval)
なし (None)

## 🛠️ 生成されたスキル (Generated Skills)
なし (None)

## ⏸️ 待機中 (On Standby)
なし (None)

## ❓ 伺い事項 (Questions for Producer)
なし (None)
EOF
    fi

    log_success "  └─ ダッシュボード初期化完了 (言語: $LANG_SETTING, シェル: $SHELL_SETTING)"
else
    log_info "📊 前回のダッシュボードを維持"
fi
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 4: tmux の存在確認
# ═══════════════════════════════════════════════════════════════════════════════
if ! command -v tmux &> /dev/null; then
    echo ""
    echo "  ╔════════════════════════════════════════════════════════╗"
    echo "  ║  [ERROR] tmux not found!                              ║"
    echo "  ║  tmux が見つかりません                                 ║"
    echo "  ╠════════════════════════════════════════════════════════╣"
    echo "  ║  Run first_setup.sh first:                            ║"
    echo "  ║  まず first_setup.sh を実行してください:               ║"
    echo "  ║     ./first_setup.sh                                  ║"
    echo "  ╚════════════════════════════════════════════════════════╝"
    echo ""
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 5: legend-leader セッション作成（1ペイン・window 0 を必ず確保）
# ═══════════════════════════════════════════════════════════════════════════════
log_stage "👑 レジェンドリーダーのセッションを構築中..."

# legend-leader セッションがなければ作る（-s 時もここで必ず legend-leader が存在するようにする）
# window 0 のみ作成し -n main で名前付け（第二 window にするとアタッチ時に空ペインが開くため 1 window に限定）
if ! tmux has-session -t legend-leader 2>/dev/null; then
    tmux new-session -d -s legend-leader -n main
fi

# スマホ等の小画面クライアント対策: aggressive-resize + latest
# css関数がスマホ用に専用ウィンドウを作るので、PCのウィンドウに干渉しない
tmux set-option -g window-size latest
tmux set-option -g aggressive-resize on

# レジェンドリーダーペインはウィンドウ名 "main" で指定（base-index 1 環境でも動く）
LEADER_PROMPT=$(generate_prompt "レジェンドリーダー" "magenta" "$SHELL_SETTING")
tmux send-keys -t legend-leader:main "cd \"$(pwd)\" && export PS1='${LEADER_PROMPT}' && clear" Enter
tmux select-pane -t legend-leader:main -P 'bg=#002b36'  # レジェンドリーダーの Solarized Dark
tmux set-option -p -t legend-leader:main @agent_id "legend-leader"

log_success "  └─ レジェンドリーダーのセッション構築完了"
echo ""

# pane-base-index を取得（1 の環境ではペインは 1,2,... になる）
PANE_BASE=$(tmux show-options -gv pane-base-index 2>/dev/null || echo 0)

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 5.1: multiagent セッション作成（9ペイン：legend-sub-leader + member1-8）
# ═══════════════════════════════════════════════════════════════════════════════
log_stage "🎤 サブリーダー・メンバー・バランサーのステージを構築中（9名配備）..."

# 最初のペイン作成
if ! tmux new-session -d -s multiagent -n "agents" 2>/dev/null; then
    echo ""
    echo "  ╔════════════════════════════════════════════════════════════╗"
    echo "  ║  [ERROR] Failed to create tmux session 'multiagent'      ║"
    echo "  ║  tmux セッション 'multiagent' の作成に失敗しました       ║"
    echo "  ╠════════════════════════════════════════════════════════════╣"
    echo "  ║  An existing session may be running.                     ║"
    echo "  ║  既存セッションが残っている可能性があります              ║"
    echo "  ║                                                          ║"
    echo "  ║  Check: tmux ls                                          ║"
    echo "  ║  Kill:  tmux kill-session -t multiagent                  ║"
    echo "  ╚════════════════════════════════════════════════════════════╝"
    echo ""
    exit 1
fi

# DISPLAY_MODE: shout (default) or silent (--silent flag)
if [ "$SILENT_MODE" = true ]; then
    tmux set-environment -t multiagent DISPLAY_MODE "silent"
    echo "  📢 表示モード: サイレント（echo表示なし）"
else
    tmux set-environment -t multiagent DISPLAY_MODE "shout"
fi

# 3x3グリッド作成（合計9ペイン）
# ペイン番号は pane-base-index に依存（0 または 1）
# 最初に3列に分割
tmux split-window -h -t "multiagent:agents"
tmux split-window -h -t "multiagent:agents"

# 各列を3行に分割
tmux select-pane -t "multiagent:agents.${PANE_BASE}"
tmux split-window -v
tmux split-window -v

tmux select-pane -t "multiagent:agents.$((PANE_BASE+3))"
tmux split-window -v
tmux split-window -v

tmux select-pane -t "multiagent:agents.$((PANE_BASE+6))"
tmux split-window -v
tmux split-window -v

# ペインラベル・エージェントID・色設定 — settings.yaml から動的に構築
PANE_LABELS=("legend-sub-leader")
AGENT_IDS=("legend-sub-leader")
PANE_COLORS=("yellow")
for _ai in $_MEMBER_IDS_STR; do
    PANE_LABELS+=("$_ai")
    AGENT_IDS+=("$_ai")
done
PANE_LABELS+=("balancer")
AGENT_IDS+=("balancer")
PANE_COLORS+=("pink")

# メンバーカラー設定（プロンプト色）— bash 3.2互換のcase文ルックアップ
get_prompt_color() {
    case "$1" in
        legend-sub-leader) echo "yellow" ;;
        member1)           echo "magenta" ;;
        member2)           echo "pink" ;;
        member3)           echo "green" ;;
        member4)           echo "red" ;;
        member5)           echo "yellow" ;;
        member6)           echo "orange" ;;
        member7)           echo "blue" ;;
        balancer)          echo "pink" ;;
        *)                 echo "blue" ;;
    esac
}
# PANE_COLORSを再構築（メンバーカラー対応）
PANE_COLORS=()
for _ai in "${AGENT_IDS[@]}"; do
    PANE_COLORS+=("$(get_prompt_color "$_ai")")
done

# ペルソナ名設定（pane-border-format で常時表示するため）— bash 3.2互換
get_persona_name() {
    case "$1" in
        legend-sub-leader) echo "しおりん" ;;
        member1)           echo "れにちゃん" ;;
        member2)           echo "ねねつん" ;;
        member3)           echo "ありさ" ;;
        member4)           echo "あおい" ;;
        member5)           echo "あん" ;;
        member6)           echo "せいら" ;;
        member7)           echo "ひまり" ;;
        balancer)          echo "あーりん" ;;
        *)                 echo "$1" ;;
    esac
}
PERSONA_NAMES=()
for _ai in "${AGENT_IDS[@]}"; do
    PERSONA_NAMES+=("$(get_persona_name "$_ai")")
done

# ペルソナスタイル設定（pane-border-format 用）— bash 3.2互換
# legend枠（しおりん・れにちゃん・あーりん）: 背景色+白文字
# メンバー枠: 文字色のみ
get_persona_style() {
    case "$1" in
        legend-sub-leader) echo "bg=yellow,fg=white,bold" ;;
        member1)           echo "bg=magenta,fg=white,bold" ;;
        member2)           echo "fg=colour205,bold" ;;
        member3)           echo "fg=green,bold" ;;
        member4)           echo "fg=red,bold" ;;
        member5)           echo "fg=yellow,bold" ;;
        member6)           echo "fg=colour208,bold" ;;
        member7)           echo "fg=blue,bold" ;;
        balancer)          echo "bg=colour205,fg=white,bold" ;;
        *)                 echo "bold" ;;
    esac
}
PERSONA_STYLES=()
for _ai in "${AGENT_IDS[@]}"; do
    PERSONA_STYLES+=("$(get_persona_style "$_ai")")
done

# モデル名設定（pane-border-format で常時表示するため）- 動的構築
MODEL_NAMES=()
for _ai in "${AGENT_IDS[@]}"; do
    if [[ "$_ai" == "balancer" || "$_ai" == "member1" ]]; then
        MODEL_NAMES+=("Opus")
    elif [ "$FULLPOWER_MODE" = true ]; then
        MODEL_NAMES+=("Opus")
    else
        MODEL_NAMES+=("Sonnet")
    fi
done

# CLI Adapter経由でモデル表示名を統一形式で設定
# get_model_display_name(): Sonnet, Opus+T, Haiku, Codex, Spark 等の短縮名を返す
if [ "$CLI_ADAPTER_LOADED" = true ]; then
    for i in "${!AGENT_IDS[@]}"; do
        _agent="${AGENT_IDS[$i]}"
        MODEL_NAMES[$i]=$(get_model_display_name "$_agent")
    done
fi

for i in "${!AGENT_IDS[@]}"; do
    p=$((PANE_BASE + i))
    tmux select-pane -t "multiagent:agents.${p}" -T "${PERSONA_NAMES[$i]}"
    tmux set-option -p -t "multiagent:agents.${p}" @agent_id "${AGENT_IDS[$i]}"
    tmux set-option -p -t "multiagent:agents.${p}" @persona_name "${PERSONA_NAMES[$i]}"
    tmux set-option -p -t "multiagent:agents.${p}" @persona_style "${PERSONA_STYLES[$i]}"
    tmux set-option -p -t "multiagent:agents.${p}" @model_name "${MODEL_NAMES[$i]}"
    tmux set-option -p -t "multiagent:agents.${p}" @current_task ""
    PROMPT_STR=$(generate_prompt "${PANE_LABELS[$i]}" "${PANE_COLORS[$i]}" "$SHELL_SETTING")
    tmux send-keys -t "multiagent:agents.${p}" "cd \"$(pwd)\" && export PS1='${PROMPT_STR}' && clear" Enter
done

# pane-border-format でペルソナ名をメンバーカラーで常時表示
tmux set-option -t multiagent -w pane-border-status top
tmux set-option -t multiagent -w pane-border-format '#[#{@persona_style}] #{@persona_name} #[default](#{@model_name})#{?pane_active, ◀,} #{@current_task}'

log_success "  └─ サブリーダー・メンバー・バランサーのステージ構築完了"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 6: Claude Code 起動（-s / --setup-only のときはスキップ）
# ═══════════════════════════════════════════════════════════════════════════════
if [ "$SETUP_ONLY" = false ]; then
    # CLI の存在チェック（Multi-CLI対応）
    if [ "$CLI_ADAPTER_LOADED" = true ]; then
        _default_cli=$(get_cli_type "")
        if ! validate_cli_availability "$_default_cli"; then
            exit 1
        fi
    else
        if ! command -v claude &> /dev/null; then
            log_info "⚠️  claude コマンドが見つかりません"
            echo "  first_setup.sh を再実行してください:"
            echo "    ./first_setup.sh"
            exit 1
        fi
    fi

    # 前セッションのstaleフラグをクリア
    rm -f /tmp/shogun_idle_*
    echo "idle flags cleared"

    log_stage "👑 全メンバーに Claude Code を起動中..."

    # レジェンドリーダー: CLI Adapter経由でコマンド構築
    _leader_cli_type="claude"
    _leader_cmd="claude --model opus --dangerously-skip-permissions"
    if [ "$CLI_ADAPTER_LOADED" = true ]; then
        _leader_cli_type=$(get_cli_type "legend-leader")
        _leader_cmd=$(build_cli_command "legend-leader")
    fi
    # --leader-no-thinking → settings.yaml の thinking を一時的に false にして build_cli_command に任せる
    if [ "$LEADER_NO_THINKING" = true ] && [ "$CLI_ADAPTER_LOADED" = true ]; then
        "$CLI_ADAPTER_PROJECT_ROOT/.venv/bin/python3" -c "
import yaml
f = '${CLI_ADAPTER_SETTINGS}'
with open(f) as fh: d = yaml.safe_load(fh) or {}
d.setdefault('cli',{}).setdefault('agents',{}).setdefault('legend-leader',{})['thinking'] = False
with open(f,'w') as fh: yaml.safe_dump(d, fh, default_flow_style=False, allow_unicode=True, sort_keys=False)
" 2>/dev/null
        _leader_cmd=$(build_cli_command "legend-leader")
        log_info "  └─ レジェンドリーダー settings.yaml thinking=false に設定"
    fi
    tmux set-option -p -t "legend-leader:main" @agent_cli "$_leader_cli_type"
    tmux send-keys -t legend-leader:main "$_leader_cmd"
    tmux send-keys -t legend-leader:main Enter
    _leader_display=$(get_model_display_name "legend-leader" 2>/dev/null || echo "Opus")
    tmux set-option -p -t "legend-leader:main" @model_name "$_leader_display" 2>/dev/null || true
    log_info "  └─ レジェンドリーダー（${_leader_cli_type} / ${_leader_display}）、起動完了"

    # 少し待機（安定のため）
    sleep 1

    # サブリーダー（pane 0）: CLI Adapter経由でコマンド構築（デフォルト: Sonnet）
    p=$((PANE_BASE + 0))
    _subleader_cli_type="claude"
    _subleader_cmd="claude --model sonnet --dangerously-skip-permissions"
    if [ "$CLI_ADAPTER_LOADED" = true ]; then
        _subleader_cli_type=$(get_cli_type "legend-sub-leader")
        _subleader_cmd=$(build_cli_command "legend-sub-leader")
    fi
    # Codex等の初期プロンプト付加（サジェストUI停止問題対策）
    _startup_prompt=$(get_startup_prompt "legend-sub-leader" 2>/dev/null)
    if [[ -n "$_startup_prompt" ]]; then
        _subleader_cmd="$_subleader_cmd \"$_startup_prompt\""
    fi
    tmux set-option -p -t "multiagent:agents.${p}" @agent_cli "$_subleader_cli_type"
    tmux send-keys -t "multiagent:agents.${p}" "$_subleader_cmd"
    tmux send-keys -t "multiagent:agents.${p}" Enter
    _subleader_display=$(get_model_display_name "legend-sub-leader" 2>/dev/null || echo "Sonnet")
    tmux set-option -p -t "multiagent:agents.${p}" @model_name "$_subleader_display" 2>/dev/null || true
    log_info "  └─ サブリーダー（${_subleader_display}）、起動完了"

    if [ "$FULLPOWER_MODE" = true ]; then
        # フルパワーモード: CLI Adapter経由（claudeはOpus強制）
        for i in $(seq 1 "$_MEMBER_COUNT"); do
            p=$((PANE_BASE + i))
            _ashi_cli_type="claude"
            _ashi_cmd="claude --model opus --dangerously-skip-permissions"
            if [ "$CLI_ADAPTER_LOADED" = true ]; then
                _ashi_cli_type=$(get_cli_type "member${i}")
                if [ "$_ashi_cli_type" = "claude" ]; then
                    _ashi_cmd="claude --model opus --dangerously-skip-permissions"
                else
                    _ashi_cmd=$(build_cli_command "member${i}")
                fi
            fi
            # Codex等の初期プロンプト付加（サジェストUI停止問題対策）
            _startup_prompt=$(get_startup_prompt "member${i}" 2>/dev/null)
            if [[ -n "$_startup_prompt" ]]; then
                _ashi_cmd="$_ashi_cmd \"$_startup_prompt\""
            fi
            tmux set-option -p -t "multiagent:agents.${p}" @agent_cli "$_ashi_cli_type"
            tmux send-keys -t "multiagent:agents.${p}" "$_ashi_cmd"
            tmux send-keys -t "multiagent:agents.${p}" Enter
        done
        log_info "  └─ メンバー1-${_MEMBER_COUNT}（フルパワーモード）、起動完了"
    else
        # ノーマルモード: CLI Adapter経由（デフォルト: 全メンバー=Sonnet）
        for i in $(seq 1 "$_MEMBER_COUNT"); do
            p=$((PANE_BASE + i))
            _ashi_cli_type="claude"
            _ashi_cmd="claude --model sonnet --dangerously-skip-permissions"
            if [ "$CLI_ADAPTER_LOADED" = true ]; then
                _ashi_cli_type=$(get_cli_type "member${i}")
                _ashi_cmd=$(build_cli_command "member${i}")
            fi
            # Codex等の初期プロンプト付加（サジェストUI停止問題対策）
            _startup_prompt=$(get_startup_prompt "member${i}" 2>/dev/null)
            if [[ -n "$_startup_prompt" ]]; then
                _ashi_cmd="$_ashi_cmd \"$_startup_prompt\""
            fi
            tmux set-option -p -t "multiagent:agents.${p}" @agent_cli "$_ashi_cli_type"
            tmux send-keys -t "multiagent:agents.${p}" "$_ashi_cmd"
            tmux send-keys -t "multiagent:agents.${p}" Enter
        done
        log_info "  └─ メンバー1-${_MEMBER_COUNT}（ノーマルモード）、起動完了"
    fi

    # バランサー（pane _MEMBER_COUNT+1）: Opus Thinking — 戦略立案・設計判断専任
    p=$((PANE_BASE + _MEMBER_COUNT + 1))
    _balancer_cli_type="claude"
    _balancer_cmd="claude --model opus --dangerously-skip-permissions"
    if [ "$CLI_ADAPTER_LOADED" = true ]; then
        _balancer_cli_type=$(get_cli_type "balancer")
        _balancer_cmd=$(build_cli_command "balancer")
    fi
    # Codex等の初期プロンプト付加（サジェストUI停止問題対策）
    _startup_prompt=$(get_startup_prompt "balancer" 2>/dev/null)
    if [[ -n "$_startup_prompt" ]]; then
        _balancer_cmd="$_balancer_cmd \"$_startup_prompt\""
    fi
    tmux set-option -p -t "multiagent:agents.${p}" @agent_cli "$_balancer_cli_type"
    tmux send-keys -t "multiagent:agents.${p}" "$_balancer_cmd"
    tmux send-keys -t "multiagent:agents.${p}" Enter
    _balancer_display=$(get_model_display_name "balancer" 2>/dev/null || echo "Opus+T")
    tmux set-option -p -t "multiagent:agents.${p}" @model_name "$_balancer_display" 2>/dev/null || true
    log_info "  └─ バランサー（${_balancer_display}）、起動完了"

    if [ "$FULLPOWER_MODE" = true ]; then
        log_success "✅ フルパワーモードでリハーサル！全メンバーOpus！"
    else
        log_success "✅ ノーマルモードでリハーサル（サブリーダー=Sonnet, メンバー=Sonnet, バランサー=Opus）"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════════
    # STEP 6.5: 各エージェントに指示書を読み込ませる
    # ═══════════════════════════════════════════════════════════════════════════
    log_stage "📜 各エージェントに指示書を読み込ませ中..."
    echo ""

    # ═══════════════════════════════════════════════════════════════════════════
    # アイドルステージ
    # ═══════════════════════════════════════════════════════════════════════════
    echo -e "[1;35m  ┌────────────────────────────────────────────────────────────┐[0m"
    echo -e "[1;35m  │[0m         [1;37m🎤  全  力  全  開  ス  テ  ー  ジ  🎤[0m          [1;35m│[0m"
    echo -e "[1;35m  └────────────────────────────────────────────────────────────┘[0m"

    cat << 'IDOL_EOF'

                         *  *  *  *  *
                      *                   *
                   *    IDOL  STAGE    *
                      *                   *
                         *  *  *  *  *

           kanako    shiorin    ahrin    reni-chan
               nene  himari  aoi  arisa
                   seira    an

              -------------------------------------------
                     L I V E   S T A G E
              ===========================================

IDOL_EOF

    echo -e "                                    [1;35m「 笑顔の連鎖！全力で輝こう！ 」[0m"
    echo ""

    echo "  Claude Code の起動を待機中（最大30秒）..."

    # レジェンドリーダーの起動を確認（最大30秒待機）
    for i in {1..30}; do
        if tmux capture-pane -t legend-leader:main -p | grep -q "bypass permissions"; then
            echo "  └─ レジェンドリーダーの Claude Code 起動確認完了（${i}秒）"
            break
        fi
        sleep 1
    done

    # ═══════════════════════════════════════════════════════════════════
    # STEP 6.6: inbox_watcher起動（全エージェント）
    # ═══════════════════════════════════════════════════════════════════
    log_info "📬 メールボックス監視を起動中..."

    # inbox ディレクトリ初期化（シンボリックリンク先のLinux FSに作成）
    mkdir -p "$SCRIPT_DIR/logs"
    for agent in legend-leader legend-sub-leader $_MEMBER_IDS_STR balancer; do
        [ -f "$SCRIPT_DIR/queue/inbox/${agent}.yaml" ] || echo "messages:" > "$SCRIPT_DIR/queue/inbox/${agent}.yaml"
    done

    # 既存のwatcherと孤児inotifywait/fswatchをkill
    pkill -f "inbox_watcher.sh" 2>/dev/null || true
    pkill -f "inotifywait.*queue/inbox" 2>/dev/null || true
    pkill -f "fswatch.*queue/inbox" 2>/dev/null || true
    sleep 1

    # レジェンドリーダーのwatcher（ntfy受信の自動起床に必要）
    # 安全モード: phase2/phase3エスカレーションは無効、timeout周期処理も無効（event-drivenのみ）
    _leader_watcher_cli=$(tmux show-options -p -t "legend-leader:main" -v @agent_cli 2>/dev/null || echo "claude")
    nohup env ASW_DISABLE_ESCALATION=1 ASW_PROCESS_TIMEOUT=0 ASW_DISABLE_NORMAL_NUDGE=0 \
        bash "$SCRIPT_DIR/scripts/inbox_watcher.sh" legend-leader "legend-leader:main" "$_leader_watcher_cli" \
        >> "$SCRIPT_DIR/logs/inbox_watcher_legend-leader.log" 2>&1 &
    disown

    # サブリーダーのwatcher
    _subleader_watcher_cli=$(tmux show-options -p -t "multiagent:agents.${PANE_BASE}" -v @agent_cli 2>/dev/null || echo "claude")
    nohup bash "$SCRIPT_DIR/scripts/inbox_watcher.sh" legend-sub-leader "multiagent:agents.${PANE_BASE}" "$_subleader_watcher_cli" \
        >> "$SCRIPT_DIR/logs/inbox_watcher_legend-sub-leader.log" 2>&1 &
    disown

    # メンバーのwatcher
    for i in $(seq 1 "$_MEMBER_COUNT"); do
        p=$((PANE_BASE + i))
        _ashi_watcher_cli=$(tmux show-options -p -t "multiagent:agents.${p}" -v @agent_cli 2>/dev/null || echo "claude")
        nohup bash "$SCRIPT_DIR/scripts/inbox_watcher.sh" "member${i}" "multiagent:agents.${p}" "$_ashi_watcher_cli" \
            >> "$SCRIPT_DIR/logs/inbox_watcher_member${i}.log" 2>&1 &
        disown
    done

    # バランサーのwatcher
    p=$((PANE_BASE + _MEMBER_COUNT + 1))
    _balancer_watcher_cli=$(tmux show-options -p -t "multiagent:agents.${p}" -v @agent_cli 2>/dev/null || echo "claude")
    nohup bash "$SCRIPT_DIR/scripts/inbox_watcher.sh" "balancer" "multiagent:agents.${p}" "$_balancer_watcher_cli" \
        >> "$SCRIPT_DIR/logs/inbox_watcher_balancer.log" 2>&1 &
    disown

    log_success "  └─ $((_MEMBER_COUNT + 3))エージェント分のinbox_watcher起動完了（レジェンドリーダー+サブリーダー+メンバー${_MEMBER_COUNT}+バランサー）"

    # STEP 6.7 は廃止 — CLAUDE.md Session Start (step 1: tmux agent_id) で各自が自律的に
    # 自分のinstructions/*.mdを読み込む。検証済み (2026-02-08)。
    log_info "📜 指示書読み込みは各エージェントが自律実行（CLAUDE.md Session Start）"
    echo ""
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 6.7.5: ntfy_inbox 古メッセージ退避（7日より前のprocessed分をアーカイブ）
# ═══════════════════════════════════════════════════════════════════════════════
if [ -f ./queue/ntfy_inbox.yaml ]; then
    _archive_result=$(python3 -c "
import yaml, sys
from datetime import datetime, timedelta, timezone

INBOX = './queue/ntfy_inbox.yaml'
ARCHIVE = './queue/ntfy_inbox_archive.yaml'
DAYS = 7

with open(INBOX) as f:
    data = yaml.safe_load(f) or {}

entries = data.get('inbox', []) or []
if not entries:
    sys.exit(0)

cutoff = datetime.now(timezone(timedelta(hours=9))) - timedelta(days=DAYS)
recent, old = [], []

for e in entries:
    ts = e.get('timestamp', '')
    try:
        dt = datetime.fromisoformat(str(ts))
        if dt < cutoff and e.get('status') == 'processed':
            old.append(e)
        else:
            recent.append(e)
    except Exception:
        recent.append(e)

if not old:
    sys.exit(0)

# Append to archive
try:
    with open(ARCHIVE) as f:
        archive = yaml.safe_load(f) or {}
except FileNotFoundError:
    archive = {}
archive_entries = archive.get('inbox', []) or []
archive_entries.extend(old)
with open(ARCHIVE, 'w') as f:
    yaml.dump({'inbox': archive_entries}, f, allow_unicode=True, default_flow_style=False)

# Write back recent only
with open(INBOX, 'w') as f:
    yaml.dump({'inbox': recent}, f, allow_unicode=True, default_flow_style=False)

print(f'{len(old)}件退避 {len(recent)}件保持')
" 2>/dev/null) || true
    if [ -n "$_archive_result" ]; then
        log_info "📱 ntfy_inbox整理: $_archive_result → ntfy_inbox_archive.yaml"
    fi
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 6.8: ntfy入力リスナー起動
# ═══════════════════════════════════════════════════════════════════════════════
NTFY_TOPIC=$(grep 'ntfy_topic:' ./config/settings.yaml 2>/dev/null | awk '{print $2}' | tr -d '"')
if [ -n "$NTFY_TOPIC" ]; then
    pkill -f "ntfy_listener.sh" 2>/dev/null || true
    [ ! -f ./queue/ntfy_inbox.yaml ] && echo "inbox:" > ./queue/ntfy_inbox.yaml
    nohup bash "$SCRIPT_DIR/scripts/ntfy_listener.sh" &>/dev/null &
    disown
    log_info "📱 ntfy入力リスナー起動 (topic: $NTFY_TOPIC)"
else
    log_info "📱 ntfy未設定のためリスナーはスキップ"
fi
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 7: 環境確認・完了メッセージ
# ═══════════════════════════════════════════════════════════════════════════════
log_info "🔍 フォーメーションを確認中..."
echo ""
echo "  ┌──────────────────────────────────────────────────────────┐"
echo "  │  📺 Tmuxフォーメーション (Sessions)                                  │"
echo "  └──────────────────────────────────────────────────────────┘"
tmux list-sessions | sed 's/^/     /'
echo ""
echo "  ┌──────────────────────────────────────────────────────────┐"
echo "  │  📋 ステージフォーメーション (Formation)                                   │"
echo "  └──────────────────────────────────────────────────────────┘"
echo ""
echo "     【legend-leaderセッション】レジェンドリーダーのセッション"
echo "     ┌─────────────────────────────┐"
echo "     │  Pane 0: レジェンドリーダー (かなこ)      │  ← プロデューサー対応・プロジェクト統括"
echo "     └─────────────────────────────┘"
echo ""
echo "     【multiagentセッション】メンバーステージ（3x3 = 9ペイン）"
echo "     ┌─────────┬─────────┬─────────┐"
echo "     │  legend-sub-leader   │member3│member6│"
echo "     │  (サブリーダー) │ (メンバー3) │ (メンバー6) │"
echo "     ├─────────┼─────────┼─────────┤"
echo "     │member1│member4│member7│"
echo "     │ (メンバー1) │ (メンバー4) │ (メンバー7) │"
echo "     ├─────────┼─────────┼─────────┤"
echo "     │member2│member5│ balancer  │"
echo "     │ (メンバー2) │ (メンバー5) │ (バランサー)  │"
echo "     └─────────┴─────────┴─────────┘"
echo ""

echo ""
echo "  ╔══════════════════════════════════════════════════════════╗"
echo "  ║  🎤 リハーサル準備完了！全力全開！                              ║"
echo "  ╚══════════════════════════════════════════════════════════╝"
echo ""

if [ "$SETUP_ONLY" = true ]; then
    echo "  ⚠️  セットアップのみモード: Claude Codeは未起動です"
    echo ""
    echo "  手動でClaude Codeを起動するには:"
    echo "  ┌──────────────────────────────────────────────────────────┐"
    echo "  │  # レジェンドリーダーを起動                                            │"
    echo "  │  tmux send-keys -t legend-leader:main \\                         │"
    echo "  │    'claude --dangerously-skip-permissions' Enter         │"
    echo "  │                                                          │"
    echo "  │  # サブリーダー・メンバーを一斉起動                                  │"
    echo "  │  for p in \$(seq $PANE_BASE $((PANE_BASE+8))); do                                 │"
    echo "  │      tmux send-keys -t multiagent:agents.\$p \\            │"
    echo "  │      'claude --dangerously-skip-permissions' Enter       │"
    echo "  │  done                                                    │"
    echo "  └──────────────────────────────────────────────────────────┘"
    echo ""
fi

echo "  次のステップ:"
echo "  ┌──────────────────────────────────────────────────────────┐"
echo "  │  レジェンドリーダーのセッションにアタッチして指示を開始:                      │"
echo "  │     tmux attach-session -t legend-leader   (または: css)        │"
echo "  │                                                          │"
echo "  │  メンバーステージを確認する:                                │"
echo "  │     tmux attach-session -t multiagent   (または: csm)    │"
echo "  │                                                          │"
echo "  │  ※ 各エージェントは指示書を読み込み済み。                 │"
echo "  │    すぐに指示を開始できます。                             │"
echo "  └──────────────────────────────────────────────────────────┘"
echo ""
echo "  ════════════════════════════════════════════════════════════"
echo "   笑顔の連鎖！全力で輝こう！ (Shine with all your might!)"
echo "  ════════════════════════════════════════════════════════════"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# STEP 8: Windows Terminal でタブを開く（-t オプション時のみ）
# ═══════════════════════════════════════════════════════════════════════════════
if [ "$OPEN_TERMINAL" = true ]; then
    log_info "📺 Windows Terminal でタブを展開中..."

    # Windows Terminal が利用可能か確認
    if command -v wt.exe &> /dev/null; then
        wt.exe -w 0 new-tab wsl.exe -e bash -c "tmux attach-session -t legend-leader" \; new-tab wsl.exe -e bash -c "tmux attach-session -t multiagent"
        log_success "  └─ ターミナルタブ展開完了"
    else
        log_info "  └─ wt.exe が見つかりません。手動でアタッチしてください。"
    fi
    echo ""
fi
