# The connection to Brim

How the probe reaches Brim without ever holding up the app.

## Overview

The probe runs inside someone else's app, on whichever thread called into Foundation Models. Brim may be missing, slow, restarted or gone. Whatever happens to Brim, the app must not wait for it or crash because of it.

### The socket's path

``ProbeSocketPath`` finds Brim's socket. During development, `BRIM_SOCKET` gives the path when it's set. Otherwise the socket is in Brim's container under the Mac's home, which the simulator gives as `SIMULATOR_HOST_HOME`. A path longer than a socket's 103 bytes counts as no path, as it does when neither variable is set. Without a path, there's nothing to make a client for.

### Sending

``ProbeClient/send(_:)`` hands the event to the client's serial queue and returns. Everything else happens on that queue. The event is encoded to its line and kept in a ``DropOldestBuffer``, which holds 1,024 lines by default. When the buffer is full, the oldest line is dropped and counted. The line being written leaves the buffer before its first byte goes out, so a drop never cuts a line in half.

Brim closes a connection on a line longer than 1 MiB, ``ProbeClient/maxLineLength``, so such a line would never get through. The client refuses the line, and counts it as a drop.

The socket is non-blocking and never raises `SIGPIPE`. A write interrupted by a signal is simply made again. When the socket is full, the client waits for room with the connection's write source, and goes on from where the line stopped. The source is cancelled when the connection goes. The descriptor is closed only then, once dispatch has stopped watching it. ``ProbeClient/close()`` disconnects and discards what's queued, and later sends do nothing. A client that's let go without a call to `close()` disconnects too.

The client writes through a ``ProbeConnection``, which the client's ``ProbeClient/Connect`` opens. That's the socket, unless the client is given another connection. The client's retries wait on its ``ProbeClient/ScheduleRetry``, which is a timer on its queue by default. The tests give the client a connection in memory and retries that they fire, so its rules run with no socket and no clock.

### Brim missing, and back

The client connects when it first has something to send. When nothing listens, the client tries again after 0.25, 0.5, 1, 2 and 4 seconds, then every 5 seconds. A failed connect costs microseconds, and a Brim started after the app hears from the app within seconds. Only one retry waits at a time. While it waits, sends only add to the buffer.

The attempts are counted from the last event written whole, not from the last connection or report. A Brim that accepts and closes before an event gets through therefore can't make the client spin.

### Losing Brim

Any other failed write means that Brim has gone. The client disconnects and retries. An event cut off part way is kept, and it's sent again whole on the next connection. Brim discards a line that its probe never finished.

Every connection after the first opens with a status report. So does a first connection after drops. The probe builds the report from its current state and the drops not yet reported, so a restarted Brim learns what it's talking to before anything else. Drops made while connected are reported once the queue drains, after the events still queued, so under load a report never goes between every line. The drops are acknowledged once the report is written whole. A report that's cut off is built again for the next connection, with the drops made since.

### Telling the probe

``ProbeClient/Statistics`` give what's connected, queued, sent and dropped. A ``ProbeClient/StateHandler`` is told when the connection comes up, with the drops it reports. The handler is also told when the connection goes down, with the failed call and its `errno`. It hears only the changes, not every failed retry, so that the probe can log them.

The handler and the ``ProbeClient/StatusReport`` are called on the client's queue, so neither may call back into the client. ``ProbeClient/statistics()`` and ``ProbeClient/close()`` wait on that queue.
