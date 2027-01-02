import Foundation
import LayoutIR

/// Writes a DEFDocument to DEF text format.
public enum DEFLibraryWriter {

    /// - Parameter progress: Receives the completed work. Its errors end the operation.
    public static func write(_ doc: DEFDocument, progress: CodecProgress = { _ in }) throws -> Data {
        var lines = DEFTextLines()

        lines.append("VERSION \(doc.version) ;")
        lines.append("DESIGN \(doc.designName) ;")

        if let bc = doc.busbitChars {
            lines.append("BUSBITCHARS \"\(bc)\" ;")
        }
        if let dc = doc.dividerChar {
            lines.append("DIVIDERCHAR \"\(dc)\" ;")
        }

        lines.append("UNITS DISTANCE MICRONS \(formatNum(doc.dbuPerMicron)) ;")

        if !doc.propertyDefinitions.isEmpty {
            lines.append("")
            lines.append("PROPERTYDEFINITIONS")
            for pd in doc.propertyDefinitions {
                try progress(1)
                var line = "  \(pd.objectType) \(pd.propName) \(pd.propType)"
                if let dv = pd.defaultValue { line += " \"\(dv)\"" }
                line += " ;"
                lines.append(line)
            }
            lines.append("END PROPERTYDEFINITIONS")
        }

        if let area = doc.dieArea {
            let pointsStr = area.points.map { "( \($0.x) \($0.y) )" }.joined(separator: " ")
            lines.append("DIEAREA \(pointsStr) ;")
        }

        for row in doc.rows {
            try progress(1)
            writeRow(row, to: &lines)
        }

        for track in doc.tracks {
            try progress(1)
            try writeTrack(track, to: &lines, progress: progress)
        }

        for grid in doc.gcellGrids {
            try progress(1)
            writeGCellGrid(grid, to: &lines)
        }

        if !doc.viaDefs.isEmpty {
            lines.append("")
            lines.append("VIAS \(doc.viaDefs.count) ;")
            for via in doc.viaDefs {
                try progress(1)
                try writeViaDef(via, to: &lines, progress: progress)
            }
            lines.append("END VIAS")
        }

        if !doc.nondefaultRules.isEmpty {
            lines.append("")
            lines.append("NONDEFAULTRULES \(doc.nondefaultRules.count) ;")
            for rule in doc.nondefaultRules {
                try progress(1)
                writeNondefaultRule(rule, to: &lines)
            }
            lines.append("END NONDEFAULTRULES")
        }

        if !doc.components.isEmpty {
            lines.append("")
            lines.append("COMPONENTS \(doc.components.count) ;")
            for comp in doc.components {
                try progress(1)
                try writeComponent(comp, to: &lines, progress: progress)
            }
            lines.append("END COMPONENTS")
        }

        if !doc.pins.isEmpty {
            lines.append("")
            lines.append("PINS \(doc.pins.count) ;")
            for pin in doc.pins {
                try progress(1)
                try writePin(pin, to: &lines, progress: progress)
            }
            lines.append("END PINS")
        }

        if !doc.blockages.isEmpty {
            lines.append("")
            lines.append("BLOCKAGES \(doc.blockages.count) ;")
            for blk in doc.blockages {
                try progress(1)
                try writeBlockage(blk, to: &lines, progress: progress)
            }
            lines.append("END BLOCKAGES")
        }

        if !doc.regions.isEmpty {
            lines.append("")
            lines.append("REGIONS \(doc.regions.count) ;")
            for reg in doc.regions {
                try progress(1)
                try writeRegion(reg, to: &lines, progress: progress)
            }
            lines.append("END REGIONS")
        }

        if !doc.nets.isEmpty {
            lines.append("")
            lines.append("NETS \(doc.nets.count) ;")
            for net in doc.nets {
                try progress(1)
                try writeNet(net, to: &lines, progress: progress)
            }
            lines.append("END NETS")
        }

        if !doc.specialNets.isEmpty {
            lines.append("")
            lines.append("SPECIALNETS \(doc.specialNets.count) ;")
            for snet in doc.specialNets {
                try progress(1)
                try writeSpecialNet(snet, to: &lines, progress: progress)
            }
            lines.append("END SPECIALNETS")
        }

        if !doc.fills.isEmpty {
            lines.append("")
            lines.append("FILLS \(doc.fills.count) ;")
            for fill in doc.fills {
                try progress(1)
                try writeFill(fill, to: &lines, progress: progress)
            }
            lines.append("END FILLS")
        }

        if !doc.groups.isEmpty {
            lines.append("")
            lines.append("GROUPS \(doc.groups.count) ;")
            for grp in doc.groups {
                try progress(1)
                try writeGroup(grp, to: &lines, progress: progress)
            }
            lines.append("END GROUPS")
        }

        if !doc.properties.isEmpty {
            for prop in doc.properties {
                try progress(1)
                lines.append("PROPERTY \(prop.key) \(prop.value) ;")
            }
        }

        lines.append("")
        lines.append("END DESIGN")
        lines.append("")

        return lines.data
    }

