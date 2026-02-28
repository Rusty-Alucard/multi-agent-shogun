---
name: leader-upstream-merge
description: >
  upstream (multi-agent-shogun) の変更をfetchしてマージし、コンフリクトを解決してPRを作成するスキル。
  名前変更（shogun→idol naming）を維持しつつ新機能をポートする。
  Trigger: "upstream同期", "upstream merge", "shogunの変更取り込み", "upstream sync"
---

# /leader-upstream-merge — upstream マージ & コンフリクト解決

## Overview

upstream リポジトリ (multi-agent-shogun) の最新変更を取り込み、idol naming を維持したまま
新機能をポートする。コンフリクト解決後に `/leader-naming-lint` で旧名残留チェックを行い、
構文チェックを経てPRを作成する。

## When to Use

- upstream に新機能や修正がマージされた時
- 「upstream同期して」「shogunの変更取り込んで」と言われた時
- 定期的な upstream 追従タイミング

## Prerequisites

- upstream remote が設定済み: `git remote -v | grep upstream`
- 未設定の場合: `git remote add upstream git@github.com:yohey-w/multi-agent-shogun.git`

---

## Instructions

### Step 1: 事前確認

```bash
# working tree がクリーンか確認
git status
# upstream remote の確認
git remote -v | grep upstream
```

作業中の変更がある場合は先にコミットまたはstashする。

### Step 2: upstream fetch & ブランチ作成

```bash
git fetch upstream
git checkout main
git checkout -b merge/upstream-sync
```

既に `merge/upstream-sync` ブランチが存在する場合は、日付付きで作成:
`merge/upstream-sync-YYYY-MM-DD`

### Step 3: マージ実行

```bash
git merge upstream/main
```

コンフリクトが発生する場合、Step 4 へ。クリーンマージなら Step 6 へ。

### Step 4: コンフリクト分類

コンフリクトを以下の3カテゴリに分類する:

| カテゴリ | 説明 | 対応 |
|---------|------|------|
| **deleted-by-us** | idol fork で削除/リネーム済みファイル | `git rm` で解決 |
| **純名前変更** | shogun/karo/ashigaru/gunshi → idol naming の差分のみ | ours側を採用 |
| **新機能ポート** | upstream の新機能・修正 | 内容をマージしつつ idol naming に変換 |

```bash
# コンフリクト一覧を確認
git diff --name-only --diff-filter=U
# deleted-by-us を確認
git status | grep "deleted by us"
```

### Step 5: コンフリクト解決

#### 5a: deleted-by-us ファイル

```bash
# 例: upstream で変更されたが idol fork では削除済みのファイル
git rm <deleted-file>
```

#### 5b: 名前変更コンフリクト

ours側（idol naming）を維持:

```bash
git checkout --ours <file>
git add <file>
```

#### 5c: 新機能ポート

手動マージが必要。以下の置換ルールを適用:

| upstream (旧名) | idol (新名) |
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

**注意**: ファイル名・ディレクトリ名も対象（例: `shogun-model-switch/` → `leader-model-switch/`）

### Step 6: naming lint 実行

`/leader-naming-lint` スキルを実行して旧名の残留をチェック・修正する。

### Step 7: シェル構文チェック

```bash
# 全 .sh ファイルの構文チェック
find . -name "*.sh" -not -path "./.venv/*" -not -path "./.git/*" | while read f; do
  if ! bash -n "$f" 2>/dev/null; then
    echo "SYNTAX ERROR: $f"
    bash -n "$f"
  fi
done
```

### Step 8: コミット

```bash
git add -A
git commit -m "Merge upstream/main: port new features with idol naming"
```

### Step 9: PR作成

```bash
gh pr create \
  --title "Merge upstream: sync with multi-agent-shogun" \
  --body "## Summary
- upstream (multi-agent-shogun) の最新変更を取り込み
- コンフリクト解決: idol naming を維持しつつ新機能をポート
- /leader-naming-lint で旧名残留チェック済み
- シェル構文チェック済み

## Changes
(ここにマージで取り込んだ主な変更を記載)
"
```

---

## Naming Mapping Reference

| upstream | idol | 用途 |
|----------|------|------|
| multi-agent-shogun | multi-agent-idol | リポジトリ名 |
| shogun | legend-leader | リーダー |
| karo | legend-sub-leader | サブリーダー |
| ashigaru | member | メンバー |
| gunshi | balancer | バランサー |
| shogun-private | idol-private | プライベートリポジトリ |

## Notes

- README.md の upstream 説明セクションでは意図的に shogun/karo 等の旧名が残る（upstream リポジトリへの参照のため）。これらは `/leader-naming-lint` の除外対象。
- `.gitignore` のスキルエントリは `leader-*` プレフィックスを使用。
