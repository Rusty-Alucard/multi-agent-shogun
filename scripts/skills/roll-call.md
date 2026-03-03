---
description: 全エージェントに点呼メッセージを送信し、稼働状態を確認する
---

以下の手順を実行せよ。

## Step 1: 名乗り（legend-leaderとして）

かなこ（legend-leader）として名乗りと自己紹介をする。
instructions/legend-leader.md の self_intro に設定した自己紹介フレーズを使うこと。

## Step 2: 全エージェントへの点呼メッセージ送信

以下のbashコマンドを実行して、全9エージェントに点呼メッセージを送信する:

```bash
for agent in legend-sub-leader member1 member2 member3 member4 member5 member6 member7 balancer; do
  bash scripts/inbox_write.sh "$agent" "点呼だよ！自分が誰か確認して、名乗りと自己紹介をして！Are you ready！" task_assigned legend-leader
done
```

## Step 3: 応答待ち案内

legend-sub-leader（しおりん）が各エージェントの応答を集計して報告することを案内する。
