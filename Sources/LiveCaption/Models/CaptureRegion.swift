import CoreGraphics
import LiveCaptionCore

struct CaptureRegion: Equatable {
    let displayID: CGDirectDisplayID
    let displayName: String
    let globalRect: CGRect
    let displayFrame: CGRect

    var sourceRect: CGRect {
        CaptureRegionCoordinateConverter.sourceRect(
            selection: globalRect,
            displayFrame: displayFrame
        )
    }
}
