# Mock Workload Identity Provider

![Workload Authorization Grant](assets/wag.png)

## Overview

This is a mock implementation of a **Workload Identity Provider**, primarily
intended for testing the **Workload Authorization Grant** (**WAG**).

The main tasks of this implementation are as follows:

1. Providing endpoints that publish Workload Identity Provider metadata.
2. Providing an endpoint that publishes the Workload Identity Provider's JWK Set document.
3. Providing an endpoint for generating assertions that conform to the WAG specification.

## Build and Run

```shell
docker compose build
docker compose up
```

By default, the server listens for requests on port `10080`.

You can change the port number using the `WORKLOAD_IDP_PORT` environment variable.
When running via Docker Compose, you can change the host-side port number using
the `WORKLOAD_IDP_HOST_PORT` environment variable.

## Endpoints

### Metadata Endpoint

Workload Identity Provider metadata is published at the following three endpoints.
All three return the exact same content:

1. `/.well-known/workload-identity-provider{path}`
2. `/.well-known/oauth-authorization-server{path}`
3. `{path}/.well-known/openid-configuration`

Note: The `/.well-known/workload-identity-provider` path is a well-known path
we proposed in [Issue 39][ISSUE_39], and is not included in the WAG specification
as of December 20, 2026.

The `{path}` portion in the paths above is replaced with the path component of
the Workload Identity Provider's issuer identifier, if present. If the issuer
identifier does not contain a path component, `{path}` becomes empty.

The Workload Identity Provider's issuer identifier can be specified via the
`WORKLOAD_IDP_IDENTIFIER` environment variable. If this environment variable
is not set or its value is an empty string, `http://host.docker.internal:10080`
is used as the default issuer identifier.

The metadata content is concise; in the current implementation, it only contains
`issuer` and `jwks_uri`. Below is an example of the published metadata:

```json
{
  "issuer": "http://host.docker.internal:10080",
  "jwks_uri": "http://host.docker.internal:10080/jwks"
}
```

The values of `issuer` and `jwks_uri` change accordingly based on the value of
the `WORKLOAD_IDP_IDENTIFIER` environment variable. Below is an example of
running the server with `WORKLOAD_IDP_IDENTIFIER` specified.

Start with the `WORKLOAD_IDP_IDENTIFIER` environment variable specified:

```shell
WORKLOAD_IDP_IDENTIFIER=https://workload-idp.example.com docker compose up
```

Access the metadata endpoint:

```shell
curl http://localhost:10080/.well-known/workload-identity-provider
```

Response from the metadata endpoint:

```json
{
  "issuer": "https://workload-idp.example.com",
  "jwks_uri": "https://workload-idp.example.com/jwks"
}
```

### JWK Set Document Endpoint

The JWK Set document is published at `/jwks`. Below is an example of
a JWK Set document:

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

This mock implementation reads a private key in JWK format from the file
specified by the `WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE` environment
variable and uses that key to sign assertions. The JWK Set document returned
by `/jwks` contains the public key corresponding to that signing key.

If the `WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE` environment variable is not
set or its value is an empty string, `/run/secrets/assertion-signing-key.jwk`
is used as the default file containing the private key. Note that due to the
`secrets` configuration in `compose.yaml`, the local
`keys/assertion-signing-key.jwk` file is mapped to
`/run/secrets/assertion-signing-key.jwk`.

### Assertion Endpoint

This mock implementation provides an `/assertion` endpoint for generating
arbitrary assertions that conform to the WAG specification. Of course, this
endpoint is not part of the WAG specification itself.

The simplest way to use this endpoint is to send an HTTP `GET` request without
any parameters:

```shell
curl http://localhost:10080/assertion
```

The response message body contains an assertion (JWT) conforming to the WAG
specification. Below is an example of an assertion:

```
eyJ0eXAiOiJvYXV0aC13YWcrand0IiwiYWxnIjoiRVMzODQiLCJraWQiOiJxelBmMW5RbUlualJodDNweTlFajdlMTlxS05RQjlSdFU4REczMWpwOWQ0In0.eyJpc3MiOiJodHRwOi8vaG9zdC5kb2NrZXIuaW50ZXJuYWw6MTAwODAiLCJzdWIiOiJhZ2VudDpBTEJWNktaQiIsImF1ZCI6Imh0dHBzOi8vdHJpYWwuYXV0aGxldGUubmV0IiwiaWF0IjoxNzk3NzM2MjIyLCJleHAiOjE3OTc3Mzk4MjIsImp0aSI6InBiRkltT2c1M200VkpBZzIifQ.KSHqKV_YHKqwSaIM_oxYYvkz6YLRUS6qRd5wc8_gRN0QRwQresFr-kkBQX2D_m4q0o1PwM6uWXW5ohQsP8fUpp0ShQzsAale9MYqv_O-2ofZdtmNbXNucAWoWAfAcnYZ
```

Base64url-decoding the header and payload parts of this assertion yields the
following JSON:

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

The value of the `typ` header parameter is `oauth-wag+jwt`, indicating that this
is an assertion for the WAG flow.

