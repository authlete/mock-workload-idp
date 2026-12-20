# Workload Identity Provider モック実装

![Workload Authorization Grant](assets/wag.png)

## 概要

これは、**Workload Authorization Grant** (**WAG**) のテストで使用することを主な用途とする
**Workload Identity Provider** のモック実装です。

この実装の主要なタスクは次の通りです。

1. Workload Identity Provider のメタデータを公開するエンドポイントの提供
2. Workload Identity Provider の JWK Set ドキュメントを公開するエンドポイントの提供
3. WAG 仕様に準拠するアサーションを生成するためのエンドポイントの提供

## ビルドと実行

```shell
docker compose build
docker compose up
```

デフォルトでは `10080` 番ポートでリクエストを待ち受けます。

環境変数 `WORKLOAD_IDP_PORT` でポート番号を変更できます。Docker Compose
で起動する場合のホスト側のポート番号は環境変数 `WORKLOAD_IDP_HOST_PORT` で変更できます。

## エンドポイント

### メタデータエンドポイント

Workload Identity Provider のメタデータは次の 3 つのエンドポイントで公開されます。内容はいずれも同じです。

1. `/.well-known/workload-identity-provider{path}`
2. `/.well-known/oauth-authorization-server{path}`
3. `{path}/.well-known/openid-configuration`

注: `/.well-known/workload-identity-provider` というパスは [Issue 39][ISSUE_39]
で我々が提案している well-known パスであり、2026 年 12 月 20 日時点の WAG 仕様には含まれていません。

パス中の `{path}` の部分は、Workload Identity Provider の発行者識別子 (issuer identifier)
がパスコンポーネントを含む場合、その値で置き換えられます。パスコンポーネントを含まない場合は
`{path}` 部分は空になります。

Workload Identity Provider の発行者識別子は環境変数 `WORKLOAD_IDP_IDENTIFIER`
で指定できます。この環境変数が設定されていない、またはその値が空文字列の場合、デフォルト値として
`http://host.docker.internal:10080` が発行者識別子として用いられます。

メタデータの内容は短く、現実装では `issuer` と `jwks_uri` しか含んでいません。
下記は公開されるメタデータの例です。

```json
{
  "issuer": "http://host.docker.internal:10080",
  "jwks_uri": "http://host.docker.internal:10080/jwks"
}
```

環境変数 `WORKLOAD_IDP_IDENTIFIER` の値に従って、`issuer` と `jwks_uri`
の値は適宜変更されます。以下は環境変数 `WORKLOAD_IDP_IDENTIFIER`
を指定する場合の実行例です。

環境変数 `WORKLOAD_IDP_IDENTIFIER` を指定して起動:

```shell
WORKLOAD_IDP_IDENTIFIER=https://workload-idp.example.com docker compose up
```

メタデータエンドポイントにアクセス:

```shell
curl http://localhost:10080/.well-known/workload-identity-provider
```

メタデータエンドポイントからのレスポンス:

```json
{
  "issuer": "https://workload-idp.example.com",
  "jwks_uri": "https://workload-idp.example.com/jwks"
}
```

### JWK Set ドキュメントエンドポイント

JWK Set ドキュメントは `/jwks` で公開されます。下記は JWK Set ドキュメントの例です。

```json
{
  "keys": [
    {
      "kty": "EC",
      "alg": "ES384",
      "kid": "qzPf1nQmInjRht3py9Ej7e19qKNQB9RtU8DG31jp9d4",
      "crv": "P-384",
      "x": "cnpnxKqwn1BdN9vPXo6T8Ji9prTFnmQCo6_zD8cqpOhcV8_16qJskHArTiuPJcq3",
      "y": "cWACyMXR652sbD1-oJrgiLT9KkR23CzDCBjIV7GSt_d_AMGbiHsPNvcA5mdNPXco"
    }
  ]
}
```

このモック実装は、環境変数 `WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE` で指定されるファイルから
JWK 形式の秘密鍵を読み込み、その鍵をアサーションの署名鍵として用います。`/jwks` が返す JWK Set
ドキュメントには、その署名鍵に対応する公開鍵が含まれます。

環境変数 `WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE`
が設定されていない、またはその値が空文字列である場合、デフォルト値として
`/run/secrets/assertion-signing-key.jwk` が秘密鍵を含むファイルとして用いられます。
なお、`compose.yaml` 内の `secrets` 設定により、`keys/assertion-signing-key.jwk` ファイルが
`/run/secrets/assertion-signing-key.jwk` にマッピングされている点に留意してください。

### アサーションエンドポイント

このモック実装は、WAG 仕様に準拠する任意のアサーションを生成するためのエンドポイント、`/assertion`
を提供します。もちろんこのエンドポイントは WAG 仕様の一部ではありません。

