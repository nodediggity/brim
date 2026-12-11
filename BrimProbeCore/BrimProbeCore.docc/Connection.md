# The connection to Brim

How the probe reaches Brim without ever holding up the app.

## Overview

The probe runs inside someone else's app, on whichever thread called into Foundation Models. Whatever happens to Brim, missing, slow, restarted or gone, the app must not wait for it or crash because of it.

### The socket's path

``ProbeSocketPath`` finds Brim's socket: `BRIM_SOCKET` when it's set, for development; else Brim's container under the Mac's home, which the simulator gives as `SIMULATOR_HOST_HOME`. A path longer than a socket's 103 bytes is no path, so the probe runs without a client, as it does when neither variable is set.

### Sending

``ProbeClient/send(_:)`` hands the event to the client's serial queue and returns. Everything else happens there: the event is encoded to its line and kept in a ``DropOldestBuffer``, 1,024 lines by default. When the buffer is full, the oldest line is dropped and counted. The line being written leaves the buffer before its first byte goes out, so a drop never cuts a line in half.

The socket is non-blocking and never raises `SIGPIPE`. When it's full, the client waits for room with a one-shot write source and goes on from where the line stopped. ``ProbeClient/close()`` disconnects and discards what's queued, and later sends do nothing.

### Brim missing, and back

The client connects when it first has something to send. When nothing listens, it tries again after 0.25, 0.5, 1, 2 and 4 seconds, then every 5: a failed connect costs microseconds, and a Brim started after the app hears from it within seconds. Only one retry waits at a time, and sends while it waits only add to the buffer.

The attempts are counted from the last complete write, not the last connection, so a Brim that accepts and closes at once can't make the client spin.

### Losing Brim

A write that fails other than for a full socket means Brim has gone: the client disconnects and retries. An event cut off part way is kept and sent again whole on the next connection; Brim discards a line its probe never finished.

Every connection after the first, and a first one after drops, opens with a status report, built by the probe from its current state and the drops not yet reported. A restarted Brim learns what it's talking to before anything else. The drops are acknowledged once the report is written whole; a report cut off is built again for the next connection, with the drops made since.

### Telling the probe

``ProbeClient/Statistics`` give what's connected, queued, sent and dropped. A ``ProbeClient/StateHandler`` is told on the client's queue when the connection comes up, with the drops it reports, or goes down, with the failed call and its `errno`; only the changes, not every failed retry. The probe logs them.
