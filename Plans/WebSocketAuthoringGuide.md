# WebSocket Endpoint Authoring Guide

This guide explains how to write WebSocket endpoints for GSWeb applications,
how identity and security work, how clients should reconnect, and how message
resume is implemented. It corresponds to §2, §4.3, §7, §8, and §9 of
`WebSocketPlan.md`.

## 1. URL scheme

A WebSocket endpoint is reached at:

    /wo/<App>.woa/<N>/ws/<endpoint-class>[/<extra-path-parts>]

- `ws` is the request-handler key (same name in GSW and WO spelling).
- The first path part after `/ws/` is the endpoint class name:
  `/ws/Chat` instantiates the `Chat` class.
- Extra path parts are available to the endpoint via
  `-[GSWRequest requestHandlerPathArray]` (e.g. `/ws/Chat/room7` →
  `@[@"Chat", @"room7"]`).
- `<N>` selects the instance: `0` lets the Apache balancer choose, a positive
  number pins the instance.

Availability (plan §1):

- **Apache2 adapter only.** The standalone `GSWWebServer` does not support
  WebSockets.
- **Multi-thread mode only.** In single-thread mode the app never creates the
  manager and a `ws` handshake is rejected with HTTP 503.

## 2. Writing an endpoint

Implement the `GSWWebSocketEndpoint` protocol (`GSWeb/GSWWebSocketEndpoint.h`).
One endpoint instance is created per connection and destroyed when the
connection closes.

```objc
#import <GSWeb/GSWWebSocketEndpoint.h>
#import <GSWeb/GSWWebSocketConnection.h>

@interface Chat : NSObject <GSWWebSocketEndpoint>
{
  GSWWebSocketConnection* connection;   /* ASSIGN, not retained long-term */
  NSOperationQueue* workQueue;
}
@end

@implementation Chat

-(void)dealloc { DESTROY(connection); DESTROY(workQueue); [super dealloc]; }

/* Optional: called on the worker thread during the handshake, before the
 * 101 is sent. Return NO to reject the connection (the handshake fails
 * with 403). */
-(BOOL)webSocketShouldAccept:(GSWRequest*)request
{
  /* The Origin check has already been applied by the request handler.
   * Add your own authentication here, e.g. check the session cookie
   * or a ?ticket=... query parameter (see §4). */
  return YES;
}

/* Required: connection established (101 sent). Runs on the worker thread. */
-(void)webSocketDidOpen:(GSWWebSocketConnection*)conn
{
  ASSIGN(conn, connection);           /* borrow; the manager owns it */
  /* Resolve the user here (see §3), register under bus keys, and —
   * for resume — read the handshake request's ?since=<seq> (see §5). */
}

/* Required: a complete text message (fragments reassembled). I/O thread. */
-(void)webSocket:(GSWWebSocketConnection*)conn didReceiveText:(NSString*)text
{
  /* Do NOT block. Queue long work off-thread: */
  [workQueue addOperationWithBlock:^{
      NSString* reply = [self processMessage:text];   /* app code */
      [conn sendText:reply];                          /* thread-safe */
  }];
}

/* Optional: a complete binary message. I/O thread. */
-(void)webSocket:(GSWWebSocketConnection*)conn didReceiveData:(NSData*)data
{
}

/* Optional: ping received. The manager auto-pongs; this is notification only. */
-(void)webSocket:(GSWWebSocketConnection*)conn didReceivePing:(NSData*)payload
{
}

/* Required: connection closed. I/O thread. code is the RFC 6455 close code. */
-(void)webSocket:(GSWWebSocketConnection*)conn
       closeCode:(int)code
          reason:(NSString*)reason
{
  /* Unregister from bus keys, release per-connection state.
   * The endpoint is released right after this call returns. */
}

@end
```

Register nothing: the endpoint class is resolved purely from the URL, like a
direct action class. Just make sure the class is linked into the application.

## 3. Threading rules (plan §8)

