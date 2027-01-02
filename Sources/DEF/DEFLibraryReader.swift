import Foundation
import LayoutIR

/// Parses DEF text data into a DEFDocument.
public enum DEFLibraryReader {

    /// - Parameter progress: Receives the completed work. Its errors end the operation.
    public static func read(_ data: Data, progress: CodecProgress = { _ in }) throws -> DEFDocument {
        guard let text = String(data: data, encoding: .utf8) else {
            throw DEFError.invalidEncoding
        }

        return try readTokens(DEFTokenizer.tokenize(text, progress: progress), strict: false, progress: progress).0
    }

    /// Admits explicit source units and represented net geometry/connectivity for routed PEX.
    public static func readForRoutedPEX(
        _ data: Data, maximumSourceBytes: Int, isCancelled: () -> Bool = { Task.isCancelled }
    ) throws -> DEFSourceDocument {
        guard maximumSourceBytes > 0, data.count <= maximumSourceBytes else {
            throw DEFError.sourceLimitExceeded(maximumBytes: maximumSourceBytes, actualBytes: data.count)
        }
        func progress(_: Int) throws { if isCancelled() { throw DEFError.cancelled } }
        try progress(0)
        guard let text = String(data: data, encoding: .utf8) else { throw DEFError.invalidEncoding }
        let tokens = try DEFTokenizer.tokenize(text, progress: progress)
        let (document, units) = try readTokens(tokens, strict: true, progress: progress)
        guard let units else {
            throw DEFError.unsupportedSourceFeature(context: "DEF source", feature: "omitted UNITS DISTANCE MICRONS")
        }
        try progress(0)
        return DEFSourceDocument(document: document, unitsDeclaration: units)
    }

