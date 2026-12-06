import BastionCore
import BastionWording
import Foundation

/// The list whose deletion the alert is asking about, with the alert's words, worked out
/// when it was asked so the alert does not change under the person's eyes.
struct ListDeletionRequest {
    let listID: UUID
    let text: ListDeletionText
}
