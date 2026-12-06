# WebSocket Support for GNUstep Web

Plan for adding WebSocket support to the GNUstep Web library (GSWeb) and the
Apache2 adapter (mod_gsw).

> Intended final location: `WebSocketPlan.md` at the repo root
> (`.../libs-gsweb/WebSocketPlan.md`).
>
> Revision 2. Appendix C lists what changed from the first draft; Appendix B
> records what was verified by prototype and what was not.

## 1. Overview

### URL scheme

    /wo/<App>.woa/<N>/ws/<endpoint-path>

- `ws` is a new request-handler key, following the existing dual-naming pattern
  (`cr`/`wo`, `dr`/`wa`, `sr`/`wis`, `ja`/`ja`). The GSW name is `ws`; the WO
  name is also `ws` (no legacy WO spelling exists for this feature).
- The endpoint path after `/ws/` resolves to an endpoint class, mirroring how
  direct actions resolve: `/ws/Chat` → class `Chat` (or `Chat/roomName` style
  path segments for parameterized endpoints).
- `<N>` behaves as for HTTP: `0` lets the balancer choose, a positive number
  pins the instance.

### Availability

- **Apache2 adapter only.** The standalone `GSWWebServer` (direct socket
  listener) does not support WebSockets in v1. Rationale: the Apache adapter is
  the production path, it provides TLS (wss), and it already does the
  instance-balancing that a multi-instance deployment needs.
- **Multi-thread mode only.** Endpoint callbacks run on the manager's own I/O
  thread. An application running in single-thread mode assumes that only one
  thread ever touches its state, and adding a second thread would break that
  assumption. In single-thread mode the app does not create the manager and a
  `ws` handshake is rejected with HTTP 503.

