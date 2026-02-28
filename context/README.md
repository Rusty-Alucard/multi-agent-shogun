# context ディレクトリ

プロジェクト固有のコンテキストを管理するディレクトリ。

## 目的
- プロジェクトごとの知識・決定事項を保存
- セッション間での情報共有
- 新規参加者（メンバー）への引継ぎ

## ファイル構成
```
context/
  README.md           ← このファイル
  {project_id}.md     ← プロジェクト固有のコンテキスト
  domains/            ← ドメイン専門知識（プロジェクト横断）
    recruitment-consulting.md  ← 採用コンサル（プロセス設計、媒体選定、RPO）
    hrbp-coe.md                ← HRBP/CoE（組織標準、制度設計、評価制度）
    employer-branding.md       ← 採用広報・技術広報（プレゼンス向上）
    budget-finops.md           ← 管理会計・Budget Planning・FP&A
    datamart-dashboard.md      ← datamart設計、BI/可視化、経営ダッシュボード
```

## ドメインコンテキストの使い方

タスクYAMLに `domain:` フィールドがある場合、`context/domains/{domain}.md` を読み込んでから作業を開始する。
`project:` と併用可能。両方ある場合は両方読む。

### ドメインファイルの構成
各ドメインファイルには以下のセクションが含まれる:
- **専門用語集**: そのドメインの用語・略語の定義
- **フレームワーク**: 使うべき分析手法・テンプレート
- **品質基準**: そのドメインでの「良いアウトプット」の定義
- **よくある落とし穴**: 過去の失敗パターンと回避策
- **参考情報源**: 信頼できるソース

### domain: フィールドの付与責務
- **Legend-leader（かなこ）**: cmdに `project:` を指定する。`domain:` は指定しない
- **Legend-sub-leader（しおりん）**: タスク分解時に、サブタスクごとに適切な `domain:` を判定して付与する
- 1つのcmdが複数ドメインにまたがる場合、サブタスクごとに異なる `domain:` を振り分ける

### タスクYAMLでの指定例
```yaml
task:
  task_id: subtask_010a
  project: rpo                    # → context/rpo.md（Legend-leaderが指定）
  domain: recruitment-consulting  # → context/domains/recruitment-consulting.md（Legend-sub-leaderが付与）
  description: |
    RPO向けスカウト媒体の比較分析を行え。
```

## 使い方

### 新規プロジェクト追加時
1. `context/{project_id}.md` を作成
2. 下記テンプレートに沿って記載

### 作業開始時
1. `memory/global_context.md` を読む（システム全体の設定）
2. `context/{project_id}.md` を読む（プロジェクト固有情報）

## テンプレート

```markdown
# {project_id} プロジェクトコンテキスト
最終更新: YYYY-MM-DD

## 基本情報
- **プロジェクトID**: {project_id}
- **正式名称**: {name}
- **パス**: {path}
- **Notion URL**: {url}（あれば）

## 概要
{プロジェクトの概要を1-2文で}

## 技術スタック
- 言語:
- フレームワーク:
- データベース:

## 重要な決定事項
- {決定1}
- {決定2}

## マイルストーン
- **期限**: YYYY-MM-DD（{イベント名}）

## 進行状況
- [x] 完了タスク
- [ ] 未完了タスク

## 注意事項
{プロジェクト固有の注意点}
```

## 更新ルール
- 重要な決定があったら即座に更新
- 日付を必ず更新
- 不要になった情報は削除（シンプルに保つ）
