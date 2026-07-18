import CoreGraphics

enum ScreenPermissionService {
    static var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func request() -> Bool {
        CGRequestScreenCaptureAccess()
    }
}
