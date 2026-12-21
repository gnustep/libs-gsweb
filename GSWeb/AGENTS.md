# GSWeb Build System Notes

## WO Compatibility Headers

The WO*.h files are symlinks to WebObjects.h, created automatically by the makefile.

**Do not create these files manually.** Instead, add the filename to the `WO_HEADER_FILES` list in `GNUmakefile`.

The mechanism is in `Makefile.postamble`:

```makefile
WebObjects.h: WebObjects/WebObjects.h
	$(ECHO_NOTHING)cp WebObjects/WebObjects.h .;$(END_ECHO)

$(WO_HEADER_FILES): WebObjects.h
	$(ECHO_NOTHING)$(LN_S) WebObjects.h $@;$(END_ECHO)
```

So when you need to add a new WO compatibility header:
1. Add the filename to `WO_HEADER_FILES` in `GNUmakefile`
2. The makefile will create the symlink automatically during build

## Example: Adding GSWAdminAction

To add a new class `GSWAdminAction` with a WO compatibility header:

1. Create the implementation files:
   - `GSWAdminAction.h` (the actual header)
   - `GSWAdminAction.m` (the implementation)

2. Add the naming define to `GSWWOCompatibility.h`:
   ```objc
   #define GSWAdminAction			WOAdminAction
   ```

3. Add to `GNUmakefile`:
   ```makefile
   GSW_OBJC_FILES = \
       ...
       GSWAdminAction.m \
       ...
   
   GSW_HEADER_FILES = \
       ...
       GSWAdminAction.h \
       ...
   
   WO_HEADER_FILES = \
       ...
       WOAdminAction.h \
       ...
   ```

4. The makefile will create `WOAdminAction.h -> WebObjects.h` automatically

## Code Style

- Method bodies should end with `}`, not `};`
- Do not add unnecessary semicolons after method closing braces
- Write clean, modern Objective-C code
- Do not include `$Revision$` or `$Date$` lines in file headers

The .woo files are essentially unused beyond encoding detection. The original WebObjects framework likely used them for more (component metadata, associations, etc.), but the GNUstep Web implementation only extracts the encoding.
And because we are defaulting to UTF-8 we do not need them.

## URL Structure, Session IDs and Request Handlers

GSWeb uses **URL-based sessions**: the session ID lives in the URL path, not in a cookie.
Every link and form action the framework generates therefore carries the session ID, and the
session ID is carried back on every subsequent request. Understanding this is essential when
debugging "confused" navigation or malformed URLs.

### Naming conventions

Two naming conventions exist, selected by the entry point that starts the application
(see `GSWApplication.h` / `GSWApplication.m`):

| Entry point | `GSWebNamingConv` | Meaning |
|-------------|-------------------|---------|
| `WOApplicationMain` | `WONAMES_INDEX` (1) | WebObjects-compatible names (`WebObjects`, `.woa`, `.wo`, `wo`, `wosid`, …) |
| `GSWApplicationMain` | `GSWNAMES_INDEX` (0) | GSWeb-native names (`GSWeb`, `.gswa`, `.gswc`, `cr`, `gswsid`, …) |

The global `GSWebNamingConv` indexes the two-element arrays in `GSWConstants.m`
(`GSWApplicationSuffix`, `GSWPageSuffix`, `GSWKey_*`, request-handler keys, etc.).
`GSWebNamingConvInversed` flips between the two. **Most GSWeb apps run under the WO
convention**, so the examples below use WO names.

### URL layout

A GSWeb/WO request URL has this shape:

```
http://host:port/<urlPrefix>/<AppName>.woa/<instanceNumber>/<requestHandlerKey>/<requestHandlerPath>
```

Example (WO convention):

```
http://172.16.3.1:5000/WebObjects/GSWMonitor.woa/0/wo/117A286B00000000CFF61B7AEC4273D27B84D27A65038FD8/3.0.9
```

Segment by segment:

| Segment | Value (example) | Source |
|---------|----------------|--------|
| `<urlPrefix>` | `WebObjects` | `GSWURLPrefix[GSWebNamingConv]` |
| `<AppName>.woa` | `GSWMonitor.woa` | application name + `GSWApplicationPSuffix` |
| `<instanceNumber>` | `0` | application/instance number (`GSWKey_InstanceID`) |
| `<requestHandlerKey>` | `wo` | selects the request handler (see below) |
| `<requestHandlerPath>` | `117A286B…/3.0.9` | everything after the handler key, split on `/` |

The **request handler path** is itself a `/`-separated list. `-[GSWRequest _uriElements]`
(`GSWRequest.m`) walks it positionally:

1. An optional **page name** — recognized only if the segment carries the page suffix
   (`.wo` / `.gswc`).
2. The **session ID** — the next segment (a 40-character hex string, e.g.
   `117A286B00000000CFF61B7AEC4273D27B84D27A65038FD8`).
3. The **sender ID** — the following segment, of the form `<contextID>.<elementID>`
   (e.g. `3.0.9` → context ID `3`, element ID `0.9`).

Because the session ID is positional, **editing or truncating the URL by hand easily shifts
these positions** and makes the framework misread the session/context/element IDs. This is
the usual cause of "it gets confused when I remove parts of the session ID."

### Key constants (`GSWConstants.m`)

| Constant | WO value | GSWeb value |
|----------|---------|-------------|
| `GSWKey_SessionID` | `wosid` | `gswsid` |
| `GSWKey_InstanceID` | `woinst` | `gswinst` |
| `GSWKey_ContextID` | `wocid` | `gswcid` |
| `GSWKey_ElementID` | `woeid` | `gsweid` |
| `GSWKey_PageName` | `wopage` | `gswpage` |
| `GSWKey_Data` | `wodata` | `gswdata` |
| `GSWKey_SubmitAction` | `WOSubmitAction` | `GSWSubmitAction` |
| `GSWKey_IsmapCoords` | `WOIsmapCoords` | `GSWIsmapCoords` |

### Request handler keys

The request handler key selects which handler processes the request
(`GSWConstants.m`, `GSWOPTValue_*RequestHandlerKey`):

| Handler | WO key | GSWeb key |
|---------|--------|-----------|
| Component | `wo` | `cr` |
| Resource | `wr` | `rr` |
| Direct action | `wa` | `dr` |
| Ajax | `ja` | `ja` |
| Stream action | `wis` | `sr` |
| Ping action | `womp` | `womp` |
| WebSocket | `ws` | `ws` |
| Static resource | `_wr_` | `_rr_` |

### Where the pieces live

- `GSWDynamicURLString` (`GSWDynamicURLString.m`) — parses (`_parse`) and re-composes (`_compose`)
  the URL into prefix / application name / application number / request handler key /
  request handler path / query string.
- `GSWRequest` (`GSWRequest.m`) — exposes `uri`, `adaptorPrefix`, `applicationName`,
  `applicationNumber`, `requestHandlerKey`, `requestHandlerPath`, `sessionID`, and the
  `_uriElements` / `uriOrFormOrCookiesElements` lookups that read the session/context/element
  IDs back out of the URL, form, or cookies.
- `GSWContext` (`GSWContext.m`) — holds the current `_url` and builds action/redirect URLs via
  `urlWithURLPrefix:…` and `directActionURLForActionNamed:…`.