**All callbacks except `webSocketShouldAccept:` and `webSocketDidOpen:` run on
the manager's single I/O thread.** `webSocketShouldAccept:` and
`webSocketDidOpen:` run on the worker thread (the thread that handled the HTTP
upgrade request). This has consequences:

- **Never block the I/O thread.** Long work (databases, network, CPU) must be
  dispatched to your own queue (e.g. an `NSOperationQueue`), then come back
  via `sendText:`/`sendData:`, which are thread-safe. `webSocketShouldAccept:`
  and `webSocketDidOpen:` run on the worker thread instead; keep them brief too,
  since the worker thread is shared with the HTTP request that performed the
  upgrade.
- **Neither the I/O thread nor the worker thread is a main thread, and neither
  has a default editing context.** Endpoints touching shared state need their own
  synchronization or their own editing contexts (create one in `webSocketDidOpen:`,
  release it in `webSocket:closeCode:reason:`).
- **Callbacks are synchronous with the read that triggered them**, so message
  order per connection is preserved without locking.
- A slow callback delays reads for *all* connections on the instance. Keep
  callbacks cheap; the send-queue caps protect against slow *clients*, not
  slow endpoints.

Public connection API (thread-safe, callable from any thread):

    -(void)sendText:(NSString*)text;
    -(void)sendData:(NSData*)data;
    -(void)closeWithCode:(int)code reason:(NSString*)reason;
    -(NSString*)userID;
    -(NSString*)subprotocol;
    -(GSWRequest*)handshakeRequest;

## 4. Identity and security (plan §7)

- **Handshake identity**: browsers send cookies on the WebSocket handshake, so
  the wosid session cookie identifies the user. The session → user mapping is
  resolved once at accept time and stored on the connection (`userID`). The WO
  session is **not** held for the socket's lifetime — sessions time out
  independently; the socket may outlive the session.
- **Origin checking**: the request handler always checks `Origin` (falling back
  to `Referer`) against the policy before the endpoint is consulted. The
  default policy compares the origin host with `-[GSWRequest publicHost]` (the
  public host, not the backend `Host` the instance sees behind the proxy).
  `GSWWebSocketAllowedOrigins` extends the list (comma-separated).
- **Non-browser / cross-origin clients — ticket pattern**: have a direct
  action issue a one-time token (stored in the session or a short-lived
  table); the client passes it as `?ticket=...` in the handshake URL; validate
  and consume it in `webSocketShouldAccept:`. Because the URL appears in
  Apache access logs, tickets must be single-use and short-lived (seconds).
- **TLS**: wss requires TLS in front (Apache terminates it). The framework
  sees plain TCP; `X-Forwarded-Proto` tells it the original scheme. Nothing to
  do in endpoint code.
- **Limits** (configurable, plan §6): max connections per instance, per-message
  size cap (violation → close 1009), per-connection send-queue caps (slow
  client → close 1013), idle ping/pong (no pong → close 1011), idle timeout
  (→ close 1000), hard maximum lifetime (→ close 1001).

## 5. Resume after restarts (plan §2, §9)

An instance restart drops all sockets; mod_proxy closes the client side. To
recover missed messages:

- Sequence numbers belong to a **stream owned by the endpoint** (typically one
  per user or channel), **not** to a connection. The manager neither assigns
  nor interprets sequence numbers and adds no envelope.
- The endpoint assigns the numbers, stores replayable messages in its own
  persistent store (e.g. a per-user table), and embeds the number in its own
  message format, e.g. JSON `{"seq": 42, ...}`.
- The client remembers the last sequence number it processed and passes
  `?since=<seq>` in the reconnect handshake URL.
- In `webSocketDidOpen:`, read the handshake request:

  ```objc
  -(void)webSocketDidOpen:(GSWWebSocketConnection*)conn
  {
    GSWRequest* hs = [conn handshakeRequest];
    NSString* since = [hs formValueForKey:@"since"];  /* or parse the query */
    if (since != nil)
      {
        /* Replay everything after <seq> from the endpoint's store. */
      }
  }
  ```

