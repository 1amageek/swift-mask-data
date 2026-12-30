import Foundation
import LayoutIR

/// Converts an IRLibrary to GDSII binary data.
public enum GDSLibraryWriter {

    /// - Parameter progress: Receives the completed work. Its errors end the operation.
    public static func write(_ library: IRLibrary, progress: CodecProgress = { _ in }) throws -> Data {
        guard library.metadata.isEmpty else {
            throw GDSError.unsupportedGeometry(context: "library metadata", reason: "GDSII has no generic file-scoped property mapping.")
        }
        // FIXME(INCOMPLETE_IMPLEMENTATION): Named via export has no bound master resolver.
        // Production write calls must reject before serialization until resolved geometry and
        // the explicit via role can be preserved by the standard encoding.
        for cell in library.cells {
            try progress(1)
            guard cell.properties.isEmpty else {
                throw GDSError.unsupportedGeometry(context: "cell properties",
                    reason: "GDSII has no cell-scoped PROPERTY record for '\(cell.name)'.")
            }
            for element in cell.elements {
                try progress(1)
                if case .via = element { throw GDSError.unsupportedGeometry(context: "via", reason: "Named via requires a bound master and role-preserving encoding.") }
            }
        }
        var w = GDSRecordWriter()
        let scale = library.databaseUnitScale

        // HEADER
        try w.checkedWriteInt16(.header, values: [600])

        // BGNLIB (creation + modification timestamps, 12 int16s)
        let createdAt = library.createdAt ?? currentTimestamp()
        let modifiedAt = library.modifiedAt ?? createdAt
        try w.checkedWriteInt16(.bgnlib, values: createdAt.gdsValues + modifiedAt.gdsValues)

        // LIBNAME
        try w.writeString(.libname, value: library.name)

        // UNITS: userUnitsPerDBU, metersPerDBU
        try w.checkedWriteReal8(.units, values: [
            1.0 / scale.databaseUnitsPerMicrometer,
            1e-6 / scale.databaseUnitsPerMicrometer,
        ])

        // Structures (cells)
        for cell in library.cells {
            try progress(1)
            try writeCell(&w, cell, progress: progress)
        }

        // ENDLIB
        try w.checkedWriteNoData(.endlib)

        return w.data
    }

    // MARK: - Cell

    private static func writeCell(_ w: inout GDSRecordWriter, _ cell: IRCell, progress: CodecProgress) throws {
        let createdAt = cell.createdAt ?? currentTimestamp()
        let modifiedAt = cell.modifiedAt ?? createdAt
        try w.checkedWriteInt16(.bgnstr, values: createdAt.gdsValues + modifiedAt.gdsValues)
        try w.writeString(.strname, value: cell.name)

        for element in cell.elements {
            try progress(1)
            try writeElement(&w, element, progress: progress)
        }

        try w.checkedWriteNoData(.endstr)
    }

    // MARK: - Elements

    private static func writeElement(_ w: inout GDSRecordWriter, _ element: IRElement, progress: CodecProgress) throws {
        switch element {
        case .via:
            throw GDSError.unsupportedGeometry(context: "via", reason: "Named via requires a bound master and role-preserving encoding.")
        case .boundary(let b):
            try writeBoundary(&w, b, progress: progress)
        case .path(let p):
            try writePath(&w, p, progress: progress)
        case .cellRef(let r):
            try writeCellRef(&w, r, progress: progress)
        case .arrayRef(let a):
            try writeArrayRef(&w, a, progress: progress)
        case .text(let t):
            try writeText(&w, t, progress: progress)
        }
    }

    private static func writeBoundary(_ w: inout GDSRecordWriter, _ b: IRBoundary, progress: CodecProgress) throws {
        try w.checkedWriteNoData(.boundary)
        try w.checkedWriteInt16(.layer, values: [b.layer])
        try w.checkedWriteInt16(.datatype, values: [b.datatype])
        try w.checkedWriteXY(b.points)
        try writeProperties(&w, b.properties, progress: progress)
        try w.checkedWriteNoData(.endel)
    }

