---
name: aws-profiles
description: AWS プロファイル一覧の表示
user-invocable: false
---

# AWS プロファイル一覧の表示

## ワークフロー

### ステップ 1: プロファイル一覧取得

以下のスクリプトを実行して、AWS プロファイル情報を取得する:

```bash
~/dotfiles/home-manager/programs/agent/scripts/parse-aws-config.ts
```

### ステップ 2: 一覧表示

JSON 出力の `profiles` 配列からプロファイル一覧をユーザーに表示する。

各プロファイルについて以下の情報を含める:
- プロファイル名
- 認証方式（`isSso` が true なら IAM Identity Center、false なら従来の aws-vault 経路）
- `mfa_serial` の設定有無（`requiresMfa`）。SSO ログイン時の MFA 要否はこの値から判定できない。
