# WebSocket Implementation

This document describes the WebSocket framework as it currently stands. The
design plan lives in `WebSocketPlan.md`; endpoint authoring is documented in
`WebSocketAuthoringGuide.md`.

## New Files

### `GSWeb/GSWWebSocketFrameCodec.h` / `GSWWebSocketFrameCodec.m`

RFC 6455 WebSocket frame codec. One instance per connection.

- **`GSWWebSocketFrame`** — a decoded frame: opcode, FIN bit, mask bit, payload.
- **`GSWWebSocketFrameCodec`** — stateful decoder/encoder:
  - `decodeBytes:` — feeds raw bytes, returns an array of decoded `GSWWebSocketFrame` objects. Handles fragmentation reassembly (continuation frames), extended 16/64-bit payload lengths, masking. Returns `nil` on protocol error (size violation, unexpected continuation, control frame > 125 bytes).
  - `encodeText:` / `encodeData:` — encode a complete message, fragmenting at 64 KB.
  - `encodePing:` / `encodePong:` / `encodeCloseWithCode:reason:` — control frames.
  - `encodeFrameWithOpcode:fin:masked:payload:` — single frame.
  - `reset` — clears buffer and fragmentation state.
  - `_wsAcceptKeyForClientKey:` — computes the `Sec-WebSocket-Accept` value (SHA-1 + base64) using the portable `NSData+SHA1` category.

### `GSWeb/GSWWebSocketConnection.h` / `GSWWebSocketConnection.m`

One per socket. Owned by the manager.

- Holds: connection ID, user ID, subprotocol, file handle/descriptor, handshake request, endpoint, codec, state (open/closing/closed), send queue (bounded), timing (connect, last activity, last ping, awaiting pong), keys for bus delivery.
- **Thread-safe public API**: `sendText:`, `sendData:`, `closeWithCode:reason:` — callable from any thread. The manager's I/O thread drains the send queue.
- **I/O thread callbacks**: `handleRead` (reads socket, decodes frames, dispatches to endpoint), `handleWrite` (drains send queue with non-blocking writes, handles partial writes), `close` (closes fd, notifies endpoint, tells manager to remove).
- Send queue caps: max bytes and max messages. When full, the connection is closed with code 1013 (Try Again Later).
- Auto-pongs received pings. Echoes close frames.
- On close: calls endpoint's `webSocket:closeCode:reason:` with the recorded close code and reason, closes the fd, tells the manager.
- All `_sendQueue` access happens under `_lock`. `handleWrite` holds the lock for the entire write loop (safe because the socket is non-blocking). `_enqueueRaw:` returns a `BOOL` indicating whether the queue was full; callers handle the queue-full case.
- Exposes `lock`/`unlock` methods for the manager to use around enqueue operations.

### `GSWeb/GSWWebSocketManager.h` / `GSWWebSocketManager.m`

Central WebSocket manager. One per app process. Created by `GSWApplication` in multi-thread mode.

- **Single I/O thread** with a `poll()`-based loop. Wakes every 1 second to check timeouts. Each iteration takes one snapshot of `_connections` (under `_registryLock`) and uses it for the `pollfd` array, the timeout/ping pass, and the dispatch. The dispatch retains each connection into a `dispatchConns` array by index, preventing use-after-free.
- **Connection registry**: connection ID → `GSWWebSocketConnection`, plus a key index (key → array of connections) for bus delivery. All access to `_connections` and `_keyIndex` is protected by `_registryLock` (`NSLock`).
- **Safety enforcement**: max connections, send-queue caps, idle ping/pong timers, message-size cap, maximum lifetime. The I/O loop reads timeout values from the manager's own ivars, so runtime changes via the setters take effect.
- **`acceptConnectionWithHandle:request:endpoint:`** — called by the request handler after 101 is sent. Takes over the file handle from the worker thread: clears `SO_RCVTIMEO`/`SO_SNDTIMEO`, sets non-blocking, creates the connection, calls `webSocketDidOpen:` on the worker thread, then registers the connection and inserts it into `_keyIndex`.
- **`sendText:toKey:`** — thread-safe. Delivers to all local connections under the key, then publishes to the bus for other instances.
- **`stop`** — signals the I/O thread, polls `isFinished` (50 ms interval), closes all connections with 1001 (Going Away).
- Reads config from `GSWApplication+Defaults` (11 options).
- Bus: instantiates the class named by `webSocketBusClassName` if it conforms to `GSWWebSocketBus`.

