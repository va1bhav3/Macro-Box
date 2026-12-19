import Foundation
import Virtualization

/// Builds the Virtualization.framework configuration for a bundle.
public enum VMFactory {
    public static func makeConfiguration(for bundle: VMBundle, config: VMConfig) throws -> VZVirtualMachineConfiguration {
        try config.validate()

        let platform = VZMacPlatformConfiguration()
        platform.hardwareModel = try bundle.loadHardwareModel()
        platform.machineIdentifier = try bundle.loadMachineIdentifier()
        platform.auxiliaryStorage = VZMacAuxiliaryStorage(url: bundle.auxiliaryStorageURL)

        let vm = VZVirtualMachineConfiguration()
        vm.platform = platform
        vm.bootLoader = VZMacOSBootLoader()
        vm.cpuCount = clamp(config.cpuCount,
                            VZVirtualMachineConfiguration.minimumAllowedCPUCount,
                            VZVirtualMachineConfiguration.maximumAllowedCPUCount)
        vm.memorySize = clamp(config.memoryMB * 1024 * 1024,
                              VZVirtualMachineConfiguration.minimumAllowedMemorySize,
                              VZVirtualMachineConfiguration.maximumAllowedMemorySize)

        // Display: a fixed, non-Retina screen. Many macro tools need exactly this.
        let graphics = VZMacGraphicsDeviceConfiguration()
        graphics.displays = [VZMacGraphicsDisplayConfiguration(
            widthInPixels: config.display.width,
            heightInPixels: config.display.height,
            pixelsPerInch: config.display.pixelsPerInch)]
        vm.graphicsDevices = [graphics]

        // Disk
        let attachment = try VZDiskImageStorageDeviceAttachment(url: bundle.diskURL, readOnly: false)
        vm.storageDevices = [VZVirtioBlockDeviceConfiguration(attachment: attachment)]

        // Network: NAT through the host. The host is reachable from the guest
        // at the bridge address (usually 192.168.64.1).
        let net = VZVirtioNetworkDeviceConfiguration()
        net.attachment = VZNATNetworkDeviceAttachment()
        if let mac = config.macAddress.flatMap(VZMACAddress.init(string:)) {
            net.macAddress = mac
        }
        vm.networkDevices = [net]

        // Input. The guest gets its OWN keyboard and pointer, which is the whole point:
        // a macro inside the VM can click and type without touching the host's cursor.
        if #available(macOS 14.0, *) {
            vm.keyboards = [VZMacKeyboardConfiguration()]
        } else {
            vm.keyboards = [VZUSBKeyboardConfiguration()]
        }
        vm.pointingDevices = [VZMacTrackpadConfiguration(), VZUSBScreenCoordinatePointingDeviceConfiguration()]

        // Audio out only (no microphone, so the guest never asks for it).
        if config.audioOutput {
            let sound = VZVirtioSoundDeviceConfiguration()
            let out = VZVirtioSoundDeviceOutputStreamConfiguration()
            out.sink = VZHostAudioOutputStreamSink()
            sound.streams = [out]
            vm.audioDevices = [sound]
        }

        vm.entropyDevices = [VZVirtioEntropyDeviceConfiguration()]
        vm.memoryBalloonDevices = [VZVirtioTraditionalMemoryBalloonDeviceConfiguration()]

        // Shared folder: ~/MacroBox Shared shows up in the guest Finder as "My Shared Files".
        if config.shareFolder {
            try FileManager.default.createDirectory(at: Paths.sharedFolder, withIntermediateDirectories: true)
            let share = VZSingleDirectoryShare(directory: VZSharedDirectory(url: Paths.sharedFolder, readOnly: false))
            let fs = VZVirtioFileSystemDeviceConfiguration(tag: VZVirtioFileSystemDeviceConfiguration.macOSGuestAutomountTag)
            fs.share = share
            vm.directorySharingDevices = [fs]
        }

        try vm.validate()
        return vm
    }

    static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
}
