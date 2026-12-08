import Foundation
import SwiftSignalKit
import TelegramPresentationData
import NotificationsPresentationData

// OldGram: there are no home screen widgets, so WidgetDataContext is not created. Of what it did, only this is
// still needed: the texts the notification service extension shows for a locked app's message and story and for
// an incoming call, in the app's language. It is the notification part of WidgetDataContext, unchanged.
final class OldGramNotificationsPresentationDataContext {
    private var disposable: Disposable?
    
    init(basePath: String, presentationData: Signal<PresentationData, NoError>) {
        self.disposable = (presentationData
        |> map { presentationData -> NotificationsPresentationData in
            var incomingCallString = presentationData.strings.PUSH_PHONE_CALL_REQUEST("").string
            if let range = incomingCallString.range(of: "|") {
                incomingCallString = String(incomingCallString[range.upperBound...])
            }
            
            return NotificationsPresentationData(
                applicationLockedMessageString: presentationData.strings.PUSH_LOCKED_MESSAGE("").string,
                applicationLockedStoryString: presentationData.strings.PUSH_LOCKED_STORY("").string,
                incomingCallString: incomingCallString
            )
        }
        |> distinctUntilChanged).startStrict(next: { value in
            let path = notificationsPresentationDataPath(rootPath: basePath)
            if let data = try? JSONEncoder().encode(value) {
                let _ = try? data.write(to: URL(fileURLWithPath: path), options: [.atomic])
            } else {
                let _ = try? FileManager.default.removeItem(atPath: path)
            }
        })
    }
    
    deinit {
        self.disposable?.dispose()
    }
}