### `GSWeb/GSWWebSocketEndpoint.h`

Protocol for application code to handle WebSocket connections. One endpoint instance per connection.

- `webSocketShouldAccept:` — optional, called during handshake before 101. Return NO to reject.
- `webSocketDidOpen:` — required, called after 101 is sent.
- `webSocket:didReceiveText:` — required, complete text message (fragments reassembled).
- `webSocket:didReceiveData:` — optional, complete binary message.
- `webSocket:didReceivePing:` — optional, notification only (manager auto-pongs).
- `webSocket:closeCode:reason:` — required, connection closed.

All callbacks run on the manager's I/O thread. Endpoints must not block that thread.

### `GSWeb/GSWUpgradeRequestHandler.h`

Protocol for request handlers that support protocol upgrades. The worker thread checks whether the request handler conforms; if so, it calls `upgradeRequest:onHandle:` instead of the normal dispatch+response path. Returns YES if the handler owns the connection (worker must skip dispatch+response and must NOT close the file handle).

### `GSWeb/GSWWebSocketRequestHandler.h` / `GSWWebSocketRequestHandler.m`

Concrete request handler for `ws` requests. Conforms to `GSWUpgradeRequestHandler`.

- `upgradeRequest:onHandle:` — performs the WebSocket handshake:
  1. Guard: checks the app has a running manager (multi-thread mode); returns NO otherwise so the worker sends an error response through the normal path.
  2. Checks `Upgrade: websocket` header.
  3. Checks `Sec-WebSocket-Key` header.
  4. Checks `Sec-WebSocket-Version` header (must be 13).
  5. Checks origin against `webSocketAllowedOrigins`, falling back to comparison with `publicHost` when no explicit list is configured.
  6. Resolves the endpoint class from the request path (`/ws/Chat` → `Chat`) and instantiates it per connection.
  7. Calls `webSocketShouldAccept:` if implemented; returns NO on rejection.
  8. Computes `Sec-WebSocket-Accept` (SHA1 of key + magic GUID, base64) via `GSWWebSocketFrameCodec`.
  9. Negotiates subprotocol from `Sec-WebSocket-Protocol` (first requested protocol echoed).
  10. Sends 101 response (raw write via `+[GSWHTTPIO sendUpgradeResponseToHandle:request:acceptKey:subprotocol:]`, bypassing `GSWResponse`).
  11. Hands the socket + endpoint + request to the manager via `acceptConnectionWithHandle:request:endpoint:`.
  12. Returns YES (worker thread skips dispatch+response, does not close the handle). Returns NO if any step failed.

- `handleRequest:` — reached only for non-upgrade requests on the `ws` key (e.g., missing `Upgrade` header). Replies 426 Upgrade Required via `[GSWResponse responseWithMessage:inContext:forRequest:]`.

- `endpointClassNameForRequest:` — resolves the endpoint class name from `requestHandlerPathArray` (first path component after `/ws/`).

### `GSWeb/GSWWebSocketBus.h`

Protocol for multi-instance message fan-out. v1 ships the protocol only (no implementation). With more than one instance, messages for users connected to other instances are silently dropped.

- `publishText:toKey:` — deliver to every connection registered under the key on any instance.
- `deliverText:toKey:` — called on this instance when the bus delivers a message for a local key.

### `GSWeb/NSData+SHA1.h` / `NSData+SHA1.m`