このエンドポイントの最も簡単な利用方法は、何もパラメータを付けずに HTTP GET メソッドを投げる方法です。

```shell
curl http://localhost:10080/assertion
```

レスポンスのメッセージボディには WAG 仕様に準拠するアサーション (JWT) が含まれています。
次のものはアサーションの例です。

```
eyJ0eXAiOiJvYXV0aC13YWcrand0IiwiYWxnIjoiRVMzODQiLCJraWQiOiJxelBmMW5RbUlualJodDNweTlFajdlMTlxS05RQjlSdFU4REczMWpwOWQ0In0.eyJpc3MiOiJodHRwOi8vaG9zdC5kb2NrZXIuaW50ZXJuYWw6MTAwODAiLCJzdWIiOiJhZ2VudDpBTEJWNktaQiIsImF1ZCI6Imh0dHBzOi8vdHJpYWwuYXV0aGxldGUubmV0IiwiaWF0IjoxNzk3NzM2MjIyLCJleHAiOjE3OTc3Mzk4MjIsImp0aSI6InBiRkltT2c1M200VkpBZzIifQ.KSHqKV_YHKqwSaIM_oxYYvkz6YLRUS6qRd5wc8_gRN0QRwQresFr-kkBQX2D_m4q0o1PwM6uWXW5ohQsP8fUpp0ShQzsAale9MYqv_O-2ofZdtmNbXNucAWoWAfAcnYZ
```

このアサーションのヘッダ部とペイロード部を base64url でデコードすると、次の JSON が得られます。

```json
{
  "typ": "oauth-wag+jwt",
  "alg": "ES384",
  "kid": "qzPf1nQmInjRht3py9Ej7e19qKNQB9RtU8DG31jp9d4"
}
{
  "iss": "http://host.docker.internal:10080",
  "sub": "agent:ALBV6KZB",
  "aud": "https://trial.authlete.net",
  "iat": 1797736222,
  "exp": 1797739822,
  "jti": "pbFImOg53m4VJAg2"
}
```

`typ` ヘッダパラメータの値は `oauth-wag+jwt` になっており、これは WAG
フロー用のアサーションであることを示しています。

#### ペイロードのカスタマイズ

`iss` クレームの値は Workload Identity Provider の発行者識別子です。Workload Identity
Provider のモック実装を起動したときに指定した環境変数 `WORKLOAD_IDP_IDENTIFIER`
の値、もしくはデフォルト値の `http://host.docker.internal:10080` となっています。

このアサーションエンドポイントの良いところは、`iss` クエリーパラメータを指定すると、`iss`
クレームの値を変更できることです。例えば、次のように呼び出すと、

```shell
curl http://localhost:10080/assertion?iss=http://my-workload-idp
```

次のようなアサーションが生成され、

```
eyJ0eXAiOiJvYXV0aC13YWcrand0IiwiYWxnIjoiRVMzODQiLCJraWQiOiJxelBmMW5RbUlualJodDNweTlFajdlMTlxS05RQjlSdFU4REczMWpwOWQ0In0.eyJpc3MiOiJodHRwOi8vbXktd29ya2xvYWQtaWRwIiwic3ViIjoiYWdlbnQ6cEE4dWVqQnAiLCJhdWQiOiJodHRwczovL3RyaWFsLmF1dGhsZXRlLm5ldCIsImlhdCI6MTc5NzczNjc5MywiZXhwIjoxNzk3NzQwMzkzLCJqdGkiOiJOVHdHcE5PczRPY2FmaVJ4In0.8vMm9quEwaAa9zxyBNwqPCS_NTc-wI6RTv_f3I3xko45RX5hHHyETP-MFKjI3WJfhc8I6ERGfptX9Hyz5opZ_N9KgRH3reJD3wQwT57XTHbQRiSsVaecsz_mx7ZTxvTX
```

ペイロード部のデコード結果は次のようになります。

```json
{
  "iss": "http://my-workload-idp",
  "sub": "agent:pA8uejBp",
  "aud": "https://trial.authlete.net",
  "iat": 1797736793,
  "exp": 1797740393,
  "jti": "NTwGpNOs4OcafiRx"
}
```

同じことを、`iss` プロパティを含む JSON を HTTP POST メソッドで投げつけることでも実現できます。

```shell
curl http://localhost:10080/assertion --json '{
  "iss": "http://my-workload-idp"
}'
```

同様にして、他のクレームについても、クエリーパラメータやリクエストボディ内の JSON
プロパティで値を変更することができます。下表はクレーム値の変更方法の説明です。

