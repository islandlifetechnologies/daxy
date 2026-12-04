# Expressions

**Table of Contents**

<!-- START doctoc -->

- [Overview](#overview)
- [Where Expressions Are Used](#where-expressions-are-used)
  - [1. Interceptor Conditions](#1-interceptor-conditions)
  - [2. Interceptor Transient Variables](#2-interceptor-transient-variables)
  - [3. GUI Expression Evaluator](#3-gui-expression-evaluator)
- [Context Options](#context-options)
  - [`requestBody` and `responseBody`](#requestbody-and-responsebody)
  - [Other Request, Response, and Variable Context Keys](#other-request-response-and-variable-context-keys)
  - [Condition-Only Context Key](#condition-only-context-key)
  - [Built-In Helpers (`DefaultTemplateContext`)](#built-in-helpers-defaulttemplatecontext)
- [Examples](#examples)
  - [Inspecting `requestBody` in a Condition](#inspecting-requestbody-in-a-condition)
  - [Capturing `responseBody` Fields into Transient Variables](#capturing-responsebody-fields-into-transient-variables)
  - [Checking Response Status with `value`](#checking-response-status-with-value)
  - [Using `vars` and Built-In Helpers](#using-vars-and-built-in-helpers)
- [Extending the Template Context](#extending-the-template-context)

<!-- END doctoc -->

---

## Overview

`daxy_server` uses the [`template_expressions`](https://pub.dev/packages/template_expressions) package (`Template(expression).evaluate(context: ...)`) to evaluate `${...}` expressions against the current request, response, variables, and helper functions.

Expressions are evaluated by `daxy_server` using a context map built by `InterceptorContext.asContext()` layered on top of the server's `TemplateContext` (by default, `DefaultTemplateContext`).

---

## Where Expressions Are Used

### 1. Interceptor Conditions

Each `InterceptorCondition` has two fields: `contextPath` and `criteria`.

1. **`contextPath`** is evaluated as a template expression against `InterceptorContext.asContext()`.
   - If `contextPath` does not start with `${`, Daxy automatically wraps it as `${<contextPath>}`. For example, `method` is evaluated as `${method}`, and `response['status']` is evaluated as `${response['status']}`.
   - If `contextPath` evaluates to `null`, the condition does not match (`false`).
2. **`criteria`** is evaluated against the resolved `contextPath` value:
   - **Template expression (`${...}`)**: If `criteria` starts with `${`, Daxy first attempts `json.decode` on the resolved value (so a JSON-encoded string becomes a decoded `Map`, `List`, or primitive). It then evaluates `criteria` with the decoded value exposed as `value` alongside all other context keys. The condition matches if the result is `true` or `'true'` (case-insensitive).
   - **Regular expression**: Otherwise, `criteria` is compiled as a `RegExp` and tested with `RegExp(criteria).hasMatch(value)`.

### 2. Interceptor Transient Variables

When a matched interceptor defines entries in `variables`, `daxy_server` evaluates each entry's value with `Template(entry.value).evaluate(context: ...)` against `InterceptorContext.asContext()` (with both `request` and `response` available). The evaluated values are stored in `VariableRepository.transient` and become available to subsequent requests under `vars`.

### 3. GUI Expression Evaluator

The Daxy GUI's expression evaluator invokes the `evaluateExpression` JSON-RPC method on `DaxyGui`, which evaluates the expression with `Template(expression).evaluate(context: ...)` against the same `InterceptorContext.asContext()` map for the selected captured request (and optional response).

---

## Context Options

### `requestBody` and `responseBody`

Because HTTP request and response payloads in `request['body']` and `response['body']` are typically stored as raw JSON strings, `InterceptorContext.asContext()` provides pre-decoded convenience keys:

| Key            | Source                     | Value when valid JSON                       | Value when absent, non-JSON, or unavailable |
| -------------- | -------------------------- | ------------------------------------------- | ------------------------------------------- |
| `requestBody`  | `request.asJson('body')`   | Decoded `Map`, `List`, or JSON primitive    | `null`                                      |
| `responseBody` | `response?.asJson('body')` | Decoded `Map`, `List`, or JSON primitive    | `null`                                      |

How `asJson('body')` behaves:
- If `context['body']` is already a `Map` or `List`, it is returned directly.
- If `context['body']` is a non-null string, Daxy decodes it with `json.decode`.
- If `'body'` is missing, `null`, or fails to parse as JSON, it returns `null` without aborting evaluation.
- During `on: request` condition evaluation (before an upstream or mocked response exists), `response` is `null`, so `responseBody` is also `null`.

Because `requestBody` and `responseBody` are decoded structures, you can traverse nested fields directly using dot notation, bracket indexing, or `template_expressions` functions such as `json_path`:

```text
${requestBody.user.email}
${requestBody['items'][0]['id']}
${responseBody.token}
${json_path(requestBody, '$.person.firstName')}
```

### Other Request, Response, and Variable Context Keys

In addition to `requestBody` and `responseBody`, `InterceptorContext.asContext()` exposes:

| Key        | Type                    | Description                                                                                                                                      |
| ---------- | ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `method`   | `String`                | The request HTTP method (e.g., `'GET'`, `'POST'`).                                                                                               |
| `uri`      | `String`                | The request URI as a string (`request.uri.toString()`).                                                                                          |
| `request`  | `Map<String, dynamic>`  | `request.fullContext`: includes `'uri'`, `'method'`, and all keys from `request.context` (for HTTP, typically `'headers'` and `'body'`).         |
| `response` | `Map<String, dynamic>?` | `response?.fullContext`: includes `'uri'`, `'method'`, and all keys from `response.context` (for HTTP, typically `'status'`, `'headers'`, `'body'`), or `null` when no response exists. |
| `vars`     | `Map<String, dynamic>`  | Effective variables from `VariableRepository.variables`, combining persisted `standard` variables with runtime `transient` variables (`transient` overrides `standard`). |

> [!NOTE]
> In `DaxyProxyEntry.fullContext`, keys from `entry.context` are spread after `'uri'` and `'method'`, so plugin-supplied keys in `context` take precedence if they share those names. Likewise, `InterceptorContext.asContext()` spreads `templateContext` first, so the standard keys (`method`, `request`, `requestBody`, `response`, `responseBody`, `uri`, `vars`) override any identically named keys in `templateContext`.

### Condition-Only Context Key

| Key     | Type      | Description                                                                                                                                      |
| ------- | --------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `value` | `dynamic` | Available only when evaluating a `${...}` expression in `InterceptorCondition.criteria`. Holds the resolved `contextPath` value (JSON-decoded if it was a JSON string). |

### Built-In Helpers (`DefaultTemplateContext`)

When `daxy_server` is configured with `DefaultTemplateContext`, every template evaluation also has access to:

| Helper             | Signature / Return | Description                                                                                 |
| ------------------ | ------------------ | ------------------------------------------------------------------------------------------- |
| `File(path)`       | `File`             | Returns a `File` handle for `path` via `fs.file(path)` (`package:io_ext`).                  |
| `stringify(input)` | `String`           | JSON-encodes `Map`/`List` values (when passed dynamically) and escapes `"` as `\"` for embedding in templates. |
| `uuid()`           | `String`           | Generates and returns a new v4 UUID string.                                                 |

---

## Examples

### Inspecting `requestBody` in a Condition

Match `POST` requests whose JSON body has `person.firstName` equal to `John`:

```yaml
conditions:
  - id: 11111111-1111-4111-8111-111111111111
    contextPath: method
    criteria: ^POST$
  - id: 22222222-2222-4222-8222-222222222222
    contextPath: requestBody.person.firstName
    criteria: ^John$
```

Or using `json_path` from `template_expressions`:

```yaml
conditions:
  - id: 22222222-2222-4222-8222-222222222222
    contextPath: "${json_path(requestBody, '$.person.firstName')}"
    criteria: ^John$
```

### Capturing `responseBody` Fields into Transient Variables

Extract fields from a JSON response body and save them into `vars` for subsequent requests:

```yaml
variables:
  authToken: "${responseBody['token']}"
  firstName: "${responseBody.user.firstName}"
  lastName: "${responseBody.user.lastName}"
```

### Checking Response Status with `value`

Match responses where `response['status']` is `200`:

```yaml
conditions:
  - id: 33333333-3333-4333-8333-333333333333
    contextPath: response['status']
    criteria: "${value == 200}"
```

### Using `vars` and Built-In Helpers

Read a persisted or transient variable and generate a UUID in a condition or variable expression:

```yaml
conditions:
  - id: 44444444-4444-4444-8444-444444444444
    contextPath: request['headers']['authorization']
    criteria: "${value == 'Bearer ' + vars['authToken']}"
variables:
  correlationId: "${uuid()}"
```

---

## Extending the Template Context

When embedding `DaxyServer` programmatically, you can pass custom functions or values into `DefaultTemplateContext` (or provide your own `TemplateContext` / `Map<String, dynamic>`) when constructing `InterceptorRepository`:

```dart
final repo = InterceptorRepository(
  templateContext: DefaultTemplateContext(
    context: {
      'env': 'staging',
      'upper': (String s) => s.toUpperCase(),
    },
  ),
);
```
