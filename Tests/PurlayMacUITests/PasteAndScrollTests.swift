import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import PurlayMacUI

@MainActor
@Suite("Pasteboard attachment handling and scroll bottom check")
struct PasteAndScrollTests {
    private static func makeSamplePNGData() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    private static func makeSampleJPEGData() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.systemGreen.setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        return try #require(rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]))
    }

    @Test("attaches Finder file URLs even when the pasteboard also contains filename string")
    func attachesFinderFileURLWithFilenameString() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("purlay-test-\(UUID().uuidString).png")
        let png = try Self.makeSamplePNGData()
        try png.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([tempURL as NSURL])
        pasteboard.setString(tempURL.lastPathComponent, forType: .string)

        #expect(PickedFiles.shouldAttachFromPasteboard(pasteboard))
        let batch = await PickedFiles.fromPasteboard(pasteboard)
        #expect(batch.unreadable.isEmpty)
        #expect(batch.files.count == 1)
        #expect(batch.files[0].name == tempURL.lastPathComponent)
        #expect(batch.files[0].data == png)
    }

    @Test("attaches raw PNG screenshot, TIFF conversion, and JPEG image bytes")
    func attachesClipboardImages() async throws {
        let png = try Self.makeSamplePNGData()
        let jpeg = try Self.makeSampleJPEGData()

        let pngPasteboard = NSPasteboard.withUniqueName()
        defer { pngPasteboard.releaseGlobally() }
        pngPasteboard.clearContents()
        pngPasteboard.setData(png, forType: .png)
        #expect(PickedFiles.shouldAttachFromPasteboard(pngPasteboard))
        let pngBatch = await PickedFiles.fromPasteboard(pngPasteboard)
        #expect(pngBatch.files.first?.name == "Pasted image.png")
        #expect(pngBatch.files.first?.data == png)

        let tiffImage = try #require(NSImage(data: png))
        let tiffData = try #require(tiffImage.tiffRepresentation)
        let tiffPasteboard = NSPasteboard.withUniqueName()
        defer { tiffPasteboard.releaseGlobally() }
        tiffPasteboard.clearContents()
        tiffPasteboard.setData(tiffData, forType: .tiff)
        #expect(PickedFiles.shouldAttachFromPasteboard(tiffPasteboard))
        let tiffBatch = await PickedFiles.fromPasteboard(tiffPasteboard)
        #expect(tiffBatch.files.first?.name == "Pasted image.png")
        #expect(!(tiffBatch.files.first?.data.isEmpty ?? true))

        let jpegPasteboard = NSPasteboard.withUniqueName()
        defer { jpegPasteboard.releaseGlobally() }
        jpegPasteboard.clearContents()
        jpegPasteboard.setData(jpeg, forType: NSPasteboard.PasteboardType(UTType.jpeg.identifier))
        #expect(PickedFiles.shouldAttachFromPasteboard(jpegPasteboard))
        let jpegBatch = await PickedFiles.fromPasteboard(jpegPasteboard)
        #expect(jpegBatch.files.first?.name == "Pasted image.jpg")
        #expect(jpegBatch.files.first?.data == jpeg)
    }

    @Test("does not treat plain text pasteboard as a file attachment")
    func plainTextIsNotAttached() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("Just a regular message", forType: .string)
        #expect(!PickedFiles.shouldAttachFromPasteboard(pasteboard))
    }

    @Test("ScrollBottom stays true for short feeds and bottom-aligned feeds with safe area bars")
    func scrollBottomCalculation() {
        // Short feed fitting inside visible viewport (even with taller bottom safeAreaBar composer)
        #expect(ScrollBottom.isAtBottom(visibleMaxY: 320, contentHeight: 320, visibleHeight: 450))
        // Tall feed scrolled to bottom inside visibleRect (accounting for safeAreaBar insets)
        #expect(ScrollBottom.isAtBottom(visibleMaxY: 2000, contentHeight: 2000, visibleHeight: 450))
        // Within threshold (80pt)
        #expect(ScrollBottom.isAtBottom(visibleMaxY: 1940, contentHeight: 2000, visibleHeight: 450))
        // Scrolled up significantly past threshold
        #expect(!ScrollBottom.isAtBottom(visibleMaxY: 1500, contentHeight: 2000, visibleHeight: 450))
    }
}
