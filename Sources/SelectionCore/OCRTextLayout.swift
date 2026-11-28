import CoreGraphics
import Foundation

/// One Vision observation, normalized to the image's top-left origin.
struct RecognizedLine: Equatable {
    let text: String
    let frame: CGRect
}

/// Rebuilds reading order and paragraph breaks from Vision's line boxes.
///
/// Vision returns separate observations for columns and fragments on the same
/// visual row. Sorting every box by its center is not enough: it can split a
/// row into multiple output lines and flatten real paragraph gaps. This layout
/// groups same-row fragments, reads them left to right, then inserts one
/// newline per line and a blank line for a paragraph-sized vertical gap.
///
/// Three layouts are attempted in order:
/// 1. table grids, where rows with aligned cell starts are joined with tabs;
/// 2. two-or-more article columns, read top-to-bottom per column;
/// 3. ordinary single-column text.
enum OCRTextLayout {
    static func text(from lines: [RecognizedLine]) -> String? {
        let lines = lines.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !lines.isEmpty else { return nil }

        if let table = tableAwareText(from: lines) {
            return table
        }
        if let split = columnSplit(in: lines) {
            return columnAwareText(lines: lines, split: split)
        }
        return layoutText(from: lines)
    }

    /// Flattens already-ordered lines into paragraphs. Column detection is
    /// intentionally not recursive here: callers pass a single column (or a
    /// normal one-column page), so a second split would be a table/figure.
    private static func layoutText(from lines: [RecognizedLine]) -> String? {
        guard !lines.isEmpty else { return nil }
        let rows = rows(of: lines)
        guard let first = rows.first else { return nil }

        let heights = rows.map(\.frame.height).sorted()
        let medianHeight = heights[heights.count / 2]
        let paragraphGap = max(0.03, medianHeight * 1.7)
        let lineGap = max(0.012, medianHeight * 0.8)
        let rightEdge = rows.map(\.frame.maxX).max() ?? first.frame.maxX

        var output = first.text
        for (previous, row) in zip(rows, rows.dropFirst()) {
            let gap = row.frame.minY - previous.frame.maxY
            if gap > paragraphGap {
                output += "\n\n" + row.text
            } else if gap > lineGap
                || startsListItem(row.text)
                || hasRoom(for: row, after: previous, rightEdge: rightEdge) {
                output += "\n" + row.text
            } else {
                output = joinWrapped(output, row.text)
            }
        }

        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Tables

    /// A table is a run of at least three visual rows where most rows expose
    /// two or more cells, the cell left edges repeat across rows, and the cells
    /// do not simply fill their columns (which is how article text looks).
    /// Prose before/after a table is kept in its normal paragraph order.
    private static func tableAwareText(from lines: [RecognizedLine]) -> String? {
        let rows = rows(of: lines)
        guard rows.count >= 3 else { return nil }
        let pageWidth = (lines.map(\.frame.maxX).max() ?? 0)
            - (lines.map(\.frame.minX).min() ?? 0)
        guard pageWidth > 0.05 else { return nil }

        var blocks: [String] = []
        var prose: [RecognizedLine] = []
        var foundTable = false
        var index = 0

        func flushProse() {
            guard !prose.isEmpty else { return }
            if let text = layoutText(from: prose), !text.isEmpty {
                blocks.append(text)
            }
            prose.removeAll(keepingCapacity: true)
        }

        while index < rows.count {
            if let run = tableRun(in: rows, startingAt: index, pageWidth: pageWidth) {
                flushProse()
                let table = tableText(rows: Array(rows[run]))
                if !table.isEmpty {
                    blocks.append(table)
                    foundTable = true
                }
                index = run.upperBound
            } else {
                prose.append(contentsOf: rows[index].cells)
                index += 1
            }
        }
        flushProse()
        guard foundTable else { return nil }

        let result = blocks.joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    private static func tableRun(
        in rows: [Row],
        startingAt start: Int,
        pageWidth: CGFloat
    ) -> Range<Int>? {
        var end = start
        while end < rows.count, rows[end].cells.count >= 2 {
            end += 1
        }
        guard end - start >= 3 else { return nil }
        guard isTable(rows: Array(rows[start..<end]), pageWidth: pageWidth) else {
            return nil
        }
        return start..<end
    }

    private static func isTable(rows: [Row], pageWidth: CGFloat) -> Bool {
        guard rows.count >= 3 else { return false }
        let cells = rows.flatMap(\.cells)
        guard cells.count >= 6 else { return false }

        // Cluster cell left edges. Article columns also repeat left edges, so
        // this only establishes the grid; the fill-ratio check below separates
        // table cells from full-width article lines.
        let tolerance = max(0.008, pageWidth * 0.025)
        let starts = cells.map(\.frame.minX).sorted()
        var anchors: [CGFloat] = []
        for start in starts {
            if let last = anchors.last, abs(start - last) <= tolerance {
                continue
            }
            anchors.append(start)
        }
        guard anchors.count >= 2 else { return false }

        var columnCells = Array(repeating: [RecognizedLine](), count: anchors.count)
        var rowColumnCounts: [Int] = []
        for row in rows {
            var columns = Set<Int>()
            for cell in row.cells {
                guard let index = nearestAnchor(to: cell.frame.minX, in: anchors) else {
                    continue
                }
                guard abs(cell.frame.minX - anchors[index]) <= tolerance else {
                    continue
                }
                columnCells[index].append(cell)
                columns.insert(index)
            }
            rowColumnCounts.append(columns.count)
        }

        guard anchors.count >= 2,
              columnCells.allSatisfy({ $0.count >= 2 }) else {
            return false
        }
        let alignedRows = rowColumnCounts.filter { $0 >= 2 }.count
        guard alignedRows >= max(3, Int(Double(rows.count) * 0.8)) else {
            return false
        }

        // If cells fill their column, this is article text, not a table.
        // At least half of the columns must have visibly shorter cells.
        let fillRatios = columnCells.map { cells -> CGFloat in
            let widths = cells.map(\.frame.width)
            let maximum = widths.max() ?? 1
            return widths.reduce(0, +) / CGFloat(max(widths.count, 1)) / max(maximum, 0.001)
        }
        let medianFill = fillRatios.sorted()[fillRatios.count / 2]
        return medianFill < 0.82
    }

    private static func nearestAnchor(to value: CGFloat, in anchors: [CGFloat]) -> Int? {
        anchors.enumerated().min {
            abs($0.element - value) < abs($1.element - value)
        }?.offset
    }

    private static func tableText(rows: [Row]) -> String {
        rows.map { row in
            row.cells
                .sorted { $0.frame.minX < $1.frame.minX }
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\t")
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    // MARK: - Multi-column articles

    private struct ColumnSplit {
        let columns: [ClosedRange<CGFloat>]
        let gutters: [ClosedRange<CGFloat>]
        let fullWidth: [RecognizedLine]
    }

    /// Detect article columns from empty vertical gutters. Full-width
    /// titles/footers are excluded from gutter detection and placed back as
    /// horizontal separators. Requiring at least three lines per column avoids
    /// turning a row of table cells (or a short caption) into a column layout.
    private static func columnSplit(in lines: [RecognizedLine]) -> ColumnSplit? {
        guard lines.count >= 6 else { return nil }
        let minX = lines.map(\.frame.minX).min() ?? 0
        let maxX = lines.map(\.frame.maxX).max() ?? 0
        let pageWidth = maxX - minX
        guard pageWidth > 0.05 else { return nil }

        let narrow = lines.filter { $0.frame.width <= pageWidth * 0.60 }
        guard narrow.count >= 6 else { return nil }

        var intervals = narrow.map { (start: $0.frame.minX, end: $0.frame.maxX) }
            .sorted { $0.start < $1.start }
        var merged: [(start: CGFloat, end: CGFloat)] = []
        for interval in intervals {
            if let last = merged.last, interval.start <= last.end + 0.002 {
                merged[merged.count - 1].end = max(last.end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        intervals.removeAll(keepingCapacity: false)

        let minimumGutter = max(0.012, pageWidth * 0.03)
        var gutters: [ClosedRange<CGFloat>] = []
        for (left, right) in zip(merged, merged.dropFirst()) {
            let width = right.start - left.end
            if width >= minimumGutter {
                gutters.append(left.end...right.start)
            }
        }
        guard !gutters.isEmpty else { return nil }

        // Build column ranges from page edges and gutters. A gap that is only
        // an isolated short line will leave a column with fewer than three
        // lines and be rejected below.
        var columns: [ClosedRange<CGFloat>] = []
        var start = minX
        for gutter in gutters {
            guard gutter.lowerBound > start else { return nil }
            columns.append(start...gutter.lowerBound)
            start = gutter.upperBound
        }
        columns.append(start...maxX)
        guard columns.count >= 2 else { return nil }

        let tolerance: CGFloat = 0.004
        func columnIndex(for line: RecognizedLine) -> Int? {
            let center = line.frame.midX
            if let index = columns.firstIndex(where: { $0.contains(center) }) {
                return index
            }
            return columns.enumerated().min {
                abs(($0.element.lowerBound + $0.element.upperBound) / 2 - center)
                    < abs(($1.element.lowerBound + $1.element.upperBound) / 2 - center)
            }?.offset
        }

        func spansGutter(_ line: RecognizedLine) -> Bool {
            gutters.contains {
                line.frame.minX < $0.lowerBound - tolerance
                    && line.frame.maxX > $0.upperBound + tolerance
            }
        }

        let fullWidth = lines.filter {
            $0.frame.width > pageWidth * 0.60 || spansGutter($0)
        }
        let columnLines = columns.enumerated().map { index, _ in
            lines.filter { line in
                guard !fullWidth.contains(line) else { return false }
                return columnIndex(for: line) == index
            }
        }

        guard columns.count >= 2,
              columns.allSatisfy({ $0.upperBound - $0.lowerBound >= pageWidth * 0.12 }),
              columnLines.allSatisfy({ $0.count >= 3 }) else {
            return nil
        }
        return ColumnSplit(columns: columns, gutters: gutters, fullWidth: fullWidth)
    }

    private static func columnAwareText(
        lines: [RecognizedLine],
        split: ColumnSplit
    ) -> String? {
        let separators = split.fullWidth.sorted { $0.frame.midY < $1.frame.midY }

        func columnIndex(for line: RecognizedLine) -> Int? {
            let center = line.frame.midX
            if let index = split.columns.firstIndex(where: { $0.contains(center) }) {
                return index
            }
            return nil
        }
        func segmentText(_ segment: [RecognizedLine]) -> String? {
            var columns = Array(repeating: [RecognizedLine](), count: split.columns.count)
            var full: [RecognizedLine] = []
            for line in segment {
                if split.fullWidth.contains(line) {
                    full.append(line)
                } else if let index = columnIndex(for: line) {
                    columns[index].append(line)
                } else {
                    full.append(line)
                }
            }
            let fullText = layoutText(from: full)
            let columnTexts = columns.compactMap { layoutText(from: $0) }
            return ([fullText] + columnTexts)
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
        }

        var blocks: [String] = []
        var pending = lines
        for separator in separators {
            let before = pending.filter { $0.frame.midY < separator.frame.minY }
            if let text = segmentText(before), !text.isEmpty {
                blocks.append(text)
            }
            pending.removeAll { line in
                line == separator || line.frame.midY < separator.frame.minY
            }
            if let text = layoutText(from: [separator]), !text.isEmpty {
                blocks.append(text)
            }
        }
        if let text = segmentText(pending), !text.isEmpty {
            blocks.append(text)
        }
        let result = blocks.joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    // MARK: - Shared row/paragraph logic

    /// A wrapped line only ends early when the next word does not fit, so
    /// room for that word plus slack means the line was broken on purpose.
    /// Widths are estimated from the previous row's average character width.
    private static func hasRoom(
        for row: Row,
        after previous: Row,
        rightEdge: CGFloat
    ) -> Bool {
        let characterWidth = previous.frame.width / CGFloat(max(previous.text.count, 1))
        let room = rightEdge - previous.frame.maxX
        let firstWord: Int
        if let first = row.text.first, first.isCJKIdeograph {
            firstWord = 1
        } else {
            firstWord = row.text.prefix { !$0.isWhitespace }.count
        }
        return room > characterWidth * (CGFloat(firstWord) * 1.4 + 1)
    }

    private static func startsListItem(_ text: String) -> Bool {
        guard let first = text.first else { return false }
        if "•◦▪▫‣∙·●○■□▸►".contains(first) {
            return true
        }
        let rest = text.dropFirst()
        if "-*+".contains(first) {
            return rest.first == " "
        }
        let digits = text.prefix { $0.isASCII && $0.isNumber }
        guard (1...3).contains(digits.count) else { return false }
        let marker = text.dropFirst(digits.count)
        if marker.first == "、" {
            return true
        }
        return (marker.first == "." || marker.first == ")")
            && marker.dropFirst().first == " "
    }

    /// CJK wraps without spaces; Latin wraps at a space or a hyphen.
    private static func joinWrapped(_ head: String, _ tail: String) -> String {
        guard let last = head.last, let first = tail.first else {
            return head + tail
        }
        if last.isCJKIdeograph || first.isCJKIdeograph {
            return head + tail
        }
        if last == "-", head.dropLast().last?.isLetter == true, first.isLowercase {
            return String(head.dropLast()) + tail
        }
        return head + " " + tail
    }

    private struct Row {
        var text: String
        var frame: CGRect
        var cells: [RecognizedLine]
    }

    private static func rows(of lines: [RecognizedLine]) -> [Row] {
        // Vision's coordinate space has a bottom-left origin; the caller
        // already normalized these frames to top-left coordinates.
        let sorted = lines.sorted {
            if abs($0.frame.midY - $1.frame.midY) > 0.005 {
                return $0.frame.midY < $1.frame.midY
            }
            return $0.frame.minX < $1.frame.minX
        }

        var groups: [[RecognizedLine]] = []
        for line in sorted {
            if let last = groups.last?.last,
               abs(line.frame.midY - last.frame.midY) < min(line.frame.height, last.frame.height) * 0.5 {
                groups[groups.count - 1].append(line)
            } else {
                groups.append([line])
            }
        }

        return groups.map { group in
            let ordered = group.sorted { $0.frame.minX < $1.frame.minX }
            let text = ordered.map {
                $0.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }.joined(separator: " ")
            let frame = ordered.dropFirst().reduce(ordered[0].frame) {
                $0.union($1.frame)
            }
            return Row(text: text, frame: frame, cells: ordered)
        }
    }
}


private extension Character {
    var isCJKIdeograph: Bool {
        unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
                 0xF900...0xFAFF, 0xFF00...0xFFEF:
                true
            default:
                false
            }
        }
    }
}
