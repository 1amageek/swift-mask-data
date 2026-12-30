import Foundation
import CircuiteFoundation
import LayoutIR

/// Converts GDSII binary data to an IRLibrary.
public enum GDSLibraryReader {

    /// - Parameter progress: Receives the completed work. Its errors end the operation.
    public static func read(_ data: Data, options: GDSReadOptions = .default, progress: CodecProgress = { _ in }) throws -> IRLibrary {
        var reader = GDSRecordReader(data: data)
        return try readLibrary(&reader, options: options, progress: progress)
    }

    // MARK: - Library

    private static func readLibrary(_ r: inout GDSRecordReader, options: GDSReadOptions, progress: CodecProgress) throws -> IRLibrary {
        // HEADER
        let header = try r.readRecord()
        guard header.recordType == .header else {
            throw GDSError.unexpectedRecord(got: header.recordType, expected: .header, offset: 0)
        }

        // BGNLIB
        let bgnlib = try r.readRecord()
        guard bgnlib.recordType == .bgnlib else {
            throw GDSError.unexpectedRecord(got: bgnlib.recordType, expected: .bgnlib, offset: r.currentOffset)
        }
        let libraryTimestamps = timestamps(from: bgnlib)

        // LIBNAME
        let libnameRec = try r.readRecord()
        guard libnameRec.recordType == .libname else {
            throw GDSError.missingRequiredRecord(.libname, context: "after BGNLIB")
        }
        guard case .string(let libName) = libnameRec.payload else {
            throw GDSError.missingRequiredRecord(.libname, context: "invalid payload")
        }

        // UNITS
        let unitsOffset = r.currentOffset
        let unitsRec = try r.readRecord()
        guard unitsRec.recordType == .units else {
            throw GDSError.missingRequiredRecord(.units, context: "after LIBNAME")
        }
        guard case .real8(let values) = unitsRec.payload, values.count >= 2 else {
            throw GDSError.invalidUnits(
                offset: unitsOffset,
                context: "UNITS must contain user-units-per-DBU and meters-per-DBU"
            )
        }

        let userUnitsPerDBU = values[0]
        let metersPerDBU = values[1]
        let dbuPerMicron: Double
        if userUnitsPerDBU.isFinite, userUnitsPerDBU > 0 {
            dbuPerMicron = 1.0 / userUnitsPerDBU
        } else if metersPerDBU.isFinite, metersPerDBU > 0 {
            dbuPerMicron = 1e-6 / metersPerDBU
        } else {
            throw GDSError.invalidUnits(
                offset: unitsOffset,
                context: "UNITS values must define a finite positive database-unit scale"
            )
        }

        let scale: DatabaseUnitScale
        do {
            scale = try DatabaseUnitScale(databaseUnitsPerMicrometer: dbuPerMicron)
        } catch let error as DatabaseUnitScaleError {
            throw GDSError.invalidUnits(offset: unitsOffset, context: error.localizedDescription)
        }
        // Read structures until ENDLIB
        var cells: [IRCell] = []
        var foundEndlib = false
        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endlib {
                _ = try r.readRecord()
                foundEndlib = true
                break
            } else if nextType == .bgnstr {
                let cell = try readCell(&r, options: options, progress: progress)
                cells.append(cell)
            } else if isOptionalLibraryRecord(nextType) {
                _ = try r.readRecord()
            } else {
                throw GDSError.unsupportedRecord(
                    recordType: nextType,
                    context: "library",
                    offset: r.currentOffset
                )
            }
        }
        guard foundEndlib else {
            throw GDSError.missingRequiredRecord(.endlib, context: "library")
        }

