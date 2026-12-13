import Darwin

/// The address `dlsym` finds for `name` in the process's images, searched in load order.
func defaultSymbol(_ name: String) -> UnsafeMutableRawPointer? {
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)
}
