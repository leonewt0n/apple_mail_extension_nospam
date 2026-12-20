import MailKit

@objc(SpamReturnExtension)
final class MailExtension: NSObject, MEExtension {
    private let handler = ArrivalHandler()
    func handlerForMessageActions() -> MEMessageActionHandler { handler }
}

final class ArrivalHandler: NSObject, MEMessageActionHandler {
    func decideAction(for message: MEMessage, completionHandler: @escaping (MEMessageActionDecision?) -> Void) {
        // Signal only. Never expose message data or change Mail's classification.
        DistributedNotificationCenter.default().postNotificationName(
            .init("local.spamreturn.mac.arrival"), object: nil, userInfo: nil,
            deliverImmediately: true)
        completionHandler(nil)
    }
}
