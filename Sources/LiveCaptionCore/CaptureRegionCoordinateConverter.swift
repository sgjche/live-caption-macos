import CoreGraphics

public enum CaptureRegionCoordinateConverter {
    public static func sourceRect(
        selection: CGRect,
        displayFrame: CGRect
    ) -> CGRect {
        CGRect(
            x: selection.minX - displayFrame.minX,
            y: displayFrame.maxY - selection.maxY,
            width: selection.width,
            height: selection.height
        )
    }
}