#### Customizing the Payload

The value of the `iss` claim is the issuer identifier of the Workload Identity
Provider, either the value specified via the `WORKLOAD_IDP_IDENTIFIER` environment
variable when starting the mock Workload Identity Provider, or the default value
`http://host.docker.internal:10080`.

A convenient feature of this assertion endpoint is that you can change the value
of the `iss` claim by specifying the `iss` query parameter. For example, calling:

```shell
curl http://localhost:10080/assertion?iss=http://my-workload-idp
```

generates an assertion like:

```
eyJ0eXAiOiJvYXV0aC13YWcrand0IiwiYWxnIjoiRVMzODQiLCJraWQiOiJxelBmMW5RbUlualJodDNweTlFajdlMTlxS05RQjlSdFU4REczMWpwOWQ0In0.eyJpc3MiOiJodHRwOi8vbXktd29ya2xvYWQtaWRwIiwic3ViIjoiYWdlbnQ6cEE4dWVqQnAiLCJhdWQiOiJodHRwczovL3RyaWFsLmF1dGhsZXRlLm5ldCIsImlhdCI6MTc5NzczNjc5MywiZXhwIjoxNzk3NzQwMzkzLCJqdGkiOiJOVHdHcE5PczRPY2FmaVJ4In0.8vMm9quEwaAa9zxyBNwqPCS_NTc-wI6RTv_f3I3xko45RX5hHHyETP-MFKjI3WJfhc8I6ERGfptX9Hyz5opZ_N9KgRH3reJD3wQwT57XTHbQRiSsVaecsz_mx7ZTxvTX
```

Decoding its payload yields:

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

The same result can also be achieved by sending an HTTP POST request with a
JSON body containing the `iss` property:

```shell
curl http://localhost:10080/assertion --json '{
  "iss": "http://my-workload-idp"
}'
```

Similarly, the values of other claims can be customized using query parameters
or JSON properties in the request body. The table below explains how each claim
value can be customized:


| Claim | Description |
|:--|:--|
| `iss` | Represents the issuer identifier of the Workload Identity Provider. Its value is either the value specified by the `WORKLOAD_IDP_IDENTIFIER` environment variable or `http://host.docker.internal:10080`. It can be overridden via the `iss` query parameter or the `iss` JSON property. |
| `sub` | Represents the identifier of the Workload (AI Agent). Its value is the prefix `agent:` followed by 8 random alphanumeric characters (changing on every call to the assertion endpoint). It can be overridden via the `sub` query parameter or the `sub` JSON property. Additionally, if the `WORKLOAD_IDP_DEFAULT_AGENT` environment variable is set, its value is used unless overridden by a query parameter or JSON property. |
| `aud` | Represents the issuer identifier of the target authorization server. Its value is either the value specified by the `WORKLOAD_IDP_DEFAULT_AUTHORIZATION_SERVER` environment variable or `https://trial.authlete.net`. It can be overridden via the `aud` query parameter or the `aud` JSON property. |
| `iat` | Represents the issuance time of the assertion. It defaults to the current time when the assertion endpoint is called, and can be overridden via the `iat` query parameter or the `iat` JSON property. |
| `exp` | Represents the expiration time of the assertion. It is automatically calculated by adding the validity duration (in seconds) to the `iat` claim value. The duration can be specified via the `WORKLOAD_IDP_DEFAULT_ASSERTION_DURATION` environment variable, the `duration` query parameter, or the `duration` JSON property; if none are specified, it defaults to 3600 seconds. You can also specify the `exp` claim value directly via the `exp` query parameter or the `exp` JSON property. |
| `jti` | Represents the JWT ID. Its value is a 16-character random alphanumeric string. It can be overridden via the `jti` query parameter or the `jti` JSON property. |
| `scope` | Represents the scope to be associated with the issued access token. Because this is an optional claim, it has no default value. It can be specified via the `scope` query parameter or the `scope` JSON property. |
| `nickname` | Represents the nickname of the Workload. Because this is an optional claim, it has no default value. It can be specified via the `nickname` query parameter or the `nickname` JSON property. |
| `roles` | Represents the roles to be associated with the issued access token. This claim was proposed by us in [Issue 43][ISSUE_43], and is not included in the WAG specification as of December 20, 2026. Because this is an optional claim, it has no default value. It can be specified via the `roles` query parameter or the `roles` JSON property (as a JSON array). When specified via a query parameter, the value is split by whitespace into an array of strings. |
| `groups` | Represents the groups to be associated with the issued access token. This claim was proposed by us in [Issue 43][ISSUE_43], and is not included in the WAG specification as of December 20, 2026. Because this is an optional claim, it has no default value. It can be specified via the `groups` query parameter or the `groups` JSON property (as a JSON array). When specified via a query parameter, the value is split by whitespace into an array of strings. |
| `entitlements` | Represents the entitlements to be associated with the issued access token. This claim was proposed by us in [Issue 43][ISSUE_43], and is not included in the WAG specification as of December 20, 2026. Because this is an optional claim, it has no default value. It can be specified via the `entitlements` query parameter or the `entitlements` JSON property (as a JSON array). When specified via a query parameter, the value is split by whitespace into an array of strings. |
| Others | Any other claims included in the JSON passed to the assertion endpoint are embedded directly into the assertion's payload. |

