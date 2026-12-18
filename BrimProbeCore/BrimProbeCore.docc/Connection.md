# The connection to Brim

How the probe reaches Brim without ever holding up the app.

## Overview

The probe runs inside someone else's app, on whichever thread called into Foundation Models. Whatever happens to Brim, missing, slow, restarted or gone, the app must not wait for it or crash because of it.

### The socket's path

``ProbeSocketPath`` finds Brim's socket: `BRIM_SOCKET` when it's set, for development; else Brim's container under the Mac's home, which the simulator gives as `SIMULATOR_HOST_HOME`. A path longer than a socket's 103 bytes is no path, as when neither variable is set, so there's nothing to make a client for.

### Sending

``ProbeClient/send(_:)`` hands the event to the client's serial queue and returns. Everything else happens there: the event is encoded to its line and kept in a ``DropOldestBuffer``, 1,024 lines by default. When the buffer is full, the oldest line is dropped and counted. The line being written leaves the buffer before its first byte goes out, so a drop never cuts a line in half.

Brim closes a connection on a line longer than 1 MiB, ``ProbeClient/maxLineLength``, so such a line would never get through. The client refuses it, and counts it as a drop.

The socket is non-blocking and never raises `SIGPIPE`, and a write interrupted by a signal is simply made again. When the socket is full, the client waits for room with the connection's write source, and goes on from where the line stopped. The source is cancelled when the connection goes, and the descriptor is closed only then, once dispatch has stopped watching it. ``ProbeClient/close()`` disconnects and discards what's queued, and later sends do nothing; a client let go without it disconnects too.

The client writes through a ``ProbeConnection``, which its ``ProbeClient/Connect`` opens: the socket, unless it's given another. Its retries wait on its ``ProbeClient/ScheduleRetry``, by default a timer on its queue. The tests give it a connection in memory and retries they fire, so its rules run with no socket and no clock.

### Brim missing, and back

The client connects when it first has something to send. When nothing listens, it tries again after 0.25, 0.5, 1, 2 and 4 seconds, then every 5: a failed connect costs microseconds, and a Brim started after the app hears from it within seconds. Only one retry waits at a time, and sends while it waits only add to the buffer.

The attempts are counted from the last event written whole, not from the last connection or report, so a Brim that accepts and closes before an event gets through can't make the client spin.

### Losing Brim

Any other failed write means Brim has gone: the client disconnects and retries. An event cut off part way is kept and sent again whole on the next connection; Brim discards a line its probe never finished.

Every connection after the first, and a first one after drops, opens with a status report, built by the probe from its current state and the drops not yet reported. A restarted Brim learns what it's talking to before anything else. Drops made while connected are reported once the queue drains, after the events still queued, so under load a report never goes between every line. The drops are acknowledged once the report is written whole; a report cut off is built again for the next connection, with the drops made since.

### Telling the probe

``ProbeClient/Statistics`` give what's connected, queued, sent and dropped. A ``ProbeClient/StateHandler`` is told when the connection comes up, with the drops it reports, or goes down, with the failed call and its `errno`; only the changes, not every failed retry, for the probe to log.

The handler and the ``ProbeClient/StatusReport`` are called on the client's queue, so neither may call back into the client: ``ProbeClient/statistics()`` and ``ProbeClient/close()`` wait on that queue.
