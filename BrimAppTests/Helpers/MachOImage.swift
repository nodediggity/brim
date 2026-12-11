import Foundation
import MachO

/// What the tests read from a thin 64-bit Mach-O file's header, load commands and symbols.
struct MachOImage {
    struct Malformed: Error {}

    let magic: UInt32
    let cpuType: cpu_type_t
    let fileType: UInt32
    private(set) var platform: UInt32?
    private(set) var minimumOS: String?
    private(set) var loadedLibraries: [String] = []
    /// The functions dyld runs as it loads the image, by symbol name.
    private(set) var initialisers: [String] = []
    /// The names the image defines.
    var definedSymbols: Set<String> { Set(symbols.values) }
    private var symbols: [UInt64: String] = [:]

    init(_ data: Data) throws {
        let bytes = [UInt8](data)
        func read<T>(_ type: T.Type, at offset: Int) throws -> T {
            guard offset >= 0, offset + MemoryLayout<T>.size <= bytes.count else { throw Malformed() }
            return bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: T.self) }
        }
        func string(at offset: Int, before end: Int) throws -> String {
            guard offset >= 0, offset <= end, end <= bytes.count else { throw Malformed() }
            return String(decoding: bytes[offset..<end].prefix { $0 != 0 }, as: UTF8.self)
        }

        let header = try read(mach_header_64.self, at: 0)
        magic = header.magic
        cpuType = header.cputype
        fileType = header.filetype
        guard magic == MH_MAGIC_64 else { return }

        var initialiserOffsets: [UInt32] = []
        var textAddress: UInt64 = 0
        var offset = MemoryLayout<mach_header_64>.size
        for _ in 0..<header.ncmds {
            let command = try read(load_command.self, at: offset)
            switch command.cmd {
            case UInt32(LC_BUILD_VERSION):
                let build = try read(build_version_command.self, at: offset)
                platform = build.platform
                minimumOS = "\(build.minos >> 16).\((build.minos >> 8) & 0xFF)"
            case UInt32(LC_LOAD_DYLIB), LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB:
                let dylib = try read(dylib_command.self, at: offset)
                loadedLibraries.append(try string(at: offset + Int(dylib.dylib.name.offset), before: offset + Int(command.cmdsize)))
            case UInt32(LC_SEGMENT_64):
                let segment = try read(segment_command_64.self, at: offset)
                if withUnsafeBytes(of: segment.segname, { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }) == SEG_TEXT {
                    textAddress = segment.vmaddr
                }
                var sectionOffset = offset + MemoryLayout<segment_command_64>.size
                for _ in 0..<segment.nsects {
                    let section = try read(section_64.self, at: sectionOffset)
                    if section.flags & UInt32(SECTION_TYPE) == S_INIT_FUNC_OFFSETS {
                        for entry in stride(from: Int(section.offset), to: Int(section.offset) + Int(section.size), by: 4) {
                            initialiserOffsets.append(try read(UInt32.self, at: entry))
                        }
                    }
                    sectionOffset += MemoryLayout<section_64>.size
                }
            case UInt32(LC_SYMTAB):
                let table = try read(symtab_command.self, at: offset)
                let stringsEnd = Int(table.stroff) + Int(table.strsize)
                for index in 0..<Int(table.nsyms) {
                    let symbol = try read(nlist_64.self, at: Int(table.symoff) + index * MemoryLayout<nlist_64>.size)
                    guard symbol.n_type & UInt8(N_STAB) == 0, symbol.n_type & UInt8(N_TYPE) == UInt8(N_SECT) else { continue }
                    symbols[symbol.n_value] = try string(at: Int(table.stroff) + Int(symbol.n_un.n_strx), before: stringsEnd)
                }
            default:
                break
            }
            offset += Int(command.cmdsize)
        }
        initialisers = initialiserOffsets.map { symbols[textAddress + UInt64($0)] ?? String(format: "0x%x", $0) }
    }
}