| クレーム | 説明 |
|:-:|:--|
| `iss` | このクレームは Workload Identity Provider の発行者識別子を表します。その値は、環境変数 `WORKLOAD_IDP_IDENTIFIER` で指定された値か `http://host.docker.internal:10080` です。クエリーパラメータ `iss` または JSON プロパティ `iss` で値を上書きできます。 |
| `sub` | このクレームは Workload (AI Agent) の識別子を表します。その値は、接頭辞 `agent:` の後にランダムな 8 桁の英数字が続く文字列です (アサーションエンドポイントを呼ぶたびに値が変わります)。クエリーパラメータ `sub` または JSON プロパティ `sub` で値を上書きできます。また、環境変数 `WORKLOAD_IDP_DEFAULT_AGENT` が設定されている場合、クエリーパラメータや JSON プロパティで上書きされない限り、その環境変数の値が用いられます。 |
| `aud` | このクレームは対象となる認可サーバの発行者識別子を表します。その値は、環境変数 `WORKLOAD_IDP_DEFAULT_AUTHORIZATION_SERVER` で指定された値か `https://trial.authlete.net` です。クエリーパラメータ `aud` または JSON プロパティ `aud` で値を上書きできます。 |
| `iat` | このクレームはアサーションの発行時刻を表します。アサーションエンドポイントを呼び出したときの現在時刻が値として設定されますが、クエリーパラメータ `iat` や JSON プロパティ `iat` で上書きできます。 |
| `exp` | このクレームはアサーションの有効期間終了時刻を表します。`iat` クレームの値に有効期間秒数を加えた値が自動的に設定されます。有効期間秒数は、環境変数 `WORKLOAD_IDP_DEFAULT_ASSERTION_DURATION` や、クエリーパラメータ `duration` や JSON プロパティ `duration` で指定できます。これらが指定されていない場合はデフォルト値の 3600 秒となります。なお、クエリーパラメータ `exp` や JSON プロパティ `exp` により、直接的に `exp` クレームの値を指定することもできます。 |
| `jti` | このクレームは JWT ID を表します。その値は、16 桁のランダムな英数字です。クエリーパラメータ `jti` や JSON プロパティ `jti` で上書きできます。 |
| `scope` | このクレームは発行されるアクセストークンに紐付けるスコープを表します。任意クレームのため、デフォルト値はありません。クエリーパラメータ `scope` や JSON プロパティ `scope` で値を指定できます。 |
| `nickname` | このクレームは Workload のニックネームを表します。任意クレームのため、デフォルト値はありません。クエリーパラメータ `nickname` や JSON プロパティ `nickname` で上書きできます。 |
| `roles` | このクレームは発行されるアクセストークンに紐付けるロール群を表します。このクレームは [Issue 43][ISSUE_43] で我々が提案しているクレームであり、2026 年 12 月 20 日時点での WAG 仕様には含まれていません。任意クレームのため、デフォルト値はありません。クエリーパラメータ `roles` や JSON プロパティ `roles` (JSON 配列) で上書きできます。クエリーパラメータで指定された場合、その値はスペースで分割され、文字列の配列として扱われます。 |
| `groups` | このクレームは発行されるアクセストークンに紐付けるグループ群を表します。このクレームは [Issue 43][ISSUE_43] で我々が提案しているクレームであり、2026 年 12 月 20 日時点での WAG 仕様には含まれていません。任意クレームのため、デフォルト値はありません。クエリーパラメータ `groups` や JSON プロパティ `groups` (JSON 配列) で上書きできます。クエリーパラメータで指定された場合、その値はスペースで分割され、文字列の配列として扱われます。 |
| `entitlements` | このクレームは発行されるアクセストークンに紐付ける資格群を表します。このクレームは [Issue 43][ISSUE_43] で我々が提案しているクレームであり、2026 年 12 月 20 日時点での WAG 仕様には含まれていません。任意クレームのため、デフォルト値はありません。クエリーパラメータ `entitlements` や JSON プロパティ `entitlements` (JSON 配列) で上書きできます。クエリーパラメータで指定された場合、その値はスペースで分割され、文字列の配列として扱われます。 |
| その他 | アサーションエンドポイントに渡された JSON に含まれるその他のクレーム群は、そのままアサーションのペイロード部に埋め込まれます。 |

## Authlete

認可サーバと OpenID プロバイダの実装である [Authlete][AUTHLETE] は、バージョン 3.0.41 以降で
Workload Authorization Grant (WAG) 仕様をサポートします。

### Service プロパティ

WAG 関連の Service プロパティとして、次のものが新設されました。

| プロパティ | 型 | 説明 |
|:--|:--|:--|
| `wagSupported` | boolean | WAG サポートを有効化するかどうか |
| `wagResourceOptional` | boolean | WAG のトークンリクエストで `resource` リクエストパラメータの省略を許すかどうか |
| `workloadIdentityProviders` | array | 信頼する Workload Identity Provider のリスト |

`workloadIdentityProviders` リスト内の各要素は
[WorkloadIdentityProvider クラス][WIP_CLASS]が表す構造を持っており、次のプロパティ群を含んでいます。

