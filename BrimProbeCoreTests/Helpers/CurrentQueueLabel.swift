import Dispatch

/// The label of the queue the caller runs on.
func currentQueueLabel() -> String {
    String(cString: __dispatch_queue_get_label(nil))
}