### End-to-end flow

    Browser ──wss──► Apache (TLS terminated here)
                        │  mod_gsw translate_name hook: key "ws" + Upgrade: websocket
                        │  picks the instance (existing find_app(): pinning / balancer)
                        │  rewrites to proxy:ws://<instance host>:<port>/wo/<App>.woa/<N>/ws/...
                        ▼
                     mod_proxy / mod_proxy_http (synchronous tunnel, plain ws://)
                        ▼
                     GSW instance (GSWDefaultAdaptor → GSWWorkerThread)
                        │  worker sees requestHandlerKey == "ws" and hands the
                        │  NSFileHandle to the ws handler instead of dispatching
                        ▼
                     GSWWebSocketManager (created by the app)
                        │  validates handshake, writes 101, takes over the socket
                        ▼
                     endpoint object (app code, GSWWebSocketEndpoint protocol)

### Apache question: mod_proxy or a custom relay in mod_gsw

**Decision: use mod_proxy (mod_proxy_http) behind a small routing hook in
mod_gsw.** mod_gsw keeps what it is good at (parsing the URI, choosing the
instance with `find_app()`); Apache's existing tunnel code does the byte
relay. The first draft proposed a custom streaming relay inside mod_gsw; that
is kept as a documented alternative in §3.6. Reasons for the change, all from
a prototype (Apache 2.4.58, Appendix B):

- **The hook is small and reuses the existing selection.** About 40 lines;
  nothing of the balancer or pinning logic is duplicated.
- **TLS needs no special handling.** A handler that relays by itself would
  have to read and write the client through the connection filter chain
  (the raw client socket carries ciphertext under mod_ssl) and first drain
  bytes Apache had already buffered. mod_proxy already does this correctly.
- **The event MPM does not make a custom relay cheaper.** A relay loop inside
  a handler, and mod_proxy's tunnel in 2.4.58, both occupy one worker thread
  per open WebSocket for the connection's lifetime. Capacity is therefore set
  by `MaxRequestWorkers` either way (§3.3).
- **`mod_proxy_wstunnel` is not required.** With `mod_proxy` and
  `mod_proxy_http` loaded, a `proxy:ws://` target works. (The `proxy:http://`
  form does not: the Upgrade header is dropped.)

Costs of the proxy route:

- A WebSocket handshake is not retried on another instance and does not feed
  `mark_unreachable()` or the shared-memory statistics (§3.5). Clients
  reconnect anyway (§9), and normal HTTP traffic still marks dead instances.
- The module depends on `mod_proxy` and `mod_proxy_http` being loaded (§3.2
  adds a guard).

## 2. Protocol scope (v1)

RFC 6455 core only:

- Text, binary, ping, pong, close frames
- Fragmentation (continuation frames)
- Mandatory client-side masking (unmasked client frames → close 1002)
- Subprotocol negotiation (`Sec-WebSocket-Protocol`) — cheap, include it
- **Not** included: permessage-deflate (RFC 7692), extensions in general.
  Server-initiated ping *is* included (used for idle detection).

Safety limits (all configurable, see §6):

- Max simultaneous connections per instance
- Per-connection send-queue cap (bytes and/or messages); slow clients are
  dropped with a close frame rather than buffered indefinitely
- Idle timeout: server sends ping every N seconds; no pong within M seconds →
  close 1011
- Hard cap on message size (reassembled, across fragments)
- Hard cap on connection lifetime

Resume mechanism (for instance restarts, which drop all sockets):

- Sequence numbers belong to a **stream owned by the endpoint** (typically one
  per user or per channel), not to a connection: a new connection would
  restart a per-connection counter and `since` would be meaningless.
- The endpoint assigns the sequence numbers, stores the messages it wants to
  be replayable in its own persistent store (e.g. a per-user table), and puts
  the number into its own message format (e.g. JSON `{"seq": 42, ...}`). The
  manager neither assigns nor interprets sequence numbers and adds no
  envelope.
- The client remembers the last sequence number it processed; on reconnect it
  passes `?since=<seq>` in the handshake URL.
- `webSocketDidOpen:` can read the handshake request
  (`-[GSWWebSocketConnection handshakeRequest]`), so the endpoint reads
  `since` and replays everything after it.
- Clients reconnect with exponential backoff + jitter.
- This is endpoint-level, not manager-level: what is replayable is
  app-specific.

## 3. Apache2 adapter (mod_gsw) changes

Files: `GSWAdaptors/Apache2/`

### 3.1 Routing hook — `mod_gsw.c`

A new hook function `gsw_translate_name()`, registered with
`ap_hook_translate_name(..., APR_HOOK_FIRST)` and ordered before
`mod_proxy.c` (successor list), in the style of `mod_rewrite`'s `[P]` flag.
The complete tested code is in Appendix A. Behavior:

1. Only act on URIs starting with `/wo/`; parse them with the existing
   `gsw_parse_uri()`. If the rest of the path does not start with `ws/`
   (or equal `ws`): `DECLINED`, so every other request takes the existing path
   untouched.
2. If the request lacks `Upgrade: websocket` plus `Connection: upgrade`:
   return `426 Upgrade Required`.
3. `find_app()` chooses the instance exactly as for HTTP (pinned number,
   lowest-load or round-robin). No app → `404`.
4. Rewrite the request for mod_proxy:
   `r->filename = "proxy:ws://<host>:<port>/wo/<App>.woa/<instance>/<rest>"`,
   `r->proxyreq = PROXYREQ_REVERSE`, `r->handler = "proxy-server"`; return OK.
   The rewritten path always contains the **chosen** instance number, like
   `fixRequestString()`. IPv6 literals are wrapped in `[...]`.
5. **Do not** append the query string to the filename: mod_proxy appends
   `r->args` itself (the prototype doubled and escaped it before this was
   fixed). Reject CR/LF in the query string with 400 (`gsw_header_is_safe()`).
6. Because TLS ends at Apache and mod_proxy forwards `r->headers_in`, set the
   headers the instance can no longer derive itself:
   `X-Forwarded-Proto` (from `ap_http_scheme(r)`) and
   `x-webobjects-adaptor-version`. See §5.1 for why the second one matters.

### 3.2 Guard in `gsw_handler()`

`gsw_handler()` claims every `/wo/` URI regardless of `r->handler`. If an
upgrade request on the `ws` key ever reaches it (for example because
`mod_proxy` is not loaded), it must not be forwarded through the one-shot
path — that path sends `Connection: close` and would return an invalid 101.
Return `501 Not Implemented` and log a clear message. *(Not yet implemented in
the prototype.)*

### 3.3 Required modules and Apache configuration

    LoadModule proxy_module      modules/mod_proxy.so
    LoadModule proxy_http_module modules/mod_proxy_http.so
    # mod_proxy_wstunnel is NOT required

    ProxyTimeout 3600            # see "Timeouts" below

    <IfModule mpm_event_module>
      ThreadsPerChild    100
      ServerLimit        8
      MaxRequestWorkers  800     # must be >= ThreadsPerChild * StartServers..ServerLimit, check the startup log
    </IfModule>

**Capacity.** On Apache 2.4.58 every open WebSocket tunnel holds one worker
thread for its whole life; the tunnel is synchronous. `ProxyWebsocketAsync`
exists only in the development documentation (marked experimental) and is
rejected by 2.4.58. Consequences:

- WebSockets and ordinary HTTP share the same worker pool. When all workers
  are held by sockets, HTTP requests hang (observed: 50 workers, 200 sockets
  attempted → exactly 50 sockets opened, HTTP timed out).
- Size `MaxRequestWorkers` for *expected simultaneous sockets + HTTP
  concurrency*, and cap the sockets (§3.4) well below that. Apache may clamp
  the configured value if `ServerLimit` is too small; read the startup log.
- The event MPM is still recommended for general keep-alive efficiency, but
  it gives no per-socket advantage for tunnels. Prefork is not suitable
  (one process per socket).
- Re-test with the newest 2.4.x you deploy: async tunneling may become
  available.

**Timeouts.** mod_gsw's `WOWaitTimeout` applies to the one-shot relay only.
For tunnels, Apache's `Timeout`/`ProxyTimeout` govern idleness, and the
framework's own ping/pong (§6) keeps healthy sockets alive. The idle-expiry
behaviour was **not** tested in the prototype; test it before relying on it.
(`ProxyWebsocketIdleTimeout` is also not available in 2.4.58.)

### 3.4 New directives — `gsw_cmds.c` / `gsw_private.h`

Named `WOWebSocket…` to match the existing `WOConnectTimeout`, `WOWaitTimeout`,
`WORetryCount`, `WOBalancer`, `WOMaxBodySize`. Context `RSRC_CONF` like the
others.

| Directive | Default | Meaning |
|---|---|---|
| `WOWebSocketEnabled` | `On` | Master switch for the routing hook; Off → `ws` URLs get 404 |
| `WOWebSocketMaxConnections` | `0` (unlimited) | Per Apache child process; the hook increments a counter and a pool cleanup decrements it when the tunnel ends; excess handshakes get 503. Set it clearly below `ThreadsPerChild` so HTTP keeps worker threads |

There is intentionally no relay idle-timeout or lifetime directive in mod_gsw:
idleness is covered by `ProxyTimeout` and the framework ping/pong, and the
maximum lifetime is enforced by the framework (§6).

### 3.5 What WebSocket handshakes do not get

- The retry loop in `gsw_handler()` (`BACKEND_DOWN` → next instance).
- `mark_unreachable()`, `update_app_statistics()` and the load figure in
  shared memory.

If balancing quality matters, a follow-up could have the instance include its
WebSocket connection count in the load it reports on normal HTTP responses, so
the balancer accounts for open sockets. Not in v1.

`WOBalancer round-robin` keeps its counter in per-process memory (`gsw_cfg`),
so with several Apache child processes the distribution is only approximate.

### 3.6 Alternative considered: custom streaming relay in mod_gsw (not for v1)

`gsw_handler()` would detect the upgrade, open the backend socket itself,
forward the headers, read the response headers, relay a `101` to the client,
and then run a poll loop copying bytes in both directions.

- Advantage: keeps the retry loop, `mark_unreachable()` and statistics during
  the handshake, and has no dependency on `mod_proxy`.
- Cost/requirements: read and write the client through
  `c->input_filters`/`c->output_filters` (mandatory for TLS), drain bytes
  already buffered by Apache, flush the 101 correctly, forward
  `Connection: Upgrade` (today `send_headers()` strips `Connection` and sends
  `Connection: close`), enforce idle and lifetime limits itself, and take the
  backend socket out of the one-shot lifecycle. It still occupies one worker
  thread per socket, so it does not improve capacity.
- Revisit only if handshake retry/statistics become a requirement.

### 3.7 Documentation

Extend `GSWAdaptors/README.txt` with the new directives and a WebSocket
section: required modules, `MaxRequestWorkers` sizing, timeouts, wss/TLS
notes (TLS stays in Apache), restart behavior.

## 4. Framework: new classes

Files in `GSWeb/` (registered in `GNUmakefile` / `Makefile.preamble.in`):

### 4.1 `GSWWebSocketManager`

One instance per app process, **created by the app** (`GSWApplication`) when
multi-thread mode is active; reachable through a new accessor
`-(GSWWebSocketManager*)webSocketManager` on the application. Responsibilities:

- **Single I/O thread with its own run loop** (chosen design; see §8 for the
  alternative). The thread:
  - watches the connections' file descriptors for readability and writability
    (NSRunLoop; see §5.2 for the mechanism)
  - reads frames for **all** connections into per-connection buffers and
    decodes them (RFC 6455 codec, §5.3)
  - dispatches endpoint callbacks **on this thread**
  - serializes all writes: `sendText:`/`sendData:` called from any thread are
    queued and written from the I/O thread using **non-blocking** I/O and
    write-readiness notification, so a slow client can never stall the thread
- **Connection registry**: connection ID → `GSWWebSocketConnection`, plus
  lookup by key (user, channel) for pushes
- **Safety enforcement**: max connections, per-connection send-queue caps
  (drop slow clients with close 1013 "try again later"), idle ping/pong
  timers, message-size cap, maximum lifetime
- **Bus interface** for multi-instance fan-out (§4.4)
- Lifecycle: starts with the app, drains on shutdown (sends close 1001 to all
  connections, waits briefly, then exits)

### 4.2 `GSWWebSocketConnection`

One per socket, owned by the manager. Holds:

- The file descriptor / `NSFileHandle` (post-101), set non-blocking
- The endpoint object (strong — the endpoint is created per connection and
  destroyed on close; document that endpoints must not retain the connection
  in a way that outlives the socket)
- The handshake `GSWRequest` (so the endpoint can read `since`, the query,
  cookies)
- Identity: user ID resolved at accept time (see §7)
- Read buffer, bounded send queue
- Subprotocol (negotiated)
- State: open / closing / closed

Sequence numbers are deliberately **not** part of the connection (§2).

Public API (thread-safe — callable from any thread):

    -(void)sendText:(NSString*)text;
    -(void)sendData:(NSData*)data;
    -(void)closeWithCode:(int)code reason:(NSString*)reason;
    -(NSString*)userID;
    -(NSString*)subprotocol;
    -(GSWRequest*)handshakeRequest;

### 4.3 `GSWWebSocketEndpoint` (protocol)

Mirrors the direct-action pattern. App code implements:

    @protocol GSWWebSocketEndpoint <NSObject>

    // Optional: called on the I/O thread during handshake, before 101 is sent.
    // Return NO to reject (manager sends 401/403).
    -(BOOL)webSocketShouldAccept:(GSWRequest*)request;

    // Required: connection established (101 sent). I/O thread.
    -(void)webSocketDidOpen:(GSWWebSocketConnection*)connection;

    // Required: a complete text message (fragments reassembled). I/O thread.
    -(void)webSocket:(GSWWebSocketConnection*)connection
       didReceiveText:(NSString*)text;

    // Optional: a complete binary message. I/O thread.
    -(void)webSocket:(GSWWebSocketConnection*)connection
       didReceiveData:(NSData*)data;

    // Optional: ping received (manager auto-pongs; this is notification only).
    -(void)webSocket:(GSWWebSocketConnection*)connection
         didReceivePing:(NSData*)payload;

    // Required: connection closed. I/O thread. code is the RFC 6455 code.
    -(void)webSocket:(GSWWebSocketConnection*)connection
               closeCode:(int)code
                  reason:(NSString*)reason;

    @end

**Threading rules (documented in the header):**

- All callbacks run on the manager's I/O thread.
- Endpoints must not block that thread: long work must be dispatched to the
  app's own worker queue (e.g. `NSOperationQueue`), then call
  `sendText:`/`sendData:` (which are thread-safe).
- Endpoints that touch shared state (databases, in-memory registries) need
  their own synchronization or their own editing contexts; the I/O thread is
  **not** a main thread and has no default editing context.
- `webSocketDidOpen:` is where the endpoint resolves the user (from the
  connection's `userID`) and sets up per-connection state.

### 4.4 Bus interface (multi-instance fan-out)

The manager's connection registry is per-instance. To deliver a message to a
client whose socket lives on another instance, define a small protocol,
addressed by a **key** rather than only by user so that rooms and topics work:

    @protocol GSWWebSocketBus <NSObject>
    // Deliver a message to every connection registered under the key on any
    // instance (keys are app-defined, e.g. @"user:42", @"room:7").
    // No-op if nobody is registered. Implementations: no-op (default),
    // 
    -(void)publishText:(NSString*)text toKey:(NSString*)key;
    // Called on this instance when the bus delivers a message for a local key.
    -(void)deliverText:(NSString*)text toKey:(NSString*)key;
    @end

- Default implementation: no-op (single-instance deployments).
- Connections register under one or more keys (the manager adds the
  `user:<id>` key automatically); the app calls
  `-[GSWWebSocketManager sendText:toKey:]`. If the key has local connections
  they are served directly; the manager also publishes to the bus so other
  instances can serve theirs.
- v1 ships the protocol + no-op implementation only. **With more than one
  instance, the no-op bus silently drops messages for users connected to other
  instances** — say so prominently in the docs. 
  
### 4.5 `GSWWebSocketRequestHandler`

Mirrors `GSWDirectActionRequestHandler`, plus a second entry point for the
socket handover:

- `requestHandlerKey` = `ws` (registered in `GSWApplication registerRequestHandlers`)
- New protocol `GSWUpgradeRequestHandler` with a method such as
  `-(BOOL)upgradeRequest:(GSWRequest*)request onHandle:(NSFileHandle*)handle`
  that the worker thread calls (§5.1). `GSWWebSocketRequestHandler` conforms
  to it. Other request handlers are unaffected.
- `upgradeRequest:onHandle:`:
  1. Guard: the app has a manager (multi-thread mode), else reply 503 through
     the normal response path (the socket is still the worker's at this
     point)
  2. Resolve the endpoint class from the request path (same 1-part/2-part
     logic as `GSWActionRequestHandler getRequestActionClassNameInto:...`)
  3. Instantiate the endpoint (per-connection, like direct actions)
  4. Check the `Origin` policy (§7), then call `webSocketShouldAccept:`
     (if implemented); on rejection reply 401/403 through the normal path
  5. Hand socket + endpoint + request to `GSWWebSocketManager`, which writes
     the 101 (bypassing `GSWResponse` finalize — no Content-Length, no cache
     headers) and registers the connection; return YES
- `handleRequest:` (reached only if a `ws` URL arrives without the upgrade
  path, e.g. no `Upgrade` header) returns a 426/400 response.

## 5. Framework: modifications to existing classes

### 5.1 `GSWWorkerThread` / `GSWApplication`

In `GSWWorkerThread -runOnce` (multi-thread mode), after the request has been
read and the existing direct-connect check has passed:

- look up the request handler; if the key is `ws` and the handler conforms to
  `GSWUpgradeRequestHandler`:
  - do **not** dispatch a normal request and do **not** call `sendResponse`
  - call `-upgradeRequest:onHandle:`; if it returns YES the manager owns the
    connection: skip dispatch and response and fall through to the existing
    cleanup, which now only drops the worker's reference. **Never call
    `closeFile`** on the handle in this path.
  - if it returns NO (the handler already replied with an error through the
    normal path), continue to the normal cleanup
- **Clear the read timeout.** `runOnce` sets `SO_RCVTIMEO` (currently 900 ms)
  on the connection. The manager must reset it to 0 (no timeout) and switch
  the descriptor to non-blocking before the socket is used for WebSocket
  traffic; otherwise idle sockets die after about a second.
- Closing today is implicit: `_closeSocket` closes `_currentSocket`, which is
  never assigned, so the descriptor is actually closed when the
  `NSFileHandle` is deallocated. The manager's retained reference therefore
  keeps the connection alive; verify in gnustep-base that accepted handles
  close on dealloc and behave this way on all target platforms.
- The existing check that drops requests when direct connect is disabled and
  `[request isUsingWebServer]` is NO must still pass for WebSocket requests.
  The routing hook sets `x-webobjects-adaptor-version` for that reason (§3.1);
  **verify what exactly sets `isUsingWebServer`** and make the hook supply it.
- Single-thread mode: no manager; a `ws` request gets 503.

`GSWApplication` creates and starts the manager when `isMultiThreadEnabled`
is YES and exposes it via `-webSocketManager`. `GSWDefaultAdaptor` is not
involved beyond the worker threads it already creates.

### 5.2 `GSWHTTPIO` and socket I/O

- `readRequestFromFromHandle` already reads the request line + headers +
  content. For the WS handshake the content is empty (GET), so it works
  unchanged. Note that `readDataLine` reads byte-at-a-time and never reads
  past the end of the headers, so no early client bytes are lost at handover.
- **New**: a method to send a raw 101 response without the normal
  `_sendMessage` behavior (which forces `Connection: close` and Content-Length
  for HTTP/1.1):

      -(void)sendSwitchingProtocolsResponse:(GSWRequest*)request
                                  toHandle:(NSFileHandle*)handle;

  Sends: `HTTP/1.1 101 Switching Protocols`, `Upgrade: websocket`,
  `Connection: Upgrade`, `Sec-WebSocket-Accept: <computed>`, optional
  `Sec-WebSocket-Protocol: <chosen>`, blank line. No body. (The accept key
  needs SHA-1 + base64; use gnutls/OpenSSL or a small implementation.)
- **Frame I/O does not go through `GSWHTTPIO`'s byte reader.** The manager
  works on the raw file descriptor with its own per-connection buffers.
- **Event mechanism:** do not depend on `dispatch_source`; libdispatch is not
  reliably available on every GNUstep/FreeBSD target. Use the run loop:
  either GNUstep's descriptor watchers on `NSRunLoop`
  (`-addEvent:type:watcher:forMode:` for read/write readiness) or
  `NSFileHandle` background-read notifications. Writes need write-readiness
  handling because they are non-blocking. Confirm the chosen API on the
  platforms you build on.

### 5.3 Frame codec (new `GSWWebSocketFrameCodec` or inside the manager)

- Decode: parse 2-byte header, extended length (16/64-bit), masking key
  (client frames must be masked; server frames must not), opcode, payload.
  Enforce message-size cap during reassembly.
- Encode: server frames unmasked, with 16/64-bit length as needed.
- Fragmentation: reassemble continuation frames into complete messages before
  calling endpoint callbacks; outgoing messages over a threshold (e.g. 64 KB)
  are fragmented.
- Control frames (ping/pong/close) may be interleaved and are handled
  immediately, not queued behind data fragments.

### 5.4 `GSWRequest`

- The WS handshake is a GET with `Upgrade: websocket`; the existing
  `initWithMethod:uri:httpVersion:headers:content:userInfo:` accepts GET, so
  no change needed for the handshake itself.
- Existing accessors (header lookup inherited from `GSWMessage`) already give
  `Upgrade`, `Sec-WebSocket-Key`, `Sec-WebSocket-Protocol`, `Origin`.
- **New accessors:**
  - `-(NSString*)origin` — convenience, reads the `Origin` header (fall back
    to `Referer` for very old clients, per RFC 6455 §7.1).
  - `-(NSString*)publicHost` — the host the browser used: `X-Forwarded-Host`
    or the adaptor's server-name header when present, else `Host`. Needed for
    the origin check (§7), because behind the proxy the instance sees the
    backend's host and port in `Host`.
- `requestHandlerKey`/`requestHandlerPathArray` already work for `/ws/...`
  URLs via `GSWDynamicURLString` — no change needed there.

### 5.5 `GSWApplication`

- `registerRequestHandlers`: register `GSWWebSocketRequestHandler` for key
  `ws` (both GSW and WO naming slots).
- Create the `GSWWebSocketManager` when multi-thread mode is active; expose
  `-webSocketManager`.
- `GSWConstants.m`: add `GSWOPTValue_WebSocketRequestHandlerKey[2] = { "ws", "ws" }`
  and the new option-name constants (see §6).

### 5.6 `GSWResponse`

- No change to the normal path. The 101 response bypasses `GSWResponse`
  entirely (raw write via `GSWHTTPIO`), because `_finalizeInContext:` adds
  cache headers and load-average headers that must not appear on a 101.

## 6. Configuration (framework-side)

New option names in `GSWConstants.m` (dual-naming pattern), settable in the
app's `.woa`/`.gsa` or via `GSWApplication` options:

| Option | Default | Meaning |
|---|---|---|
| `GSWWebSocketMaxConnections` | `500` | Per instance; excess handshakes → 503. Keep it consistent with the Apache worker pool (§3.3) |
| `GSWWebSocketMaxMessageSize` | `1048576` (1 MB) | Reassembled message cap; violation → close 1009 |
| `GSWWebSocketSendQueueMaxBytes` | `1048576` | Per-connection; overflow → close 1013 |
| `GSWWebSocketSendQueueMaxMessages` | `1000` | Per-connection; overflow → close 1013 |
| `GSWWebSocketPingInterval` | `30` (s) | Server ping cadence |
| `GSWWebSocketPongTimeout` | `10` (s) | No pong within this after a ping → close 1011 |
| `GSWWebSocketIdleTimeout` | `300` (s) | No traffic at all → close 1000 |
| `GSWWebSocketMaxLifetime` | `86400` (s) | Hard cap on a single connection → close 1001 (client reconnects) |
| `GSWWebSocketAllowedOrigins` | (same public host) | Origin policy (§7) |
| `GSWWebSocketBus` | (none) | Class name of a `GSWWebSocketBus` implementation |

## 7. Identity and security

- **Handshake identity**: browsers send cookies on the WebSocket handshake, so
  the wosid session cookie identifies the user. `webSocketShouldAccept:` (or
  the manager, before calling it) resolves the session → user ID **once** and
  stores it on the `GSWWebSocketConnection`. The WO session is **not** held
  for the socket's lifetime — sessions time out independently; the socket
  outlives the session.
- **Non-browser / cross-origin clients**: a ticket pattern — a direct action
  issues a one-time token (stored in the session or a short-lived table); the
  client passes it as `?ticket=...` in the handshake URL; the manager
  validates and consumes it. Because the URL appears in Apache access logs,
  tickets must be single-use and short-lived (seconds).
- **Origin checking**: always check `Origin` (fall back to `Referer`) — this
  is what protects cookie-authenticated sockets from cross-site hijacking. The
  default policy compares the origin with `-[GSWRequest publicHost]`, **not**
  the `Host` header the instance sees (which names the backend behind the
  proxy). `GSWWebSocketAllowedOrigins` extends the list. Endpoints doing
  custom auth must still validate Origin.
- **TLS**: wss requires TLS in front (Apache). The framework sees plain TCP;
  `X-Forwarded-Proto` tells it the original scheme. Nothing else to do in the
  framework.
- **Frame limits** (§2, §6) protect against oversized messages and slow
  clients; the connection cap protects the instance and, indirectly, Apache's
  worker pool.

## 8. Threading model — chosen design and alternative

**Chosen: one WebSocket I/O thread with its own run loop.**

- Reads frames for all connections, decodes, and runs endpoint callbacks on
  this thread.
- Sends from any thread are queued and written from this thread, with
  non-blocking writes (single writer per socket — no locking around
  `send()`, and a slow client cannot block the thread).
- Pros: single writer per socket (no write races), callbacks are synchronous
  with the read that triggered them (natural ordering), no contention with
  the HTTP worker pool.
- Cons: a slow endpoint callback blocks reads for *all* connections; mitigated
  by documenting that endpoints must dispatch long work off-thread, and by the
  send-queue caps protecting against slow *clients*.

**Alternative (rejected for v1): dispatch callbacks onto the HTTP worker
pool.**

- Pros: no new thread; endpoint callbacks get the same thread pool as HTTP.
- Cons: WebSockets at scale starve HTTP of pool threads (a connection with
  frequent messages hogs a worker); the fixed pool is sized for request
  latency, not for long-lived I/O; write ordering across pool threads needs
  per-socket write locks. Revisit if the single-thread model proves a
  bottleneck (it won't be the first bottleneck — the frame codec and the bus
  will be).

**Shared-state rules (documented in the endpoint protocol header):**

- Callbacks run on the I/O thread, which is not the main thread and has no
  default editing context.
- Endpoints touching shared state must use their own synchronization or their
  own editing contexts (create one in `webSocketDidOpen:`, release in
  `webSocket:closeCode:reason:`).
- The I/O thread must never block on app work; callbacks are called
  synchronously, so the *endpoint* is responsible — documented, plus a
  debug-mode watchdog that logs callbacks exceeding a threshold.

## 9. Restarts and reconnection

- Instance restart drops all sockets (unavoidable). mod_proxy sees the backend
  close and closes the client side.
- Clients reconnect with exponential backoff + jitter (client-side guidance in
  the docs; a small JS helper snippet in the documentation).
- Resume: `?since=<seq>` in the handshake URL → endpoint replays from its
  persistent store (§2). The sequence numbers are the endpoint's stream
  numbers, not per-connection numbers.
- Pinning: a reconnect to `/wo/<App>.woa/<N>/ws/...` with `N > 0` reaches the
  same instance if it is alive; with `N = 0` the balancer picks one. If the
  instance is gone, the balancer picks another and the endpoint's
  replay-from-store handles the gap. A handshake that hits a dead instance
  fails with 503 and the client retries with backoff (no server-side retry,
  §3.5).

## 10. Build and test notes

**Status: all implementation is done, but none of the tests below have been
written or run yet** (see `CHANGES_WS.md`). The framework code compiles
warning-free; the Apache-side routing hook was prototyped against stand-in
backends (Appendix B), but no real WebSocket client has exercised the GSWeb
code.

- New framework sources: `GSWWebSocketManager.h/.m`,
  `GSWWebSocketConnection.h/.m`, `GSWWebSocketEndpoint.h` (protocol only),
  `GSWWebSocketRequestHandler.h/.m`, `GSWUpgradeRequestHandler.h` (protocol
  only), `GSWWebSocketBus.h` (protocol only),
  `GSWWebSocketFrameCodec.h/.m` (or folded into the manager). Register in
  `GSWeb/GNUmakefile` and `GSWeb/Makefile.preamble.in`.
- Adapter: the routing hook lives in the existing `mod_gsw.c`; no new source
  file or build-file change is needed for it.
- **The adapter is built on a different machine** (per `GSWAdaptors/AGENTS.md`);
  final build/test of mod_gsw is done by the user there, including FreeBSD if
  that is a target. The hook was prototyped and tested on Linux (Apache
  2.4.58) with stand-in backends (Appendix B), so the Apache side does not
  need to wait for the framework side.
- Unit tests (framework): frame codec (masking, fragmentation, extended
  lengths, control-frame interleaving, size caps), send-queue overflow with
  non-blocking writes, ping/pong idle logic, subprotocol negotiation, `since`
  parsing, origin policy.
- Integration test: a small test app with a `Chat`-style endpoint; a Python
  or Node WebSocket client exercising handshake, text/binary, ping/pong,
  close codes, slow-client drop, and reconnect-with-since. Also run it through
  Apache with `wss://` and with a small `MaxRequestWorkers` to confirm the
  connection cap protects HTTP.

## 11. Implementation order

0. **Vertical slice (spike):** the routing hook (Appendix A, already
    prototyped) + the `GSWWorkerThread` handover with a trivial echo endpoint
    and a minimal frame reader/writer + a Python client through Apache. This
    settles the socket-handover, timeout-clearing and `isUsingWebServer`
    questions before the rest is built. ✅ done
    (the unit tests planned for this step are not written yet)
1. Frame codec ✅ done (unit tests not written yet — see §10)
2. `GSWWebSocketConnection` + `GSWWebSocketManager` (I/O thread, non-blocking
    writes, registry, limits, ping/pong) ✅ done (unit tests not written yet)
3. `GSWWebSocketEndpoint` protocol + `GSWUpgradeRequestHandler` +
    `GSWWebSocketRequestHandler` + `GSWApplication`/`GSWConstants` registration ✅ done
4. `GSWHTTPIO` 101 path + `GSWWorkerThread` handover (productionize step 0) ✅ done
5. mod_gsw: guard in `gsw_handler`, `WOWebSocket*` directives, README ✅ done
6. `GSWWebSocketBus` protocol + no-op implementation ✅ done
7. Documentation: endpoint authoring guide (threading rules, identity,
    resume), client reconnection guidance, Apache deployment notes (module
    list, worker sizing, timeouts, wss) ✅ done

The unit tests and integration tests from §10 are the only remaining work.

---

## Appendix A: routing hook (tested)

Added to `mod_gsw.c`. Built and exercised against Apache 2.4.58.

    #ifndef GSW_WS_SCHEME
    #define GSW_WS_SCHEME "ws"     /* "http" does NOT work: Upgrade is dropped */
    #endif

    static int gsw_is_ws_upgrade(request_rec *r)
    {
      const char *up   = apr_table_get(r->headers_in, "Upgrade");
      const char *conn = apr_table_get(r->headers_in, "Connection");

      return (up != NULL) && (conn != NULL) &&
             (strcasecmp(up, "websocket") == 0) &&
             ap_find_token(r->pool, conn, "upgrade");
    }

    static int gsw_translate_name(request_rec *r)
    {
      char           app_name[MAX_NAME_LENGTH];
      char           rest[MAX_URL_LENGTH];
      int            inst = -1;
      gsw_app_conf * app;
      const char   * host;

      if (r->uri == NULL ||
          strncmp(r->uri, ADAPTOR_PREFIX, strlen(ADAPTOR_PREFIX)) != 0) {
        return DECLINED;
      }
      if (!gsw_parse_uri(r->uri, app_name, sizeof(app_name), &inst,
                         rest, sizeof(rest))) {
        return DECLINED;
      }
      if (strncmp(rest, "ws/", 3) != 0 && strcmp(rest, "ws") != 0) {
        return DECLINED;               /* not the ws request handler key */
      }
      if (!gsw_is_ws_upgrade(r)) {
        return HTTP_UPGRADE_REQUIRED;  /* 426 */
      }

      app = find_app(r);
      if (app == NULL) {
        return HTTP_NOT_FOUND;
      }

      host = (strchr(app->host_name, ':') != NULL)
             ? apr_pstrcat(r->pool, "[", app->host_name, "]", NULL)  /* IPv6 */
             : app->host_name;

      r->filename = apr_psprintf(r->pool,
                                 "proxy:" GSW_WS_SCHEME "://%s:%u/wo/%s.woa/%d/%s",
                                 host, (unsigned) app->port,
                                 app_name, app->instance_number, rest);

      /* the query string is NOT added here: mod_proxy appends r->args itself,
       * and adding it to the filename would double it and escape the '?' */
      if (r->args && *r->args && !gsw_header_is_safe("", r->args)) {
        return HTTP_BAD_REQUEST;       /* CR/LF in the query string */
      }

      r->proxyreq = PROXYREQ_REVERSE;
      r->handler  = "proxy-server";

      /* what the instance cannot see any more because TLS ends here */
      apr_table_set(r->headers_in, "X-Forwarded-Proto", ap_http_scheme(r));
      apr_table_set(r->headers_in, "x-webobjects-adaptor-version", "20130612");
      return OK;
    }

Registration, inside `gsw_register_hooks()`:

    static const char * const succ[] = { "mod_proxy.c", NULL };
    ap_hook_translate_name(gsw_translate_name, NULL, succ, APR_HOOK_FIRST);

Still to add: the `WOWebSocketEnabled` check, the connection counter
(`WOWebSocketMaxConnections`) and the `gsw_handler` guard (§3.2).

## Appendix B: what the prototype verified

Setup: Apache 2.4.58 (Ubuntu), event MPM, mod_ssl with a self-signed
certificate, `mod_gsw` built unchanged from the repo plus the hook above, and
two Python programs standing in for GSW instances on ports 9901/9902 (plain
HTTP and WebSocket on one port, echoing, and pushing a message every second).
**No GSW instance code was involved.**

Verified:

- `wss://` through Apache reaches the instance as plain `ws://`;
  `X-Forwarded-Proto` is `https` or `http` accordingly; `Origin` and `Cookie`
  are forwarded.
- Messages flow in both directions, including server-initiated pushes.
- Pinned (`/2/`) and balanced (`/0/`) instance selection both work; with
  `WOBalancer round-robin`, 3 balanced connections went 1, 2, 2 (per-process
  counter, §3.5).
- Ordinary HTTP through mod_gsw is unchanged. A `ws` URL without `Upgrade`
  returns 426; an unknown app returns 404.
- Query strings arrive correctly (`?room=7`) once the filename no longer
  carries them.
- `mod_proxy_wstunnel` is not needed with `mod_proxy` + `mod_proxy_http`
  and a `ws://` target; a `http://` target fails (backend saw no Upgrade).
- One worker thread per tunnel: with 50 workers, 200 attempted sockets gave
  exactly 50 open and a hanging HTTP request; the same over plain `ws://`
  (so not TLS-related). With a pool of 512 threads (Apache clamped my
  configured 800 because of `ServerLimit`), 500 of 500 sockets opened and an
  ordinary HTTP request still answered in about 0.01 s.
- `ProxyWebsocketAsync` is rejected as an unknown directive by 2.4.58.

Not verified:

- Idle-timeout behavior (`Timeout`/`ProxyTimeout`) on tunnels.
- `<Location>`-scoped `App` configuration (the prototype used server-level
  `App` directives; the hook runs before per-location config is merged).
- Prefork/worker MPMs, newer 2.4.x releases, FreeBSD, browser clients.
- Everything on the GSW instance side (handover in `GSWWorkerThread`, the
  manager, the codec). Those are read from the source, not run.

## Appendix C: changes from the first draft

- §1: mod_proxy decision reversed (routing hook + `mod_proxy_http`); custom
  relay moved to §3.6 as a rejected alternative; multi-thread rationale
  corrected; flow diagram updated.
- §2/§4.2/§9: sequence numbers moved from the connection to the
  endpoint-owned stream; the non-existent "envelope in §5.3" removed;
  `handshakeRequest` added so endpoints can read `since`.
- §3: rewritten around the hook; capacity and timeout notes from testing; the
  event-MPM claim corrected; directives renamed `WOWebSocket*` and reduced to
  what mod_gsw can enforce; lifetime moved to the framework; handler guard
  added.
- §4.1/§5.1/§5.5: the manager is **created by the app**, not by the adaptor,
  and reached via `-webSocketManager`.
- §4.1/§5.2/§8: non-blocking writes with write-readiness handling;
  `dispatch_source` dropped in favor of run-loop descriptor watchers.
- §4.4: bus addressed by key (user, room, topic); no-op limitation called out.
- §4.5/§5.1: handler and worker-thread flows reconciled through
  `GSWUpgradeRequestHandler`.
- §5.1: clearing of the 900 ms read timeout, close-by-dealloc behavior, and
  the `isUsingWebServer` dependency recorded.
- §5.4/§7: `publicHost` added; the origin check compares against it rather
  than the backend `Host`; ticket-in-URL logging caveat.
- §6: `GSWWebSocketMaxLifetime` and `GSWWebSocketAllowedOrigins` added.
- §10/§11: test notes updated; step 0 vertical slice added.
- Appendices A–C added.
