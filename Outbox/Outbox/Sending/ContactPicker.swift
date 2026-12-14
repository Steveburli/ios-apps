import Contacts
import ContactsUI
import UIKit
import OutboxKit

/// One contact, as picked. The picker runs out of process, so no Contacts permission is asked for.
struct PickedContact {
    var name: String
    var handle: String
    var identifier: String
    var birthday: MonthDay?
}

/// Shows the system contact picker. Steve taps a contact, then the number or email to text.
@MainActor
final class ContactPicker: NSObject, CNContactPickerDelegate {
    private static var current: ContactPicker?
    private let completion: @MainActor (PickedContact?) -> Void

    private init(completion: @escaping @MainActor (PickedContact?) -> Void) {
        self.completion = completion
    }

    static func present(completion: @escaping @MainActor (PickedContact?) -> Void) {
        let picker = ContactPicker(completion: completion)
        let controller = CNContactPickerViewController()
        controller.delegate = picker
        controller.displayedPropertyKeys = [CNContactPhoneNumbersKey, CNContactEmailAddressesKey]
        controller.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0")
        // Only phone numbers and emails can be picked, never the contact as a whole.
        controller.predicateForSelectionOfContact = NSPredicate(value: false)
        guard Presenter.present(controller) else {
            completion(nil)
            return
        }
        current = picker
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
        MainActor.assumeIsolated {
            let contact = contactProperty.contact
            var handle = ""
            if let number = contactProperty.value as? CNPhoneNumber {
                handle = number.stringValue
            } else if let email = contactProperty.value as? String {
                handle = email
            }
            finish(PickedContact(name: Self.name(of: contact), handle: handle,
                                 identifier: contact.identifier, birthday: Self.birthday(of: contact)))
        }
    }

    nonisolated func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        MainActor.assumeIsolated { finish(nil) }
    }

    private func finish(_ contact: PickedContact?) {
        completion(contact)
        ContactPicker.current = nil
    }

    private static func name(of contact: CNContact) -> String {
        var parts: [String] = []
        if contact.isKeyAvailable(CNContactGivenNameKey), !contact.givenName.isEmpty { parts.append(contact.givenName) }
        if contact.isKeyAvailable(CNContactFamilyNameKey), !contact.familyName.isEmpty { parts.append(contact.familyName) }
        if parts.isEmpty, contact.isKeyAvailable(CNContactNicknameKey), !contact.nickname.isEmpty { parts.append(contact.nickname) }
        if parts.isEmpty, contact.isKeyAvailable(CNContactOrganizationNameKey) { parts.append(contact.organizationName) }
        return parts.joined(separator: " ")
    }

    private static func birthday(of contact: CNContact) -> MonthDay? {
        guard contact.isKeyAvailable(CNContactBirthdayKey),
              let birthday = contact.birthday, let month = birthday.month, let day = birthday.day else { return nil }
        return MonthDay(month: month, day: day)
    }
}
