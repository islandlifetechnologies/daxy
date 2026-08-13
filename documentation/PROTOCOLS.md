## Protocols

**Table of Contents**

<!-- START doctoc -->

...

<!-- END doctoc -->

## Introduction

Within Daxy, there are three separate process / applications.

1. `Daxy GUI`: This is the Daxy proxy application itself from the [daxy](../packages/daxy) package.
1. `Daxy Server`: The headless server that opens a websocket and proxies between the `Daxy GUI` and the `Application`. This resides in the [daxy_server](../packages/daxy_server/) package.
1. `Application`: This is the application which is having data proxied. In general the application will need to utilize the [daxy_client](../packages/daxy_client/) package, likely though a plugin such as the [daxy_plugin_http](../packages/daxy_plugin_http/) package. A very simple CLI example is provided in the [daxy_plugin_http example](../packages/daxy_plugin_http/example) package.

---

## Protocol

### Application Connecting

```mermaid
sequenceDiagram
  participant app as Application
  participant server as Daxy Server

  app->>+server: method: attach(name, ProxyType.application)
  server-->>app: <name, ProxyType.application>
```

### Daxy GUI Connecting

```mermaid
sequenceDiagram
  participant gui as Daxy GUI
  participant server as Daxy Server

  gui->>+server: method: attach(name, ProxyType.gui)
  server-->>gui: <name, ProxyType.gui>

  server-->>gui: notify: onPersistenceChanged(PersistCollection.interceptors, interceptors)
  server-->>gui: notify: onPersistenceChanged(PersistCollection.variables, interceptors)
```

### Proxy Protocol

```mermaid
sequenceDiagram
  participant app as Application
  participant server as Daxy Server
  participant gui as Daxy GUI

  app->>+server: method: proxy(request)

  server->>+gui: notify: notifyRequest(request)
  server->>server: applyRequestInterceptor(request)

  server->>server: applyResponseInterceptor(response)

  alt Response Found
    server-->>server: <response>
  end

  alt Response Needed
    server->>app: method: onExecute(request)
    app-->>server: <response>
  end

  server->>+gui: notify: notifyResponse(response)
  server-->>-app: <response>
```