Portable SHA-1 `NSData` category (per TLS.md §3). Needed because neither Apple Foundation nor gnustep-base provides a digest API, and the WebSocket handshake requires SHA-1 (RFC 6455 `Sec-WebSocket-Accept`).

- `-(NSData*)sha1Digest;` — 20-byte digest, or nil on failure.
- `-(NSString*)sha1HexString;` — 40 lowercase hex chars, or nil on failure.
- Backend selection at compile time via `SHA1_BACKEND_*` macros defined by `configure.ac`: libmd (FreeBSD), GnuTLS (Linux), OpenSSL, BSD libc, CommonCrypto (Apple).
- Feeds data in chunks so lengths beyond the 32-bit counters of the legacy APIs work.

### `WebSocketAuthoringGuide.md` (repo root)

Endpoint authoring guide covering URL scheme, the `GSWWebSocketEndpoint` protocol with a worked `Chat` example, threading rules, identity/security (session cookie at handshake, origin policy, ticket pattern, TLS), restart/resume (`?since=<seq>` with endpoint-owned sequence numbers), client reconnection guidance with an exponential-backoff-plus-jitter JS snippet, multi-instance bus usage, and the configuration reference table. Cross-references `GSWAdaptors/README.txt` for the Apache-side directives and worker sizing.

## Modified Files

### `GSWeb/GSWConstants.h` / `GSWConstants.m`

- 6 new HTTP header constants: `GSWHTTPHeader_Origin`, `GSWHTTPHeader_Host`, `GSWHTTPHeader_Upgrade`, `GSWHTTPHeader_WebSocketKey`, `GSWHTTPHeader_WebSocketVersion`, `GSWHTTPHeader_WebSocketProtocol`.
- 11 new option names (dual GSW/WO naming): `GSWOPT_WebSocketEnabled`, `GSWOPT_WebSocketMaxConnections`, `GSWOPT_WebSocketMaxMessageSize`, `GSWOPT_WebSocketSendQueueMaxBytes`, `GSWOPT_WebSocketSendQueueMaxMessages`, `GSWOPT_WebSocketPingInterval`, `GSWOPT_WebSocketPongTimeout`, `GSWOPT_WebSocketIdleTimeout`, `GSWOPT_WebSocketMaxLifetime`, `GSWOPT_WebSocketAllowedOrigins`, `GSWOPT_WebSocketBusClassName`.
- 1 new option value: `GSWOPTValue_WebSocketRequestHandlerKey` = `{"ws", "ws"}`.

### `GSWeb/GSWApplication+Defaults.h` / `GSWApplication+Defaults.m`

- 11 new entries in the `gswDefaultsOptions` dictionary.
- 11 `LOGOPT`/`LOGOPT_NC` pairs in `GSWeb_InitializeGlobalAppDefaultOptions`.
- 11 static `_dflt_init_X`/`_dflt_X` pairs + getter/setter pairs.
- Defaults: `webSocketEnabled` NO, `webSocketMaxConnections` 500, `webSocketMaxMessageSize` 1 MB, `webSocketSendQueueMaxBytes` 1 MB, `webSocketSendQueueMaxMessages` 1000, `webSocketPingInterval` 30.0, `webSocketPongTimeout` 10.0, `webSocketIdleTimeout` 300.0, `webSocketMaxLifetime` 86400.0, `webSocketAllowedOrigins` nil, `webSocketBusClassName` nil.

### `GSWeb/GSWApplication.h` / `GSWApplication.m`

- `@class GSWWebSocketManager;` forward declaration.
- `GSWWebSocketManager* _webSocketManager;` ivar.
- `-(id)webSocketManager;` accessor (returns `id` to avoid a new header dependency).
- `DESTROY(_webSocketManager);` in dealloc.
- `registerRequestHandlers` — registers `GSWWebSocketRequestHandler` for the `ws` key (multi-thread mode only; single-thread `ws` requests get 503).
- Manager is created and started in multi-thread mode.

