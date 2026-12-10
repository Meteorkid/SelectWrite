import XCTest
@testable import SelectionTranslator

final class OCRTextLayoutTests: XCTestCase {
    func testSameRowFragmentsJoinLeftToRight() {
        let lines = [
            RecognizedLine(
                text: "world",
                frame: CGRect(x: 0.55, y: 0.00, width: 0.35, height: 0.05)
            ),
            RecognizedLine(
                text: "Hello",
                frame: CGRect(x: 0.05, y: 0.01, width: 0.40, height: 0.05)
            )
        ]

        XCTAssertEqual(OCRTextLayout.text(from: lines), "Hello world")
    }

    func testParagraphGapBecomesBlankLine() {
        let lines = [
            RecognizedLine(
                text: "First paragraph",
                frame: CGRect(x: 0.10, y: 0.00, width: 0.70, height: 0.04)
            ),
            RecognizedLine(
                text: "Second paragraph",
                frame: CGRect(x: 0.10, y: 0.13, width: 0.70, height: 0.04)
            )
        ]

        XCTAssertEqual(OCRTextLayout.text(from: lines), "First paragraph\n\nSecond paragraph")
    }

    func testTwoColumnArticleReadsLeftColumnBeforeRight() {
        var lines: [RecognizedLine] = [
            RecognizedLine(
                text: "Article title",
                frame: CGRect(x: 0.16, y: 0.00, width: 0.56, height: 0.04)
            )
        ]
        for index in 0..<3 {
            let y = 0.10 + CGFloat(index) * 0.08
            lines.append(RecognizedLine(
                text: "Left \(index + 1)",
                frame: CGRect(x: 0.05, y: y, width: 0.38, height: 0.04)
            ))
            lines.append(RecognizedLine(
                text: "Right \(index + 1)",
                frame: CGRect(x: 0.55, y: y, width: 0.38, height: 0.04)
            ))
        }
        lines.append(RecognizedLine(
            text: "Page footer",
            frame: CGRect(x: 0.10, y: 0.36, width: 0.80, height: 0.04)
        ))

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Article title\n\nLeft 1\nLeft 2\nLeft 3\n\nRight 1\nRight 2\nRight 3\n\nPage footer"
        )
    }

    func testFullWidthSectionHeadingSplitsColumnSegments() {
        var lines: [RecognizedLine] = [
            RecognizedLine(
                text: "Article title",
                frame: CGRect(x: 0.16, y: 0.00, width: 0.56, height: 0.04)
            )
        ]
        for index in 0..<3 {
            let y = 0.10 + CGFloat(index) * 0.08
            lines.append(RecognizedLine(
                text: "Left \(index + 1)",
                frame: CGRect(x: 0.05, y: y, width: 0.38, height: 0.04)
            ))
            lines.append(RecognizedLine(
                text: "Right \(index + 1)",
                frame: CGRect(x: 0.55, y: y, width: 0.38, height: 0.04)
            ))
        }
        lines.append(RecognizedLine(
            text: "Section",
            frame: CGRect(x: 0.16, y: 0.30, width: 0.56, height: 0.04)
        ))
        for index in 0..<3 {
            let y = 0.36 + CGFloat(index) * 0.08
            lines.append(RecognizedLine(
                text: "Left \(index + 4)",
                frame: CGRect(x: 0.05, y: y, width: 0.38, height: 0.04)
            ))
            lines.append(RecognizedLine(
                text: "Right \(index + 4)",
                frame: CGRect(x: 0.55, y: y, width: 0.38, height: 0.04)
            ))
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Article title\n\nLeft 1\nLeft 2\nLeft 3\n\nRight 1\nRight 2\nRight 3\n\nSection\n\nLeft 4\nLeft 5\nLeft 6\n\nRight 4\nRight 5\nRight 6"
        )
    }

    func testTwoColumnsWithoutHeaderStayInReadingOrder() {
        var lines: [RecognizedLine] = []
        for index in 0..<3 {
            let y = 0.04 + CGFloat(index) * 0.08
            lines.append(RecognizedLine(
                text: "L\(index + 1)",
                frame: CGRect(x: 0.04, y: y, width: 0.40, height: 0.04)
            ))
            lines.append(RecognizedLine(
                text: "R\(index + 1)",
                frame: CGRect(x: 0.56, y: y, width: 0.40, height: 0.04)
            ))
        }

        XCTAssertEqual(OCRTextLayout.text(from: lines), "L1\nL2\nL3\n\nR1\nR2\nR3")
    }

    func testSingleColumnWithManyNarrowLinesIsNotSplit() {
        var lines: [RecognizedLine] = []
        for index in 0..<6 {
            lines.append(RecognizedLine(
                text: "Line \(index + 1)",
                frame: CGRect(x: 0.05, y: CGFloat(index) * 0.10, width: 0.38, height: 0.04)
            ))
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Line 1\nLine 2\nLine 3\nLine 4\nLine 5\nLine 6"
        )
    }

    func testOrdinaryLineGapUsesSingleNewline() {
        let lines = [
            RecognizedLine(
                text: "line one",
                frame: CGRect(x: 0.10, y: 0.00, width: 0.70, height: 0.04)
            ),
            RecognizedLine(
                text: "line two",
                frame: CGRect(x: 0.10, y: 0.09, width: 0.70, height: 0.04)
            )
        ]

        XCTAssertEqual(OCRTextLayout.text(from: lines), "line one\nline two")
    }

    func testWrappedLinesJoinIntoParagraph() {
        let lines = [
            RecognizedLine(
                text: "The quick brown fox",
                frame: CGRect(x: 0.04, y: 0.00, width: 0.80, height: 0.04)
            ),
            RecognizedLine(
                text: "jumps over the dog.",
                frame: CGRect(x: 0.04, y: 0.05, width: 0.55, height: 0.04)
            )
        ]

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "The quick brown fox jumps over the dog."
        )
    }

    func testListMarkerStartsNewLine() {
        let lines = [
            RecognizedLine(
                text: "Intro",
                frame: CGRect(x: 0.04, y: 0.00, width: 0.40, height: 0.04)
            ),
            RecognizedLine(
                text: "• First item",
                frame: CGRect(x: 0.04, y: 0.05, width: 0.40, height: 0.04)
            )
        ]

        XCTAssertEqual(OCRTextLayout.text(from: lines), "Intro\n• First item")
    }

    func testChineseWrappedLinesJoinWithoutSpace() {
        let lines = [
            RecognizedLine(
                text: "这是第一行",
                frame: CGRect(x: 0.04, y: 0.00, width: 0.80, height: 0.04)
            ),
            RecognizedLine(
                text: "这是第二行",
                frame: CGRect(x: 0.04, y: 0.05, width: 0.40, height: 0.04)
            )
        ]

        XCTAssertEqual(OCRTextLayout.text(from: lines), "这是第一行这是第二行")
    }


    func testThreeColumnArticleReadsColumnsLeftToRight() {
        var lines: [RecognizedLine] = [
            RecognizedLine(
                text: "Three columns",
                frame: CGRect(x: 0.05, y: 0.00, width: 0.80, height: 0.04)
            )
        ]
        let columnX: [CGFloat] = [0.05, 0.36, 0.67]
        for column in 0..<3 {
            for index in 0..<3 {
                lines.append(RecognizedLine(
                    text: "\(["A", "B", "C"][column])\(index + 1)",
                    frame: CGRect(
                        x: columnX[column],
                        y: 0.10 + CGFloat(index) * 0.08,
                        width: 0.26,
                        height: 0.04
                    )
                ))
            }
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Three columns\n\nA1\nA2\nA3\n\nB1\nB2\nB3\n\nC1\nC2\nC3"
        )
    }

    func testTableRowsPreserveCellColumns() {
        let rows: [(String, String, String)] = [
            ("Name", "Age", "City"),
            ("Alice", "30", "Beijing"),
            ("Bob", "25", "Shanghai"),
            ("Carol", "41", "Shenzhen")
        ]
        let widths: [[CGFloat]] = [
            [0.14, 0.06, 0.10],
            [0.10, 0.04, 0.12],
            [0.07, 0.04, 0.13],
            [0.09, 0.04, 0.14]
        ]
        let columns: [CGFloat] = [0.05, 0.40, 0.70]

        var lines: [RecognizedLine] = []
        for (rowIndex, row) in rows.enumerated() {
            let y = 0.05 + CGFloat(rowIndex) * 0.09
            for (columnIndex, text) in [row.0, row.1, row.2].enumerated() {
                lines.append(RecognizedLine(
                    text: text,
                    frame: CGRect(
                        x: columns[columnIndex],
                        y: y,
                        width: widths[rowIndex][columnIndex],
                        height: 0.04
                    )
                ))
            }
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Name\tAge\tCity\nAlice\t30\tBeijing\nBob\t25\tShanghai\nCarol\t41\tShenzhen"
        )
    }

    func testTableWithProseKeepsParagraphAndTabularBlock() {
        var lines: [RecognizedLine] = [
            RecognizedLine(
                text: "Quarterly report",
                frame: CGRect(x: 0.05, y: 0.00, width: 0.80, height: 0.04)
            )
        ]
        let rows: [(String, String, String)] = [
            ("Region", "Sales", "Growth"),
            ("North", "120", "8%"),
            ("South", "95", "5%"),
            ("West", "110", "7%")
        ]
        let widths: [[CGFloat]] = [
            [0.14, 0.07, 0.09],
            [0.11, 0.05, 0.04],
            [0.10, 0.05, 0.04],
            [0.09, 0.06, 0.04]
        ]
        let columns: [CGFloat] = [0.05, 0.40, 0.70]
        for (rowIndex, row) in rows.enumerated() {
            let y = 0.12 + CGFloat(rowIndex) * 0.09
            for (columnIndex, text) in [row.0, row.1, row.2].enumerated() {
                lines.append(RecognizedLine(
                    text: text,
                    frame: CGRect(
                        x: columns[columnIndex],
                        y: y,
                        width: widths[rowIndex][columnIndex],
                        height: 0.04
                    )
                ))
            }
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Quarterly report\n\nRegion\tSales\tGrowth\nNorth\t120\t8%\nSouth\t95\t5%\nWest\t110\t7%"
        )
    }


    func testTwoColumnTableWithShortCellsUsesTabs() {
        let rows: [(String, String)] = [
            ("Item", "Price"),
            ("Coffee", "18"),
            ("Tea", "12"),
            ("Cake", "26")
        ]
        let widths: [[CGFloat]] = [
            [0.12, 0.06],
            [0.10, 0.03],
            [0.05, 0.03],
            [0.07, 0.04]
        ]
        let columns: [CGFloat] = [0.05, 0.55]

        var lines: [RecognizedLine] = []
        for (rowIndex, row) in rows.enumerated() {
            let y = 0.05 + CGFloat(rowIndex) * 0.09
            for (columnIndex, text) in [row.0, row.1].enumerated() {
                lines.append(RecognizedLine(
                    text: text,
                    frame: CGRect(
                        x: columns[columnIndex],
                        y: y,
                        width: widths[rowIndex][columnIndex],
                        height: 0.04
                    )
                ))
            }
        }

        XCTAssertEqual(
            OCRTextLayout.text(from: lines),
            "Item\tPrice\nCoffee\t18\nTea\t12\nCake\t26"
        )
    }

    func testEmptyInputReturnsNil() {
        XCTAssertNil(OCRTextLayout.text(from: []))
        XCTAssertNil(OCRTextLayout.text(from: [
            RecognizedLine(text: "  \n ", frame: CGRect(x: 0, y: 0, width: 1, height: 0.1))
        ]))
    }

    func testQualityRequiresEnoughConfidenceAndText() {
        XCTAssertTrue(
            OCRQuality(text: "Hello", averageConfidence: 0.7, lineCount: 1).isReliable
        )
        XCTAssertFalse(
            OCRQuality(text: "x", averageConfidence: 0.7, lineCount: 1).isReliable
        )
        XCTAssertFalse(
            OCRQuality(text: "Hello", averageConfidence: 0.3, lineCount: 1).isReliable
        )
    }

    func testQualityScoreRewardsLongerResult() {
        let shortHighConfidence = OCRQuality(
            text: "Hi",
            averageConfidence: 0.9,
            lineCount: 1
        )
        let longerSlightlyLowerConfidence = OCRQuality(
            text: String(repeating: "context ", count: 10),
            averageConfidence: 0.7,
            lineCount: 2
        )
        XCTAssertGreaterThan(longerSlightlyLowerConfidence.score, shortHighConfidence.score)
    }

    func testEnhancerUpscalesSmallImage() throws {
        let image = try XCTUnwrap(makeImage(width: 200, height: 100))
        let enhanced = try XCTUnwrap(OCRImageEnhancer.enhanced(from: image))
        XCTAssertEqual(enhanced.width, 400)
        XCTAssertEqual(enhanced.height, 200)
    }

    func testGrayscaleFallbackScalesBoostsContrastAndInverts() throws {
        let source = try XCTUnwrap(CGContext(
            data: nil, width: 2, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        source.setFillColor(gray: 0.25, alpha: 1)
        source.fill(CGRect(x: 0, y: 0, width: 2, height: 1))
        let image = try XCTUnwrap(source.makeImage())
        func sample(inverted: Bool) throws -> Int {
            let result = try XCTUnwrap(OCRImageEnhancer.grayscaleFallback(
                from: image, size: CGSize(width: 4, height: 2), inverted: inverted
            ))
            XCTAssertEqual(result.width, 4)
            XCTAssertEqual(result.height, 2)
            XCTAssertEqual(result.bitsPerPixel, 8)
            let data = try XCTUnwrap(result.dataProvider?.data)
            return Int(try XCTUnwrap(CFDataGetBytePtr(data)).pointee)
        }
        let normal = try sample(inverted: false)
        XCTAssertGreaterThan(normal, 0)
        XCTAssertLessThan(normal, 64)
        XCTAssertEqual(try sample(inverted: true), 255 - normal)
    }

    func testGrayscaleFallbackRejectsOversizeOrInvalidDimensions() throws {
        let image = try XCTUnwrap(makeImage(width: 1, height: 1))
        for size in [CGSize(width: 8_192, height: 8_192), CGSize(width: CGFloat.infinity, height: 1), .zero] {
            XCTAssertNil(OCRImageEnhancer.grayscaleFallback(from: image, size: size, inverted: false))
        }
    }

    private func makeImage(width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
