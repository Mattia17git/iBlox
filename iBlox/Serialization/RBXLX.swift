import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

enum RBXLXWriter {
    static let rootExtrasKey = "__RootXML"

    static func write(_ game: Instance) -> Data {
        var out = ""
        out.reserveCapacity(64 * 1024)
        out += "<roblox xmlns:xmime=\"http://www.w3.org/2005/05/xmlmime\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:noNamespaceSchemaLocation=\"http://www.roblox.com/roblox.xsd\" version=\"4\">\n"
        out += "\t<Meta name=\"ExplicitAutoJoints\">true</Meta>\n"
        out += "\t<External>null</External>\n\t<External>nil</External>\n"
        let roots = game.className == "DataModel" ? game.children : [game]
        for child in roots { writeItem(child, into: &out, indent: 1) }
        if case .raw(_, let xml)? = game[rootExtrasKey] { out += xml + "\n" }
        out += "</roblox>\n"
        return Data(out.utf8)
    }

    static func referent(for inst: Instance) -> String {
        if let r = inst.referent { return r }
        let r = "RBX" + inst.id.uuidString.replacingOccurrences(of: "-", with: "")
        inst.referent = r
        return r
    }

    private static func writeItem(_ inst: Instance, into out: inout String, indent: Int) {
        let pad = String(repeating: "\t", count: indent)
        out += "\(pad)<Item class=\"\(escape(inst.className))\" referent=\"\(referent(for: inst))\">\n"
        out += "\(pad)\t<Properties>\n"
        for key in inst.propertyOrder {
            guard key != rootExtrasKey, let value = inst[key] else { continue }
            out += "\(pad)\t\t" + property(key, value) + "\n"
        }
        out += "\(pad)\t</Properties>\n"
        for c in inst.children { writeItem(c, into: &out, indent: indent + 1) }
        out += "\(pad)</Item>\n"
    }

    static func property(_ name: String, _ value: PropertyValue) -> String {
        let n = escape(name)
        let tag = value.xmlTag
        let body: String
        switch value {
        case .string(let s): body = escape(s)
        case .protectedString(let s):
            body = "<![CDATA[" + s.replacingOccurrences(of: "]]>", with: "]]]]><![CDATA[>") + "]]>"
        case .bool(let b): body = b ? "true" : "false"
        case .int(let i), .token(let i): body = String(i)
        case .int64(let i): body = String(i)
        case .float(let d), .double(let d): body = number(d)
        case .vector3(let v):
            body = "<X>\(number(v.x))</X><Y>\(number(v.y))</Y><Z>\(number(v.z))</Z>"
        case .cframe(let c):
            var s = "<X>\(number(c.position.x))</X><Y>\(number(c.position.y))</Y><Z>\(number(c.position.z))</Z>"
            let names = ["R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
            for (i, k) in names.enumerated() { s += "<\(k)>\(number(c.r[i]))</\(k)>" }
            body = s
        case .color3(let c):
            body = "<R>\(number(c.r))</R><G>\(number(c.g))</G><B>\(number(c.b))</B>"
        case .color3uint8(let c): body = String(c.packed)
        case .content(let s): body = s.isEmpty ? "<null></null>" : "<url>\(escape(s))</url>"
        case .binaryString(let s): body = s
        case .raw(_, let xml): body = xml
        }
        return "<\(tag) name=\"\(n)\">\(body)</\(tag)>"
    }

    static func number(_ d: Double) -> String {
        if d.isNaN { return "NAN" }
        if d.isInfinite { return d > 0 ? "INF" : "-INF" }
        if d == d.rounded() && abs(d) < 1e15 { return String(Int64(d)) }
        return String(d)
    }

    static func escape(_ s: String) -> String {
        var r = ""
        r.reserveCapacity(s.count)
        for ch in s.unicodeScalars {
            switch ch {
            case "&": r += "&amp;"
            case "<": r += "&lt;"
            case ">": r += "&gt;"
            case "\"": r += "&quot;"
            case "'": r += "&apos;"
            default:
                if ch.value < 0x20 && ch != "\n" && ch != "\t" && ch != "\r" {
                    r += "&#\(ch.value);"
                } else {
                    r.unicodeScalars.append(ch)
                }
            }
        }
        return r
    }
}

enum RBXLXError: LocalizedError {
    case binaryFormat
    case parse(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .binaryFormat:
            return "This is a binary file (.rbxl). In Roblox Studio use File > Save to File As... and pick the .rbxlx (XML) format."
        case .parse(let m): return "Invalid .rbxlx file: \(m)"
        case .empty: return "The file contains no objects."
        }
    }
}

final class RBXLXReader: NSObject, XMLParserDelegate {
    static func read(_ data: Data) throws -> Instance {
        if data.starts(with: Array("<roblox!".utf8)) { throw RBXLXError.binaryFormat }
        let reader = RBXLXReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        guard parser.parse() else {
            throw RBXLXError.parse(parser.parserError?.localizedDescription ?? "unknown error")
        }
        if reader.game.children.isEmpty { throw RBXLXError.empty }
        if !reader.rootExtras.isEmpty {
            reader.game.set(RBXLXWriter.rootExtrasKey, .raw(tag: "__root", innerXML: reader.rootExtras))
        }
        return reader.game
    }

