import Foundation

enum XCell {
    case text(String)
    case number(Double)
    case header(String)
}

struct XSheet {
    var name: String
    var rows: [[XCell]]
    var columnWidths: [Double] = []
}

/// 直接生成 Office Open XML（.xlsx）——ZIP(stored) + SpreadsheetML，
/// 不依赖任何第三方库，导出的文件可被 Excel / Numbers / WPS 正常打开。
enum XLSXWriter {

    static func build(_ sheets: [XSheet]) -> Data {
        var files: [(String, Data)] = []

        files.append(("[Content_Types].xml", Data(contentTypes(sheets.count).utf8)))
        files.append(("_rels/.rels", Data(rootRels.utf8)))
        files.append(("xl/workbook.xml", Data(workbook(sheets).utf8)))
        files.append(("xl/_rels/workbook.xml.rels", Data(workbookRels(sheets.count).utf8)))
        files.append(("xl/styles.xml", Data(styles.utf8)))

        for (i, sheet) in sheets.enumerated() {
            files.append(("xl/worksheets/sheet\(i + 1).xml", Data(worksheet(sheet).utf8)))
        }

        return zip(files)
    }

    // MARK: - SpreadsheetML

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func colName(_ index: Int) -> String {
        var i = index
        var s = ""
        while i >= 0 {
            s = String(UnicodeScalar(UInt8(65 + i % 26))) + s
            i = i / 26 - 1
        }
        return s
    }

    private static func contentTypes(_ count: Int) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
        <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        """
        for i in 1...count {
            s += "<Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        s += "</Types>"
        return s
    }

    private static let rootRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    </Relationships>
    """

    private static func workbook(_ sheets: [XSheet]) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <sheets>
        """
        for (i, sheet) in sheets.enumerated() {
            s += "<sheet name=\"\(esc(sheet.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
        }
        s += "</sheets></workbook>"
        return s
    }

    private static func workbookRels(_ count: Int) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for i in 1...count {
            s += "<Relationship Id=\"rId\(i)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i).xml\"/>"
        }
        s += "<Relationship Id=\"rId\(count + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        s += "</Relationships>"
        return s
    }

    private static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    <numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00"/></numFmts>
    <fonts count="3">
    <font><sz val="11"/><name val="Calibri"/><color rgb="FF0A1222"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/><color rgb="FFFFFFFF"/></font>
    <font><sz val="10"/><name val="Calibri"/><color rgb="FF6B7A90"/></font>
    </fonts>
    <fills count="3">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF1D4ED8"/><bgColor indexed="64"/></patternFill></fill>
    </fills>
    <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
    <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
    <cellXfs count="3">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center"/></xf>
    <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
    </cellXfs>
    <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
    </styleSheet>
    """

    private static func worksheet(_ sheet: XSheet) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        """
        if !sheet.columnWidths.isEmpty {
            s += "<cols>"
            for (i, w) in sheet.columnWidths.enumerated() {
                s += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\(w)\" customWidth=\"1\"/>"
            }
            s += "</cols>"
        }
        s += "<sheetData>"
        for (r, row) in sheet.rows.enumerated() {
            let rowIndex = r + 1
            s += "<row r=\"\(rowIndex)\">"
            for (c, cell) in row.enumerated() {
                let ref = "\(colName(c))\(rowIndex)"
                switch cell {
                case .text(let v):
                    if v.isEmpty {
                        s += "<c r=\"\(ref)\"/>"
                    } else {
                        s += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(v))</t></is></c>"
                    }
                case .header(let v):
                    s += "<c r=\"\(ref)\" s=\"1\" t=\"inlineStr\"><is><t>\(esc(v))</t></is></c>"
                case .number(let v):
                    s += "<c r=\"\(ref)\" s=\"2\"><v>\(String(format: "%.2f", v))</v></c>"
                }
            }
            s += "</row>"
        }
        s += "</sheetData></worksheet>"
        return s
    }

    // MARK: - ZIP (stored)

    private static func crc32(_ data: Data) -> UInt32 {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            table[i] = c
        }
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    private static func appendU16(_ data: inout Data, _ v: UInt16) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendU32(_ data: inout Data, _ v: UInt32) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func zip(_ files: [(String, Data)]) -> Data {
        var local = Data()
        var central = Data()
        var offset: UInt32 = 0
        let (dosTime, dosDate) = (UInt16(0x6000), UInt16(0x5821)) // 12:00, 2024-01-01

        for (name, payload) in files {
            let nameData = Data(name.utf8)
            let crc = crc32(payload)
            let size = UInt32(payload.count)

            // local file header
            var header = Data()
            appendU32(&header, 0x04034b50)
            appendU16(&header, 20)
            appendU16(&header, 0)
            appendU16(&header, 0)          // method: stored
            appendU16(&header, dosTime)
            appendU16(&header, dosDate)
            appendU32(&header, crc)
            appendU32(&header, size)
            appendU32(&header, size)
            appendU16(&header, UInt16(nameData.count))
            appendU16(&header, 0)

            local.append(header)
            local.append(nameData)
            local.append(payload)

            // central directory record
            var cd = Data()
            appendU32(&cd, 0x02014b50)
            appendU16(&cd, 20)
            appendU16(&cd, 20)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, dosTime)
            appendU16(&cd, dosDate)
            appendU32(&cd, crc)
            appendU32(&cd, size)
            appendU32(&cd, size)
            appendU16(&cd, UInt16(nameData.count))
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU32(&cd, 0)
            appendU32(&cd, offset)
            central.append(cd)
            central.append(nameData)

            offset += UInt32(header.count + nameData.count + payload.count)
        }

        var out = local
        let cdOffset = UInt32(local.count)
        out.append(central)

        var eocd = Data()
        appendU32(&eocd, 0x06054b50)
        appendU16(&eocd, 0)
        appendU16(&eocd, 0)
        appendU16(&eocd, UInt16(files.count))
        appendU16(&eocd, UInt16(files.count))
        appendU32(&eocd, UInt32(central.count))
        appendU32(&eocd, cdOffset)
        appendU16(&eocd, 0)
        out.append(eocd)

        return out
    }
}