        return IRLibrary(
            name: libName,
            databaseUnitScale: scale,
            cells: cells,
            createdAt: libraryTimestamps.createdAt,
            modifiedAt: libraryTimestamps.modifiedAt
        )
    }

    // MARK: - Cell

    private static func readCell(_ r: inout GDSRecordReader, options: GDSReadOptions, progress: CodecProgress) throws -> IRCell {
        // BGNSTR
        let bgnstr = try r.readRecord()
        let cellTimestamps = timestamps(from: bgnstr)

        // STRNAME
        let nameRec = try r.readRecord()
        guard nameRec.recordType == .strname else {
            throw GDSError.missingRequiredRecord(.strname, context: "after BGNSTR")
        }
        guard case .string(let cellName) = nameRec.payload else {
            throw GDSError.missingRequiredRecord(.strname, context: "invalid payload")
        }

        // Read elements until ENDSTR
        var elements: [IRElement] = []
        var foundEndstr = false
        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endstr {
                _ = try r.readRecord()
                foundEndstr = true
                break
            }
            if let element = try readElement(&r, options: options, progress: progress) {
                elements.append(element)
            }
        }
        guard foundEndstr else {
            throw GDSError.missingRequiredRecord(.endstr, context: "cell \(cellName)")
        }

        return IRCell(
            name: cellName,
            elements: elements,
            createdAt: cellTimestamps.createdAt,
            modifiedAt: cellTimestamps.modifiedAt
        )
    }

    private static func timestamps(from record: GDSRecord) -> (createdAt: IRDateTime?, modifiedAt: IRDateTime?) {
        guard case .int16(let values) = record.payload, values.count >= 12 else {
            return (nil, nil)
        }
        let createdAt = IRDateTime(
            year: values[0],
            month: values[1],
            day: values[2],
            hour: values[3],
            minute: values[4],
            second: values[5]
        )
        let modifiedAt = IRDateTime(
            year: values[6],
            month: values[7],
            day: values[8],
            hour: values[9],
            minute: values[10],
            second: values[11]
        )
        return (createdAt, modifiedAt)
    }

    // MARK: - Elements

    private static func readElement(_ r: inout GDSRecordReader, options: GDSReadOptions, progress: CodecProgress) throws -> IRElement? {
        let startOffset = r.currentOffset
        let startRec = try r.readRecord()

        switch startRec.recordType {
        case .boundary:
            return try .boundary(readBoundary(&r, progress: progress))
        case .path:
            return try .path(readPath(&r, progress: progress))
        case .sref:
            return try .cellRef(readCellRef(&r, progress: progress))
        case .aref:
            return try .arrayRef(readArrayRef(&r, progress: progress))
        case .text:
            return try .text(readText(&r, progress: progress))
        case .box:
            switch options.boxMode {
            case .asBoundary:
                return try .boundary(readBox(&r, progress: progress))
            case .ignore:
                try skipToEndel(&r, progress: progress)
                return nil
            }
        case .node:
            // NODE is a connectivity hint, not visible geometry
            try skipToEndel(&r, progress: progress)
            return nil
        default:
            throw GDSError.unsupportedRecord(
                recordType: startRec.recordType,
                context: "cell element",
                offset: startOffset
            )
        }
    }

    private static func isOptionalLibraryRecord(_ recordType: GDSRecordType) -> Bool {
        switch recordType {
        case .reflibs, .fonts, .attrtable, .generations, .format:
            return true
        default:
            return false
        }
    }

    private static func readBoundary(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRBoundary {
        var layer: Int16?
        var datatype: Int16?
        var points: [IRPoint] = []
        var properties: [IRProperty] = []
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .layer:
                layer = try requiredInt16(rec.payload, recordType: .layer, context: "boundary")
            case .datatype:
                datatype = try requiredInt16(rec.payload, recordType: .datatype, context: "boundary")
            case .xy:
                // Multi-XY: append points from consecutive XY records
                points.append(contentsOf: try extractPoints(rec.payload, context: "boundary", progress: progress))
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "boundary")
        guard let layer else { throw GDSError.missingRequiredRecord(.layer, context: "boundary") }
        guard let datatype else { throw GDSError.missingRequiredRecord(.datatype, context: "boundary") }
        guard !points.isEmpty else { throw GDSError.missingRequiredRecord(.xy, context: "boundary") }

        return IRBoundary(layer: layer, datatype: datatype, points: points, properties: properties)
    }

    private static func readPath(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRPath {
        var layer: Int16?
        var datatype: Int16?
        var pathType: IRPathType = .flush
        var width: Int32 = 0
        var points: [IRPoint] = []
        var properties: [IRProperty] = []
        var beginExtension: Int32?
        var endExtension: Int32?
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .layer:
                layer = try requiredInt16(rec.payload, recordType: .layer, context: "path")
            case .datatype:
                datatype = try requiredInt16(rec.payload, recordType: .datatype, context: "path")
            case .pathtype:
                if case .int16(let v) = rec.payload, let first = v.first {
                    pathType = IRPathType(rawValue: first) ?? .flush
                }
            case .width:
                if case .int32(let v) = rec.payload, let first = v.first { width = first }
            case .bgnextn:
                if case .int32(let v) = rec.payload, let first = v.first { beginExtension = first }
            case .endextn:
                if case .int32(let v) = rec.payload, let first = v.first { endExtension = first }
            case .xy:
                // Multi-XY: append points from consecutive XY records
                points.append(contentsOf: try extractPoints(rec.payload, context: "path", progress: progress))
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "path")
        guard let layer else { throw GDSError.missingRequiredRecord(.layer, context: "path") }
        guard let datatype else { throw GDSError.missingRequiredRecord(.datatype, context: "path") }
        guard !points.isEmpty else { throw GDSError.missingRequiredRecord(.xy, context: "path") }

        return IRPath(
            layer: layer, datatype: datatype, pathType: pathType,
            width: width, points: points, properties: properties,
            beginExtension: beginExtension, endExtension: endExtension
        )
    }

    private static func readCellRef(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRCellRef {
        var cellName: String?
        var origin: IRPoint?
        var transform = IRTransform.identity
        var properties: [IRProperty] = []
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .sname:
                if case .string(let s) = rec.payload {
                    cellName = s
                } else {
                    throw GDSError.missingRequiredRecord(.sname, context: "sref invalid payload")
                }
            case .strans:
                transform = readTransformStart(rec.payload, transform: transform)
            case .mag:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: first, angle: transform.angle)
                }
            case .angle:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: transform.magnification, angle: first)
                }
            case .xy:
                let pts = try extractPoints(rec.payload, context: "sref", progress: progress)
                if let first = pts.first { origin = first }
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "sref")
        guard let cellName, !cellName.isEmpty else {
            throw GDSError.missingRequiredRecord(.sname, context: "sref")
        }
        guard let origin else { throw GDSError.missingRequiredRecord(.xy, context: "sref") }

        return IRCellRef(cellName: cellName, origin: origin, transform: transform, properties: properties)
    }

    private static func readArrayRef(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRArrayRef {
        var cellName: String?
        var transform = IRTransform.identity
        var columns: Int16?
        var rows: Int16?
        var referencePoints: [IRPoint] = []
        var properties: [IRProperty] = []
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .sname:
                if case .string(let s) = rec.payload {
                    cellName = s
                } else {
                    throw GDSError.missingRequiredRecord(.sname, context: "aref invalid payload")
                }
            case .strans:
                transform = readTransformStart(rec.payload, transform: transform)
            case .mag:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: first, angle: transform.angle)
                }
            case .angle:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: transform.magnification, angle: first)
                }
            case .colrow:
                if case .int16(let v) = rec.payload, v.count >= 2 {
                    columns = v[0]
                    rows = v[1]
                } else {
                    throw GDSError.missingRequiredRecord(.colrow, context: "aref invalid payload")
                }
            case .xy:
                // Multi-XY: append points from consecutive XY records
                referencePoints.append(contentsOf: try extractPoints(rec.payload, context: "aref", progress: progress))
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "aref")
        guard let cellName, !cellName.isEmpty else {
            throw GDSError.missingRequiredRecord(.sname, context: "aref")
        }
        guard let columns, let rows, columns > 0, rows > 0 else {
            throw GDSError.missingRequiredRecord(.colrow, context: "aref")
        }
        guard !referencePoints.isEmpty else { throw GDSError.missingRequiredRecord(.xy, context: "aref") }

        return IRArrayRef(cellName: cellName, transform: transform, columns: columns, rows: rows, referencePoints: referencePoints, properties: properties)
    }

    private static func readText(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRText {
        var layer: Int16?
        var texttype: Int16?
        var transform = IRTransform.identity
        var position: IRPoint?
        var string: String?
        var properties: [IRProperty] = []
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .layer:
                layer = try requiredInt16(rec.payload, recordType: .layer, context: "text")
            case .texttype:
                texttype = try requiredInt16(rec.payload, recordType: .texttype, context: "text")
            case .strans:
                transform = readTransformStart(rec.payload, transform: transform)
            case .mag:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: first, angle: transform.angle)
                }
            case .angle:
                if case .real8(let v) = rec.payload, let first = v.first {
                    transform = IRTransform(mirrorX: transform.mirrorX, magnification: transform.magnification, angle: first)
                }
            case .xy:
                let pts = try extractPoints(rec.payload, context: "text", progress: progress)
                if let first = pts.first { position = first }
            case .string:
                if case .string(let s) = rec.payload { string = s }
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "text")
        guard let layer else { throw GDSError.missingRequiredRecord(.layer, context: "text") }
        guard let texttype else { throw GDSError.missingRequiredRecord(.texttype, context: "text") }
        guard let position else { throw GDSError.missingRequiredRecord(.xy, context: "text") }
        guard let string else { throw GDSError.missingRequiredRecord(.string, context: "text") }

        return IRText(layer: layer, texttype: texttype, transform: transform, position: position, string: string, properties: properties)
    }

    private static func readBox(_ r: inout GDSRecordReader, progress: CodecProgress) throws -> IRBoundary {
        var layer: Int16?
        var boxtype: Int16?
        var points: [IRPoint] = []
        var properties: [IRProperty] = []
        var foundEndel = false

        while r.hasMore {
            try progress(1)
            let nextType = try r.peekRecordType()
            if nextType == .endel {
                _ = try r.readRecord()
                foundEndel = true
                break
            }
            let rec = try r.readRecord()
            switch rec.recordType {
            case .layer:
                layer = try requiredInt16(rec.payload, recordType: .layer, context: "box")
            case .boxtype:
                boxtype = try requiredInt16(rec.payload, recordType: .boxtype, context: "box")
            case .xy:
                points.append(contentsOf: try extractPoints(rec.payload, context: "box", progress: progress))
            case .propattr:
                let prop = try readProperty(rec, r: &r)
                properties.append(prop)
            default:
                break
            }
        }
        try requireEndel(foundEndel, context: "box")
        guard let layer else { throw GDSError.missingRequiredRecord(.layer, context: "box") }
        guard let boxtype else { throw GDSError.missingRequiredRecord(.boxtype, context: "box") }
        guard !points.isEmpty else { throw GDSError.missingRequiredRecord(.xy, context: "box") }

        // BOX uses boxtype in the datatype field (like KLayout "as rectangles" mode)
        return IRBoundary(layer: layer, datatype: boxtype, points: points, properties: properties)
    }

    // MARK: - Helpers

    private static func extractPoints(_ payload: GDSRecordPayload, context: String, progress: CodecProgress) throws -> [IRPoint] {
        guard case .int32(let values) = payload else {
            throw GDSError.missingRequiredRecord(.xy, context: "\(context) invalid payload")
        }
        guard values.count % 2 == 0 else {
            throw GDSError.missingRequiredRecord(.xy, context: "\(context) has an unpaired coordinate")
        }
        var points: [IRPoint] = []
        points.reserveCapacity(values.count / 2)
        var i = 0
        while i + 1 < values.count {
            try progress(1)
            points.append(IRPoint(x: values[i], y: values[i + 1]))
            i += 2
        }
        return points
    }

    private static func requiredInt16(
        _ payload: GDSRecordPayload,
        recordType: GDSRecordType,
        context: String
    ) throws -> Int16 {
        guard case .int16(let values) = payload, let first = values.first else {
            throw GDSError.missingRequiredRecord(recordType, context: "\(context) invalid payload")
        }
        return first
    }

    private static func requireEndel(_ foundEndel: Bool, context: String) throws {
        guard foundEndel else {
            throw GDSError.missingRequiredRecord(.endel, context: context)
        }
    }

    private static func readTransformStart(_ payload: GDSRecordPayload, transform: IRTransform) -> IRTransform {
        guard case .bitArray(let bits) = payload else { return transform }
        let mirrorX = (bits & 0x8000) != 0
        return IRTransform(mirrorX: mirrorX, magnification: transform.magnification, angle: transform.angle)
    }

    private static func readProperty(_ propAttrRec: GDSRecord, r: inout GDSRecordReader) throws -> IRProperty {
        var attribute: Int16 = 0
        if case .int16(let v) = propAttrRec.payload, let first = v.first {
            attribute = first
        }
        let valueRec = try r.readRecord()
        var value = ""
        if case .string(let s) = valueRec.payload {
            value = s
        }
        return IRProperty(attribute: attribute, value: value)
    }

    private static func skipToEndel(_ r: inout GDSRecordReader, progress: CodecProgress) throws {
        while r.hasMore {
            try progress(1)
            let rec = try r.readRecord()
            if rec.recordType == .endel { break }
        }
    }
}