    private let game = Instance("DataModel", name: "Game")
    private var stack: [Instance] = []
    private var inProperties = false

    private var propTag: String?
    private var propName: String?
    private var propDepth = 0
    private var propText = ""
    private var propRaw = ""
    private var childTexts: [String: String] = [:]
    private var currentChild: String?
    private var childText = ""

    private var rootExtras = ""
    private var rootRawDepth = 0
    private var elementDepth = 0

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        elementDepth += 1

        if rootRawDepth > 0 {
            rootRawDepth += 1
            rootExtras += openTag(elementName, attributeDict)
            return
        }

        if propTag != nil {
            propDepth += 1
            propRaw += openTag(elementName, attributeDict)
            if propDepth == 2 { currentChild = elementName; childText = "" }
            return
        }

        switch elementName {
        case "roblox":
            break
        case "Item":
            let inst = Instance(attributeDict["class"] ?? "Folder")
            inst.removeProperty("Name")
            inst.referent = attributeDict["referent"]
            if let parent = stack.last { parent.addChild(inst) } else { game.addChild(inst) }
            stack.append(inst)
        case "Properties":
            inProperties = true
        case "External", "Meta":
            break
        default:
            if inProperties {
                propTag = elementName
                propName = attributeDict["name"] ?? elementName
                propDepth = 1
                propText = ""
                propRaw = ""
                childTexts = [:]
            } else if elementDepth == 2 {
                rootRawDepth = 1
                rootExtras += "\t" + openTag(elementName, attributeDict)
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if rootRawDepth > 0 { rootExtras += RBXLXWriter.escape(string); return }
        guard propTag != nil else { return }
        propRaw += RBXLXWriter.escape(string)
        if propDepth == 1 { propText += string } else if propDepth == 2 { childText += string }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        let s = String(decoding: CDATABlock, as: UTF8.self)
        if rootRawDepth > 0 { rootExtras += "<![CDATA[\(s)]]>"; return }
        guard propTag != nil else { return }
        propRaw += "<![CDATA[" + s.replacingOccurrences(of: "]]>", with: "]]]]><![CDATA[>") + "]]>"
        if propDepth == 1 { propText += s } else if propDepth == 2 { childText += s }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        defer { elementDepth -= 1 }

        if rootRawDepth > 0 {
            rootExtras += "</\(elementName)>"
            rootRawDepth -= 1
            if rootRawDepth == 0 { rootExtras += "\n" }
            return
        }

        if let tag = propTag {
            if propDepth == 1 {
                if let name = propName, let inst = stack.last {
                    inst.set(name, convert(tag: tag))
                }
                propTag = nil
                propName = nil
                propDepth = 0
                return
            }
            if propDepth == 2, let c = currentChild {
                childTexts[c] = childText.trimmingCharacters(in: .whitespacesAndNewlines)
                currentChild = nil
            }
            propRaw += "</\(elementName)>"
            propDepth -= 1
            return
        }

        switch elementName {
        case "Item": _ = stack.popLast()
        case "Properties": inProperties = false
        default: break
        }
    }

    private func openTag(_ name: String, _ attrs: [String: String]) -> String {
        var s = "<\(name)"
        for (k, v) in attrs.sorted(by: { $0.key < $1.key }) { s += " \(k)=\"\(RBXLXWriter.escape(v))\"" }
        return s + ">"
    }

    private func num(_ s: String?) -> Double {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines) else { return 0 }
        switch s.uppercased() {
        case "INF", "+INF": return .infinity
        case "-INF": return -.infinity
        case "NAN": return .nan
        default: return Double(s) ?? 0
        }
    }

    private func convert(tag: String) -> PropertyValue {
        let text = propText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch tag {
        case "string": return .string(propText)
        case "ProtectedString": return .protectedString(propText)
        case "bool": return .bool(text.lowercased() == "true")
        case "int": return .int(Int(text) ?? Int(num(text)))
        case "int64": return .int64(Int64(text) ?? Int64(num(text)))
        case "float": return .float(num(text))
        case "double": return .double(num(text))
        case "token": return .token(Int(text) ?? 0)
        case "Vector3":
            return .vector3(Vec3(x: num(childTexts["X"]), y: num(childTexts["Y"]), z: num(childTexts["Z"])))
        case "CoordinateFrame":
            let names = ["R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
            let r = names.map { num(childTexts[$0]) }
            return .cframe(CFrame(position: Vec3(x: num(childTexts["X"]), y: num(childTexts["Y"]), z: num(childTexts["Z"])), r: r))
        case "Color3":
            if childTexts["R"] != nil {
                return .color3(Color3(r: num(childTexts["R"]), g: num(childTexts["G"]), b: num(childTexts["B"])))
            }
            return .color3(Color3(packed: UInt32(truncatingIfNeeded: Int64(text) ?? 0)))
        case "Color3uint8":
            return .color3uint8(Color3(packed: UInt32(truncatingIfNeeded: Int64(text) ?? 0)))
        case "Content":
            if let url = childTexts["url"] { return .content(url) }
            if childTexts["null"] != nil { return .content("") }
            return .raw(tag: tag, innerXML: propRaw)
        case "BinaryString": return .binaryString(text)
        default: return .raw(tag: tag, innerXML: propRaw)
        }
    }
}
