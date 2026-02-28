---
name: leader-naming-lint
description: >
  旧名（Shogun/Karo/Ashigaru/Gunshi）の残留をチェックし自動修正するスキル。
  upstream マージ後の名前変換漏れを検出・修正する。
  Trigger: "名前チェック", "naming lint", "shogun残ってない？", "旧名チェック", "naming check"
---

# /leader-naming-lint — 旧名残留チェック & 自動修正

## Overview

リポジトリ全体から Shogun/Karo/Ashigaru/Gunshi の旧名参照を検索し、
意図的な参照（README の upstream 説明等）を除外した上で、一括置換を実行する。
最後にシェル構文チェックで破損がないことを確認する。

## When to Use

- `/leader-upstream-merge` のStep 6として（マージ後の旧名残留チェック）
- 「shogun残ってない？」「名前チェックして」と言われた時
- 新ファイル追加後に旧名が混入していないか確認したい時

---

## Instructions

### Step 1: 旧名の全件検索

```bash
# .git と .venv を除外して全ファイルから検索
grep -rni --include='*' \
  --exclude-dir='.git' \
  --exclude-dir='.venv' \
  --exclude-dir='node_modules' \
  -E '(shogun|karo|ashigaru|gunshi)' . \
  | grep -v 'Binary file'
```

### Step 2: 意図的参照の除外判定

以下は **置換しない** 意図的参照:

| ファイル | パターン | 理由 |
|---------|---------|------|
| `README.md` | upstream リポジトリ名・URL (`multi-agent-shogun`, `github.com/.../multi-agent-shogun`) | upstream への参照 |
| `README.md` | 「Syncing with Upstream」セクション内の旧名説明 | 置換マッピング表 |
| `README.md` | git clone / git remote コマンド内の URL | 実際のコマンド |
| `SKILL.md` (このファイル自体) | 置換ルールの説明 | スキル定義 |
| `skills/leader-upstream-merge/SKILL.md` | 置換マッピング表 | スキル定義 |
| `.git/` 配下 | 全て | gitの内部データ |

**判定基準**: upstream リポジトリやコマンドへの参照は残す。それ以外（コード内のロール名、設定値、コメント等）は置換対象。

### Step 3: 自動置換の実行

**置換順序: 長い文字列 → 短い文字列**（部分マッチ防止）

```bash
# 対象ファイルを特定（.git, .venv, README.md の upstream セクション等を除外）
# 以下の sed コマンドを対象ファイルごとに適用

# ディレクトリ名・ファイル名の置換（git mv）
# 例: skills/shogun-model-switch/ → skills/leader-model-switch/
git mv <old-path> <new-path>

# ファイル内容の置換（sed）
# 置換順序（長い文字列→短い文字列）:
# 1. multi-agent-shogun は置換しない（リポジトリ参照）
# 2. shogun-private → idol-private (複合語を先に)
# 3. ASHIGARU → MEMBER
# 4. Ashigaru → Member
# 5. ashigaru → member
# 6. GUNSHI → BALANCER
# 7. Gunshi → Balancer
# 8. gunshi → balancer
# 9. SHOGUN → LEGEND-LEADER
# 10. Shogun → Legend-leader
# 11. shogun → legend-leader
# 12. KARO → LEGEND-SUB-LEADER
# 13. Karo → Legend-sub-leader
# 14. karo → legend-sub-leader
```

各ファイルについて、Read → Edit ツールで置換を実行する。
sed での一括置換は構文破壊リスクがあるため、Claude Code の Edit ツールを推奨。

### Step 4: 置換結果の確認

```bash
# 再度検索して残留チェック
grep -rni --include='*' \
  --exclude-dir='.git' \
  --exclude-dir='.venv' \
  --exclude-dir='node_modules' \
  -E '(shogun|karo|ashigaru|gunshi)' . \
  | grep -v 'Binary file'
```

残留がある場合:
- 意図的参照 → そのまま残す（Step 2 の除外リストに該当するか確認）
- 置換漏れ → 手動で修正

### Step 5: シェル構文チェック

```bash
# 全 .sh ファイルの構文チェック
errors=0
find . -name "*.sh" -not -path "./.venv/*" -not -path "./.git/*" | while read f; do
  if ! bash -n "$f" 2>/dev/null; then
    echo "SYNTAX ERROR: $f"
    bash -n "$f"
    errors=$((errors + 1))
  fi
done

if [ "$errors" -eq 0 ]; then
  echo "All shell scripts pass syntax check."
fi
```

### Step 6: 結果レポート

以下の形式でレポートを出力:

```
## Naming Lint Results

### 置換済み
- [ファイルパス]: [置換内容]

### 意図的参照（スキップ）
- [ファイルパス]: [理由]

### 構文チェック
- .sh ファイル数: N
- エラー: 0 / N

### ステータス: OK / NG
```

---

## Naming Mapping (Quick Reference)

| 旧名 (upstream) | 新名 (idol) |
|-----------------|------------|
| `shogun` | `legend-leader` |
| `Shogun` | `Legend-leader` |
| `SHOGUN` | `LEGEND-LEADER` |
| `karo` | `legend-sub-leader` |
| `Karo` | `Legend-sub-leader` |
| `KARO` | `LEGEND-SUB-LEADER` |
| `ashigaru` | `member` |
| `Ashigaru` | `Member` |
| `ASHIGARU` | `MEMBER` |
| `gunshi` | `balancer` |
| `Gunshi` | `Balancer` |
| `GUNSHI` | `BALANCER` |
| `shogun-private` | `idol-private` |

## Notes

- `multi-agent-shogun` はリポジトリ名参照のため **置換しない**。
- README.md 内の upstream 説明セクションは意図的参照として除外する。
- 置換後は必ずシェル構文チェックを行い、sed による構文破壊がないことを確認する。
