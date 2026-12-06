/*
   Copyright (C) 2007-2008 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Based on Apache2 Sample Module
      
   This file is part of the GNUstep Web Library.
   
   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Library General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.
   
   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Library General Public License for more details.
   
   You should have received a copy of the GNU Library General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
*/

#include "gsw_private.h"
#include "gsw_compat.h"   /* apr_parse_int64 fallback, mutex-perms shim */


/*--------------------------------------------------------------------------*/
/*                                                                          */
/* Module skeleton: the hook registrations and the module definition.  All  */
/* the implementation lives in the gsw_*.c files listed in GSW_SRCS and is  */
/* declared in gsw_private.h.                                               */
/*                                                                          */
/*--------------------------------------------------------------------------*/

/*--------------------------------------------------------------------------*/
/*                                                                          */
/* WebSocket routing hook.                                                  */
/*                                                                          */
/* For URIs of the form /wo/<App>.woa/<N>/ws/... that carry the WebSocket   */
/* upgrade headers, rewrite the request for mod_proxy so that Apache's      */
/* existing tunnel code relays the bytes to the backend instance.           */
/*                                                                          */
/* The hook is registered with a successor of mod_proxy.c and               */
/* APR_HOOK_FIRST so it runs before mod_proxy's own translate_name.         */
/*                                                                          */
/* "ws" is the correct scheme: "http" does NOT work because mod_proxy       */
/* drops the Upgrade header for http:// targets.                            */
/*                                                                          */
/*--------------------------------------------------------------------------*/
#ifndef GSW_WS_SCHEME
#define GSW_WS_SCHEME "ws"
#endif

int gsw_is_ws_upgrade(const request_rec *r)
{
  const char *up   = apr_table_get(r->headers_in, "Upgrade");
  const char *conn = apr_table_get(r->headers_in, "Connection");

  return (up != NULL) && (conn != NULL) &&
         (strcasecmp(up, "websocket") == 0) &&
         ap_find_token(r->pool, conn, "upgrade");
}

/*
 * Pool cleanup that decrements the per-config WebSocket connection counter
 * when the request pool is destroyed (i.e. when the tunnel ends).
 */
static apr_status_t gsw_ws_conn_cleanup(void *data)
{
  gsw_cfg *cfg = (gsw_cfg *) data;

  if (cfg->ws_connections > 0) {
    cfg->ws_connections--;
  }
  return APR_SUCCESS;
}

static int gsw_translate_name(request_rec *r)
{
  char           app_name[MAX_NAME_LENGTH];
  char           rest[MAX_URL_LENGTH];
  int            inst = -1;
  gsw_app_conf * app;
  gsw_cfg      * cfg;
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

  cfg = our_dconfig(r);

  if (!cfg->ws_enabled) {
    return HTTP_NOT_FOUND;         /* master switch is off */
  }

  if (!gsw_is_ws_upgrade(r)) {
    return HTTP_UPGRADE_REQUIRED;  /* 426 */
  }

  app = find_app(r);
  if (app == NULL) {
    return HTTP_NOT_FOUND;
  }

  /*
   * Connection cap: increment the counter and reject if the limit is
   * exceeded.  A pool cleanup decrements the counter when the tunnel
   * ends (the request pool is destroyed when the connection closes).
   */
  if (cfg->ws_max_connections > 0) {
    cfg->ws_connections++;
    if (cfg->ws_connections > cfg->ws_max_connections) {
      cfg->ws_connections--;
      return HTTP_SERVICE_UNAVAILABLE;   /* 503 */
    }
    apr_pool_cleanup_register(r->pool, cfg, gsw_ws_conn_cleanup, gsw_ws_conn_cleanup);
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

/*--------------------------------------------------------------------------*/
/*                                                                          */
/* Which functions are responsible for which hooks in the server.           */
/*                                                                          */
/*--------------------------------------------------------------------------*/
/*
 * Each function our module provides to handle a particular hook is
 * specified here.  The functions are registered using
 * ap_hook_foo(name, predecessors, successors, position)
 * where foo is the name of the hook.
 *
 * The args are as follows:
 * name         -> the name of the function to call.
 * predecessors -> a list of modules whose calls to this hook must be
 *                 invoked before this module.
 * successors   -> a list of modules whose calls to this hook must be
 *                 invoked after this module.
 * position     -> The relative position of this module.  One of
 *                 APR_HOOK_FIRST, APR_HOOK_MIDDLE, or APR_HOOK_LAST.
 *                 Most modules will use APR_HOOK_MIDDLE.  If multiple
 *                 modules use the same relative position, Apache will
 *                 determine which to call first.
 *                 If your module relies on another module to run first,
 *                 or another module running after yours, use the
 *                 predecessors and/or successors.
 *
 * The number in brackets indicates the order in which the routine is called
 * during request processing.  Note that not all routines are necessarily
 * called (such as if a resource doesn't have access restrictions).
 * The actual delivery of content to the browser [9] is not handled by
 * a hook; see the handler declarations below.
 */
static void gsw_register_hooks(apr_pool_t *p)
{
    /*
     * The bookkeeping cells (instance_count, last_app_index) live in the
     * server-level gsw_cfg and are initialized by gsw_create_server_config;
     * there is nothing global to reset here any more.
     */
    ap_hook_pre_config(gsw_pre_config, NULL, NULL, APR_HOOK_MIDDLE);
    ap_hook_post_config(gsw_post_config, NULL, NULL, APR_HOOK_MIDDLE);
    ap_hook_open_logs(gsw_open_logs, NULL, NULL, APR_HOOK_MIDDLE);
    ap_hook_child_init(gsw_child_init, NULL, NULL, APR_HOOK_MIDDLE);
    ap_hook_handler(gsw_handler, NULL, NULL, APR_HOOK_MIDDLE);

    /*
     * WebSocket routing: must run before mod_proxy's own translate_name so
     * that the rewritten filename (proxy:ws://...) is seen by mod_proxy.
     * The successor list ensures we are ordered before mod_proxy.c.
     */
    {
      static const char * const succ[] = { "mod_proxy.c", NULL };
      ap_hook_translate_name(gsw_translate_name, NULL, succ, APR_HOOK_FIRST);
    }
}

/*--------------------------------------------------------------------------*/
/*                                                                          */
/* Finally, the list of callback routines and data structures that provide  */
/* the static hooks into our module from the other parts of the server.     */
/*                                                                          */
/*--------------------------------------------------------------------------*/
/*
 * Module definition for configuration.  If a particular callback is not
 * needed, replace its routine name below with the word NULL.
 */
// With -fvisibility=hidden (see GNUmakefile.in) every symbol of this module
// is hidden from the dynamic symbol table except the one Apache looks up by
// name: gsw_module.  The visibility attribute must be on the definition, not
// the extern declaration in gsw_private.h.  (In Apache 2.4,
// AP_MODULE_DECLARE_DATA is exactly this attribute; it is written out
// explicitly so the symbol is exported on 2.2 as well.)
module gsw_module __attribute__((visibility("default"))) =
{
    STANDARD20_MODULE_STUFF,
    gsw_create_dir_config,    /* per-directory config creator */
    gsw_merge_dir_config,     /* dir config merger */
    gsw_create_server_config, /* server config creator */
    gsw_merge_server_config,  /* server config merger */
    gsw_cmds,                 /* command table */
    gsw_register_hooks,       /* set up other request processing hooks */
};
