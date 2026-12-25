---
name: aws-vault-exec
description: AWS の認証確認。SSO プロファイルは AWS CLI、その他は aws-vault を使用する。
argument-hint: "<profile>"
---

# AWS の認証確認

```bash
~/dotfiles/home-manager/programs/agent/scripts/parse-aws-config.ts
```

`$ARGUMENTS` のプロファイルを選ぶ。未指定で候補が 1 件ならそれを使い、複数ならユーザーに選択してもらう。以下の `<profile>` は選んだプロファイル名に置き換える。認証に失敗しても他のプロファイルや認証方式には切り替えない。

## IAM Identity Center（`isSso: true`）

```bash
aws --profile <profile> sts get-caller-identity --query '{Account:Account,Arn:Arn}' --output table
```

- 成功したら以降も `aws --profile <profile> ...` を使う。aws-vault は不要。
- SSO が未ログインまたは期限切れなら、ユーザーに別のターミナルで `aws-login <profile>` を実行するよう案内する。`private` の場合は `aws-login` だけでよい。iPhone の Safari で承認後、同じコマンドで接続を再確認する。
- それ以外のエラーでは原因を報告する。アクセス拒否をログイン切れとみなさない。

## その他のプロファイル（`isSso: false`）

```bash
aws-vault exec <profile> -- aws sts get-caller-identity --query '{Account:Account,Arn:Arn}' --output table
```

以降の AWS 操作にも毎回 `aws-vault exec <profile> -- aws ...` を使う。対話認証が必要なら本人がターミナルで実行する。

いずれの方式でも、デバイスコード、MFA、トークンをチャットに貼らせない。接続先の確認に必要な情報だけを報告する。
