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

/*--------------------------------------------------------------------------*/
/*                                                                          */
/* The content handler: dispatch /wo/<App>.woa/<instance>/... to a backend  */
/* instance, or render the status page for /wo/showapps.                    */
/*                                                                          */
/*--------------------------------------------------------------------------*/

/*
 * Sample content handler.  All this does is display the call list that has
 * been built up so far.
 *
 * The return value instructs the caller concerning what happened and what to
 * do next:
 *  OK ("we did our thing")
 *  DECLINED ("this isn't something with which we want to get involved")
 *  HTTP_mumble ("an error status should be reported")
 */
int gsw_handler(request_rec *r)
{
  gsw_app_conf   * app = NULL;
  gsw_cfg        * dcfg;
  char             data1[1024];
  char             data[1024];
  void           * user_data;
  int              handle_status = OK;
  void           * postdata = NULL;
  uint32_t         contentLen = 0;

  
//  ap_log_rerror(APLOG_MARK, APLOG_DEBUG, 0, r, "xx handler uri: %s", r->uri);

  if (strncmp(r->uri, "/wo/",4) != 0) {
//      ap_log_rerror(APLOG_MARK, APLOG_DEBUG, 0, r, "xx handler DECLINED");
      return DECLINED;
  }

  /*
   * Guard: if a WebSocket upgrade request on the "ws" key ever reaches the
   * one-shot handler (for example because mod_proxy is not loaded), it must
   * not be forwarded through the relay path — that path sends
   * "Connection: close" and would produce an invalid 101.  Return 501 with
   * a clear log message instead.
   */
  {
    char  app_name[MAX_NAME_LENGTH];
    char  rest[MAX_URL_LENGTH];
    int   inst = -1;

    if (gsw_parse_uri(r->uri, app_name, sizeof(app_name),
                      &inst, rest, sizeof(rest)) &&
        ((strncmp(rest, "ws/", 3) == 0) || (strcmp(rest, "ws") == 0)) &&
        gsw_is_ws_upgrade(r)) {
      ap_log_rerror(APLOG_MARK, APLOG_ERR, 0, r,
                    "gsw: WebSocket upgrade request %s reached the one-shot "
                    "handler; mod_proxy is probably not loaded. "
                    "Load mod_proxy and mod_proxy_http to support WebSockets.",
                    r->uri);
      return HTTP_NOT_IMPLEMENTED;   /* 501 */
    }
  }

  dcfg = our_dconfig(r);

  if (strncmp(r->uri, "/wo/showapps",12) == 0) {
    showApps(r, dcfg);
    return OK;
  }

  // Machine-readable status for scripts/monitoring.  The ?format=json query
  // argument is accepted but not required; the endpoint always answers JSON.
  if (strncmp(r->uri, "/wo/status",10) == 0) {
    showStatusJson(r, dcfg);
    return OK;
  }

  /*
    * We're about to start sending content, so we need to force the HTTP
    * headers to be sent at this point.  Otherwise, no headers will be sent
    * at all.  We can set any we like first, of course.  **NOTE** Here's
    * where you set the "Content-type" header, and you do so by putting it in
    * r->content_type, *not* r->headers_out("Content-type").  If you don't
    * set it, it will be filled in with the server's default type (typically
    * "text/plain").  You *must* also ensure that r->content_type is lower
    * case.
    *
    * We also need to start a timer so the server can know if the connexion
    * is broken.
    */
    
  
  app = find_app(r);

  if (app == NULL) {
    // no app matches the URI (or every instance is marked unreachable):
    // the old code fell through to the 504 at the bottom, which is what
    // you get when the *backend* is unreachable, not when the URI does not
    // name a configured app
    return HTTP_NOT_FOUND;
  }

  {
    int i;
    handle_status = OK;

    if (ap_setup_client_block(r, REQUEST_CHUNKED_ERROR) != OK) {
      ap_log_rerror(APLOG_MARK, APLOG_DEBUG, 0, r, "handle_request: DECLINED");
    } else {
      if (r->method_number == M_POST) {
        int body_rval;

        contentLen = get_content_len(r);
        body_rval = read_post_data(r, contentLen, r->pool, app, &postdata);
        if (body_rval == GSW_BODY_TOO_LARGE) {
          // the body exceeds WOMaxBodySize
          return HTTP_PAYLOAD_TOO_LARGE;
        }
        if (body_rval == GSW_BODY_ABORTED) {
          // the client went away mid-body; there is nothing to do
          return HTTP_BAD_REQUEST;
        }
      }

      // The retry loop: handle_request() returns BACKEND_DOWN when the
      // backend socket failed (connect refused, timeout, socket died
      // mid-headers) before any response was relayed.  Each BACKEND_DOWN
      // re-resolves the app, which skips the instance that was just marked
      // unreachable and picks the next candidate.  Anything else (OK, 302,
      // a mapped error status) ends the loop: the response has already been
      // relayed to the client, so retrying would emit a second,
      // interleaved response.
      for (i = 0; ((i < dcfg->retry_count) && (handle_status <= OK)); i++) {
        if (app == NULL) {
          // every instance of this app is marked unreachable; do not call
          // handle_request() with a NULL conf
          break;
        }
        handle_status = handle_request(r, app, postdata, contentLen);

        switch (handle_status) {
          case BACKEND_DOWN:
            // handle_request() already marked this instance unreachable;
            // only re-resolve the app here
            app = find_app(r);
            break;
          case DECLINED:
            break;
          case OK:
            return handle_status;
          case HTTP_MOVED_TEMPORARILY:
            return OK;                  // otherwise, we get a apache error doc!
          default:
            break;
        }
      }

      if ((handle_status > OK)) {
        return handle_status;
      }

      // fell through the retry loop: every attempt was BACKEND_DOWN (or the
      // app resolved to NULL).  handle_request() logged each attempt at
      // DEBUG; log the outcome here so the 504 is explainable.
      ap_log_rerror(APLOG_MARK, APLOG_DEBUG, 0, r,
                    "gsw: %s %s failed after %d attempt(s), returning 504",
                    r->method, r->uri, i);

    }
  }
    
    /*
     * If we're only supposed to send header information (HEAD request), we're
     * already there.
     */
//    if (r->header_only) {
////        return OK;
//        return 504;
//    }

    /*
     * We're all done, so cancel the timeout we set.  Since this is probably
     * the end of the request we *could* assume this would be done during
     * post-processing - but it's possible that another handler might be
     * called and inherit our outstanding timer.  Not good; to each its own.
     */
    /*
     * We did what we wanted to do, so tell the rest of the server we
     * succeeded.
     */
    return 504; // HTTP_GATEWAY_TIMEOUT
}

