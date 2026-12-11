import ObjectiveC

/// Runs an action when an object is deallocated, pure Swift objects included.
public enum DeallocationObserver {
    /// Held by the object, so it goes, and acts, as the object does.
    private final class Sentinel {
        let action: @Sendable () -> Void

        init(_ action: @escaping @Sendable () -> Void) {
            self.action = action
        }

        deinit { action() }
    }

    /// Calls `action` once, when `object` is deallocated; each observation adds an action. It runs during the deallocation,
    /// on the thread that released the last reference, so it should only hand off, and never touch the object.
    public static func observe(_ object: AnyObject, _ action: @escaping @Sendable () -> Void) {
        let sentinel = Sentinel(action)
        // The sentinel's address is unique to this observation while it lives.
        let key = UnsafeRawPointer(Unmanaged.passUnretained(sentinel).toOpaque())
        objc_setAssociatedObject(object, key, sentinel, .OBJC_ASSOCIATION_RETAIN)
    }
}
