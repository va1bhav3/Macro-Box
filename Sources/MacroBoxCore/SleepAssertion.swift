import Foundation
import IOKit.pwr_mgt

/// Keeps the Mac from idle-sleeping while a VM is running.
/// The display may still sleep; the VM keeps running either way.
public final class SleepAssertion {
    private var id: IOPMAssertionID = 0
    public private(set) var isHeld = false

    public init() {}

    public func hold(reason: String = "MacroBox virtual machine is running") {
        guard !isHeld else { return }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &id)
        isHeld = (result == kIOReturnSuccess)
    }

    public func release() {
        guard isHeld else { return }
        IOPMAssertionRelease(id)
        isHeld = false
    }

    deinit { release() }
}
