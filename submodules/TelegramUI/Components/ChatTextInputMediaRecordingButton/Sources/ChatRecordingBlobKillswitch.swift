import Foundation

/// The server switch that brings back the previous recording blob (`AudioBlob.VoiceBlobView`) in case the liquid
/// glass one misbehaves: any value under this app configuration key, as with the app's other killswitches. While it is
/// on, none of the glass blob runs, not even the background compilation of its pipelines.
public enum ChatRecordingBlobKillswitch {
    static let appConfigurationKey = "ios_killswitch_disable_glass_recording_blob"

    /// `appConfigurationValue` looks a key up in the app configuration.
    /// OldGram: no liquid glass: always on, whatever the server says, so the recording button and the dictation info
    /// sheet always show the classic blob (`VoiceBlobView`), and none of the glass blob runs or is compiled.
    public static func isActive(appConfigurationValue: (String) -> Any?) -> Bool {
        return true
    }
}