- Pinning: a reconnect to `/wo/<App>.woa/<N>/ws/...` with `N > 0` reaches the
  same instance if alive; with `N = 0` the balancer picks one. If the previous
  instance is gone the replay-from-store handles the gap. A handshake that
  hits a dead instance fails and the client retries with backoff (there is no
  server-side retry for handshakes).

## 6. Client reconnection guidance

Clients should reconnect with **exponential backoff plus jitter**, e.g.:

```js
(function connect(attempt) {
  var since = localStorage.getItem("lastSeq") || 0;
  var ws = new WebSocket("wss://host/wo/MyApp.woa/0/ws/Chat?since=" + since);
  ws.onopen = function () { attempt = 0; };
  ws.onmessage = function (ev) {
    var msg = JSON.parse(ev.data);
    localStorage.setItem("lastSeq", msg.seq);   // remember for resume
    handle(msg);
  };
  ws.onclose = function () {
    var delay = Math.min(30000, 500 * Math.pow(2, attempt)) * (0.5 + Math.random());
    setTimeout(function () { connect(attempt + 1); }, delay);
  };
})(0);
```

- Backoff: start around 0.5 s, double each attempt, cap near 30 s, and always
  add random jitter so a fleet of clients does not reconnect in sync after a
  restart.
- Update the remembered sequence number only after the message has really been
  processed.
- Send application-level heartbeats if you need them; the server pings on its
  own (`GSWWebSocketPingInterval`) and closes sockets that miss the pong.

## 7. Multi-instance fan-out (plan §4.4)

The manager's registry is per-instance. To reach a client whose socket lives
on another instance, implement `GSWWebSocketBus` (`GSWeb/GSWWebSocketBus.h`)
and name the class in the `GSWWebSocketBus` app option:

    -(void)publishText:(NSString*)text toKey:(NSString*)key;   /* to all instances */
    -(void)deliverText:(NSString*)text toKey:(NSString*)key;   /* locally, per key */

- Connections register under keys (app-defined, e.g. `@"user:42"`,
  `@"room:7"`); the manager adds the `user:<id>` key automatically.
- Send with `-[GSWWebSocketManager sendText:toKey:]`: local connections are
  served directly, and the manager publishes to the bus for other instances.
- **v1 ships the protocol and a no-op default only.** With more than one
  instance, the no-op bus **silently drops messages for users connected to
  other instances**. Implement a real bus (e.g. over a database, MQ, or UDP)
  for multi-instance deployments.

## 8. Configuration reference (plan §6)

Set in the app's `.woa`/`.gsa` or via `GSWApplication` options:

| Option | Default | Meaning |
|---|---|---|
| `GSWWebSocketEnabled` | off | Master switch; off → `ws` URLs get an error |
| `GSWWebSocketMaxConnections` | `500` | Per instance; excess handshakes → 503 |
| `GSWWebSocketMaxMessageSize` | `1048576` | Reassembled message cap; violation → close 1009 |
| `GSWWebSocketSendQueueMaxBytes` | `1048576` | Per-connection; overflow → close 1013 |
| `GSWWebSocketSendQueueMaxMessages` | `1000` | Per-connection; overflow → close 1013 |
| `GSWWebSocketPingInterval` | `30` (s) | Server ping cadence |
| `GSWWebSocketPongTimeout` | `10` (s) | No pong within this after a ping → close 1011 |
| `GSWWebSocketIdleTimeout` | `300` (s) | No traffic at all → close 1000 |
| `GSWWebSocketMaxLifetime` | `86400` (s) | Hard cap on one connection → close 1001 |
| `GSWWebSocketAllowedOrigins` | (same public host) | Origin policy (§4) |
| `GSWWebSocketBus` | (none) | Class name of a `GSWWebSocketBus` implementation |

Keep `GSWWebSocketMaxConnections` consistent with the Apache worker pool: see
the WebSocket section of `GSWAdaptors/README.txt` for the adapter-side
directives (`WOWebSocketEnabled`, `WOWebSocketMaxConnections`) and the
`MaxRequestWorkers` sizing rules.