    private static func readTokens(
        _ tokens: [String], strict: Bool, progress: CodecProgress
    ) throws -> (DEFDocument, DEFSourceDocument.UnitsDeclaration?) {
        var doc = DEFDocument()
        var unitsDeclaration: DEFSourceDocument.UnitsDeclaration?
        var i = 0

        while i < tokens.count {
            try progress(1)
            switch tokens[i].uppercased() {
            case "VERSION":
                i += 1
                if i < tokens.count && tokens[i] != ";" { doc.version = tokens[i]; i += 1 }
                i = skip(";", tokens, i)

            case "DESIGN":
                i += 1
                if i < tokens.count && tokens[i] != ";" { doc.designName = tokens[i]; i += 1 }
                i = skip(";", tokens, i)

            case "BUSBITCHARS":
                i += 1
                if i < tokens.count { doc.busbitChars = unquote(tokens[i]); i += 1 }
                i = skip(";", tokens, i)

            case "DIVIDERCHAR":
                i += 1
                if i < tokens.count { doc.dividerChar = unquote(tokens[i]); i += 1 }
                i = skip(";", tokens, i)

            case "UNITS":
                if strict {
                    guard unitsDeclaration == nil else {
                        throw DEFError.unsupportedSourceFeature(context: "DEF source", feature: "duplicate UNITS")
                    }
                    guard i + 4 < tokens.count, tokens[i + 1].uppercased() == "DISTANCE",
                          tokens[i + 2].uppercased() == "MICRONS", tokens[i + 4] == ";" else {
                        throw DEFError.invalidSourceSyntax(context: "UNITS", expected: "DISTANCE MICRONS integer ;", token: tokens[i...].first)
                    }
                    let literal = tokens[i + 3]
                    guard let integer = UInt64(literal), integer > 0, let value = Double(exactly: integer) else {
                        throw DEFError.invalidNumber(context: "UNITS DISTANCE MICRONS", token: literal)
                    }
                    unitsDeclaration = .init(dbuPerMicron: value, literal: literal, tokenRange: i..<(i + 5))
                    doc.dbuPerMicron = value
                    i += 5
                    continue
                }
                i += 1
                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i].uppercased() == "MICRONS" {
                        i += 1
                        doc.dbuPerMicron = try parseDouble(tokens, at: i, context: "UNITS DISTANCE MICRONS")
                    }
                    i += 1
                }
                i = skip(";", tokens, i)

            case "DIEAREA":
                i += 1
                let (area, next) = try parseDieArea(tokens, from: i, progress: progress)
                doc.dieArea = area
                i = next

            case "ROW":
                let (row, next) = try parseRow(tokens, from: i, progress: progress)
                if let row = row { doc.rows.append(row) }
                i = next

            case "TRACKS":
                let (track, next) = try parseTrackLine(tokens, from: i, progress: progress)
                if let track = track { doc.tracks.append(track) }
                i = next

            case "GCELLGRID":
                let (grid, next) = try parseGCellGrid(tokens, from: i, progress: progress)
                if let grid = grid { doc.gcellGrids.append(grid) }
                i = next

            case "COMPONENTS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (comps, next) = try parseComponents(tokens, from: i, progress: progress)
                doc.components = comps
                i = next

            case "PINS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (pins, next) = try parsePins(tokens, from: i, progress: progress)
                doc.pins = pins
                i = next

            case "NETS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (nets, next) = try parseNets(tokens, from: i, strict: strict, progress: progress)
                doc.nets = nets
                i = next

            case "SPECIALNETS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (snets, next) = try parseSpecialNets(tokens, from: i, strict: strict, progress: progress)
                doc.specialNets = snets
                i = next

            case "VIAS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (vias, next) = try parseVias(tokens, from: i, progress: progress)
                doc.viaDefs = vias
                i = next

            case "NONDEFAULTRULES":
                (doc.nondefaultRules, i) = try parseNondefaultRules(tokens, from: i + 1, progress: progress)

            case "BLOCKAGES":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (blk, next) = try parseBlockages(tokens, from: i, progress: progress)
                doc.blockages = blk
                i = next

            case "REGIONS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (reg, next) = try parseRegions(tokens, from: i, progress: progress)
                doc.regions = reg
                i = next

            case "FILLS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (fills, next) = try parseFills(tokens, from: i, progress: progress)
                doc.fills = fills
                i = next

            case "GROUPS":
                i += 1
                if i < tokens.count, let _ = Int(tokens[i]) { i += 1 }
                i = skip(";", tokens, i)
                let (grp, next) = try parseGroups(tokens, from: i, progress: progress)
                doc.groups = grp
                i = next

            case "PROPERTYDEFINITIONS":
                i += 1
                let (defs, next) = try parsePropertyDefinitions(tokens, from: i, progress: progress)
                doc.propertyDefinitions = defs
                i = next

            case "PROPERTY":
                i += 1
                var key = ""
                var value = ""
                if i < tokens.count && tokens[i] != ";" { key = tokens[i]; i += 1 }
                if i < tokens.count && tokens[i] != ";" { value = unquote(tokens[i]); i += 1 }
                if !key.isEmpty {
                    doc.properties.append(DEFProperty(key: key, value: value))
                }
                i = skip(";", tokens, i)

            default:
                i += 1
            }
        }

        return (doc, unitsDeclaration)
    }

    // MARK: - DIEAREA

    private static func parseDieArea(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> (DEFDieArea?, Int) {
        var i = start
        var points: [IRPoint] = []
        while i < tokens.count && tokens[i] != ";" {
            try progress(1)
            if tokens[i] == "(" {
                i += 1
                if i + 1 < tokens.count {
                    let x = try parseInt32(tokens, at: i, context: "DIEAREA x")
                    let y = try parseInt32(tokens, at: i + 1, context: "DIEAREA y")
                    points.append(IRPoint(x: x, y: y))
                    i += 2
                }
                i = skip(")", tokens, i)
            } else {
                i += 1
            }
        }
        i = skip(";", tokens, i)
        if points.count >= 2 {
            return (DEFDieArea(points: points), i)
        }
        return (nil, i)
    }

    // MARK: - ROW

    private static func parseRow(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> (DEFRow?, Int) {
        var i = start
        guard tokens[i].uppercased() == "ROW" else { return (nil, i + 1) }
        i += 1
        guard i + 4 < tokens.count else { return (nil, try skipToSemicolon(tokens, i, progress: progress)) }
        let rowName = tokens[i]; i += 1
        let siteName = tokens[i]; i += 1
        let originX = try parseInt32(tokens, at: i, context: "ROW \(rowName) origin x"); i += 1
        let originY = try parseInt32(tokens, at: i, context: "ROW \(rowName) origin y"); i += 1
        let orient = DEFOrientation(rawValue: tokens[i].uppercased()) ?? .n; i += 1

        var numX: Int32 = 1, numY: Int32 = 1, stepX: Int32 = 0, stepY: Int32 = 0

        while i < tokens.count && tokens[i] != ";" {
            try progress(1)
            if tokens[i].uppercased() == "DO" {
                i += 1
                if i < tokens.count { numX = try parseInt32(tokens, at: i, context: "ROW \(rowName) DO count x"); i += 1 }
                if i < tokens.count && tokens[i].uppercased() == "BY" { i += 1 }
                if i < tokens.count { numY = try parseInt32(tokens, at: i, context: "ROW \(rowName) DO count y"); i += 1 }
            } else if tokens[i].uppercased() == "STEP" {
                i += 1
                if i < tokens.count { stepX = try parseInt32(tokens, at: i, context: "ROW \(rowName) STEP x"); i += 1 }
                if i < tokens.count { stepY = try parseInt32(tokens, at: i, context: "ROW \(rowName) STEP y"); i += 1 }
            } else {
                i += 1
            }
        }
        i = skip(";", tokens, i)

        return (DEFRow(rowName: rowName, siteName: siteName,
                       originX: originX, originY: originY, orientation: orient,
                       numX: numX, numY: numY, stepX: stepX, stepY: stepY), i)
    }

    // MARK: - TRACKS

    private static func parseTrackLine(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> (DEFTrack?, Int) {
        var i = start
        guard tokens[i].uppercased() == "TRACKS" else { return (nil, i + 1) }
        i += 1
        guard i + 3 < tokens.count else { return (nil, try skipToSemicolon(tokens, i, progress: progress)) }
        guard let dir = DEFTrack.TrackDirection(rawValue: tokens[i].uppercased()) else {
            return (nil, try skipToSemicolon(tokens, i, progress: progress))
        }
        i += 1
        let startVal = try parseInt32(tokens, at: i, context: "TRACKS start"); i += 1
        if i < tokens.count && tokens[i].uppercased() == "DO" { i += 1 }
        let numTracks = try parseInt32(tokens, at: i, context: "TRACKS DO count"); i += 1
        if i < tokens.count && tokens[i].uppercased() == "STEP" { i += 1 }
        let step = try parseInt32(tokens, at: i, context: "TRACKS STEP"); i += 1

        var layers: [String] = []
        while i < tokens.count && tokens[i] != ";" {
            try progress(1)
            if tokens[i].uppercased() == "LAYER" {
                i += 1
                if i < tokens.count && tokens[i] != ";" { layers.append(tokens[i]); i += 1 }
            } else {
                layers.append(tokens[i]); i += 1
            }
        }
        i = skip(";", tokens, i)

        return (DEFTrack(direction: dir, start: startVal, numTracks: numTracks,
                         step: step, layerNames: layers), i)
    }

    // MARK: - GCELLGRID

    private static func parseGCellGrid(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> (DEFGCellGrid?, Int) {
        var i = start
        guard tokens[i].uppercased() == "GCELLGRID" else { return (nil, i + 1) }
        i += 1
        guard i + 3 < tokens.count else { return (nil, try skipToSemicolon(tokens, i, progress: progress)) }
        guard let dir = DEFTrack.TrackDirection(rawValue: tokens[i].uppercased()) else {
            return (nil, try skipToSemicolon(tokens, i, progress: progress))
        }
        i += 1
        let startVal = try parseInt32(tokens, at: i, context: "GCELLGRID start"); i += 1
        if i < tokens.count && tokens[i].uppercased() == "DO" { i += 1 }
        let numCols = try parseInt32(tokens, at: i, context: "GCELLGRID DO count"); i += 1
        if i < tokens.count && tokens[i].uppercased() == "STEP" { i += 1 }
        let step = try parseInt32(tokens, at: i, context: "GCELLGRID STEP"); i += 1
        i = skip(";", tokens, i)

        return (DEFGCellGrid(direction: dir, start: startVal, numColumns: numCols, step: step), i)
    }

    // MARK: - COMPONENTS

    private static func parseComponents(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFComponent], Int) {
        var i = start
        var comps: [DEFComponent] = []

        while i < tokens.count {
            try progress(1)
            let upper = tokens[i].uppercased()
            if upper == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "COMPONENTS" { i += 1 }
                return (comps, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i + 1 < tokens.count else { break }
                let name = tokens[i]; i += 1
                let macro = tokens[i]; i += 1
                var x: Int32 = 0, y: Int32 = 0
                var orient: DEFOrientation = .n
                var status: DEFComponent.PlacementStatus?
                var weight: Int?
                var region: String?
                var source: String?
                var props: [DEFProperty] = []

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" {
                        i += 1
                        guard i < tokens.count else { break }
                        let kw = tokens[i].uppercased()
                        if kw == "PLACED" || kw == "FIXED" || kw == "COVER" || kw == "UNPLACED" {
                            status = DEFComponent.PlacementStatus(rawValue: kw)
                            i += 1
                            if kw != "UNPLACED" {
                                i = skip("(", tokens, i)
                                if i < tokens.count { x = try parseInt32(tokens, at: i, context: "COMPONENT \(name) placement x"); i += 1 }
                                if i < tokens.count { y = try parseInt32(tokens, at: i, context: "COMPONENT \(name) placement y"); i += 1 }
                                i = skip(")", tokens, i)
                                if i < tokens.count, let o = DEFOrientation(rawValue: tokens[i].uppercased()) {
                                    orient = o; i += 1
                                }
                            }
                        } else if kw == "WEIGHT" {
                            i += 1
                            if i < tokens.count, let w = Int(tokens[i]) { weight = w; i += 1 }
                        } else if kw == "REGION" {
                            i += 1
                            if i < tokens.count { region = tokens[i]; i += 1 }
                        } else if kw == "SOURCE" {
                            i += 1
                            if i < tokens.count { source = tokens[i]; i += 1 }
                        } else if kw == "PROPERTY" {
                            i += 1
                            let (p, next) = try parseProperties(tokens, from: i, progress: progress)
                            props = p; i = next
                        } else {
                            i += 1
                        }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                comps.append(DEFComponent(name: name, macro: macro, x: x, y: y,
                                          orientation: orient, placementStatus: status,
                                          weight: weight, region: region, source: source,
                                          properties: props))
            } else {
                i += 1
            }
        }

        return (comps, i)
    }

    // MARK: - PINS

    private static func parsePins(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFPin], Int) {
        var i = start
        var pins: [DEFPin] = []

        func require(_ expected: String, pinName: String) throws {
            guard i < tokens.count, tokens[i] == expected else {
                throw DEFError.invalidPinSyntax(pinName: pinName, expected: expected,
                                               token: i < tokens.count ? tokens[i] : nil)
            }
            i += 1
        }
        func value(pinName: String, field: String) throws -> String {
            guard i < tokens.count, !["+", ";", "(", ")"].contains(tokens[i]) else {
                throw DEFError.invalidPinSyntax(pinName: pinName, expected: field,
                                               token: i < tokens.count ? tokens[i] : nil)
            }
            let token = tokens[i]; i += 1
            return token
        }
        func point(pinName: String, field: String) throws -> (Int32, Int32) {
            try require("(", pinName: pinName)
            let x = try parseInt32(tokens, at: i, context: "PIN \(pinName) \(field) x"); i += 1
            let y = try parseInt32(tokens, at: i, context: "PIN \(pinName) \(field) y"); i += 1
            try require(")", pinName: pinName)
            return (x, y)
        }

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "PINS" { i += 1 }
                return (pins, i)
            }
            try require("-", pinName: "<unnamed>")
            let name = try value(pinName: "<unnamed>", field: "pin name")
            var pin = DEFPin(name: name)
            var explicitPort = false
            while i < tokens.count && tokens[i] != ";" {
                try progress(1)
                try require("+", pinName: name)
                let kw = try value(pinName: name, field: "pin clause").uppercased()
                switch kw {
                case "NET":
                    pin.netName = try value(pinName: name, field: "net name")
                case "DIRECTION":
                    let token = try value(pinName: name, field: "direction").uppercased()
                    guard let direction = DEFPin.Direction(rawValue: token) else {
                        throw DEFError.invalidPinValue(pinName: name, field: "DIRECTION", token: token)
                    }
                    pin.direction = direction
                case "USE":
                    let token = try value(pinName: name, field: "use").uppercased()
                    guard let use = DEFSpecialNet.NetUse(rawValue: token) else {
                        throw DEFError.invalidPinValue(pinName: name, field: "USE", token: token)
                    }
                    pin.use = use
                case "PORT":
                    // FIXME(INCOMPLETE_IMPLEMENTATION): DEFPin cannot retain multiple port partitions.
                    // Public DEF reads must fail until all ports and their poses can be represented.
                    guard !explicitPort, pin.layerRects.isEmpty, pin.layerName == nil,
                          pin.placementStatus == nil else {
                        throw DEFError.unsupportedPinFeature(pinName: name, feature: "multiple PORTs")
                    }
                    explicitPort = true
                case "LAYER":
                    let layer = try value(pinName: name, field: "layer name")
                    pin.layerName = layer
                    // FIXME(INCOMPLETE_IMPLEMENTATION): Pin layer modifiers have no AST storage.
                    // Public DEF reads must fail until mask/spacing/width semantics round-trip.
                    if i < tokens.count, ["MASK", "SPACING", "DESIGNRULEWIDTH"].contains(tokens[i].uppercased()) {
                        throw DEFError.unsupportedPinFeature(pinName: name, feature: tokens[i].uppercased())
                    }
                    var rects: [DEFRect] = []
                    while i < tokens.count && tokens[i] == "(" {
                        try progress(1)
                        let first = try point(pinName: name, field: "layer rect first")
                        let second = try point(pinName: name, field: "layer rect second")
                        rects.append(DEFRect(x1: first.0, y1: first.1, x2: second.0, y2: second.1))
                    }
                    if !rects.isEmpty { pin.layerRects.append(.init(layerName: layer, rects: rects)) }
                case "PLACED", "FIXED", "COVER", "UNPLACED":
                    // FIXME(INCOMPLETE_IMPLEMENTATION): DEFPin owns only one placement.
                    // Public DEF reads must fail until independent port placements are retained.
                    guard pin.placementStatus == nil else {
                        throw DEFError.unsupportedPinFeature(pinName: name, feature: "multiple placements")
                    }
                    pin.placementStatus = DEFComponent.PlacementStatus(rawValue: kw)
                    if kw != "UNPLACED" {
                        let placement = try point(pinName: name, field: "placement")
                        let token = try value(pinName: name, field: "orientation").uppercased()
                        guard let orientation = DEFOrientation(rawValue: token) else {
                            throw DEFError.invalidPinValue(pinName: name, field: "orientation", token: token)
                        }
                        pin.x = placement.0; pin.y = placement.1; pin.orientation = orientation
                    }
                case "SPECIAL":
                    pin.special = true
                case "PROPERTY":
                    let (properties, next) = try parseProperties(tokens, from: i, progress: progress)
                    pin.properties.append(contentsOf: properties); i = next
                default:
                    // FIXME(INCOMPLETE_IMPLEMENTATION): Polygon/via and other pin clauses lack AST storage.
                    // Public DEF reads must fail until each clause is represented and round-trips.
                    throw DEFError.unsupportedPinFeature(pinName: name, feature: kw)
                }
            }
            try require(";", pinName: name)
            pins.append(pin)
        }
        return (pins, i)
    }

    // MARK: - NETS

    private static func parseNets(_ tokens: [String], from start: Int, strict: Bool,
                                  progress: CodecProgress) throws -> ([DEFNet], Int) {
        var i = start
        var nets: [DEFNet] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "NETS" { i += 1 }
                return (nets, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let name = tokens[i]; i += 1
                if strict && name.uppercased() == "MUSTJOIN" {
                    throw DEFError.unsupportedSourceFeature(context: "NETS", feature: "MUSTJOIN")
                }
                var conns: [DEFConnection] = []
                var use: DEFSpecialNet.NetUse?
                var nondefaultRule: String?
                var routing: [DEFRouteWire] = []
                var props: [DEFProperty] = []
                var hasNetClauses = false

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "(" {
                        if strict && hasNetClauses {
                            throw DEFError.unsupportedSourceFeature(context: "NET \(name)", feature: "connection after net clauses")
                        }
                        i += 1
                        if strict { try validateSourceConnection(tokens, at: i, context: "NET \(name)") }
                        if i + 1 < tokens.count {
                            let comp = tokens[i]; i += 1
                            let pin = tokens[i]; i += 1
                            conns.append(DEFConnection(componentName: comp, pinName: pin))
                        }
                        i = skip(")", tokens, i)
                    } else if tokens[i] == "+" || tokens[i].uppercased() == "NEW" {
                        hasNetClauses = true
                        if tokens[i] == "+" { i += 1 }
                        guard i < tokens.count else { break }
                        let kw = tokens[i].uppercased()
                        if kw == "USE" {
                            i += 1
                            if i < tokens.count {
                                use = DEFSpecialNet.NetUse(rawValue: tokens[i].uppercased())
                                if strict && use == nil {
                                    throw DEFError.invalidSourceSyntax(context: "NET \(name) USE", expected: "represented NetUse", token: tokens[i])
                                }
                                i += 1
                            }
                        } else if kw == "ROUTED" || kw == "FIXED" || kw == "COVER" || kw == "NOSHIELD" || kw == "NEW" {
                            let status = DEFRouteWire.RouteStatus(rawValue: kw) ?? .routed
                            i += 1
                            let (wire, next) = try parseRegularWire(tokens, from: i, status: status, netName: name, strict: strict, progress: progress)
                            routing.append(wire)
                            i = next
                        } else if kw == "NONDEFAULTRULE", !strict {
                            guard nondefaultRule == nil, i + 1 < tokens.count, !["+", ";"].contains(tokens[i + 1]) else {
                                throw DEFError.invalidSourceSyntax(context: "NET \(name) NONDEFAULTRULE", expected: "one rule name", token: tokens[i...].dropFirst().first)
                            }
                            nondefaultRule = tokens[i + 1]
                            i += 2
                        } else if ["NONDEFAULTRULE", "TAPER", "TAPERRULE", "STYLE", "MASK", "RECT", "VIRTUAL"].contains(kw) {
                            throw DEFError.unsupportedRouteFeature(context: "NET \(name)", feature: kw)
                        } else if kw == "PROPERTY" {
                            i += 1
                            let (p, next) = try parseProperties(tokens, from: i, progress: progress)
                            props = p; i = next
                        } else {
                            // FIXME(INCOMPLETE_IMPLEMENTATION): Ordinary reads skip unretained net clauses.
                            // Routed PEX reads must reject geometry/connectivity clauses until their AST exists.
                            if strict {
                                i = try skipSourceMetadata(tokens, at: i, context: "NET \(name)")
                                continue
                            }
                            i += 1
                        }
                    } else {
                        if strict {
                            throw DEFError.unsupportedSourceFeature(context: "NET \(name)", feature: tokens[i])
                        }
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                nets.append(DEFNet(name: name, connections: conns, use: use,
                                   routing: routing, properties: props, nondefaultRule: nondefaultRule))
            } else {
                i += 1
            }
        }

        return (nets, i)
    }

    private static func parseRegularWire(
        _ tokens: [String], from start: Int, status: DEFRouteWire.RouteStatus, netName: String, strict: Bool,
        progress: CodecProgress
    ) throws -> (DEFRouteWire, Int) {
        var i = start
        guard i < tokens.count else { throw DEFError.missingNumber(context: "NET \(netName) route layer") }
        let layerName = tokens[i]
        i += 1
        var taper = false
        if i < tokens.count, tokens[i].uppercased() == "TAPER" {
            // Extraction would need the width of the nondefault rule.
            guard !strict else { throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: tokens[i]) }
            taper = true
            i += 1
        }
        var points: [IRPoint] = []
        var extensions: [Int32?] = []
        while i < tokens.count && tokens[i] == "(" {
            try progress(1)
            i += 1
            let x = i < tokens.count && tokens[i] == "*"
                ? try previousRoutePoint(points, axis: "x", context: "NET \(netName) route wildcard")
                : try parseInt32(tokens, at: i, context: "NET \(netName) route x")
            i += 1
            let y = i < tokens.count && tokens[i] == "*"
                ? try previousRoutePoint(points, axis: "y", context: "NET \(netName) route wildcard")
                : try parseInt32(tokens, at: i, context: "NET \(netName) route y")
            i += 1
            var ext: Int32?
            if i < tokens.count && tokens[i] != ")" {
                ext = try parseInt32(tokens, at: i, context: "NET \(netName) route extension")
                guard let value = ext, value >= 0 else {
                    throw DEFError.invalidNumber(context: "NET \(netName) route extension", token: tokens[i])
                }
                i += 1
            }
            guard i < tokens.count && tokens[i] == ")" else {
                throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: "malformed routing point")
            }
            i += 1
            points.append(IRPoint(x: x, y: y))
            extensions.append(ext)
        }
        var viaName: String?
        var viaOrientation: DEFOrientation = .n
        var patch: DEFRect?
        if i < tokens.count, tokens[i].uppercased() == "RECT", !points.isEmpty {
            // Extraction builds its geometry from wires and vias only, so it must not receive a net that has other metal.
            guard !strict else { throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: tokens[i]) }
            (patch, i) = try parsePatch(tokens, from: i + 1, netName: netName)
        } else if i < tokens.count, !["+", ";", "NEW"].contains(tokens[i].uppercased()) {
            let feature = tokens[i].uppercased()
            guard !["MASK", "RECT", "VIRTUAL", "TAPER", "TAPERRULE", "STYLE", "NONDEFAULTRULE"].contains(feature),
                  Int32(tokens[i]) == nil else {
                throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: tokens[i])
            }
            viaName = tokens[i]
            i += 1
            if i < tokens.count, let orientation = DEFOrientation(rawValue: tokens[i].uppercased()) {
                viaOrientation = orientation
                i += 1
            }
        }
        guard i >= tokens.count || ["+", ";", "NEW"].contains(tokens[i].uppercased()) else {
            throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: tokens[i])
        }
        return (DEFRouteWire(status: status, layerName: layerName, points: points, viaName: viaName, taper: taper,
                             pointExtensions: extensions, viaOrientation: viaOrientation, patch: patch), i)
    }

    /// Reads the four offsets of a patch and returns the index after its closing parenthesis.
    private static func parsePatch(_ tokens: [String], from start: Int, netName: String) throws -> (DEFRect, Int) {
        guard start + 5 < tokens.count, tokens[start] == "(", tokens[start + 5] == ")" else {
            throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: "malformed RECT")
        }
        let values = try (1...4).map { try parseInt32(tokens, at: start + $0, context: "NET \(netName) route RECT") }
        let patch = DEFRect(x1: values[0], y1: values[1], x2: values[2], y2: values[3])
        guard patch.x1 < patch.x2, patch.y1 < patch.y2 else {
            throw DEFError.unsupportedRouteFeature(context: "NET \(netName)", feature: "RECT without area")
        }
        return (patch, start + 6)
    }

    // MARK: - SPECIALNETS

    private static func parseSpecialNets(_ tokens: [String], from start: Int, strict: Bool,
                                         progress: CodecProgress) throws -> ([DEFSpecialNet], Int) {
        var i = start
        var snets: [DEFSpecialNet] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "SPECIALNETS" { i += 1 }
                return (snets, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let name = tokens[i]; i += 1
                if strict && name.uppercased() == "MUSTJOIN" {
                    throw DEFError.unsupportedSourceFeature(context: "SPECIALNETS", feature: "MUSTJOIN")
                }
                var snet = DEFSpecialNet(name: name)

                // Parse connections before + keywords
                while i < tokens.count && tokens[i] == "(" {
                    try progress(1)
                    i += 1
                    if strict { try validateSourceConnection(tokens, at: i, context: "SPECIALNET \(name)") }
                    if i + 1 < tokens.count {
                        let comp = tokens[i]; i += 1
                        let pin = tokens[i]; i += 1
                        snet.connections.append(DEFConnection(componentName: comp, pinName: pin))
                    }
                    i = skip(")", tokens, i)
                }

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" || tokens[i].uppercased() == "NEW" {
                        if tokens[i] == "+" { i += 1 }
                        guard i < tokens.count else { break }
                        let kw = tokens[i].uppercased()
                        if kw == "USE" {
                            i += 1
                            if i < tokens.count {
                                snet.use = DEFSpecialNet.NetUse(rawValue: tokens[i].uppercased())
                                if strict && snet.use == nil {
                                    throw DEFError.invalidSourceSyntax(context: "SPECIALNET \(name) USE", expected: "represented NetUse", token: tokens[i])
                                }
                                i += 1
                            }
                        } else if kw == "ROUTED" || kw == "FIXED" || kw == "COVER" || kw == "SHIELD" || kw == "NEW" {
                            let status = DEFRouteSegment.RouteStatus(rawValue: kw) ?? .routed
                            i += 1
                            var shieldedNet = kw == "NEW" ? snet.routing.last?.shieldedNet : nil
                            if kw == "SHIELD" {
                                guard !strict, i < tokens.count, !["+", ";", "("].contains(tokens[i]) else {
                                    throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(name)", feature: kw)
                                }
                                shieldedNet = tokens[i]
                                i += 1
                            }
                            if i < tokens.count {
                                let layerName = tokens[i]; i += 1
                                var width: Int32 = 0
                                if i < tokens.count {
                                    width = try parseInt32(tokens, at: i, context: "SPECIALNET \(name) route width")
                                    i += 1
                                }

                                var shape: DEFRouteSegment.RouteShape?
                                // Parse optional + SHAPE before points
                                if i < tokens.count && tokens[i] == "+" {
                                    let saved = i
                                    i += 1
                                    if i < tokens.count && tokens[i].uppercased() == "SHAPE" {
                                        i += 1
                                        if i < tokens.count {
                                            shape = DEFRouteSegment.RouteShape(rawValue: tokens[i].uppercased())
                                            i += 1
                                        }
                                    } else {
                                        i = saved  // Not SHAPE, restore
                                    }
                                }

                                var points: [DEFRoutePoint] = []
                                while i < tokens.count && tokens[i] == "(" {
                                    try progress(1)
                                    i += 1
                                    var pt = DEFRoutePoint()
                                    if i < tokens.count {
                                        if tokens[i] == "*" {
                                            pt.x = nil; i += 1
                                        } else {
                                            let v = try parseInt32(tokens, at: i, context: "SPECIALNET \(name) route x")
                                            pt.x = v; i += 1
                                        }
                                    }
                                    if i < tokens.count {
                                        if tokens[i] == "*" {
                                            pt.y = nil; i += 1
                                        } else {
                                            let v = try parseInt32(tokens, at: i, context: "SPECIALNET \(name) route y")
                                            pt.y = v; i += 1
                                        }
                                    }
                                    // Optional extension
                                    if i < tokens.count && tokens[i] != ")" {
                                        pt.ext = try parseInt32(tokens, at: i, context: "SPECIALNET \(name) route extension")
                                        if let ext = pt.ext, ext < 0 {
                                            throw DEFError.invalidNumber(context: "SPECIALNET \(name) route extension", token: String(ext))
                                        }
                                        i += 1
                                    }
                                    guard i < tokens.count, tokens[i] == ")" else {
                                        throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(name)", feature: "malformed routing point")
                                    }
                                    i += 1
                                    points.append(pt)
                                }
                                // Check for via name after points
                                if i < tokens.count && tokens[i] != "+" && tokens[i] != ";" && tokens[i] != "(" {
                                    if ["MASK", "RECT", "VIRTUAL", "TAPER", "TAPERRULE", "STYLE"].contains(tokens[i].uppercased()) || Int32(tokens[i]) != nil {
                                        throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(name)", feature: tokens[i])
                                    }
                                    if tokens[i].uppercased() != "NEW" {
                                        let via = tokens[i]; i += 1
                                        var orientation: DEFOrientation?
                                        if i < tokens.count, let value = DEFOrientation(rawValue: tokens[i].uppercased()) {
                                            orientation = value
                                            i += 1
                                        }
                                        points.append(DEFRoutePoint(viaName: via, viaOrientation: orientation))
                                    }
                                }
                                if i < tokens.count, !["+", ";", "NEW"].contains(tokens[i].uppercased()) {
                                    throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(name)", feature: tokens[i])
                                }
                                snet.routing.append(DEFRouteSegment(status: status, layerName: layerName,
                                                                    width: width, points: points, shape: shape, shieldedNet: shieldedNet))
                            }
                        } else if ["WIDTH", "NONDEFAULTRULE", "TAPER", "TAPERRULE", "STYLE", "MASK"].contains(kw) {
                            throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(name)", feature: kw)
                        } else if kw == "SOURCE" {
                            i += 1
                            if i < tokens.count { snet.source = tokens[i]; i += 1 }
                        } else if kw == "WEIGHT" {
                            i += 1
                            if i < tokens.count, let w = Int(tokens[i]) { snet.weight = w; i += 1 }
                        } else if kw == "PROPERTY" {
                            i += 1
                            let (p, next) = try parseProperties(tokens, from: i, progress: progress)
                            snet.properties = p; i = next
                        } else {
                            // FIXME(INCOMPLETE_IMPLEMENTATION): Ordinary reads skip unretained special-net clauses.
                            // Routed PEX reads require represented connectivity and geometry before acceptance.
                            if strict {
                                i = try skipSourceMetadata(tokens, at: i, context: "SPECIALNET \(name)")
                                continue
                            }
                            i += 1
                        }
                    } else {
                        if strict {
                            throw DEFError.unsupportedSourceFeature(context: "SPECIALNET \(name)", feature: tokens[i])
                        }
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                snets.append(snet)
            } else {
                i += 1
            }
        }

        return (snets, i)
    }

    // MARK: - VIAS

    private static func parseVias(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFViaDef], Int) {
        var i = start
        var vias: [DEFViaDef] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "VIAS" { i += 1 }
                return (vias, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let name = tokens[i]; i += 1
                var via = DEFViaDef(name: name)

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" {
                        i += 1
                        guard i < tokens.count else { break }
                        let kw = tokens[i].uppercased()
                        if kw == "VIARULE" {
                            i += 1
                            if i < tokens.count { via.viaRule = tokens[i]; i += 1 }
                        } else if kw == "CUTSIZE" {
                            i += 1
                            if i + 1 < tokens.count {
                                let w = try parseInt32(tokens, at: i, context: "VIA \(name) CUTSIZE width")
                                let h = try parseInt32(tokens, at: i + 1, context: "VIA \(name) CUTSIZE height")
                                via.cutSize = (w, h); i += 2
                            }
                        } else if kw == "CUTSPACING" {
                            i += 1
                            if i + 1 < tokens.count {
                                let x = try parseInt32(tokens, at: i, context: "VIA \(name) CUTSPACING x")
                                let y = try parseInt32(tokens, at: i + 1, context: "VIA \(name) CUTSPACING y")
                                via.cutSpacing = (x, y); i += 2
                            }
                        } else if kw == "ENCLOSURE" {
                            i += 1
                            if i + 3 < tokens.count {
                                let bx = try parseInt32(tokens, at: i, context: "VIA \(name) ENCLOSURE bottom x")
                                let by = try parseInt32(tokens, at: i + 1, context: "VIA \(name) ENCLOSURE bottom y")
                                let tx = try parseInt32(tokens, at: i + 2, context: "VIA \(name) ENCLOSURE top x")
                                let ty = try parseInt32(tokens, at: i + 3, context: "VIA \(name) ENCLOSURE top y")
                                via.botEnclosure = (bx, by)
                                via.topEnclosure = (tx, ty)
                                i += 4
                            }
                        } else if kw == "ROWCOL" {
                            i += 1
                            if i + 1 < tokens.count {
                                let r = try parseInt32(tokens, at: i, context: "VIA \(name) ROWCOL rows")
                                let c = try parseInt32(tokens, at: i + 1, context: "VIA \(name) ROWCOL columns")
                                via.rowCol = (r, c); i += 2
                            }
                        } else if kw == "LAYERS" || kw == "RECT" {
                            // VIARULE generated via: + LAYERS botLayer cutLayer topLayer
                            if kw == "LAYERS" {
                                i += 1
                                // 3 layer names
                                for _ in 0..<3 {
                                    if i < tokens.count && tokens[i] != "+" && tokens[i] != ";" {
                                        via.layers.append(DEFViaLayer(layerName: tokens[i]))
                                        i += 1
                                    }
                                }
                            } else {
                                // + RECT layerName ( x1 y1 ) ( x2 y2 )
                                i += 1
                                if i < tokens.count {
                                    let layerName = tokens[i]; i += 1
                                    i = skip("(", tokens, i)
                                    if i + 3 < tokens.count {
                                        let x1 = try parseInt32(tokens, at: i, context: "VIA \(name) RECT x1")
                                        let y1 = try parseInt32(tokens, at: i + 1, context: "VIA \(name) RECT y1")
                                        i += 2
                                        i = skip(")", tokens, i)
                                        i = skip("(", tokens, i)
                                        if i + 1 < tokens.count {
                                            let x2 = try parseInt32(tokens, at: i, context: "VIA \(name) RECT x2")
                                            let y2 = try parseInt32(tokens, at: i + 1, context: "VIA \(name) RECT y2")
                                            let rect = DEFRect(x1: x1, y1: y1, x2: x2, y2: y2)
                                            if let idx = via.layers.firstIndex(where: { $0.layerName == layerName }) {
                                                via.layers[idx].rects.append(rect)
                                            } else {
                                                via.layers.append(DEFViaLayer(layerName: layerName, rects: [rect]))
                                            }
                                            i += 2
                                        }
                                        i = skip(")", tokens, i)
                                    }
                                }
                            }
                        } else {
                            i += 1
                        }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                vias.append(via)
            } else {
                i += 1
            }
        }

        return (vias, i)
    }

    // MARK: - NONDEFAULTRULES

    private static func parseNondefaultRules(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFNondefaultRule], Int) {
        var i = start, rules: [DEFNondefaultRule] = []
        func name(_ context: String) throws -> String {
            guard i < tokens.count, !["+", ";", "-"].contains(tokens[i]) else {
                throw DEFError.invalidSourceSyntax(context: context, expected: "name", token: i < tokens.count ? tokens[i] : nil)
            }
            defer { i += 1 }
            return tokens[i]
        }
        func number(_ context: String) throws -> Int32 {
            defer { i += 1 }
            return try parseInt32(tokens, at: i, context: context)
        }
        if i < tokens.count, Int(tokens[i]) != nil { i += 1 }
        i = skip(";", tokens, i)
        while i < tokens.count, tokens[i] == "-" {
            try progress(1)
            i += 1
            var rule = DEFNondefaultRule(name: try name("NONDEFAULTRULES"))
            let context = "NONDEFAULTRULE \(rule.name)"
            while i < tokens.count, tokens[i] == "+" {
                try progress(1)
                i += 1
                let keyword = try name(context).uppercased()
                switch keyword {
                case "HARDSPACING": rule.hasHardSpacing = true
                case "LAYER":
                    let layer = try name(context)
                    guard i < tokens.count, tokens[i].uppercased() == "WIDTH" else {
                        throw DEFError.invalidSourceSyntax(context: context, expected: "WIDTH", token: i < tokens.count ? tokens[i] : nil)
                    }
                    i += 1
                    var values = DEFNondefaultRule.Layer(name: layer, width: try number("\(context) WIDTH"))
                    while i < tokens.count, tokens[i] != "+", tokens[i] != ";" {
                        let field = try name(context).uppercased(), value = try number("\(context) \(field)")
                        switch field {
                        case "DIAGWIDTH": values.diagonalWidth = value
                        case "SPACING": values.spacing = value
                        case "WIREEXT": values.wireExtension = value
                        default: throw DEFError.unsupportedSourceFeature(context: context, feature: field)
                        }
                    }
                    rule.layers.append(values)
                case "VIA": rule.viaNames.append(try name(context))
                case "VIARULE": rule.viaRuleNames.append(try name(context))
                case "MINCUTS":
                    let layer = try name(context)
                    rule.minimumCuts.append(.init(layerName: layer, count: try number("\(context) MINCUTS")))
                case "PROPERTY":
                    let (properties, next) = try parseProperties(tokens, from: i, progress: progress)
                    rule.properties += properties
                    i = next
                default: throw DEFError.unsupportedSourceFeature(context: context, feature: keyword)
                }
            }
            guard i < tokens.count, tokens[i] == ";" else {
                throw DEFError.invalidSourceSyntax(context: context, expected: ";", token: i < tokens.count ? tokens[i] : nil)
            }
            i += 1
            rules.append(rule)
        }
        guard i + 1 < tokens.count, tokens[i].uppercased() == "END", tokens[i + 1].uppercased() == "NONDEFAULTRULES" else {
            throw DEFError.invalidSourceSyntax(context: "NONDEFAULTRULES", expected: "END NONDEFAULTRULES", token: i < tokens.count ? tokens[i] : nil)
        }
        return (rules, i + 2)
    }

    // MARK: - BLOCKAGES

    private static func parseBlockages(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFBlockage], Int) {
        var i = start
        var blockages: [DEFBlockage] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "BLOCKAGES" { i += 1 }
                return (blockages, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let kw = tokens[i].uppercased()
                var blkType: DEFBlockage.BlockageType = .placement
                var layerName: String?
                var component: String?
                var pushdown = false

                if kw == "PLACEMENT" {
                    blkType = .placement; i += 1
                } else if kw == "ROUTING" {
                    blkType = .routing; i += 1
                } else if kw == "LAYER" {
                    // The layer form of the DEF standard describes a routing blockage.
                    i += 1
                    guard i < tokens.count, tokens[i] != ";" else {
                        throw DEFError.invalidSourceSyntax(context: "BLOCKAGES", expected: "LAYER name", token: i < tokens.count ? tokens[i] : nil)
                    }
                    blkType = .routing; layerName = tokens[i]; i += 1
                }

                var rects: [DEFRect] = []
                var polygons: [[IRPoint]] = []

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" {
                        i += 1
                        guard i < tokens.count else { break }
                        let subkw = tokens[i].uppercased()
                        if subkw == "LAYER" {
                            i += 1
                            if i < tokens.count { layerName = tokens[i]; i += 1 }
                        } else if subkw == "COMPONENT" {
                            i += 1
                            if i < tokens.count { component = tokens[i]; i += 1 }
                        } else if subkw == "PUSHDOWN" {
                            pushdown = true; i += 1
                        } else {
                            i += 1
                        }
                    } else if tokens[i].uppercased() == "RECT" {
                        i += 1
                        i = skip("(", tokens, i)
                        if i + 3 < tokens.count {
                            let x1 = try parseInt32(tokens, at: i, context: "BLOCKAGE RECT x1")
                            let y1 = try parseInt32(tokens, at: i + 1, context: "BLOCKAGE RECT y1")
                            i += 2
                            i = skip(")", tokens, i)
                            i = skip("(", tokens, i)
                            if i + 1 < tokens.count {
                                let x2 = try parseInt32(tokens, at: i, context: "BLOCKAGE RECT x2")
                                let y2 = try parseInt32(tokens, at: i + 1, context: "BLOCKAGE RECT y2")
                                rects.append(DEFRect(x1: x1, y1: y1, x2: x2, y2: y2))
                                i += 2
                            }
                            i = skip(")", tokens, i)
                        }
                    } else if tokens[i].uppercased() == "POLYGON" {
                        i += 1
                        var pts: [IRPoint] = []
                        while i < tokens.count && tokens[i] == "(" {
                            try progress(1)
                            i += 1
                            if i + 1 < tokens.count {
                                let x = try parseInt32(tokens, at: i, context: "BLOCKAGE POLYGON x")
                                let y = try parseInt32(tokens, at: i + 1, context: "BLOCKAGE POLYGON y")
                                pts.append(IRPoint(x: x, y: y))
                                i += 2
                            }
                            i = skip(")", tokens, i)
                        }
                        if !pts.isEmpty { polygons.append(pts) }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                blockages.append(DEFBlockage(blockageType: blkType, layerName: layerName,
                                             component: component, pushdown: pushdown,
                                             rects: rects, polygons: polygons))
            } else {
                i += 1
            }
        }

        return (blockages, i)
    }

    // MARK: - REGIONS

    private static func parseRegions(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFRegion], Int) {
        var i = start
        var regions: [DEFRegion] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "REGIONS" { i += 1 }
                return (regions, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let name = tokens[i]; i += 1
                var rects: [DEFRect] = []
                var regionType: DEFRegion.RegionType?

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "(" {
                        i += 1
                        if i + 1 < tokens.count {
                            let x1 = try parseInt32(tokens, at: i, context: "REGION \(name) RECT x1")
                            let y1 = try parseInt32(tokens, at: i + 1, context: "REGION \(name) RECT y1")
                            i += 2
                            i = skip(")", tokens, i)
                            i = skip("(", tokens, i)
                            if i + 1 < tokens.count {
                                let x2 = try parseInt32(tokens, at: i, context: "REGION \(name) RECT x2")
                                let y2 = try parseInt32(tokens, at: i + 1, context: "REGION \(name) RECT y2")
                                rects.append(DEFRect(x1: x1, y1: y1, x2: x2, y2: y2))
                                i += 2
                            }
                            i = skip(")", tokens, i)
                        } else {
                            i = skip(")", tokens, i)
                        }
                    } else if tokens[i] == "+" {
                        i += 1
                        if i < tokens.count && tokens[i].uppercased() == "TYPE" {
                            i += 1
                            if i < tokens.count {
                                regionType = DEFRegion.RegionType(rawValue: tokens[i].uppercased())
                                i += 1
                            }
                        } else {
                            i += 1
                        }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                regions.append(DEFRegion(name: name, rects: rects, regionType: regionType))
            } else {
                i += 1
            }
        }

        return (regions, i)
    }

    // MARK: - FILLS

    private static func parseFills(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFFill], Int) {
        var i = start
        var fills: [DEFFill] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "FILLS" { i += 1 }
                return (fills, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                // Expect LAYER keyword
                var layerName = ""
                var rects: [DEFRect] = []
                var polygons: [[IRPoint]] = []
                var opc = false

                if tokens[i].uppercased() == "LAYER" {
                    i += 1
                    if i < tokens.count { layerName = tokens[i]; i += 1 }
                }

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" {
                        i += 1
                        if i < tokens.count && tokens[i].uppercased() == "OPC" {
                            opc = true; i += 1
                        } else {
                            i += 1
                        }
                    } else if tokens[i].uppercased() == "RECT" {
                        i += 1
                        i = skip("(", tokens, i)
                        if i + 3 < tokens.count {
                            let x1 = try parseInt32(tokens, at: i, context: "FILL RECT x1")
                            let y1 = try parseInt32(tokens, at: i + 1, context: "FILL RECT y1")
                            i += 2
                            i = skip(")", tokens, i)
                            i = skip("(", tokens, i)
                            if i + 1 < tokens.count {
                                let x2 = try parseInt32(tokens, at: i, context: "FILL RECT x2")
                                let y2 = try parseInt32(tokens, at: i + 1, context: "FILL RECT y2")
                                rects.append(DEFRect(x1: x1, y1: y1, x2: x2, y2: y2))
                                i += 2
                            }
                            i = skip(")", tokens, i)
                        }
                    } else if tokens[i].uppercased() == "POLYGON" {
                        i += 1
                        var pts: [IRPoint] = []
                        while i < tokens.count && tokens[i] == "(" {
                            try progress(1)
                            i += 1
                            if i + 1 < tokens.count {
                                let x = try parseInt32(tokens, at: i, context: "FILL POLYGON x")
                                let y = try parseInt32(tokens, at: i + 1, context: "FILL POLYGON y")
                                pts.append(IRPoint(x: x, y: y))
                                i += 2
                            }
                            i = skip(")", tokens, i)
                        }
                        if !pts.isEmpty { polygons.append(pts) }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                fills.append(DEFFill(layerName: layerName, rects: rects, polygons: polygons, opc: opc))
            } else {
                i += 1
            }
        }

        return (fills, i)
    }

    // MARK: - GROUPS

    private static func parseGroups(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFGroup], Int) {
        var i = start
        var groups: [DEFGroup] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "GROUPS" { i += 1 }
                return (groups, i)
            }
            if tokens[i] == "-" {
                i += 1
                guard i < tokens.count else { break }
                let name = tokens[i]; i += 1
                var components: [String] = []
                var region: String?
                var props: [DEFProperty] = []

                // Component names before +
                while i < tokens.count && tokens[i] != "+" && tokens[i] != ";" {
                    try progress(1)
                    components.append(tokens[i]); i += 1
                }

                while i < tokens.count && tokens[i] != ";" {
                    try progress(1)
                    if tokens[i] == "+" {
                        i += 1
                        guard i < tokens.count else { break }
                        let kw = tokens[i].uppercased()
                        if kw == "REGION" {
                            i += 1
                            if i < tokens.count { region = tokens[i]; i += 1 }
                        } else if kw == "PROPERTY" {
                            i += 1
                            let (p, next) = try parseProperties(tokens, from: i, progress: progress)
                            props = p; i = next
                        } else {
                            i += 1
                        }
                    } else {
                        i += 1
                    }
                }
                i = skip(";", tokens, i)
                groups.append(DEFGroup(name: name, components: components,
                                       region: region, properties: props))
            } else {
                i += 1
            }
        }

        return (groups, i)
    }

    // MARK: - PROPERTYDEFINITIONS

    private static func parsePropertyDefinitions(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFPropertyDefinition], Int) {
        var i = start
        var defs: [DEFPropertyDefinition] = []

        while i < tokens.count {
            try progress(1)
            if tokens[i].uppercased() == "END" {
                i += 1
                if i < tokens.count && tokens[i].uppercased() == "PROPERTYDEFINITIONS" { i += 1 }
                return (defs, i)
            }
            // Each definition: objectType propName propType [RANGE min max] [defaultValue] ;
            let objectType = tokens[i]; i += 1
            guard i < tokens.count else { break }
            let propName = tokens[i]; i += 1
            guard i < tokens.count else { break }
            let propType = tokens[i]; i += 1

            var defaultValue: String?
            // Consume remaining tokens until semicolon, handling RANGE keyword
            while i < tokens.count && tokens[i] != ";" {
                try progress(1)
                let tok = tokens[i].uppercased()
                if tok == "RANGE" {
                    i += 1  // skip RANGE
                    // skip min and max values
                    if i < tokens.count && tokens[i] != ";" { i += 1 }
                    if i < tokens.count && tokens[i] != ";" { i += 1 }
                } else {
                    if defaultValue == nil { defaultValue = unquote(tokens[i]) }
                    i += 1
                }
            }
            i = skip(";", tokens, i)

            defs.append(DEFPropertyDefinition(objectType: objectType, propName: propName,
                                              propType: propType, defaultValue: defaultValue))
        }

        return (defs, i)
    }

    // MARK: - Helpers

    private static func skipSourceMetadata(_ tokens: [String], at index: Int, context: String) throws -> Int {
        let feature = tokens[index].uppercased()
        guard ["SOURCE", "WEIGHT", "ESTCAP", "FREQUENCY", "XTALK", "ORIGINAL"].contains(feature) else {
            throw DEFError.unsupportedSourceFeature(context: context, feature: feature)
        }
        guard index + 1 < tokens.count, !["+", ";", "(", ")"].contains(tokens[index + 1]) else {
            throw DEFError.invalidSourceSyntax(context: context, expected: feature + " value", token: tokens.dropFirst(index + 1).first)
        }
        return index + 2
    }

    private static func validateSourceConnection(_ tokens: [String], at index: Int, context: String) throws {
        guard index + 2 < tokens.count, tokens[index + 2] == ")",
              !["(", ")", "+", ";"].contains(tokens[index]),
              !["(", ")", "+", ";"].contains(tokens[index + 1]) else {
            throw DEFError.invalidSourceSyntax(context: context, expected: "( component pin )", token: tokens.dropFirst(index).first)
        }
    }

    private static func parseInt32(_ tokens: [String], at index: Int, context: String) throws -> Int32 {
        guard index < tokens.count else {
            throw DEFError.missingNumber(context: context)
        }
        guard let value = Int32(tokens[index]) else {
            throw DEFError.invalidNumber(context: context, token: tokens[index])
        }
        return value
    }

    private static func parseDouble(_ tokens: [String], at index: Int, context: String) throws -> Double {
        guard index < tokens.count else {
            throw DEFError.missingNumber(context: context)
        }
        guard let value = Double(tokens[index]), value.isFinite else {
            throw DEFError.invalidNumber(context: context, token: tokens[index])
        }
        return value
    }

    private static func previousRoutePoint(_ points: [IRPoint], axis: String, context: String) throws -> Int32 {
        guard let point = points.last else {
            throw DEFError.missingNumber(context: context)
        }
        return axis == "x" ? point.x : point.y
    }

    private static func skip(_ token: String, _ tokens: [String], _ i: Int) -> Int {
        if i < tokens.count && tokens[i] == token { return i + 1 }
        return i
    }

    private static func skipToSemicolon(_ tokens: [String], _ start: Int, progress: CodecProgress) throws -> Int {
        var i = start
        while i < tokens.count && tokens[i] != ";" {
            try progress(1)
            i += 1
        }
        return skip(";", tokens, i)
    }

    private static func unquote(_ s: String) -> String {
        if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
            return String(s.dropFirst().dropLast())
        }
        return s
    }

    private static func parseProperties(_ tokens: [String], from start: Int, progress: CodecProgress) throws -> ([DEFProperty], Int) {
        var i = start
        var props: [DEFProperty] = []
        while i + 1 < tokens.count && tokens[i] != ";" && tokens[i] != "+" {
            try progress(1)
            let key = tokens[i]; i += 1
            let value = unquote(tokens[i]); i += 1
            props.append(DEFProperty(key: key, value: value))
        }
        return (props, i)
    }
}