## Authlete

[Authlete][AUTHLETE], an implementation of an authorization server and OpenID
provider, supports the Workload Authorization Grant (WAG) specification starting
from version 3.0.41.

### Service Properties

The following WAG-related Service properties have been newly introduced:

| Property | Type | Description |
|:--|:--|:--|
| `wagSupported` | boolean | Whether to enable WAG support. |
| `wagResourceOptional` | boolean | Whether to allow omitting the `resource` request parameter in a WAG token request. |
| `workloadIdentityProviders` | array | A list of trusted Workload Identity Providers. |

Each element in the `workloadIdentityProviders` list has the structure
represented by the [WorkloadIdentityProvider class][WIP_CLASS] and includes
the following properties:

| Property | Type | Necessity | Description |
|:--|:--|:--|:--|
| `identifier` | string | Required | The issuer identifier of the Workload Identity Provider. |
| `tenantClaimName` | string | Optional | The name of the claim used to distinguish between multiple Workload Identity Providers when they share the same issuer identifier (e.g., `tenant`). When this property is set, assertions issued by the corresponding Workload Identity Provider must contain the specified claim. |

Note that when supporting WAG, the `jwtGrantByIdentifiableClientsOnly` property
must be set to `false`. Because token requests in the WAG flow do not contain
any information identifying an OAuth client, WAG token requests will be
rejected if this property is set to `true`.

### Representation of Workload Information

As of December 20, 2026, the WAG specification does not define how information
about the Workload associated with an access token issued via the WAG flow
should be represented in introspection responses or JWT access token payloads.

In a [comment on Issue 38][ISSUE_38_COMMENT], we proposed introducing a
top-level `workload` property with the following sub-properties to represent
Workload information:

| Sub-property | Description |
|:--|:--|
| `provider` | The issuer identifier of the Workload Identity Provider. This corresponds to the `iss` claim in the WAG assertion. This property is mandatory. |
| `tenant` | The tenant identifier. If the Workload Identity Provider registration specifies a claim name to distinguish providers sharing the same issuer identifier, this property is mandatory; otherwise, it is `null` or omitted. This corresponds to the value of the named claim (e.g., `tenant`) in the WAG assertion. |
| `identifier` | The workload identifier (also known as the agent identifier). This corresponds to the `sub` claim in the WAG assertion. This property is mandatory. |
| `nickname` | The human-readable nickname of the workload. This corresponds to the `nickname` claim in the WAG assertion. This property is optional. |

Example representation:

```json
"workload": {
  "provider": "https://acme.agents.platform.example",
  "tenant": null,
  "identifier": "agent/7f3d9as3",
  "nickname": "Database Migration helper"
}
```

Introspection responses and JWT access tokens generated by Authlete support
this `workload` representation.

However, please note that the implementation may change depending on the
outcome of ongoing specification discussions.

### Token Endpoint Implementation

When the assertion presented in a JWT authorization grant flow
(<code>grant_type<wbr>=<wbr>urn:<wbr>ietf:<wbr>params:<wbr>oauth:<wbr>grant-type:<wbr>jwt-bearer</code>)
is a WAG assertion (`"typ":"oauth-wag+jwt"`), the response from Authlete's
`/api/{service-id}/auth/token` API (when WAG is supported) includes
`"wagUsed":"true"`.

In this case (assuming no error has occurred), Authlete has already handled
signature verification of the WAG assertion and access token issuance, and
the `responseContent` parameter in the API response is appropriately populated.
Therefore, you can build the token response directly using that `responseContent`.

Below is an example excerpted from the
[TokenRequestHandler class][TOKEN_REQUEST_HANDLER_CLASS] in the
[authlete-java-jaxrs library][AUTHLETE_JAVA_JAXRS], showing how to branch
processing based on the value of the `wagUsed` response parameter:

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

### Contact

[Contact Us][CONTACT] -&gt; https://www.authlete.com/contact

<!-- LINKS -->

[AUTHLETE]: https://www.authlete.com/
[AUTHLETE_JAVA_JAXRS]: https://github.com/authlete/authlete-java-jaxrs
[CONTACT]: https://www.authlete.com/contact
[ISSUE_38_COMMENT]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/38#issuecomment-7716691994
[ISSUE_39]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/39
[ISSUE_43]: https://github.com/pcarleton/draft-carleton-workload-authz-grant/issues/43
[TOKEN_REQUEST_HANDLER_CLASS]: https://github.com/authlete/authlete-java-jaxrs/blob/master/src/main/java/com/authlete/jaxrs/TokenRequestHandler.java
[WIP_CLASS]: https://authlete.github.io/authlete-java-common/com/authlete/common/dto/WorkloadIdentityProvider.html