### `GSWeb/GSWRequest.h` / `GSWRequest.m`

- `-(NSString*)origin;` — returns the `Origin` header.
- `-(NSString*)publicHost;` — returns the `Host` header, falling back to the URI's host.
- `description` extended with `origin` and `publicHost`.

### `GSWeb/GSWWorkerThread.m`

- `runOnce` — after the direct-connect/web-server check, checks whether the request handler conforms to `GSWUpgradeRequestHandler`. If so, calls `upgradeRequest:onHandle:`. If it returns YES, the worker thread skips dispatch+response and does NOT call `closeFile` on the handle (the manager owns it). If it returns NO, the worker continues to normal cleanup.
- After a successful upgrade, the worker releases `_serverSocket` so the connection owns the fd.

### `GSWeb/GSWHTTPIO.m`

- New method `sendUpgradeResponseToHandle:request:acceptKey:subprotocol:` — sends a raw 101 response (status line + headers + CRLF) directly to the socket, bypassing `GSWResponse` (which would add cache/load headers that must not appear on a 101).

### `GSWeb/GSWDynamicURLString.m`

- `_parse` handles direct-connect mode where the application number is omitted from the URL (defaults to 0).

### `GSWeb/GNUmakefile`

- `GSWeb_OBJC_FILES`: added `GSWWebSocketFrameCodec.m`, `GSWWebSocketConnection.m`, `GSWWebSocketManager.m`, `GSWWebSocketRequestHandler.m`, `NSData+SHA1.m`.
- `GSWeb_HEADER_FILES`: added `GSWWebSocketFrameCodec.h`, `GSWWebSocketConnection.h`, `GSWWebSocketManager.h`, `GSWWebSocketRequestHandler.h`, `GSWWebSocketEndpoint.h`, `GSWUpgradeRequestHandler.h`, `GSWWebSocketBus.h`, `NSData+SHA1.h`.

### `GSWeb/Makefile.preamble.in`

