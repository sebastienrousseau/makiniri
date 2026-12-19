// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The workspace indicator, as DMS's bar shows niri's workspaces: a dot
// per workspace beside the strip in the menu bar, the shown one filled,
// and the same said in words for VoiceOver and the tooltip.

import AppKit
import Testing
@testable import Tiling

@MainActor struct WorkspaceIndicatorTests {
    let left = CGRect(x: 0, y: 0, width: 100, height: 50)
    let right = CGRect(x: 112, y: 0, width: 200, height: 50)

    @Test func theWorkspaceShownIsSaidFirstWhenThereIsMoreThanOne() {
        var layout = TileLayout(windows: [left, right], focus: 1, focusedApp: "Safari")
        #expect(layout.position == "Safari · 2 of 2")
        layout.workspace = ColumnPlace(index: 0, count: 1)
        #expect(layout.position == "Safari · 2 of 2", "one workspace: nothing to say")
        layout.workspace = ColumnPlace(index: 1, count: 3)
        #expect(layout.position == "Workspace 2 of 3 · Safari · 2 of 2")
        #expect(TileLayout(windows: [left, right], workspace: ColumnPlace(index: 2, count: 3)).position
                == "Workspace 3 of 3 · 2 columns")
        #expect(StripIcon.image(layout).accessibilityDescription == "Makiniri: Workspace 2 of 3 · Safari · 2 of 2")
    }

    @Test func aDotPerWorkspaceTopToBottomTheShownOneFilled() {
        let side = CGRect(x: 36, y: 0, width: StripIcon.dotsWidth, height: 16)
        let three = StripIcon.dots(ColumnPlace(index: 1, count: 3), in: side)
        #expect(three.map(\.shown) == [false, true, false])
        #expect(three[0].rect.minY > three[1].rect.maxY && three[1].rect.minY > three[2].rect.maxY, "top to bottom")
        #expect(three.allSatisfy { side.contains($0.rect) })
        // Nine workspaces: the five around the shown one.
        for (index, row) in [(0, 0), (4, 2), (8, 4)] {
            let nine = StripIcon.dots(ColumnPlace(index: index, count: 9), in: side)
            #expect(nine.count == 5 && nine.firstIndex(where: \.shown) == row, "\(index)")
            #expect(nine.allSatisfy { side.contains($0.rect) })
        }
    }

    @Test func theIconWidensForTheDotsAndFillsOnlyTheShownOne() throws {
        let single = ColumnPlace(index: 0, count: 1)
        let one = StripIcon.image(TileLayout(windows: [left, right], focus: 0, workspace: single))
        #expect(one.size.width == StripIcon.size.width)
        let place = ColumnPlace(index: 0, count: 2)
        let icon = StripIcon.image(TileLayout(windows: [left, right], focus: 0, workspace: place))
        #expect(icon.size.width == StripIcon.size.width + StripIcon.dotsWidth)
        let scale = 4
        let wide = Int(icon.size.width) * scale, high = Int(icon.size.height) * scale
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high,
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: NSRect(x: 0, y: 0, width: wide, height: high))
        NSGraphicsContext.restoreGraphicsState()
        let side = CGRect(x: StripIcon.size.width, y: 0, width: StripIcon.dotsWidth, height: 16)
        let middles = StripIcon.dots(place, in: side).map { dot in
            // The bitmap's rows run top down; the icon's points bottom up.
            bitmap.colorAt(x: Int(dot.rect.midX * CGFloat(scale)),
                           y: high - 1 - Int(dot.rect.midY * CGFloat(scale)))?.alphaComponent ?? 0
        }
        #expect(middles[0] > 0.8 && middles[1] < 0.2, "\(middles)")
    }
}
