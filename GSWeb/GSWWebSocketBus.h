/** GSWWebSocketBus.h - <title>GSWeb: Protocol GSWWebSocketBus</title>

    Copyright (C) 2026 Free Software Foundation, Inc.

    This file is part of the GNUstep Web Library.

    <license>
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
    </license>
**/

#ifndef _GSWWebSocketBus_h__
#define _GSWWebSocketBus_h__

/*
 * GSWWebSocketBus is a protocol for multi-instance message fan-out.
 *
 * The manager's connection registry is per-instance. To deliver a message
 * to a client whose socket lives on another instance, the manager publishes
 * to the bus, and each instance's bus implementation delivers messages for
 * local keys to the local registry.
 *
 * Keys are app-defined strings (e.g. @"user:42", @"room:7").
 *
 * v1 ships a no-op implementation only. With more than one instance, the
 * no-op bus silently drops messages for users connected to other instances.
 * A PostgreSQL LISTEN/NOTIFY or Redis pub/sub implementation is the
 * recommended follow-up.
 */
@protocol GSWWebSocketBus <NSObject>

/*
 * Deliver a message to every connection registered under the key on any
 * instance. No-op if nobody is registered.
 */
-(void)publishText:(NSString*)text toKey:(NSString*)key;

/*
 * Called on this instance when the bus delivers a message for a local key.
 * The implementation should look up local connections under the key and
 * deliver the text to each.
 */
-(void)deliverText:(NSString*)text toKey:(NSString*)key;

@end

#endif // _GSWWebSocketBus_h__