- SHA-1 link flags moved into `configure.ac`. This file previously carried an `ifeq ($(KERNEL),...)` block adding `-lmd` on FreeBSD and gnutls via pkg-config on Linux; that was both incomplete (apps didn't get it) and duplicative of what `@AUX_LIBS@` already supplies. Replaced with a comment pointing at `configure.ac` and TLS.md.

### `GSWeb/GSWeb.h`

- Umbrella header now includes the new WebSocket headers (`GSWWebSocketFrameCodec.h`, `GSWWebSocketConnection.h`, `GSWWebSocketManager.h`, `GSWWebSocketRequestHandler.h`, `GSWWebSocketEndpoint.h`, `GSWUpgradeRequestHandler.h`, `GSWWebSocketBus.h`, `NSData+SHA1.h`, `NSObject+XML.h`, `WOKeyValueUnarchiver.h`) so that `#include <WebObjects/GSWeb.h>` picks them up.

### `configure.ac`

- SHA-1 backend probe: tries backends in priority order (libmd, GnuTLS, OpenSSL, BSD libc, CommonCrypto) and defines exactly one `SHA1_BACKEND_*` macro. Appends the appropriate `-l…` flag to `LIBS` and header paths to `AUX_INCS`. Emits `AC_MSG_WARN` naming the packages to install when no backend is found.

### `config.h.in`

- Added `#undef SHA1_BACKEND_LIBMD`, `#undef SHA1_BACKEND_GNUTLS`, `#undef SHA1_BACKEND_OPENSSL`, `#undef SHA1_BACKEND_BSDLIBC`, `#undef SHA1_BACKEND_COMMONCRYPTO` placeholders.

### `configure`

- Regenerated from `configure.ac` (Autoconf 2.73).

### `Testing/DynamicElements/Chat.h` / `Testing/DynamicElements/Chat.m`

- New WebSocket endpoint class implementing `GSWWebSocketEndpoint`. Echoes every message back to the sender and broadcasts it to all other open connections. Maintains a ring buffer of the last 64 messages; a client resuming with `?since=<seq>` gets everything newer. Sets a user ID on open.

### `Testing/DynamicElements/WebSockets.wo/WebSockets.html`

- New page with a JavaScript `WebSocket` client: connect/disconnect buttons, a message input, and a log pane. Includes a "Reduce timeout to 10s" button that submits a `WOForm` to trigger the `reduceIdleTimeout` action. The `wsBasePath` is injected server-side via a `WOString` dynamic element.

### `Testing/DynamicElements/WebSockets.wo/WebSockets.wod`

- New declarations file with a link back to the Main page, a `WOString` for `wsBasePath`, and a `WOForm`/`WOSubmitButton` for the `reduceIdleTimeout` action.

### `Testing/DynamicElements/WebSockets.h` / `Testing/DynamicElements/WebSockets.m`

- New page class (empty `WOComponent` subclass) with `webSocketBasePath` (builds the WebSocket base path from the request's adaptor prefix, application name, and application number) and `reduceIdleTimeout` (sets the idle timeout to 10 seconds at runtime).

### `Testing/DynamicElements/Main.wo/Main.html` / `Main.wod`

- Added a `WebSocketsLink` hyperlink to the new WebSockets page.

### `Testing/DynamicElements/GNUmakefile`

- Added `WebSockets.m`, `Chat.m` to `DynamicElements_OBJC_FILES`.
- Added `WebSockets.wo` to `DynamicElements_COMPONENTS`.

### `Testing/DynamicElements/Resources/Info-DynamicElements.plist`

- Added `GSWWebSocket*` keys: `GSWWebSocketEnabled=YES`, `GSWWebSocketPingInterval=10`, `GSWWebSocketPongTimeout=3`, `GSWWebSocketIdleTimeout=60`, `GSWWebSocketMaxLifetime=3600`, `GSWWebSocketMaxConnections=50`, `GSWWebSocketMaxMessageSize=1048576`, `GSWWebSocketSendQueueMaxBytes=1048576`, `GSWWebSocketSendQueueMaxMessages=1000`.

### `Testing/DynamicElements/INSTALL`

- Added a "WebSocket demo" section documenting the demo URL, configuration, and the `reduceIdleTimeout` action.

### `Tests/gsweb/WebSocketFrameCodec/GNUmakefile`

- New test directory with a `GNUmakefile` for the `general` test tool.

### `Tests/gsweb/WebSocketFrameCodec/general.m`

- New unit test program for `GSWWebSocketFrameCodec`: frame encode/decode round-trips (7-bit, 16-bit, 64-bit length fields), client masking (RFC 6455 §5.7 example vectors), ping/pong/close handling, message fragmentation and reassembly, protocol error detection, and `Sec-WebSocket-Accept` key derivation (RFC 6455 §1.3 vector). Uses the `Testing.h` harness with inline `PASS` macros.

### `Tests/gsweb/GNUmakefile`

- New aggregate makefile for the `Tests/gsweb` directory; includes `gsweb.make` and links `-lWebObjects`.

### `GNUmakefile` (repo root)

- Added `Tests` to `SUBPROJECTS` so the test directory is built with the top-level `make`.

### `README`

- Added a "URL scheme with WO Names" section documenting the `.woa` suffix requirement and the WebSocket URL pattern. Added a reference to `WebSocketAuthoringGuide.md` in the "Initial reading" section.

## Apache2 Adapter

6 files changed, 290 lines added:

- `GSWAdaptors/Apache2/gsw_private.h` — 3 new `gsw_cfg` fields (`ws_enabled`, `ws_max_connections`, `ws_connections`), `DEFAULT_WS_ENABLED`/`DEFAULT_WS_MAX_CONNECTIONS` defines, `gsw_is_ws_upgrade()` prototype.
- `GSWAdaptors/Apache2/gsw_config.c` — init/merge of the new fields in all 4 create/merge functions.
- `GSWAdaptors/Apache2/gsw_cmds.c` — `set_ws_enabled` (FLAG) + `set_ws_max_connections` (TAKE1) handlers, 2 command-table entries, both `RSRC_CONF`.
- `GSWAdaptors/Apache2/mod_gsw.c` — `gsw_is_ws_upgrade()`, `gsw_ws_conn_cleanup()` (returns `apr_status_t`, registered for both plain and child cleanup slots), `gsw_translate_name()` (enabled check → 404, no-upgrade → 426, find_app → 404, connection cap → 503, pool cleanup decrement, `proxy:ws://` rewrite with IPv6 brackets, query CR/LF → 400, `PROXYREQ_REVERSE` + `proxy-server` handler, `X-Forwarded-Proto` + `x-webobjects-adaptor-version` headers); hook registered with successor `mod_proxy.c`, `APR_HOOK_FIRST`.
- `GSWAdaptors/Apache2/gsw_handler.c` — ws upgrade request reaching the one-shot handler → 501 + log.
- `GSWAdaptors/README.txt` — WebSocket section (URL scheme, required modules, directives, capacity, timeouts, TLS/wss, restart behavior).

## Design Decisions

- **One WebSocket I/O thread** with its own run loop (no dispatch_source — not reliably available on GNUstep/FreeBSD targets). Non-blocking writes with write-readiness; single writer per socket.
- **Endpoint callbacks run on the I/O thread.** Send-queue caps drop slow clients (close 1013).
- **101 response bypasses `GSWResponse`** entirely (raw write via new `GSWHTTPIO` method) because `_finalizeInContext:` adds cache/load headers that must not appear on a 101.
- **`readDataLine` never reads past the end of headers**, so no early client bytes are lost at socket handover.
- **Bus interface**: v1 ships the protocol only (no implementation); multi-instance deployments silently drop cross-instance messages (documented prominently).
- **`isUsingWebServer` mechanism**: `GSWRequest initWithMethod:uri:httpVersion:headers:content:userInfo:` sets it from the `GSWHTTPHeader_AdaptorVersion` header (`x-gsweb-adaptor-version` / `x-webobjects-adaptor-version`); mod_gsw sets `x-webobjects-adaptor-version` on proxied requests, so proxied requests are correctly detected.
- **`GSWApplication` holds a `_webSocketManager` ivar** (DESTROYed in dealloc) and a `-webSocketManager` accessor; the manager is only created in multi-thread mode (single-thread `ws` requests get 503).
- **`webSocketBasePath`** in the test app uses `[request adaptorPrefix]` + `[request applicationName]` + `.woa` + `[request applicationNumber]` to build the WebSocket base path, handling any application number for Apache2 multi-app deployments.

## Build Notes

- `GSWeb/GNUmakefile` has `ADDITIONAL_OBJCFLAGS = -Werror-implicit-function-declaration` — new code must be warning-clean.
- `WO*` headers in `GSWeb/` are symlinks to `GSW*` equivalents — edit the `GSW*` originals only.
- `GSWWebSocketManager` is NOT in the WO compat header — it stays `GSWWebSocketManager` even in WO-named code.
- `webSocketManager` returns `id` (declared in `GSWApplication.h`).

## Verification

- All 13 node integration tests pass (handshake, text/binary echo, broadcast, ping/pong, close codes, fragmentation, slow-client drop, reconnect-with-`since`).
- Browser test page works: `wsBasePath` renders correctly, WebSocket connects, echo works, broadcast works.
- "Reduce timeout" button works via `WOForm`/`WOSubmitButton` dynamic elements.
- Build verified green: both `GSWeb` and `WebObjects` frameworks compile and link. All five WebSocket sources compile with zero warnings.
- The Apache adapter was built and verified on FreeBSD; non-WebSocket code works.