    private static func writePath(_ w: inout GDSRecordWriter, _ p: IRPath, progress: CodecProgress) throws {
        try w.checkedWriteNoData(.path)
        try w.checkedWriteInt16(.layer, values: [p.layer])
        try w.checkedWriteInt16(.datatype, values: [p.datatype])
        if p.pathType != .flush {
            try w.checkedWriteInt16(.pathtype, values: [p.pathType.rawValue])
        }
        if p.width != 0 {
            try w.checkedWriteInt32(.width, values: [p.width])
        }
        if let bext = p.beginExtension {
            try w.checkedWriteInt32(.bgnextn, values: [bext])
        }
        if let eext = p.endExtension {
            try w.checkedWriteInt32(.endextn, values: [eext])
        }
        try w.checkedWriteXY(p.points)
        try writeProperties(&w, p.properties, progress: progress)
        try w.checkedWriteNoData(.endel)
    }

    private static func writeCellRef(_ w: inout GDSRecordWriter, _ r: IRCellRef, progress: CodecProgress) throws {
        try w.checkedWriteNoData(.sref)
        try w.writeString(.sname, value: r.cellName)
        try writeTransform(&w, r.transform)
        try w.checkedWriteXY([r.origin])
        try writeProperties(&w, r.properties, progress: progress)
        try w.checkedWriteNoData(.endel)
    }

    private static func writeArrayRef(_ w: inout GDSRecordWriter, _ a: IRArrayRef, progress: CodecProgress) throws {
        try w.checkedWriteNoData(.aref)
        try w.writeString(.sname, value: a.cellName)
        try writeTransform(&w, a.transform)
        try w.checkedWriteInt16(.colrow, values: [a.columns, a.rows])
        try w.checkedWriteXY(a.referencePoints)
        try writeProperties(&w, a.properties, progress: progress)
        try w.checkedWriteNoData(.endel)
    }

    private static func writeText(_ w: inout GDSRecordWriter, _ t: IRText, progress: CodecProgress) throws {
        try w.checkedWriteNoData(.text)
        try w.checkedWriteInt16(.layer, values: [t.layer])
        try w.checkedWriteInt16(.texttype, values: [t.texttype])
        try writeTransform(&w, t.transform)
        try w.checkedWriteXY([t.position])
        try w.writeString(.string, value: t.string)
        try writeProperties(&w, t.properties, progress: progress)
        try w.checkedWriteNoData(.endel)
    }

    // MARK: - Transform

    private static func writeTransform(_ w: inout GDSRecordWriter, _ t: IRTransform) throws {
        let hasTransform = t.mirrorX || t.magnification != 1.0 || t.angle != 0.0
        guard hasTransform else { return }

        var bits: UInt16 = 0
        if t.mirrorX { bits |= 0x8000 }
        try w.checkedWriteBitArray(.strans, value: bits)

        if t.magnification != 1.0 {
            try w.checkedWriteReal8(.mag, values: [t.magnification])
        }
        if t.angle != 0.0 {
            try w.checkedWriteReal8(.angle, values: [t.angle])
        }
    }

    // MARK: - Properties

    private static func writeProperties(_ w: inout GDSRecordWriter, _ props: [IRProperty], progress: CodecProgress) throws {
        for prop in props {
            try progress(1)
            try w.checkedWriteInt16(.propattr, values: [prop.attribute])
            try w.writeString(.propvalue, value: prop.value)
        }
    }

    // MARK: - Timestamp

    private static func currentTimestamp() -> IRDateTime {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        return IRDateTime(
            year: Int16(components.year ?? 0),
            month: Int16(components.month ?? 0),
            day: Int16(components.day ?? 0),
            hour: Int16(components.hour ?? 0),
            minute: Int16(components.minute ?? 0),
            second: Int16(components.second ?? 0)
        )
    }
}