    // MARK: - ROW

    private static func writeRow(_ row: DEFRow, to lines: inout DEFTextLines) {
        var line = "ROW \(row.rowName) \(row.siteName) \(row.originX) \(row.originY) \(row.orientation.rawValue)"
        if row.numX != 1 || row.numY != 1 {
            line += " DO \(row.numX) BY \(row.numY)"
        }
        if row.stepX != 0 || row.stepY != 0 {
            line += " STEP \(row.stepX) \(row.stepY)"
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - TRACKS

    private static func writeTrack(_ track: DEFTrack, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "TRACKS \(track.direction.rawValue) \(track.start) DO \(track.numTracks) STEP \(track.step)"
        for layer in track.layerNames {
            try progress(1)
            line += " LAYER \(layer)"
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - GCELLGRID

    private static func writeGCellGrid(_ grid: DEFGCellGrid, to lines: inout DEFTextLines) {
        lines.append("GCELLGRID \(grid.direction.rawValue) \(grid.start) DO \(grid.numColumns) STEP \(grid.step) ;")
    }

    // MARK: - VIAS

    private static func writeViaDef(_ via: DEFViaDef, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(via.name)"
        if let vr = via.viaRule { line += " + VIARULE \(vr)" }
        if let cs = via.cutSize { line += " + CUTSIZE \(cs.width) \(cs.height)" }
        if let csp = via.cutSpacing { line += " + CUTSPACING \(csp.x) \(csp.y)" }
        if let be = via.botEnclosure, let te = via.topEnclosure {
            line += " + ENCLOSURE \(be.x) \(be.y) \(te.x) \(te.y)"
        }
        if let rc = via.rowCol { line += " + ROWCOL \(rc.rows) \(rc.cols)" }
        if !via.layers.isEmpty && via.viaRule != nil {
            let layerNames = via.layers.map(\.layerName).joined(separator: " ")
            line += " + LAYERS \(layerNames)"
        }
        for vl in via.layers {
            try progress(1)
            for r in vl.rects {
                try progress(1)
                line += " + RECT \(vl.layerName) ( \(r.x1) \(r.y1) ) ( \(r.x2) \(r.y2) )"
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - COMPONENTS

    private static func writeComponent(_ comp: DEFComponent, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(comp.name) \(comp.macro)"
        if let status = comp.placementStatus {
            if status == .unplaced {
                line += " + UNPLACED"
            } else {
                line += " + \(status.rawValue) ( \(comp.x) \(comp.y) ) \(comp.orientation.rawValue)"
            }
        }
        if let w = comp.weight { line += " + WEIGHT \(w)" }
        if let r = comp.region { line += " + REGION \(r)" }
        if let s = comp.source { line += " + SOURCE \(s)" }
        if !comp.properties.isEmpty {
            line += " + PROPERTY"
            for p in comp.properties {
                try progress(1)
                line += " \(p.key) \"\(p.value)\""
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - PINS

    private static func writePin(_ pin: DEFPin, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(pin.name)"
        if let net = pin.netName { line += " + NET \(net)" }
        if let dir = pin.direction { line += " + DIRECTION \(dir.rawValue)" }
        if let use = pin.use { line += " + USE \(use.rawValue)" }
        if pin.special { line += " + SPECIAL" }
        if pin.layerRects.isEmpty {
            if let layer = pin.layerName { line += " + LAYER \(layer)" }
        } else {
            for lr in pin.layerRects {
                try progress(1)
                line += " + LAYER \(lr.layerName)"
                for r in lr.rects {
                    try progress(1)
                    line += " ( \(r.x1) \(r.y1) ) ( \(r.x2) \(r.y2) )"
                }
            }
        }
        if let status = pin.placementStatus {
            if status == .unplaced {
                line += " + UNPLACED"
            } else {
                line += " + \(status.rawValue) ( \(pin.x) \(pin.y) ) \(pin.orientation.rawValue)"
            }
        }
        if !pin.properties.isEmpty {
            line += " + PROPERTY"
            for p in pin.properties {
                try progress(1)
                line += " \(p.key) \"\(p.value)\""
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - BLOCKAGES

    private static func writeBlockage(_ blk: DEFBlockage, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line: String
        if blk.blockageType == .routing, let layer = blk.layerName {
            line = "  - LAYER \(layer)"
        } else {
            line = "  - \(blk.blockageType.rawValue)"
            if let layer = blk.layerName { line += " + LAYER \(layer)" }
        }
        if let comp = blk.component { line += " + COMPONENT \(comp)" }
        if blk.pushdown { line += " + PUSHDOWN" }
        for r in blk.rects {
            try progress(1)
            line += " RECT ( \(r.x1) \(r.y1) ) ( \(r.x2) \(r.y2) )"
        }
        for poly in blk.polygons {
            try progress(1)
            let ptsStr = poly.map { "( \($0.x) \($0.y) )" }.joined(separator: " ")
            line += " POLYGON \(ptsStr)"
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - NONDEFAULTRULES

    private static func writeNondefaultRule(_ rule: DEFNondefaultRule, to lines: inout DEFTextLines) {
        var line = "  - \(rule.name)"
        if rule.hasHardSpacing { line += " + HARDSPACING" }
        for layer in rule.layers {
            line += " + LAYER \(layer.name) WIDTH \(layer.width)"
            if let value = layer.diagonalWidth { line += " DIAGWIDTH \(value)" }
            if let value = layer.spacing { line += " SPACING \(value)" }
            if let value = layer.wireExtension { line += " WIREEXT \(value)" }
        }
        for name in rule.viaNames { line += " + VIA \(name)" }
        for name in rule.viaRuleNames { line += " + VIARULE \(name)" }
        for cuts in rule.minimumCuts { line += " + MINCUTS \(cuts.layerName) \(cuts.count)" }
        if !rule.properties.isEmpty { line += " + PROPERTY" + rule.properties.map { " \($0.key) \"\($0.value)\"" }.joined() }
        lines.append(line + " ;")
    }

    // MARK: - REGIONS

    private static func writeRegion(_ reg: DEFRegion, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(reg.name)"
        for r in reg.rects {
            try progress(1)
            line += " ( \(r.x1) \(r.y1) ) ( \(r.x2) \(r.y2) )"
        }
        if let rt = reg.regionType { line += " + TYPE \(rt.rawValue)" }
        line += " ;"
        lines.append(line)
    }

    // MARK: - NETS

    private static func writeNet(_ net: DEFNet, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(net.name)"
        for conn in net.connections {
            try progress(1)
            line += " ( \(conn.componentName) \(conn.pinName) )"
        }
        if let rule = net.nondefaultRule { line += " + NONDEFAULTRULE \(rule)" }
        if let use = net.use { line += " + USE \(use.rawValue)" }
        for wire in net.routing {
            try progress(1)
            guard wire.style == nil else {
                throw DEFError.unsupportedRouteFeature(context: "NET \(net.name)", feature: "STYLE")
            }
            guard wire.pointExtensions.isEmpty || wire.pointExtensions.count == wire.points.count else {
                throw DEFError.unsupportedRouteFeature(context: "NET \(net.name)", feature: "misaligned extensions")
            }
            line += wire.status == .new_ ? " NEW \(wire.layerName)" : " + \(wire.status.rawValue) \(wire.layerName)"
            if wire.taper { line += " TAPER" }
            for (index, p) in wire.points.enumerated() {
                try progress(1)
                let ext = wire.pointExtensions.isEmpty ? nil : wire.pointExtensions[index]
                if let ext {
                    guard ext >= 0 else { throw DEFError.invalidNumber(context: "NET \(net.name) route extension", token: String(ext)) }
                    line += " ( \(p.x) \(p.y) \(ext) )"
                } else { line += " ( \(p.x) \(p.y) )" }
            }
            if let via = wire.viaName {
                line += " \(via)"
                if wire.viaOrientation != .n { line += " \(wire.viaOrientation.rawValue)" }
            }
            if let patch = wire.patch {
                guard wire.viaName == nil, !wire.points.isEmpty, patch.x1 < patch.x2, patch.y1 < patch.y2 else {
                    throw DEFError.unsupportedRouteFeature(context: "NET \(net.name)", feature: "RECT without area or after a via")
                }
                line += " RECT ( \(patch.x1) \(patch.y1) \(patch.x2) \(patch.y2) )"
            }
        }
        if !net.properties.isEmpty {
            line += " + PROPERTY"
            for p in net.properties {
                try progress(1)
                line += " \(p.key) \"\(p.value)\""
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - SPECIALNETS

    private static func writeSpecialNet(_ snet: DEFSpecialNet, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(snet.name)"
        for conn in snet.connections {
            try progress(1)
            line += " ( \(conn.componentName) \(conn.pinName) )"
        }
        if let use = snet.use { line += " + USE \(use.rawValue)" }
        if let src = snet.source { line += " + SOURCE \(src)" }
        if let w = snet.weight { line += " + WEIGHT \(w)" }
        var shieldedNet: String?
        for seg in snet.routing {
            try progress(1)
            guard seg.status == .new_ ? seg.shieldedNet == shieldedNet : (seg.status == .shield) == (seg.shieldedNet != nil) else {
                throw DEFError.unsupportedRouteFeature(context: "SPECIALNET \(snet.name)", feature: "SHIELD without its net")
            }
            shieldedNet = seg.shieldedNet
            let status = seg.status == .new_ ? "NEW" : "+ \(seg.status.rawValue)" + (shieldedNet.map { " \($0)" } ?? "")
            line += " \(status) \(seg.layerName) \(seg.width)"
            if let shape = seg.shape { line += " + SHAPE \(shape.rawValue)" }
            for p in seg.points {
                try progress(1)
                if let viaName = p.viaName {
                    line += " \(viaName)"
                    if let orientation = p.viaOrientation, orientation != .n { line += " \(orientation.rawValue)" }
                } else {
                    let xStr = p.x.map { String($0) } ?? "*"
                    let yStr = p.y.map { String($0) } ?? "*"
                    if let ext = p.ext {
                        guard ext >= 0 else { throw DEFError.invalidNumber(context: "SPECIALNET \(snet.name) route extension", token: String(ext)) }
                        line += " ( \(xStr) \(yStr) \(ext) )"
                    } else {
                        line += " ( \(xStr) \(yStr) )"
                    }
                }
            }
        }
        if !snet.properties.isEmpty {
            line += " + PROPERTY"
            for p in snet.properties {
                try progress(1)
                line += " \(p.key) \"\(p.value)\""
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - FILLS

    private static func writeFill(_ fill: DEFFill, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - LAYER \(fill.layerName)"
        if fill.opc { line += " + OPC" }
        for r in fill.rects {
            try progress(1)
            line += " RECT ( \(r.x1) \(r.y1) ) ( \(r.x2) \(r.y2) )"
        }
        for poly in fill.polygons {
            try progress(1)
            let ptsStr = poly.map { "( \($0.x) \($0.y) )" }.joined(separator: " ")
            line += " POLYGON \(ptsStr)"
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - GROUPS

    private static func writeGroup(_ grp: DEFGroup, to lines: inout DEFTextLines, progress: CodecProgress) throws {
        var line = "  - \(grp.name)"
        for comp in grp.components {
            try progress(1)
            line += " \(comp)"
        }
        if let reg = grp.region { line += " + REGION \(reg)" }
        if !grp.properties.isEmpty {
            line += " + PROPERTY"
            for p in grp.properties {
                try progress(1)
                line += " \(p.key) \"\(p.value)\""
            }
        }
        line += " ;"
        lines.append(line)
    }

    // MARK: - Helpers

    private static func formatNum(_ val: Double) -> String {
        if val == val.rounded() && val.magnitude < 1e15 { return String(Int(val)) }
        return String(val)
    }
}