| プロパティ | 型 | 要否 | 説明 |
|:--|:--|:-:|:--|
| `identifier` | string | 必須 | Workload Identity Provider の発行者識別子 |
| `tenantClaimName` | string | 任意 | 複数の Workload Identity Provider が同じ発行者識別子を共有する場合において、それぞれを区別するために用いるクレームの名前 (例: `tenant`)。このプロパティが設定されている場合、当該 Workload Identity Provider が発行するアサーションには、指定されたクレームが含まれていなければなりません。 |

WAG をサポートする場合、`jwtGrantByIdentifiableClientsOnly` プロパティの値を `false`
に設定しておく必要があることに注意してください。WAG フローのトークンリクエストは、OAuth
クライアントを特定する情報を何も含まないので、このプロパティが `true` になっていると WAG
フローのトークンリクエストは拒絶されてしまいます。

### Workload 情報の表現

2026 年 12 月 20 日時点の WAG 仕様では、WAG フローで発行されたアクセストークンに関連付けられた
Workload に関する情報を、イントロスペクションレスポンスや JWT
アクセストークンのペイロード内で表現する方法が定義されていません。

我々は [Issue 38 のコメント][ISSUE_38_COMMENT]で、Workload
情報を表現するため、次のサブプロパティを持つ `workload`
というトップレベルプロパティを導入することを提案しています。

| サブプロパティ | 要否 | 説明 |
|:--|:--|:--|
| `provider` | 必須 | Workload Identity Provider の発行者識別子。値は WAG アサーションの `iss` クレームの値。 |
| `tenant` | 任意 | テナント識別子。Workload Identity Provider 登録時に、同じ発行者識別子を共有する Workload Identity Provider 群を識別するためのクレームを指定した場合、このプロパティは必須。そうでなければ省略または `null`。値は WAG アサーションの当該クレームの値。 |
| `identifier` | 必須 | Workload 識別子 (Agent 識別子)。値は WAG アサーションの `sub` クレームの値。 |
| `nickname` | 任意 | Workload のニックネーム。WAG アサーションの `nickname` クレームの値。 |

表現例:

```json
"workload": {
  "provider": "https://acme.agents.platform.example",
  "tenant": null,
  "identifier": "agent/7f3d9as3",
  "nickname": "Database Migration helper"
}
```

Authlete が生成するイントロスペクションレスポンスや JWT アクセストークンでは、この
`workload` 表現がサポートされます。

ただし、今後の仕様策定議論の内容によっては、実装が変更になる可能性がある点には留意してください。

### トークンエンドポイントの実装

JWT 認可グラントフロー
(<code>grant_type<wbr>=<wbr>urn:<wbr>ietf:<wbr>params:<wbr>oauth:<wbr>grant-type:<wbr>jwt-bearer</code>)
で提示されたアサーションが WAG アサーションの場合 (`"typ":"oauth-wag+jwt"`)、WAG をサポートする
Authlete の `/api/{service-id}/auth/token` API のレスポンスには `"wagUsed":"true"` が含まれます。

この場合 (かつエラーが発生していなければ)、WAG アサーションの署名検証やアクセストークン発行処理は
Authlete 側で済んでおり、API レスポンス内の `responseContent` パラメータも適切に設定されています。
そのため、その `responseContent` を用いてトークンレスポンスを構築することができます。

下記は、[authlete-java-jaxrs ライブラリ][AUTHLETE_JAVA_JAXRS]の
[TokenRequestHandler クラス][TOKEN_REQUEST_HANDLER_CLASS]から抜粋した、`wagUsed`
レスポンスパラメータの値に基づいて処理分岐するコードの例です。

```java
    case JWT_BEARER:
        // Workload Authorization Grant (WAG)
        if (response.isWagUsed())
        {
            // 200 OK
            return ResponseUtil.ok(content, headers);
        }

        // Process the token request which uses the grant type
        // urn:ietf:params:oauth:grant-type:jwt-bearer (RFC 7523).
        return handleJwtBearer(response, headers);
```

### お問い合わせ

[お問い合わせ][CONTACT] → https://www.authlete.com/ja/contact

<!-- LINKS -->

[AUTHLETE]: https://www.authlete.com/ja/
[AUTHLETE_JAVA_JAXRS]: https://github.com/authlete/authlete-java-jaxrs
[CONTACT]: https://www.authlete.com/ja/contact
[ISSUE_38_COMMENT]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/38#issuecomment-7716691994
[ISSUE_39]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/39
[ISSUE_43]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/43
[TOKEN_REQUEST_HANDLER_CLASS]: https://github.com/authlete/authlete-java-jaxrs/blob/master/src/main/java/com/authlete/jaxrs/TokenRequestHandler.java
[WIP_CLASS]: https://authlete.github.io/authlete-java-common/com/authlete/common/dto/WorkloadIdentityProvider.html
